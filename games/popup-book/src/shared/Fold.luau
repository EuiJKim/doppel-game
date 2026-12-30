--!strict
-- 접힘과 솟음의 각도 곡선(순수 계산).
-- 각도는 도 단위: 0 = 서 있음, 90 = 뒤로 완전히 누움. 음수는 앞으로 기운 것(예비 동작, 지나침).
-- u 는 책등에서의 거리 비율(0 = 책등, 1 = 쪽의 바깥 끝). 높이가 큰 종이는 느리게 움직인다.
--
-- 눕기:  (1) 모두 함께 앞으로 살짝 움찔한다(예비 동작)  (2) 바깥쪽부터 차례로, 점점 빨라지며 눕는다
-- 솟기:  (3) 안쪽부터 차례로 솟는다  (4) 서는 자리를 조금 지나쳤다가 흔들리며 멈춘다(덜 감쇠된 스프링)

local Config = require(script.Parent:WaitForChild("Config"))

local Fold = {}

local F = Config.Fold

export type Item = { h: number, u: number }

local function clampHeight(height: number): number
	return math.clamp(height, 3, 40)
end

-- 무게 등급 0~3. 예비 동작의 길이를 정한다(무거울수록 길게).
function Fold.weight(height: number): number
	if height < 6 then
		return 0
	elseif height < 14 then
		return 1
	elseif height < 24 then
		return 2
	end
	return 3
end

function Fold.antiTime(height: number): number
	return F.antiBase + F.antiPerWeight * Fold.weight(height)
end

-- 가장 무거운 조각의 예비 동작이 끝나는 때. 그때까지 모두 움찔한 자세로 기다린다.
function Fold.antiHold(): number
	return F.antiBase + F.antiPerWeight * 3
end

-- 눕는 데 걸리는 시간. 크기가 k 배면 시간은 √k 배.
function Fold.fallTime(height: number): number
	return math.clamp(F.fallBase * math.sqrt(clampHeight(height) / F.refHeight), F.fallMin, F.fallMax)
end

function Fold.omega(height: number): number
	return F.omega / math.sqrt(clampHeight(height) / F.refHeight)
end

-- 솟은 뒤 흔들림이 가라앉는 데 걸리는 시간.
function Fold.settleTime(height: number): number
	return math.log(1 / F.settle) / (F.zeta * Fold.omega(height))
end

-- 지나침의 크기(도). 덜 감쇠된 스프링의 넘침 비율 exp(-πζ/√(1-ζ²)) 에 90 을 곱한 값.
function Fold.overshoot(): number
	return 90 * math.exp(-math.pi * F.zeta / math.sqrt(1 - F.zeta * F.zeta))
end

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- 눕기의 뼈대: t = 0 에 움찔하기 시작하고, start 부터 눕는다.
local function fall(height: number, t: number, start: number): number
	if t <= 0 then
		return 0
	end
	local anti = -F.antiAmp * 90
	if t < start then
		return anti * smooth(t / Fold.antiTime(height))
	end
	local tau = (t - start) / Fold.fallTime(height)
	if tau >= 1 then
		return 90
	end
	return anti + (90 - anti) * tau * tau
end

-- 솟기의 뼈대: t = 0 에 솟기 시작한다.
local function rise(height: number, t: number): number
	if t <= 0 then
		return 90
	end
	if t >= Fold.settleTime(height) then
		return 0
	end
	local w = Fold.omega(height)
	local z = F.zeta
	local wd = w * math.sqrt(1 - z * z)
	return 90 * math.exp(-z * w * t) * (math.cos(wd * t) + z * w / wd * math.sin(wd * t))
end

function Fold.fallDelay(u: number): number
	return Fold.antiHold() + F.fallStagger * (1 - math.clamp(u, 0, 1))
end

function Fold.riseDelay(u: number): number
	return F.riseStagger * math.clamp(u, 0, 1)
end

-- 쪽이 접힐 때 한 조각의 각도. t 는 접힘이 시작한 뒤의 시간.
function Fold.fallAngle(height: number, u: number, t: number): number
	return fall(height, t, Fold.fallDelay(u))
end

-- 쪽이 솟을 때 한 조각의 각도. t 는 솟음이 시작한 뒤의 시간.
function Fold.riseAngle(height: number, u: number, t: number): number
	return rise(height, t - Fold.riseDelay(u))
end

-- 조건이 바뀌어 조각 하나가 서거나 누울 때(낮밤 등). 차례를 기다리지 않는다.
function Fold.toggleAngle(height: number, standing: boolean, t: number): number
	if standing then
		return rise(height, t)
	end
	return fall(height, t, Fold.antiTime(height))
end

function Fold.toggleTime(height: number, standing: boolean): number
	if standing then
		return Fold.settleTime(height)
	end
	return Fold.antiTime(height) + Fold.fallTime(height)
end

-- 쪽 전체가 눕는 데 걸리는 시간.
function Fold.fallTotal(items: { Item }): number
	local total = 0
	for _, item in items do
		total = math.max(total, Fold.fallDelay(item.u) + Fold.fallTime(item.h))
	end
	return math.min(total, F.maxFall)
end

-- 쪽 전체가 솟아 자리를 잡는 데 걸리는 시간.
function Fold.riseTotal(items: { Item }): number
	local total = 0
	for _, item in items do
		total = math.max(total, Fold.riseDelay(item.u) + Fold.settleTime(item.h))
	end
	return math.min(total, F.maxRise)
end

return Fold
