--!strict
-- 카메라의 시야각은 이 파일만 바꾼다. 큰 것이 무너질 때 뒤로 물러나고(pull), 섬을 옮길 때 벌어진다(kick).
--   둘이 겹치면 큰 쪽만 보인다. 원래 값은 둘 다 쉬고 있을 때만 읽는다. 벌어진 값을 원래 값으로 외우는 일이 없다.
--   움직임을 줄인 사람에게는 둘 다 하지 않는다.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Lens = {}

Lens.WIDE = 84 -- 물러났을 때의 시야각(도). 늘 잘려 있던 탑 꼭대기가 들어온다
Lens.GAP = 30 -- 한 번 물러난 뒤 이만큼은 다시 물러나지 않는다(초). 잦으면 울렁거리고 흔한 것이 된다
local OPEN, STAY, CLOSE = 0.15, 1.2, 0.7

local base = 0 -- 원래의 시야각. 0이면 쉬는 중이다
local clock = 0
local wide = 0 -- 물러난 정도(0~1)
local holdUntil = -math.huge -- 이때까지 물러나 있다
local pulledAt = -math.huge -- 마지막으로 물러나기 시작한 때
local kicks = { amount = 0, seconds = 1, age = math.huge }

Lens.pulls = 0 -- 물러난 횟수(시험이 본다)

-- 쉬고 있었으면 지금 시야각을 원래 값으로 적는다.
local function wake(): boolean
	local camera = Workspace.CurrentCamera
	if not camera or ClientState.reduced() then
		return false
	end
	if base == 0 then
		base = camera.FieldOfView
	end
	return true
end

-- 뒤로 물러난다. force 면 바로 앞에 물러났어도 또 한다.
function Lens.pull(force: boolean?)
	local open = wide > 0 or clock < holdUntil
	if not open and not force and clock - pulledAt < Lens.GAP then
		return
	end
	if not wake() then
		return
	end
	if not open then
		pulledAt = clock
		Lens.pulls += 1
	end
	holdUntil = clock + OPEN + STAY -- 이미 물러나 있으면 머무는 시간만 다시 센다
end

-- amount 도만큼 벌렸다가 seconds 초에 돌아온다.
function Lens.kick(amount: number, seconds: number)
	if wake() then
		kicks.amount, kicks.seconds, kicks.age = amount, seconds, 0
	end
end

-- 환생 연출을 시작할 때: 처음 시야각으로 돌린다.
function Lens.clear()
	wide, holdUntil, kicks.age = 0, -math.huge, math.huge
	local camera = Workspace.CurrentCamera
	if base > 0 and camera then
		camera.FieldOfView = base
	end
	base = 0
end

local function step(dt: number)
	clock += dt
	if base == 0 then
		return
	end
	wide = if clock < holdUntil then math.min(1, wide + dt / OPEN) else math.max(0, wide - dt / CLOSE)
	kicks.age += dt
	local left = math.max(0, 1 - kicks.age / kicks.seconds)
	if wide <= 0 and left <= 0 and clock >= holdUntil then
		Lens.clear()
		return
	end
	local camera = Workspace.CurrentCamera
	if camera then
		local eased = wide * wide * (3 - 2 * wide)
		camera.FieldOfView = base + math.max(math.max(0, Lens.WIDE - base) * eased, kicks.amount * left * left)
	end
end

function Lens.start()
	RunService.RenderStepped:Connect(step)
end

return Lens
