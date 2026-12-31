--!strict
-- 손맛: 내 함정이 가까워질 때의 심장 박동과 화면 가장자리, 거뒀다·자폭의 짧은 멈춤과 카메라 흔들림.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Runner = require(script.Parent:WaitForChild("Runner"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Juice = {}

local player = Players.LocalPlayer

local shakeAmount, shakeUntil, shakeSpan = 0, 0, 1
local stopUntil = 0
local stopped: { root: Part, velocity: Vector3, spin: Vector3 }? = nil
local nextBeat = 0
local tension = 0 -- 0..1, 내 함정이 가까울수록 크다
local baseFov: number? = nil
local rng = Random.new(7)

local APPROACH = 80 -- 이 거리(스터드)부터 떨리기 시작한다

function Juice.tension(): number
	return tension
end

-- 카메라를 흔든다.
function Juice.shake(amount: number, seconds: number)
	local now = ClientState.now()
	if now > shakeUntil or amount >= shakeAmount then
		shakeAmount, shakeUntil, shakeSpan = amount, now + seconds, seconds
	end
end

-- 짧은 멈춤: 몸을 그 자리에 붙잡았다가 놓는다.
function Juice.hitstop(seconds: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("Part") or root.Anchored then
		return
	end
	stopped = { root = root, velocity = root.AssemblyLinearVelocity, spin = root.AssemblyAngularVelocity }
	stopUntil = ClientState.now() + seconds
	root.Anchored = true
end

-- 멈춤을 그만둔다(몸을 다른 곳으로 옮겼다. 옛 속도를 되살리지 않는다).
function Juice.clear()
	local hold = stopped
	stopped = nil
	if hold and hold.root.Parent then
		hold.root.Anchored = false
	end
end

function Juice.stopping(): boolean
	return stopped ~= nil
end

function Juice.update(now: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")

	local hold = stopped
	if hold and now >= stopUntil then
		stopped = nil
		if hold.root.Parent and Runner.mode() ~= "glide" then
			hold.root.Anchored = false
			hold.root.AssemblyLinearVelocity = hold.velocity
			hold.root.AssemblyAngularVelocity = hold.spin
		end
	end

	if humanoid then
		if now < shakeUntil then
			local k = shakeAmount * (shakeUntil - now) / shakeSpan
			humanoid.CameraOffset = Vector3.new(rng:NextNumber(-k, k), rng:NextNumber(-k, k), rng:NextNumber(-k, k) * 0.5)
		elseif shakeAmount > 0 then
			shakeAmount = 0
			humanoid.CameraOffset = Vector3.zero
		end
	end

	-- 내 함정이 가까워지면: 박동이 빨라지고, 항아리가 클수록 세다.
	local distance = Runner.distanceToMine()
	local trap = ClientState.myTrap()
	local target = 0
	if distance and trap and distance < APPROACH and distance > -30 and ClientState.get().phase == "run" then
		local closeness = 1 - math.clamp(distance / APPROACH, 0, 1)
		local weight = math.clamp(0.45 + trap.pot / 16, 0.45, 1)
		target = closeness * weight
	end
	tension += (target - tension) * 0.2
	if tension < 0.01 then
		tension = 0
	end
	if tension > 0.08 and now >= nextBeat then
		nextBeat = now + (0.95 - 0.55 * tension)
		Sfx.heartbeat(tension)
		Juice.shake(0.08 * tension, 0.12)
	end
	-- 시야를 살짝 좁힌다(숨을 죽이는 느낌)
	local camera = Workspace.CurrentCamera
	if camera then
		local base = baseFov or camera.FieldOfView
		baseFov = base
		local want = base - 5 * tension
		if math.abs(camera.FieldOfView - want) > 0.05 then
			camera.FieldOfView = want
		end
	end
end

return Juice
