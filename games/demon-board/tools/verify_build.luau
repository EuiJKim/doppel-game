-- 빌드한 장소 파일을 다시 읽어, 그 안의 스크립트가 원본 파일과 글자 하나까지 같은지 본다.
--   실행(게임 폴더에서): lune run tools/verify_build.luau
-- 스튜디오 없이 할 수 있는 확인이다. 스튜디오가 이 파일을 제대로 여는지는 여기서 알 수 없다.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local PLACE = "build/DemonBoard.rbxl"
local game = roblox.deserializePlace(fs.readFile(PLACE))

-- default.project.json 의 연결과 같다.
local ROOTS = {
	{ dir = "src/shared", service = "ReplicatedStorage", path = { "Shared" } },
	{ dir = "src/client", service = "ReplicatedStorage", path = { "Client" } },
	{ dir = "src/server", service = "ServerScriptService", path = { "Server" } },
	{ dir = "src/loader", service = "StarterPlayer", path = { "StarterPlayerScripts" } },
}

local problems = {}
local checked = 0
local classes = {}

local function find(root, names)
	local at = root
	for _, name in names do
		at = at and at:FindFirstChild(name)
	end
	return at
end

local function expectClass(file)
	if string.match(file, "%.server%.luau$") then
		return "Script", (string.gsub(file, "%.server%.luau$", ""))
	elseif string.match(file, "%.client%.luau$") then
		return "LocalScript", (string.gsub(file, "%.client%.luau$", ""))
	end
	return "ModuleScript", (string.gsub(file, "%.luau$", ""))
end

local function walk(dir, instance, label)
	if not instance then
		table.insert(problems, "장소 파일에 없다: " .. label)
		return
	end
	local seen = {}
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			seen[entry] = true
			local child = instance:FindFirstChild(entry)
			if fs.isFile(path .. "/init.luau") then
				if not child or child.ClassName ~= "ModuleScript" then
					table.insert(problems, "폴더 모듈이 없다: " .. path)
				elseif child.Source ~= fs.readFile(path .. "/init.luau") then
					table.insert(problems, "내용이 다르다: " .. path .. "/init.luau")
				else
					checked += 1
				end
			end
			walk(path, child, label .. "." .. entry)
		elseif string.match(entry, "%.luau$") and entry ~= "init.luau" then
			local className, name = expectClass(entry)
			seen[name] = true
			local child = instance:FindFirstChild(name)
			if not child then
				table.insert(problems, "장소 파일에 없다: " .. path)
			elseif child.ClassName ~= className then
				table.insert(problems, string.format("종류가 다르다: %s (%s, 기대 %s)", path, child.ClassName, className))
			elseif child.Source ~= fs.readFile(path) then
				table.insert(problems, "내용이 다르다: " .. path)
			else
				checked += 1
				classes[className] = (classes[className] or 0) + 1
			end
		end
	end
	-- 거꾸로: 장소 파일에만 있는 스크립트가 없는지
	for _, child in instance:GetChildren() do
		if
			(child.ClassName == "ModuleScript" or child.ClassName == "Script" or child.ClassName == "LocalScript") and not seen[child.Name]
		then
			table.insert(problems, "원본이 없는 스크립트: " .. label .. "." .. child.Name)
		end
	end
end

for _, root in ROOTS do
	walk(root.dir, find(game:GetService(root.service), root.path), root.service .. "." .. table.concat(root.path, "."))
end

-- 서버 코드가 클라이언트에 복제되는 곳에 들어가지 않았는지
for _, service in { "ReplicatedStorage", "ReplicatedFirst", "StarterPlayer", "StarterGui", "Workspace" } do
	for _, item in game:GetService(service):GetDescendants() do
		if item.ClassName == "Script" then
			table.insert(problems, "서버 스크립트가 복제되는 곳에 있다: " .. item:GetFullName())
		end
	end
end

print(
	string.format(
		"견준 스크립트 %d개 (모듈 %d, 서버 %d, 클라이언트 %d)",
		checked,
		classes.ModuleScript or 0,
		classes.Script or 0,
		classes.LocalScript or 0
	)
)
print(string.format("장소 파일 크기 %d 바이트", #fs.readFile(PLACE)))
if #problems > 0 then
	for _, line in problems do
		print("  문제: " .. line)
	end
	print("VERIFY FAILED")
	process.exit(1)
end
print("VERIFY OK")
