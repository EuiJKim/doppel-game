--!strict
-- 걷고 뛰는 몸의 간단한 운동 모델. 걷기 16, 뛰는 높이 7.2, 중력 196.2.
-- 쓰는 곳: 통과 가능 증명(시험), 로봇의 길(서버가 정하고 화면이 같은 식으로 그린다).
-- 계획(plan)은 0.05초마다의 행동을 적은 글자열이다: r 달린다, w 선다, R 달리며 뛴다, W 제자리에서 뛴다.

local Config = require(script.Parent:WaitForChild("Config"))
local Traps = require(script.Parent:WaitForChild("Traps"))

local Motion = {}

local DT = 0.05
local STEP = Config.WALK * DT
local V0 = math.sqrt(2 * Config.GRAVITY * Config.JUMP_HEIGHT)
local AIR = 2 * V0 / Config.GRAVITY -- 떠 있는 시간(약 0.54초)
local AIR_TICKS = math.ceil(AIR / DT)
local LAND_PART = AIR - (AIR_TICKS - 1) * DT -- 마지막 틱에서 땅에 닿기까지
local EXIT = Config.CELL_LEN - Config.PAD
local HALF = Config.LANE_HALF

Motion.DT = DT
Motion.AIR = AIR
Motion.JUMP_DIST = Config.WALK * AIR
Motion.BLIND = string.rep("r", 200)

function Motion.height(tau: number): number
	return math.max(0, V0 * tau - Config.GRAVITY * tau * tau / 2)
end

type Trap = Traps.Trap

local R, W, RJ, WJ = string.byte("r"), string.byte("w"), string.byte("R"), string.byte("W")

local function floorAt(trap: Trap?, t: number, x: number, z: number, margin: number): boolean
	if margin > 0 then
		return Traps.floor(trap, t, x - margin, z) and Traps.floor(trap, t, x + margin, z)
	end
	return Traps.floor(trap, t, x, z)
end

-- 한 틱. t 는 틱이 끝나는 시각. 돌려주는 것: 새 x, 새 air(0 = 땅), 높이, 상태("ok" | "hit" | "void")
local function step(
	trap: Trap?,
	t: number,
	x: number,
	air: number,
	action: number,
	z: number,
	margin: number
): (number, number, number, string)
	local run = action == R or action == RJ
	local x0, y0 = x, if air > 0 then Motion.height(air * DT) else 0
	if air == 0 and (action == RJ or action == WJ) then
		air = 1
	elseif air > 0 then
		air += 1
	end
	local y = 0
	if air >= AIR_TICKS then
		-- 이 틱 안에서 땅에 닿는다. 닿는 자리와 틱이 끝나는 자리 둘 다에 바닥이 있어야 한다.
		local landX = if run then x + Config.WALK * LAND_PART else x
		if not floorAt(trap, t, landX, z, margin) then
			return landX, 0, 0, "void"
		end
		air = 0
	elseif air > 0 then
		y = Motion.height(air * DT)
	end
	if run then
		x += STEP
	end
	if air == 0 and not floorAt(trap, t, x, z, margin) then
		return x, 0, 0, "void"
	end
	if trap then
		-- 틱의 끝과 가운데에서 본다(빠른 막대가 틱 사이에 지나가는 것을 놓치지 않게).
		if Traps.hit(trap, t, x, y, z, margin) then
			return x, air, y, "hit"
		end
		local midY = if air > 0 then Motion.height((air - 0.5) * DT) elseif y0 > 0 then y0 / 2 else 0
		if Traps.hit(trap, t - DT / 2, (x0 + x) / 2, midY, z, margin) then
			return x, air, y, "hit"
		end
	end
	return x, air, y, "ok"
end

export type Trace = {
	fell: boolean,
	cause: string?, -- "hit" | "void"
	tick: number, -- 떨어진 틱, 또는 구역을 벗어난(x >= 42) 틱
	x: number,
	y: number,
	jumps: number,
}

-- 계획대로 달려 본다. 계획이 끝난 뒤에는 그냥 달린다.
-- from: 이 틱까지는 이미 지나온 것으로 보고 함정을 겪지 않는다(달리는 도중에 함정이 바뀌었을 때).
function Motion.trace(trap: Trap?, tEnter: number, plan: string, z: number, margin: number?, from: number?): Trace
	local x, air, y = 0, 0, 0
	local jumps = 0
	local m = margin or 0
	local skip = from or 0
	for tick = 1, 400 do
		local action = string.byte(plan, tick) or R
		if air == 0 and (action == RJ or action == WJ) then
			jumps += 1
		end
		local status
		x, air, y, status = step(if tick > skip then trap else nil, tEnter + tick * DT, x, air, action, z, m)
		if status ~= "ok" then
			return { fell = true, cause = status, tick = tick, x = x, y = y, jumps = jumps }
		end
		if air == 0 and x >= EXIT then
			return { fell = false, tick = tick, x = x, y = 0, jumps = jumps }
		end
	end
	return { fell = false, tick = 400, x = x, y = y, jumps = jumps }
end

-- 지나갈 길을 찾는다(깊이 우선, 죽은 상태는 기억한다). 없으면 nil.
-- maxTicks: 이 안에 구역을 벗어나야 한다. margin: 몸을 이만큼 크게, 바닥을 이만큼 좁게 본다(여유 있는 길).
local ORDER = { R, RJ, W, WJ }
function Motion.solve(trap: Trap?, tEnter: number, z: number, maxTicks: number?, margin: number?): string?
	local limit = maxTicks or 160
	local m = margin or 0
	if math.abs(z) > HALF then
		return nil
	end
	local dead: { [number]: boolean } = {}
	local actions = table.create(limit, R)
	local function visit(tick: number, n: number, x: number, air: number): number
		if air == 0 and x >= EXIT then
			return tick
		end
		if tick >= limit then
			return 0
		end
		local key = (tick * 128 + n) * 16 + air
		if dead[key] then
			return 0
		end
		for _, action in ORDER do
			if air > 0 and (action == RJ or action == WJ) then
				continue -- 떠 있는 동안에는 다시 뛸 수 없다
			end
			local x2, air2, _, status = step(trap, tEnter + (tick + 1) * DT, x, air, action, z, m)
			if status == "ok" then
				actions[tick + 1] = action
				local done = visit(tick + 1, if x2 > x then n + 1 else n, x2, air2)
				if done > 0 then
					return done
				end
			end
		end
		dead[key] = true
		return 0
	end
	local done = visit(0, 0, 0, 0)
	if done == 0 then
		return nil
	end
	local chars = table.create(done)
	for tick = 1, done do
		chars[tick] = string.char(actions[tick])
	end
	return table.concat(chars)
end

-- 계획의 뛰는 때를 흔든다(shift: 뛰기마다 옮길 틱 수를 주는 함수). 사람의 박자 실수를 흉내 낸다.
function Motion.jitter(plan: string, shift: () -> number): string
	local n = #plan
	local chars = table.create(n)
	for i = 1, n do
		local c = string.sub(plan, i, i)
		chars[i] = if c == "R" then "r" elseif c == "W" then "w" else c
	end
	local lead = math.max(0, shift())
	local keep = math.min(n, 6) -- 처음 몇 틱은 그대로 둔다(칸에 들어설 때 걸음이 끊기지 않게)
	for i = 1, n do
		local c = string.sub(plan, i, i)
		if c == "R" or c == "W" then
			local j = math.clamp(i + shift(), 1, n)
			if j <= keep and i > keep then
				j = keep + 1
			end
			chars[j] = if chars[j] == "w" then "W" else "R"
		end
	end
	return table.concat(chars, "", 1, keep) .. string.rep("w", lead) .. table.concat(chars, "", keep + 1)
end

-- 계획을 따라갈 때 시각 dt(칸에 들어온 뒤 흐른 시간)의 자리: x, y. 그리기용(틱 사이는 곧게 잇는다).
export type Path = { xs: { number }, ys: { number }, n: number }
function Motion.path(plan: string, ticks: number): Path
	local xs, ys = table.create(ticks + 1, 0), table.create(ticks + 1, 0)
	local x, air, y = 0, 0, 0
	xs[1], ys[1] = 0, 0
	for tick = 1, ticks do
		local action = string.byte(plan, tick) or R
		x, air, y = step(nil, 0, x, air, action, 0, 0)
		xs[tick + 1], ys[tick + 1] = x, y
	end
	return { xs = xs, ys = ys, n = ticks }
end

function Motion.sample(path: Path, dt: number): (number, number)
	local f = math.clamp(dt / DT, 0, path.n)
	local i = math.min(path.n - 1, math.floor(f))
	local a = f - i
	if path.n == 0 then
		return 0, 0
	end
	return path.xs[i + 1] + (path.xs[i + 2] - path.xs[i + 1]) * a, path.ys[i + 1] + (path.ys[i + 2] - path.ys[i + 1]) * a
end

return Motion
