--!nonstrict
-- 견본 전부를 EditableMesh(B)로 둘째 줄에 세운다. 클라이언트에서 만든다 (EditableImage 는 서버에서 복제되지 않는다).
-- 게임 설정에서 "Allow Mesh / Image APIs" 가 꺼져 있으면 조용히 파트 조합으로 바뀐다. 출력 창에 까닭이 찍힌다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AssetKit = require(ReplicatedStorage:WaitForChild("AssetKit"))
local samples = ReplicatedStorage:WaitForChild("SampleAssets")

local folder = Instance.new("Folder")
folder.Name = "MeshKitRow"
folder.Parent = Workspace

local names = {}
for _, module in samples:GetChildren() do
	if module:IsA("ModuleScript") and string.sub(module.Name, -4) == "Mesh" then
		table.insert(names, module.Name)
	end
end
table.sort(names)

local x = 0
local counts = { mesh = 0, parts = 0, none = 0 }
for _, name in names do
	local data = require(samples[name])
	local width = data.boundsMax[1] - data.boundsMin[1]
	x += width / 2
	local _, kind = AssetKit.MeshKit.build(data, {
		cframe = CFrame.new(x, 0.5, -60),
		parent = folder,
		name = name,
		onFallback = function(reason)
			warn(`[MeshKitDemo] {name}: 파트 조합으로 대신함 — {reason}`)
		end,
	})
	counts[kind] += 1
	x += width / 2 + 6
end
print(`[MeshKitDemo] 메시 {counts.mesh}종, 파트 대체 {counts.parts}종, 실패 {counts.none}종`)
