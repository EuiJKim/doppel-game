--!strict
-- 함정 네 종류의 움직임. 모두 (서버 시각, 단계, 씨앗)의 순수 함수다. 엔진을 부르지 않는다.
-- 서버는 이 표(Trap)만 보내고, 화면마다 같은 식으로 그리고 같은 식으로 맞았는지 본다.
-- 칸 좌표: x 는 칸 시작에서 달리는 방향(0..48), z 는 오른쪽(-6..6), y 는 길 윗면에서의 높이.
-- 함정 구역은 x 6..42 이다. 양 끝 6스터드는 안전 발판이다.

local Config = require(script.Parent:WaitForChild("Config"))
local Rng = require(script.Parent:WaitForChild("Rng"))

local Traps = {}

export type Trap = {
	kind: string,
	seed: number,
	level: number, -- 0, 1, 2
	born: number, -- 솟기 시작한 서버 시각
	tBase: number, -- 지금 단계가 시작된 시각
	phases: { number }, -- tBase 때의 위상(단계가 바뀌어도 이어진다)
}

local TAU = 2 * math.pi
local ZONE0, ZONE1 = Config.PAD, Config.CELL_LEN - Config.PAD
local HALF = Config.LANE_HALF

Traps.ZONE0 = ZONE0
Traps.ZONE1 = ZONE1

-- 망치와 다리는 "눈 감고 똑바로 달리면 걸리는 비율"이 0.22 / 0.42 / 0.62 근처가 되게 맞췄다.
-- 막대와 징검돌은 뛰지 않으면 거의 늘 걸린다. 이 둘은 뛰는 박자를 흔든 값으로 단계 차이만 맞췄다.
-- 재는 시험: tests/suites/traps.luau, 맞출 때 쓴 도구: tests/tune.luau
local BAR = {
	pillars = { 15, 33 },
	radius = 6.6,
	half = 0.6, -- 막대 굵기의 절반
	top = 1.6, -- 막대 윗면(이보다 높이 뛰면 넘는다)
	period = { 5.0, 2.2, 1.4 },
	dir2 = { 1, -1, -1 }, -- 둘째 막대의 방향(1단계부터 반대로 돈다)
}
local HAMMER = {
	xs = { 12, 24, 36 },
	pivot = 11,
	arm = 9.5,
	head = 1.5, -- 머리(정육면체) 크기의 절반
	amp = math.rad(65),
	-- 0단계는 셋이 같은 박자이고, 달리는 속도에 맞춰 차례로 늦다(하나를 지나면 셋을 다 지난다).
	period = { { 5.4, 5.4, 5.4 }, { 4.2, 4.2, 4.2 }, { 3.1, 2.6, 3.4 } },
}
local BRIDGE = {
	planks = 6,
	len = 6,
	period = { 3.8, 3.0, 2.6 },
	off = { 0.45, 0.7, 0.9 },
	lag = { 0.375, 0.33, 0.3 }, -- 판 하나마다 꺼지는 때가 늦는 정도(초). 0단계는 달리는 속도와 같다
	warn = 0.6,
	grace = 1.0, -- 단계가 바뀐 뒤 이 동안은 모든 판이 켜져 있다(튀지 않게)
}
local STONES = {
	gaps = 3, -- 틈의 수(돌은 그보다 하나 적다)
	gap = { 3, 4, 5 },
	width = { 8, 6, 4 },
	blend = 1.0, -- 단계가 바뀔 때 이 시간에 걸쳐 돌이 옮겨 간다
}

Traps.BAR, Traps.HAMMER, Traps.BRIDGE, Traps.STONES = BAR, HAMMER, BRIDGE, STONES

local function rate(kind: string, level: number, index: number): number
	local l = level + 1
	if kind == "bar" then
		return TAU / BAR.period[l] * (if index == 2 then BAR.dir2[l] else 1)
	elseif kind == "hammer" then
		return TAU / HAMMER.period[l][index]
	elseif kind == "bridge" then
		return 1
	end
	return 0
end

function Traps.new(kind: string, seed: number, t: number): Trap
	local rng = Rng.new(seed)
	local phases = {}
	if kind == "bar" then
		phases = { rng:range(0, TAU), rng:range(0, TAU) }
	elseif kind == "hammer" then
		local base = rng:range(0, TAU)
		for k = 1, #HAMMER.xs do
			local lead = (HAMMER.xs[k] - HAMMER.xs[1]) / Config.WALK
			phases[k] = base - rate(kind, 0, k) * lead
		end
	elseif kind == "bridge" then
		phases = { rng:range(0, BRIDGE.period[1]) }
	end
	return { kind = kind, seed = seed, level = 0, born = t, tBase = t, phases = phases }
end

function Traps.phase(trap: Trap, index: number, t: number): number
	return trap.phases[index] + rate(trap.kind, trap.level, index) * (t - trap.tBase)
end

-- 한 단계 올린다. 위상은 그 시각의 값에서 이어진다(자리가 튀지 않는다).
function Traps.levelUp(trap: Trap, t: number): Trap
	local phases = {}
	for index in trap.phases do
		phases[index] = Traps.phase(trap, index, t)
	end
	return { kind = trap.kind, seed = trap.seed, level = math.min(2, trap.level + 1), born = trap.born, tBase = t, phases = phases }
end

-- 솟는 중인가(이 동안은 해가 없다)
function Traps.rising(trap: Trap, t: number): boolean
	return t < trap.born + Config.RISE
end

-- 솟은 정도 0..1 (그리기용)
function Traps.riseAlpha(trap: Trap, t: number): number
	return math.clamp((t - trap.born) / Config.RISE, 0, 1)
end

----------------------------------------------------------------------------------------------------
-- 도는 막대

function Traps.barAngle(trap: Trap, index: number, t: number): number
	return Traps.phase(trap, index, t)
end

local function barHit(trap: Trap, t: number, x: number, y: number, z: number, margin: number): boolean
	if y >= BAR.top then
		return false
	end
	local reach = BAR.half + Config.BODY_R + margin
	for index, px in BAR.pillars do
		local dx = x - px
		if math.abs(dx) < BAR.radius + reach then
			local a = Traps.phase(trap, index, t)
			local ux, uz = math.cos(a), math.sin(a)
			local along = math.clamp(dx * ux + z * uz, 0, BAR.radius)
			local ex, ez = dx - ux * along, z - uz * along
			if ex * ex + ez * ez < reach * reach then
				return true
			end
		end
	end
	return false
end

----------------------------------------------------------------------------------------------------
-- 흔들 망치

-- 망치 머리의 가운데: (옆 자리 z, 높이 y, 흔들린 각도)
function Traps.hammerHead(trap: Trap, index: number, t: number): (number, number, number)
	local angle = HAMMER.amp * math.sin(Traps.phase(trap, index, t))
	return HAMMER.arm * math.sin(angle), HAMMER.pivot - HAMMER.arm * math.cos(angle), angle
end

local function hammerHit(trap: Trap, t: number, x: number, y: number, z: number, margin: number): boolean
	local reach = HAMMER.head + Config.BODY_R + margin
	for index, hx in HAMMER.xs do
		if math.abs(x - hx) < reach then
			local hz, hy = Traps.hammerHead(trap, index, t)
			if math.abs(z - hz) < reach and y < hy + HAMMER.head and y + Config.BODY_H > hy - HAMMER.head then
				return true
			end
		end
	end
	return false
end

----------------------------------------------------------------------------------------------------
-- 깜박 다리

-- 판 index(1..6)의 상태: "on" 켜짐, "warn" 곧 꺼짐(깜박임), "off" 꺼짐
function Traps.plank(trap: Trap, index: number, t: number): string
	local l = trap.level + 1
	local period = BRIDGE.period[l]
	local cycle = ((Traps.phase(trap, 1, t) - (index - 1) * BRIDGE.lag[l]) / period) % 1
	local offFrom = 1 - BRIDGE.off[l] / period
	local state = if cycle >= offFrom then "off" elseif cycle >= offFrom - BRIDGE.warn / period then "warn" else "on"
	if state == "off" and (t - trap.tBase < BRIDGE.grace or t < trap.born + Config.RISE) then
		return "warn"
	end
	return state
end

----------------------------------------------------------------------------------------------------
-- 징검돌

-- 지금의 틈, 돌 폭, 돌 길이(단계가 바뀐 직후에는 섞인 값)
function Traps.stones(trap: Trap, t: number): (number, number, number)
	local l = trap.level + 1
	local gap, width = STONES.gap[l], STONES.width[l]
	if trap.level > 0 then
		local a = math.clamp((t - trap.tBase) / STONES.blend, 0, 1)
		if a < 1 then
			a = a * a * (3 - 2 * a)
			gap = STONES.gap[l - 1] + (gap - STONES.gap[l - 1]) * a
			width = STONES.width[l - 1] + (width - STONES.width[l - 1]) * a
		end
	end
	return gap, width, (ZONE1 - ZONE0 - STONES.gaps * gap) / (STONES.gaps - 1)
end

-- 돌 index(1..3)가 시작하는 x
function Traps.stoneStart(gap: number, len: number, index: number): number
	return ZONE0 + gap + (index - 1) * (len + gap)
end

----------------------------------------------------------------------------------------------------
-- 판정

-- 움직이는 것에 맞았는가. (x, z) 는 몸의 가운데, y 는 발바닥의 높이.
function Traps.hit(trap: Trap, t: number, x: number, y: number, z: number, margin: number?): boolean
	if t < trap.born + Config.RISE then
		return false
	end
	if trap.kind == "bar" then
		return barHit(trap, t, x, y, z, margin or 0)
	elseif trap.kind == "hammer" then
		return hammerHit(trap, t, x, y, z, margin or 0)
	end
	return false
end

-- 발밑에 바닥이 있는가.
function Traps.floor(trap: Trap?, t: number, x: number, z: number): boolean
	if math.abs(z) > HALF then
		return false
	end
	if not trap or x <= ZONE0 or x >= ZONE1 or t < trap.born + Config.RISE then
		return true
	end
	if trap.kind == "bridge" then
		local index = math.clamp(math.floor((x - ZONE0) / BRIDGE.len) + 1, 1, BRIDGE.planks)
		return Traps.plank(trap, index, t) ~= "off"
	elseif trap.kind == "stones" then
		local gap, width, len = Traps.stones(trap, t)
		if math.abs(z) > width / 2 then
			return false
		end
		local u = (x - ZONE0 - gap) % (len + gap)
		return u <= len and x - ZONE0 >= gap
	end
	return true
end

-- 바닥을 따로 그려야 하는 함정인가(이 칸의 평평한 바닥을 치운다)
function Traps.ownsFloor(kind: string): boolean
	return kind == "bridge" or kind == "stones"
end

return Traps
