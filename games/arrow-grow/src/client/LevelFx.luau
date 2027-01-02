--!strict
-- 레벨이 오른 순간: 빛의 고리가 몸을 훑고 올라가고 머리 위에 "레벨 12!"가 뜬다. 쏘기는 멈추지 않고 큰 글씨 자리도 쓰지 않는다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Signal = require(Shared:WaitForChild("Signal"))
local Skills = require(Shared:WaitForChild("Skills"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local LootFx = require(script.Parent:WaitForChild("LootFx"))
local Pulse = require(script.Parent:WaitForChild("Pulse"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local LevelFx = {}

LevelFx.up = Signal.new() :: Signal.Signal<number>

local NOTES = { 1, 1.26, 1.5, 2 }
local NOTE_GAP = 0.08
local SECONDS = 0.75
local RING, CHIPS = 8, 10 -- 떠오르는 고리의 토막 수, 나선으로 솟는 빛 조각 수
local seen: number? = nil -- 이미 보여 준 레벨

-- 발밑에서 빛의 고리가 몸을 훑고 올라가 머리 위에서 활짝 펴진다. 몸과 겨눈 곳 사이를 막지 않게 속이 비었다.
type Lift = { parts: { Part }, age: number }
local lift: Lift? = nil

local function drop()
	local now = lift
	lift = nil
	if now then
		for _, part in now.parts do
			part:Destroy()
		end
	end
end

local function raise()
	drop()
	local parts: { Part } = {}
	for index = 1, RING + CHIPS do
		local part = DebrisPool.newPart("LevelRing")
		part.Material = Enum.Material.Neon
		part.Color = if index % 3 == 0 then Color3.new(1, 1, 1) else Theme.Gold
		part.Transparency = 0.1
		part.CFrame = DebrisPool.PARK
		part.Parent = ArrowFx.folder()
		parts[index] = part
	end
	lift = { parts = parts, age = 0 }
end

local function step(dt: number)
	local now = lift
	if not now then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	now.age += dt
	if now.age >= SECONDS or not root or not root:IsA("BasePart") then
		drop()
		return
	end
	local t = now.age / SECONDS
	local open = 1 - (1 - t) ^ 2
	local foot = root.Position - Vector3.new(0, 2.8, 0)
	local frames: { CFrame } = {}
	local wide = 2.1 + 2.6 * math.max(0, t - 0.55) / 0.45
	for index, part in now.parts do
		if index <= RING then
			local angle = index / RING * math.pi * 2 + t * 3
			part.Size = Vector3.new(0.28, 0.28, wide * math.pi * 2 / RING * 0.8) * (1 - 0.6 * t)
			frames[index] = CFrame.new(foot + Vector3.new(0, 7.2 * open, 0)) * CFrame.Angles(0, angle, 0) * CFrame.new(wide, 0, 0)
		else
			local late = math.clamp(t * 1.5 - (index - RING) / CHIPS * 0.5, 0, 1)
			local angle = index * 2.4 + late * 5
			local size = 0.42 * math.sin(late * math.pi)
			part.Size = Vector3.new(0.05 + size, 0.05 + size * 2.4, 0.05 + size)
			frames[index] = CFrame.new(foot + Vector3.new(math.cos(angle) * 2.5, 9 * late, math.sin(angle) * 2.5))
		end
		part.Transparency = 0.1 + 0.9 * t * t * t
	end
	Workspace:BulkMoveTo(now.parts :: any, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function play(level: number)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		if not ClientState.reduced() then
			raise()
		end
		ArrowFx.number(root.Position + Vector3.new(0, 6, 0), string.format("레벨 %d!", level), Theme.Gold, true, true)
		ArrowFx.burst(root.Position + Vector3.new(0, 2, 0), Theme.Gold, 20)
	end
	Pulse.ring(Theme.Gold, 3, 14, 0.4)
	for index, note in NOTES do
		task.delay((index - 1) * NOTE_GAP, function()
			Sfx.note(note, 0.5)
		end)
	end
	if level == 2 then
		Hud.toast("스킬을 하나 찍을 수 있습니다! 쏘면서 골라도 됩니다", Theme.Gold, 5) -- 한 번만 나오는 안내라 더 오래
	elseif level - 1 > Skills.ALL then
		Hud.toast(string.format("레벨 %d! 별 조각 +%d", level, Config.Level.frag), Theme.Gold)
	end
	LevelFx.up:Fire(level)
end

-- 지금 레벨을 본다. 올랐으면 보여 준다. 환생 연출로 화면을 치운 동안과 여러 단계를 뛰는 동안에는 미뤄 둔다.
local function look()
	local state = ClientState.get()
	if not state or not Hud.root().Visible or LootFx.leaping() then
		return
	end
	local level = state.profile.level
	local last = seen
	seen = level
	if last and level > last then
		play(level)
	end
end

function LevelFx.start()
	RunService.Heartbeat:Connect(look)
	RunService.RenderStepped:Connect(step)
end

return LevelFx
