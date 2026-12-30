--!strict
-- 가벼운 효과: 종이 조각이 튀는 것과 화면 흔들림.
-- 화면 흔들림은 쌓인 충격(trauma, 0~1)의 제곱에 비례하고 빠르게 줄어든다. 카메라를 직접 건드리지 않고
-- Humanoid.CameraOffset 을 조금 움직인다(기본 카메라와 다투지 않는다).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Theme = require(Shared:WaitForChild("Theme"))

local Fx = {}

type Scrap = { part: Part, velocity: Vector3, spin: Vector3, life: number }

local MAX_SCRAPS = 40
local GRAVITY = 60 -- 종이라서 천천히 떨어진다
local SHAKE_DECAY = 1.6 -- 초당 줄어드는 충격
local SHAKE_MAX = 0.35 -- 가장 크게 흔들릴 때의 이동(스터드)

Fx.shakeEnabled = true

local folder: Folder
local scraps: { Scrap } = {}
local resting: { Part } = {}
local trauma = 0
local clock = 0
local random = Random.new(7)

local COLORS = { Theme.Paper.cream, Theme.Paper.white, Theme.Paper.coral, Theme.Paper.mustard }

function Fx.scrapCount(): number
	return #scraps
end

function Fx.trauma(): number
	return trauma
end

-- 종이 조각을 흩뿌린다. direction 을 주면 그쪽으로 쏠린다.
function Fx.scraps(at: Vector3, count: number, direction: Vector3?)
	for _ = 1, count do
		if #scraps >= MAX_SCRAPS then
			break
		end
		local scrap: Part
		local reused = table.remove(resting)
		if reused then
			scrap = reused
		else
			scrap = Instance.new("Part")
			scrap.Name = "Scrap"
			scrap.Anchored = true
			scrap.CanCollide = false
			scrap.CanTouch = false
			scrap.CanQuery = false
			scrap.CastShadow = false
			scrap.Material = Enum.Material.SmoothPlastic
		end
		scrap.Size = Vector3.new(random:NextNumber(0.5, 1.2), 0.08, random:NextNumber(0.4, 0.9))
		scrap.Color = COLORS[random:NextInteger(1, #COLORS)]
		scrap.CFrame = CFrame.new(at)
		scrap.Parent = folder
		local spread = Vector3.new(random:NextNumber(-1, 1), random:NextNumber(0.4, 1.4), random:NextNumber(-1, 1)) * 14
		table.insert(scraps, {
			part = scrap,
			velocity = spread + (direction or Vector3.zero) * 26,
			spin = Vector3.new(random:NextNumber(-6, 6), random:NextNumber(-6, 6), random:NextNumber(-6, 6)),
			life = random:NextNumber(0.9, 1.5),
		})
	end
end

-- 화면을 흔든다. amount: 약 0.15, 중 0.3, 강 0.5.
function Fx.shake(amount: number)
	trauma = math.clamp(trauma + amount, 0, 1)
end

function Fx.update(dt: number)
	clock += dt
	for index = #scraps, 1, -1 do
		local scrap = scraps[index]
		scrap.life -= dt
		if scrap.life <= 0 then
			scrap.part.Parent = nil
			table.insert(resting, scrap.part)
			table.remove(scraps, index)
		else
			scrap.velocity = scrap.velocity * (1 - math.min(1, dt * 2.5)) - Vector3.new(0, GRAVITY * dt, 0)
			local spin = scrap.spin * dt
			scrap.part.CFrame = (scrap.part.CFrame + scrap.velocity * dt) * CFrame.Angles(spin.X, spin.Y, spin.Z)
		end
	end

	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if trauma > 0 then
		trauma = math.max(0, trauma - SHAKE_DECAY * dt)
		if humanoid then
			local power = if Fx.shakeEnabled then trauma * trauma * SHAKE_MAX else 0
			humanoid.CameraOffset = Vector3.new(math.noise(clock * 16, 0.3) * power * 2, math.noise(0.7, clock * 16) * power * 2, 0)
		end
	elseif humanoid and humanoid.CameraOffset ~= Vector3.zero then
		humanoid.CameraOffset = Vector3.zero
	end
end

function Fx.start()
	folder = Instance.new("Folder")
	folder.Name = "PopupFx"
	folder.Parent = Workspace
end

return Fx
