// Small Roblox-aware driver around the official Luau analyzer.
// Usage: rbxcheck --defs=<defs.d.luau> --map=<modules.tsv> [--solver=old|new] [--mode=strict|nonstrict]
// modules.tsv lines: <virtual path>\t<file path>\t<module|script>
#include "Luau/BuiltinDefinitions.h"
#include "Luau/Config.h"
#include "Luau/Frontend.h"
#include "Luau/ModuleResolver.h"
#include "Luau/Parser.h"
#include "Luau/StringUtils.h"
#include "Luau/TypeCheckLimits.h"
#include "Luau/TypeInfer.h"
#include "Luau/Flags.h"
#include "Luau/LValue.h"
#include "Luau/Predicate.h"
#include "Luau/Scope.h"
#include "Luau/Type.h"
#include "Luau/TypeArena.h"

#include <cstdio>
#include <cstring>
#include <fstream>
#include <map>
#include <optional>
#include <sstream>
#include <string>
#include <vector>

LUAU_FASTINT(LuauTarjanChildLimit)
LUAU_FASTINT(LuauTypeInferIterationLimit)
LUAU_FASTINT(LuauTypeInferRecursionLimit)

struct Entry
{
    std::string file;
    bool isScript = false;
};

static std::map<std::string, Entry> gModules;

static std::optional<std::string> slurp(const std::string& path)
{
    std::ifstream in(path, std::ios::binary);
    if (!in)
        return std::nullopt;
    std::stringstream ss;
    ss << in.rdbuf();
    return ss.str();
}

static std::string parentOf(const std::string& name)
{
    size_t pos = name.find_last_of('/');
    if (pos == std::string::npos)
        return name;
    return name.substr(0, pos);
}

static std::optional<std::string> constantString(Luau::AstExpr* expr)
{
    if (Luau::AstExprConstantString* s = expr->as<Luau::AstExprConstantString>())
        return std::string(s->value.data, s->value.size);
    return std::nullopt;
}

struct RbxFileResolver : Luau::FileResolver
{
    std::optional<Luau::SourceCode> readSource(const Luau::ModuleName& name) override
    {
        auto it = gModules.find(name);
        if (it == gModules.end())
            return std::nullopt;
        std::optional<std::string> source = slurp(it->second.file);
        if (!source)
            return std::nullopt;
        return Luau::SourceCode{*source, it->second.isScript ? Luau::SourceCode::Script : Luau::SourceCode::Module};
    }

    std::optional<Luau::ModuleInfo> resolveModule(const Luau::ModuleInfo* context, Luau::AstExpr* node, const Luau::TypeCheckLimits& limits) override
    {
        if (Luau::AstExprGlobal* g = node->as<Luau::AstExprGlobal>())
        {
            std::string n = g->name.value;
            if (n == "game")
                return Luau::ModuleInfo{"game"};
            if (n == "workspace")
                return Luau::ModuleInfo{"game/Workspace"};
            if (n == "script" && context)
                return Luau::ModuleInfo{context->name};
            return std::nullopt;
        }

        if (!context)
            return std::nullopt;

        if (Luau::AstExprIndexName* idx = node->as<Luau::AstExprIndexName>())
        {
            std::string key = idx->index.value;
            if (key == "Parent")
                return Luau::ModuleInfo{parentOf(context->name)};
            return Luau::ModuleInfo{context->name + "/" + key};
        }

        if (Luau::AstExprIndexExpr* idx = node->as<Luau::AstExprIndexExpr>())
        {
            if (std::optional<std::string> key = constantString(idx->index))
                return Luau::ModuleInfo{context->name + "/" + *key};
            return std::nullopt;
        }

        if (Luau::AstExprCall* call = node->as<Luau::AstExprCall>())
        {
            Luau::AstExprIndexName* fn = call->func->as<Luau::AstExprIndexName>();
            if (!fn || !call->self || call->args.size < 1)
                return std::nullopt;
            std::optional<std::string> arg = constantString(call->args.data[0]);
            if (!arg)
                return std::nullopt;
            std::string method = fn->index.value;
            if (method == "GetService")
                return Luau::ModuleInfo{"game/" + *arg};
            if (method == "WaitForChild" || method == "FindFirstChild")
                return Luau::ModuleInfo{context->name + "/" + *arg};
            return std::nullopt;
        }

        return std::nullopt;
    }

    std::string getHumanReadableModuleName(const Luau::ModuleName& name) const override
    {
        auto it = gModules.find(name);
        if (it == gModules.end())
            return name;
        return it->second.file;
    }
};

struct RbxConfigResolver : Luau::ConfigResolver
{
    Luau::Config config;

    explicit RbxConfigResolver(Luau::Mode mode)
    {
        config.mode = mode;
    }

    const Luau::Config& getConfig(const Luau::ModuleName& name, const Luau::TypeCheckLimits& limits) const override
    {
        return config;
    }
};

// ---- Roblox-specific typing that luau-lsp also provides (old solver only) ----

// x:IsA("ClassName") narrows x to ClassName
struct MagicIsA : Luau::MagicFunction
{
    std::optional<Luau::WithPredicate<Luau::TypePackId>> handleOldSolver(
        Luau::TypeChecker& typeChecker,
        const Luau::ScopePtr& scope,
        const Luau::AstExprCall& expr,
        Luau::WithPredicate<Luau::TypePackId> withPredicate
    ) override
    {
        if (expr.args.size != 1)
            return std::nullopt;
        auto index = expr.func->as<Luau::AstExprIndexName>();
        auto str = expr.args.data[0]->as<Luau::AstExprConstantString>();
        if (!index || !str)
            return std::nullopt;
        std::optional<Luau::LValue> lvalue = Luau::tryGetLValue(*index->expr);
        std::optional<Luau::TypeFun> tfun = scope->lookupType(std::string(str->value.data, str->value.size));
        if (!lvalue || !tfun)
            return std::nullopt;
        Luau::TypeArena& arena = *typeChecker.currentModule->internalTypes;
        Luau::TypePackId booleanPack = arena.addTypePack({typeChecker.booleanType});
        return Luau::WithPredicate<Luau::TypePackId>{booleanPack, {Luau::IsAPredicate{std::move(*lvalue), expr.location, tfun->type}}};
    }

    bool infer(const Luau::MagicFunctionCallContext&) override
    {
        return false;
    }
};

// x:FindFirstChildOfClass("ClassName") and friends return ClassName?
struct MagicFindOfClass : Luau::MagicFunction
{
    std::optional<Luau::WithPredicate<Luau::TypePackId>> handleOldSolver(
        Luau::TypeChecker& typeChecker,
        const Luau::ScopePtr& scope,
        const Luau::AstExprCall& expr,
        Luau::WithPredicate<Luau::TypePackId> withPredicate
    ) override
    {
        if (expr.args.size < 1)
            return std::nullopt;
        auto str = expr.args.data[0]->as<Luau::AstExprConstantString>();
        if (!str)
            return std::nullopt;
        std::optional<Luau::TypeFun> tfun = scope->lookupType(std::string(str->value.data, str->value.size));
        if (!tfun || !tfun->typeParams.empty() || !tfun->typePackParams.empty())
            return std::nullopt;
        Luau::TypeArena& arena = *typeChecker.currentModule->internalTypes;
        Luau::TypeId optional = Luau::makeOption(typeChecker.builtinTypes, arena, tfun->type);
        return Luau::WithPredicate<Luau::TypePackId>{arena.addTypePack({optional})};
    }

    bool infer(const Luau::MagicFunctionCallContext&) override
    {
        return false;
    }
};

// x:Clone() returns the type of x
struct MagicClone : Luau::MagicFunction
{
    std::optional<Luau::WithPredicate<Luau::TypePackId>> handleOldSolver(
        Luau::TypeChecker& typeChecker,
        const Luau::ScopePtr& scope,
        const Luau::AstExprCall& expr,
        Luau::WithPredicate<Luau::TypePackId> withPredicate
    ) override
    {
        auto index = expr.func->as<Luau::AstExprIndexName>();
        if (!index)
            return std::nullopt;
        Luau::TypeArena& arena = *typeChecker.currentModule->internalTypes;
        auto instanceType = typeChecker.checkExpr(scope, *index->expr);
        return Luau::WithPredicate<Luau::TypePackId>{arena.addTypePack({instanceType.type})};
    }

    bool infer(const Luau::MagicFunctionCallContext&) override
    {
        return false;
    }
};

static bool attachTo(Luau::GlobalTypes& globals, const char* className, const char* method, std::shared_ptr<Luau::MagicFunction> magic)
{
    std::optional<Luau::TypeFun> tfun = globals.globalScope->lookupType(className);
    if (!tfun)
        return false;
    const Luau::ExternType* cls = Luau::get<Luau::ExternType>(Luau::follow(tfun->type));
    if (!cls)
        return false;
    const Luau::Property* prop = Luau::lookupExternTypeProp(cls, method);
    if (!prop || !prop->readTy)
        return false;
    Luau::TypeId ty = Luau::follow(*prop->readTy);
    if (!Luau::get<Luau::FunctionType>(ty))
        return false;
    Luau::attachMagicFunction(ty, std::move(magic));
    return true;
}

static void applyRobloxMagic(Luau::GlobalTypes& globals)
{
    bool ok = true;
    ok = attachTo(globals, "Instance", "IsA", std::make_shared<MagicIsA>()) && ok;
    ok = attachTo(globals, "Instance", "Clone", std::make_shared<MagicClone>()) && ok;
    for (const char* name : {"FindFirstChildOfClass", "FindFirstChildWhichIsA", "FindFirstAncestorOfClass", "FindFirstAncestorWhichIsA"})
        ok = attachTo(globals, "Instance", name, std::make_shared<MagicFindOfClass>()) && ok;
    if (!ok)
        fprintf(stderr, "warning: some Roblox magic functions could not be attached\n");

    // Enum.Material etc. as type names: expose EnumMaterial as Enum.Material
    std::unordered_map<Luau::Name, Luau::TypeFun> enumTypes;
    for (const auto& kv : globals.globalScope->exportedTypeBindings)
    {
        const std::string& name = kv.first;
        if (name.size() <= 4 || name.compare(0, 4, "Enum") != 0 || name == "EnumItem")
            continue;
        if (name.size() > 9 && name.compare(name.size() - 9, 9, "_INTERNAL") == 0)
            continue;
        enumTypes.emplace(name.substr(4), kv.second);
    }
    globals.globalScope->importedTypeBindings["Enum"] = std::move(enumTypes);
}

static int assertionHandler(const char* expr, const char* file, int line, const char* function)
{
    printf("%s(%d): ASSERTION FAILED: %s\n", file, line, expr);
    fflush(stdout);
    return 1;
}

int main(int argc, char** argv)
{
    Luau::assertHandler() = assertionHandler;
    setLuauFlagsDefault();

    // The Roblox definitions are large; luau-lsp raises this limit for the same reason.
    if (FInt::LuauTarjanChildLimit > 0 && FInt::LuauTarjanChildLimit < 15000)
        FInt::LuauTarjanChildLimit.value = 15000;

    std::string defsPath;
    std::string mapPath;
    Luau::Mode mode = Luau::Mode::Nonstrict;
    Luau::SolverMode solver = Luau::SolverMode::Old;

    for (int i = 1; i < argc; ++i)
    {
        if (strncmp(argv[i], "--defs=", 7) == 0)
            defsPath = argv[i] + 7;
        else if (strncmp(argv[i], "--map=", 6) == 0)
            mapPath = argv[i] + 6;
        else if (strcmp(argv[i], "--mode=strict") == 0)
            mode = Luau::Mode::Strict;
        else if (strcmp(argv[i], "--mode=nonstrict") == 0)
            mode = Luau::Mode::Nonstrict;
        else if (strcmp(argv[i], "--solver=old") == 0)
            solver = Luau::SolverMode::Old;
        else if (strcmp(argv[i], "--solver=new") == 0)
            solver = Luau::SolverMode::New;
        else if (strncmp(argv[i], "--fflags=", 9) == 0)
            setLuauFlags(argv[i] + 9);
        else
        {
            fprintf(stderr, "unknown option %s\n", argv[i]);
            return 2;
        }
    }

    if (mapPath.empty())
    {
        fprintf(stderr, "usage: rbxcheck --defs=<file> --map=<tsv> [--solver=old|new] [--mode=strict|nonstrict]\n");
        return 2;
    }

    {
        std::ifstream in(mapPath);
        if (!in)
        {
            fprintf(stderr, "cannot open map %s\n", mapPath.c_str());
            return 2;
        }
        std::string line;
        while (std::getline(in, line))
        {
            if (line.empty())
                continue;
            size_t a = line.find('\t');
            size_t b = line.find('\t', a + 1);
            if (a == std::string::npos || b == std::string::npos)
                continue;
            Entry e;
            e.file = line.substr(a + 1, b - a - 1);
            e.isScript = line.substr(b + 1) == "script";
            gModules[line.substr(0, a)] = e;
        }
    }

    Luau::FrontendOptions frontendOptions;
    frontendOptions.runLintChecks = true;

    RbxFileResolver fileResolver;
    RbxConfigResolver configResolver(mode);
    Luau::Frontend frontend(solver, &fileResolver, &configResolver, frontendOptions);

    Luau::registerBuiltinGlobals(frontend, frontend.globals);

    if (!defsPath.empty())
    {
        std::optional<std::string> defs = slurp(defsPath);
        if (!defs)
        {
            fprintf(stderr, "cannot open definitions %s\n", defsPath.c_str());
            return 2;
        }
        Luau::LoadDefinitionFileResult result = frontend.loadDefinitionFile(frontend.globals, frontend.globals.globalScope, *defs, "@roblox", false);
        if (!result.success)
        {
            fprintf(stderr, "definitions failed to load\n");
            for (const Luau::ParseError& e : result.parseResult.errors)
                fprintf(stderr, "  defs(%d,%d): %s\n", e.getLocation().begin.line + 1, e.getLocation().begin.column + 1, e.getMessage().c_str());
            if (result.module)
                for (const Luau::TypeError& e : result.module->errors)
                    fprintf(stderr, "  defs(%d,%d): %s\n", e.location.begin.line + 1, e.location.begin.column + 1, Luau::toString(e).c_str());
            return 2;
        }
    }

    if (!defsPath.empty() && solver == Luau::SolverMode::Old)
        applyRobloxMagic(frontend.globals);

    Luau::freeze(frontend.globals.globalTypes);

    int problems = 0;
    int checked = 0;
    for (const auto& kv : gModules)
    {
        Luau::CheckResult cr;
        try
        {
            cr = frontend.check(kv.first);
        }
        catch (const Luau::InternalCompilerError& ice)
        {
            fprintf(stderr, "%s: INTERNAL ERROR: %s\n", kv.second.file.c_str(), ice.what());
            ++problems;
            continue;
        }
        ++checked;

        for (const Luau::TypeError& error : cr.errors)
        {
            std::string name = fileResolver.getHumanReadableModuleName(error.moduleName);
            const char* kind = Luau::get_if<Luau::SyntaxError>(&error.data) ? "SyntaxError" : "TypeError";
            std::string msg = Luau::toString(error, Luau::TypeErrorToStringOptions{&fileResolver});
            printf("%s(%d,%d): %s: %s\n", name.c_str(), error.location.begin.line + 1, error.location.begin.column + 1, kind, msg.c_str());
            ++problems;
        }
        for (const Luau::LintWarning& w : cr.lintResult.errors)
        {
            printf("%s(%d,%d): LintError %s: %s\n", kv.second.file.c_str(), w.location.begin.line + 1, w.location.begin.column + 1, Luau::LintWarning::getName(w.code), w.text.c_str());
            ++problems;
        }
        for (const Luau::LintWarning& w : cr.lintResult.warnings)
        {
            printf("%s(%d,%d): Lint %s: %s\n", kv.second.file.c_str(), w.location.begin.line + 1, w.location.begin.column + 1, Luau::LintWarning::getName(w.code), w.text.c_str());
            ++problems;
        }
    }

    printf("rbxcheck: %d module(s) checked, %d problem(s)\n", checked, problems);
    return problems == 0 ? 0 : 1;
}
