--!strict
-- 공격 하나의 모양과 "지금 여기 서 있으면 맞는가". 그림도 이 값대로 그리므로 보이는 것과 맞는 것이 같다.

local DuelConfig = require(script.Parent:WaitForChild("DuelConfig"))

local DuelHazard = {}

export type Hazard = {
	id: number,
	kind: DuelConfig.Kind,
	wave: number, -- 함께 알려진 것끼리 같은 번호
	x: number,
	z: number,
	dir: number, -- 팔이 가는 쪽(1 이면 왼쪽에서 오른쪽)
	warnAt: number,
	from: number, -- 닿기 시작하는 때
	till: number, -- 끝나는 때
	hp: number,
	gone: boolean, -- 부서졌거나 지워졌다
	cancelled: boolean, -- 보스가 주저앉거나 단계가 바뀌어 지워졌다
	landed: boolean, -- 닿기 시작했다고 알렸다
}

local A = DuelConfig.Attack
local arena = DuelConfig.Arena
local TRAIN_W, TRAIN_L, TRAIN_V, TRAIN_Z = A.train.halfWidth, A.train.length, A.train.speed, A.train.startZ
local BOULDER_R, STEAM_R = A.boulder.radius, A.steam.radius
local ARM_W, ARM_V, ARM_EDGE = A.arm.halfWidth, A.arm.speed, arena.width / 2 + A.arm.overhang
local DEPTH = arena.depth

DuelHazard.TRAIN_SECONDS = (DEPTH - TRAIN_Z + TRAIN_L) / TRAIN_V
DuelHazard.ARM_SECONDS = ARM_EDGE * 2 / ARM_V

-- 열차 앞머리의 z. 끝벽(z = 36)을 넘은 만큼은 이미 부서진 것이다.
function DuelHazard.trainHead(hazard: Hazard, t: number): number
	return TRAIN_Z + TRAIN_V * (t - hazard.from)
end

-- 가로지르는 팔의 x.
function DuelHazard.armX(hazard: Hazard, t: number): number
	return hazard.dir * (ARM_V * (t - hazard.from) - ARM_EDGE)
end

-- 시각 t 에 (x, z)에 선 반지름 pad 의 몸이 맞는가.
function DuelHazard.hits(hazard: Hazard, t: number, x: number, z: number, pad: number): boolean
	if hazard.gone or t < hazard.from or t > hazard.till then
		return false
	end
	local kind = hazard.kind
	if kind == "train" then
		if math.abs(x - hazard.x) >= TRAIN_W + pad then
			return false
		end
		local head = TRAIN_Z + TRAIN_V * (t - hazard.from)
		return z > head - TRAIN_L - pad and z < math.min(head, DEPTH) + pad
	elseif kind == "arm" then
		return math.abs(x - hazard.dir * (ARM_V * (t - hazard.from) - ARM_EDGE)) < ARM_W + pad
	end
	local reach = (if kind == "boulder" then BOULDER_R else STEAM_R) + pad
	local dx, dz = x - hazard.x, z - hazard.z
	return dx * dx + dz * dz < reach * reach
end

return DuelHazard
