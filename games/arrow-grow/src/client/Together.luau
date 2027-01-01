--!strict
-- 옆 사람이 성을 무너뜨리면 내 앞에도 그 조각이 잠깐 쏟아진다. 폭풍이 조금 찬 것은 서버가 정한다(Rules.cheer).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Pulse = require(script.Parent:WaitForChild("Pulse"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Together = {}

local GAP = 0.2 -- 조각을 쏟는 간격(초)
local EACH = 4 -- 한 번에 쏟는 조각
local turn = 0

-- stage 번 성의 벽 위에서 조각과 금빛 가루가 쏟아진다.
function Together.rain(stage: number)
	turn += 1
	local mine = turn
	local slot = Layout.slot(stage)
	local box = Layout.gateBox(slot)
	local wide = (box.maxX - box.minX) * 0.9
	local color = Ui.arrowColor(stage)
	Sfx.breaking()
	Pulse.ring(Theme.Gold, 4, 18, 0.5)
	task.spawn(function()
		local waves = math.floor(Config.Together.seconds / GAP)
		for _ = 1, if ClientState.reduced() then math.ceil(waves / 3) else waves do
			if mine ~= turn then
				return
			end
			for index = 1, EACH do
				local at = Vector3.new(
					Layout.stageX(slot) + (math.random() * 2 - 1) * wide,
					box.maxY * (1 + 0.3 * math.random()),
					box.maxZ + 3 + math.random() * 5
				)
				local size = 0.8 + math.random() * 1.2
				DebrisPool.spawn(
					CFrame.new(at),
					Vector3.new(size, size * 0.7, size),
					if index == 1 then Theme.Gold else color,
					if index == 1 then Enum.Material.Neon else Enum.Material.SmoothPlastic,
					Vector3.new((math.random() * 2 - 1) * 6, math.random() * 6, 4 + math.random() * 8)
				)
			end
			task.wait(GAP)
		end
	end)
end

function Together.start()
	local player = Players.LocalPlayer
	local seen = player:GetAttribute("CheerShow")
	RunService.Heartbeat:Connect(function()
		local value = player:GetAttribute("CheerShow")
		if value ~= seen then
			seen = value
			if type(value) == "number" and value % 1000 >= 1 then
				Together.rain(value % 1000)
			end
		end
	end)
end

return Together
