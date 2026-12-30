--!nonstrict
-- 견본 전부를 파트 조합(C)으로 한 줄에 세운다. 서버에서 만들므로 모든 플레이어에게 보인다.
-- 아무 설정도 필요 없다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AssetKit = require(ReplicatedStorage:WaitForChild("AssetKit"))
local samples = ReplicatedStorage:WaitForChild("SampleAssets")

local folder = Instance.new("Folder")
folder.Name = "PartKitRow"
folder.Parent = Workspace

local names = {}
for _, module in samples:GetChildren() do
	if module:IsA("ModuleScript") and string.sub(module.Name, -5) == "Parts" then
		table.insert(names, module.Name)
	end
end
table.sort(names)

local x = 0
for _, name in names do
	local data = require(samples[name])
	local width = data.boundsMax[1] - data.boundsMin[1]
	x += width / 2
	AssetKit.PartKit.build(data, { cframe = CFrame.new(x, 0.5, -30), parent = folder, name = name })
	x += width / 2 + 6
end
print(`[PartKitDemo] 파트 조합 {#names}종을 세웠다`)
