--!strict
-- 피할 길 찾기. 새 공격을 알리기 전에 한 번 돌려서, 길이 없으면 알리기를 미룬다.
-- 실제로 걸을 수 있는 움직임(걷다가 멈추기, 서 있다가 한 번 구르기)을 하나씩 해 보고, 안 맞는 것이 있으면 그 길을 돌려준다.
-- 그래서 "있다"는 답에는 늘 그대로 따라 하면 되는 길이 붙어 있다.

local DuelConfig = require(script.Parent:WaitForChild("DuelConfig"))
local DuelHazard = require(script.Parent:WaitForChild("DuelHazard"))

local DuelPath = {}

-- 그대로 따라 하면 안 맞는 길. wait 초 서 있다가 (dx, dz)로 walk 초 걷거나, roll 이 true 면 그때 한 번 구른다.
export type Plan = { wait: number, dx: number, dz: number, walk: number, roll: boolean }

local STEP = 0.02 -- 판정 걸음과 같다. 더 성기면 스쳐 지나가는 열차를 놓친다
local PAD = DuelConfig.Player.radius + 0.35 -- 조금 넉넉하게 본다
local WALK = DuelConfig.Player.walk * 0.9 -- 걷기 시작이 굼뜬 만큼 느리게 센다
local WALKS = { 0.35, 0.6, 0.9, 1.3 }
local ROLL_T, ROLL_D, ROLL_SAFE = DuelConfig.Player.rollSeconds, DuelConfig.Player.rollDistance, DuelConfig.Player.rollSafe
local STAND: Plan = { wait = 0, dx = 0, dz = 0, walk = 0, roll = false }

-- 길을 따라갈 때 시각 t(지금부터의 초)의 자리.
function DuelPath.at(plan: Plan, x: number, z: number, t: number): (number, number)
	local after = t - plan.wait
	if after <= 0 then
		return x, z
	end
	local far = if plan.roll then ROLL_D * math.min(1, after / ROLL_T) else WALK * math.min(plan.walk, after)
	return DuelConfig.clamp(x + plan.dx * far, z + plan.dz * far)
end

local function safe(list: { DuelHazard.Hazard }, now: number, x: number, z: number, plan: Plan): boolean
	local free = if plan.roll then plan.wait else math.huge
	for _, hazard in list do
		-- 이 공격이 닿는 동안만 본다(그 밖의 때는 볼 것이 없다)
		for index = math.max(1, math.floor((hazard.from - now) / STEP)), math.ceil((hazard.till - now) / STEP) do
			local t = index * STEP
			if t >= free and t <= free + ROLL_SAFE - 0.02 then
				continue
			end
			local px, pz = DuelPath.at(plan, x, z, t)
			if DuelHazard.hits(hazard, now + t, px, pz, PAD) then
				return false
			end
		end
	end
	return true
end

-- now 에 (x, z)에 서 있고 구르기가 cooldown 초 뒤에 된다. wait 초 동안은 꼼짝하지 않는다고 칠 때 안 맞는 길.
function DuelPath.find(hazards: { DuelHazard.Hazard }, now: number, x: number, z: number, cooldown: number, wait: number): Plan?
	local list: { DuelHazard.Hazard } = {}
	local horizon = 0
	for _, hazard in hazards do
		if not hazard.gone and hazard.till > now then
			table.insert(list, hazard)
			horizon = math.max(horizon, hazard.till - now)
		end
	end
	if #list == 0 or safe(list, now, x, z, STAND) then
		return STAND
	end
	for _, walk in WALKS do
		for turn = 0, 15 do
			local angle = turn * math.pi / 8
			local plan: Plan = { wait = wait, dx = math.cos(angle), dz = math.sin(angle), walk = walk, roll = false }
			if safe(list, now, x, z, plan) then
				return plan
			end
		end
	end
	local first = math.max(wait, cooldown)
	for late = 0, math.ceil(math.max(0, horizon - first) / 0.1) do
		for turn = 0, 7 do
			local angle = turn * math.pi / 4
			local plan: Plan = { wait = first + late * 0.1, dx = math.cos(angle), dz = math.sin(angle), walk = 0, roll = true }
			if safe(list, now, x, z, plan) then
				return plan
			end
		end
	end
	return nil
end

-- 꼼짝하지 않으면 wait 초 안에 맞는가(그러면 "기다렸다가 움직이기"는 따질 것이 없다).
function DuelPath.hitWhileWaiting(hazards: { DuelHazard.Hazard }, now: number, x: number, z: number, wait: number): boolean
	for index = 1, math.ceil(wait / STEP) do
		for _, hazard in hazards do
			if DuelHazard.hits(hazard, now + index * STEP, x, z, PAD) then
				return true
			end
		end
	end
	return false
end

return DuelPath
