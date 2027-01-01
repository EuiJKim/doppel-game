-- 순수 규칙 모듈(src/shared)을 흉내 엔진 없이 바로 불러온다. 수천 판을 빨리 돌리려고 쓴다. 소스는 게임과 같은 파일이다.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local R = require("@lune/roblox") :: any

local Pure = {}

local modules = {}

local function load(name)
	if modules[name] then
		return modules[name]
	end
	local env = {}
	for _, key in
		{ "math", "table", "string", "bit32", "assert", "error", "type", "tostring", "tonumber", "pairs", "ipairs", "next", "select" }
	do
		env[key] = (getfenv() :: any)[key]
	end
	env.typeof = typeof
	for _, key in { "Vector3", "Color3", "Enum", "CFrame" } do
		env[key] = R[key]
	end
	env.script = { Parent = {
		WaitForChild = function(_self, child)
			return child
		end,
	} }
	env.require = load
	local source = "--!native\n--!optimize 2\n" .. fs.readFile("src/shared/" .. name .. ".luau")
	local chunk = luau.load(source, { debugName = name, environment = env, injectGlobals = false, codegenEnabled = true })
	modules[name] = chunk()
	return modules[name]
end

Pure.load = load
return Pure
