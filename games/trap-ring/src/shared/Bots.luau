--!strict
-- 로봇 일곱. 서버가 칸마다 "어떻게 달릴지"(계획)를 정해 보내고, 화면은 같은 식으로 자리를 계산해 그린다.
-- 떨어질지는 실력과 단계로 정한다(모의와 같은 식). 떨어지기로 했으면 함정의 실제 움직임에
-- 맞는 계획을 골라, 막대가 정말로 지나가는 순간에 날아가게 한다. 엔진을 부르지 않는다.

local Config = require(script.Parent:WaitForChild("Config"))
local Motion = require(script.Parent:WaitForChild("Motion"))
local Rng = require(script.Parent:WaitForChild("Rng"))
local Rules = require(script.Parent:WaitForChild("Rules"))
local Track = require(script.Parent:WaitForChild("Track"))
local Traps = require(script.Parent:WaitForChild("Traps"))

local Bots = {}

-- 화면에 보내는 것: 로봇 하나가 칸 하나를 어떻게 지나는가.
export type Record = {
	seat: number,
	cell: number,
	t0: number, -- 칸에 들어선 서버 시각
	z0: number, -- 들어설 때의 옆 자리
	z: number, -- 이 칸에서 달리는 옆 자리
	plan: string,
	side: boolean, -- 옆길로 간다
	fallTick: number?, -- 떨어지는 틱
	fallCause: string?,
	release: number?, -- 떨어진 뒤 다시 달리기 시작하는 시각
}

type Bot = {
	seat: number,
	enterT: number, -- 다음 칸에 들어설 시각
	enterCell: number,
	resultT: number?, -- 지금 칸의 함정 결과가 나는 시각
	result: string?,
	z: number,
	record: Record?, -- 지금 칸의 계획
	trapId: number?, -- 계획을 세울 때 본 함정
	motion: Traps.Trap?,
}

export type Control = {
	m: Rules.Match,
	rng: Rng.Rng,
	bots: { [number]: Bot },
	out: { Record }, -- 새로 정한 계획(서버가 가져가 보낸다)
	rideOverride: number?, -- 시험용: 모든 로봇이 옆길을 이만큼 탄다
	rideFor: { [number]: number }?, -- 시험용: 자리마다 따로
	stats: { planned: number, noSafe: number, noFall: number, replanned: number },
}

local DT = Motion.DT
local EXIT_X = Config.CELL_LEN - Config.PAD
local RESPAWN_X = Config.CELL_LEN - Config.PAD / 2

Bots.RESPAWN_X = RESPAWN_X

function Bots.new(m: Rules.Match, seed: number): Control
	return {
		m = m,
		rng = Rng.new(seed),
		bots = {},
		out = {},
		rideOverride = nil,
		rideFor = nil,
		stats = { planned = 0, noSafe = 0, noFall = 0, replanned = 0 },
	}
end

local function laneFor(rng: Rng.Rng, kind: string): number
	local side = if rng:next() < 0.5 then -1 else 1
	if kind == "stones" or kind == "bridge" then
		return side * rng:range(0, 1.5)
	end
	return side * rng:range(2.5, 4.5)
end

-- 로봇을 고리 곳곳에 "이미 달리는" 모습으로 놓는다.
function Bots.start(ctl: Control, t: number)
	local m = ctl.m
	-- 처음 온 사람이 있으면 로봇 셋을 그 사람의 칸 조금 앞에 둔다(첫 걸렸다를 8~18초에 보게).
	local stage: { number } = {}
	for _, seat in m.seats do
		if not seat.bot and seat.noRide then
			for back = 2, 4 do
				table.insert(stage, (seat.mine - back) % Config.CELLS)
			end
			break
		end
	end
	local index = 0
	for _, seat in m.seats do
		if seat.bot then
			index += 1
			local cell = stage[index] or (ctl.rng:int(Config.CELLS) - 1)
			seat.pos = (cell - 1) % Config.CELLS
			seat.posT = t - 30
			ctl.bots[seat.id] =
				{ seat = seat.id, enterT = t + 0.2 + (index * 0.37) % 3, enterCell = cell, resultT = nil, result = nil, z = 0 }
		end
	end
end

-- 자리가 로봇으로 바뀌었다(사람이 나감): 그 문에서 새로 달린다.
function Bots.adopt(ctl: Control, seatId: number, t: number)
	local seat = ctl.m.seats[seatId]
	seat.pos = nil
	ctl.bots[seatId] = { seat = seatId, enterT = t + 1.5, enterCell = seat.gate, resultT = nil, result = nil, z = 0 }
end

-- 자리가 사람으로 바뀌었다.
function Bots.drop(ctl: Control, seatId: number)
	ctl.bots[seatId] = nil
end

-- 여유가 가장 큰 길부터 찾는다.
local function safePlan(trap: Traps.Trap, t: number, z: number): string?
	for _, margin in { 0.9, 0.4, 0 } do
		local plan = Motion.solve(trap, t, z, 160, margin)
		if plan then
			return plan
		end
	end
	return nil
end

-- 떨어지는 계획을 고른다: 박자를 놓친 뜀, 또는 그냥 달려듦.
local function failPlan(ctl: Control, trap: Traps.Trap, t: number, z: number, safe: string?): (string?, Motion.Trace?)
	local rng = ctl.rng
	if safe then
		for try = 1, 6 do
			local spread = 2 + try
			local plan = Motion.jitter(safe, function()
				return rng:int(2 * spread + 1) - spread - 1
			end)
			local trace = Motion.trace(trap, t, plan, z)
			if trace.fell then
				return plan, trace
			end
		end
	end
	-- 발판 끝에서 잠깐 머뭇거리다 달려든다(머뭇거림이 짧은 것부터).
	for lead = 0, 40 do
		local plan = string.rep("r", 6) .. string.rep("w", lead)
		local trace = Motion.trace(trap, t, plan, z)
		if trace.fell then
			return plan, trace
		end
	end
	return nil, nil
end

-- 달려 본 결과(trace)를 계획과 로봇에 적는다. 돌려주는 것: 다음 칸에 들어설 시각
local function settle(bot: Bot, record: Record, trace: Motion.Trace): number
	local tail = Track.cellTime(record.cell) - Config.CELL_LEN / Config.WALK
	local at = record.t0 + trace.tick * DT
	if trace.fell then
		local release = Rules.releaseTime(record.t0, at)
		record.fallTick, record.fallCause, record.release = trace.tick, trace.cause, release
		bot.resultT, bot.result = at, "hit"
		return release + (Config.CELL_LEN - RESPAWN_X) / Config.WALK + tail
	end
	record.fallTick, record.fallCause, record.release = nil, nil, nil
	bot.resultT, bot.result = at, "clear"
	return at + (Config.CELL_LEN - trace.x) / Config.WALK + tail
end

-- 지나는 도중에 함정이 바뀌었으면(주인이 거둬 사라졌다, 옆길로 가서 빨라졌다) 남은 길을 다시 계산한다.
-- 그대로 두면 없는 함정에 날아가거나, 빨라진 망치가 몸을 그냥 지나간다.
local function refresh(ctl: Control, t: number)
	local m = ctl.m
	for _, bot in ctl.bots do
		local old, motion = bot.record, bot.motion
		if not old or not motion or not bot.resultT then
			continue
		end
		local trap = m.cells[old.cell]
		local same = trap ~= nil and trap.id == bot.trapId
		if same and trap and trap.motion == motion then
			continue
		end
		local from = math.max(0, math.ceil((t - old.t0) / DT))
		local record = table.clone(old)
		ctl.stats.replanned += 1
		if same and trap then
			bot.motion = trap.motion
			bot.enterT = settle(bot, record, Motion.trace(trap.motion, old.t0, record.plan, record.z, 0, from))
		else
			record.plan = string.sub(old.plan, 1, from)
			bot.enterT = settle(bot, record, Motion.trace(nil, old.t0, record.plan, record.z))
			bot.resultT, bot.result, bot.motion = nil, nil, nil
		end
		bot.z = if record.fallTick then 0 else record.z
		bot.record = record
		table.insert(ctl.out, record)
	end
end

local function enter(ctl: Control, bot: Bot, t: number)
	local m = ctl.m
	local seat = m.seats[bot.seat]
	local cell = bot.enterCell
	local ok = Rules.enterCell(m, seat, cell, t, ctl.rng:int(3))
	if not ok then
		bot.enterT = math.huge
		return
	end
	local trap = m.cells[cell]
	local record: Record = { seat = seat.id, cell = cell, t0 = t, z0 = bot.z, z = bot.z, plan = "", side = false }
	local leave = t + Track.cellTime(cell) -- 다음 칸에 들어설 시각
	bot.resultT, bot.result = nil, nil
	bot.record, bot.trapId, bot.motion = nil, nil, nil
	if trap and not seat.immune then
		local own = trap.owner == seat.id
		local wantRide = false
		if own then
			local fixed = if ctl.rideFor then ctl.rideFor[seat.id] else ctl.rideOverride
			local pref = fixed or seat.ride
			wantRide = trap.rides < pref and Rules.rideOpen(trap.rides, seat.noRide, m.endT - t)
			-- 성격: 항아리가 아주 크면 겁이 나서 지금 건넌다(시험용 고정 값을 줬을 때는 끈다).
			if wantRide and not fixed and trap.pot >= 12 and seat.skill >= 1 then
				wantRide = false
			end
		end
		if wantRide then
			record.side = true
			bot.resultT, bot.result = t + EXIT_X / Config.WALK, "ride"
		else
			ctl.stats.planned += 1
			local z = laneFor(ctl.rng, trap.motion.kind)
			record.z = z
			local safe = safePlan(trap.motion, t, z)
			local chance = math.min(Config.Q_MAX, Config.Q[trap.motion.level + 1] * seat.skill)
			local wantFall = ctl.rng:next() < chance
			local forced = m.forceHit[trap.id]
			if not own and forced and forced > 0 then
				wantFall = true
			end
			local plan: string?, trace: Motion.Trace? = nil, nil
			if wantFall then
				plan, trace = failPlan(ctl, trap.motion, t, z, safe)
				if not plan then
					ctl.stats.noFall += 1
				end
			end
			if not plan or not trace then
				if not safe then
					ctl.stats.noSafe += 1
				end
				local fallback: string = safe or ""
				plan = fallback
				trace = Motion.trace(trap.motion, t, fallback, z)
			end
			local tr = trace :: Motion.Trace
			record.plan = plan :: string
			leave = settle(bot, record, tr)
			bot.record, bot.trapId, bot.motion = record, trap.id, trap.motion
			if tr.fell and not own and forced and forced > 0 then
				m.forceHit[trap.id] = forced - 1
			end
		end
	end
	bot.z = if record.fallTick then 0 else record.z
	bot.enterT = leave
	bot.enterCell = Track.nextCell(cell)
	table.insert(ctl.out, record)
end

-- 시각 t 까지의 로봇 일을 시간 순서대로 한다.
function Bots.step(ctl: Control, t: number)
	local m = ctl.m
	refresh(ctl, t) -- 사람이 바꾼 것
	while m.phase == "run" do
		local nextBot: Bot? = nil
		local nextT = math.huge
		local isResult = false
		for _, bot in ctl.bots do
			local resultT = bot.resultT or math.huge
			local eventT = math.min(resultT, bot.enterT)
			if eventT <= t and (eventT < nextT or (eventT == nextT and nextBot and bot.seat < nextBot.seat)) then
				nextBot, nextT, isResult = bot, eventT, resultT <= bot.enterT
			end
		end
		if not nextBot then
			break
		end
		if nextT >= m.endT then
			break
		end
		if isResult then
			local seat = m.seats[nextBot.seat]
			Rules.trapResult(m, seat, seat.pos :: number, nextBot.result :: string, nextT)
			nextBot.resultT, nextBot.result = nil, nil
		else
			enter(ctl, nextBot, nextT)
		end
		refresh(ctl, nextT)
	end
end

----------------------------------------------------------------------------------------------------
-- 그리기용: 계획에서 자리를 계산한다(화면과 시험이 쓴다)

local paths: { [string]: Motion.Path } = {}
local function pathOf(plan: string): Motion.Path
	local path = paths[plan]
	if not path then
		path = Motion.path(plan, #plan + 140)
		paths[plan] = path
	end
	return path
end

local function smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

export type Pose = { x: number, y: number, z: number, wx: number, wz: number, heading: number, state: string, spin: number }

-- 시각 t 의 자리. x 는 칸 좌표(48 을 넘으면 끝을 도는 길), y 는 길 윗면에서의 높이.
function Bots.pose(record: Record, t: number): Pose
	local dt = math.max(0, t - record.t0)
	local x, y, z = 0, 0, record.z
	local state, spin = "run", 0
	local fallTick = record.fallTick
	local fallT = if fallTick then fallTick * DT else math.huge
	if dt >= fallT and fallTick then
		local path = pathOf(record.plan)
		local fx, fy = Motion.sample(path, fallT)
		local release = (record.release or (record.t0 + fallT + Config.TUMBLE)) - record.t0
		local since = dt - fallT
		local void = record.fallCause == "void"
		local outZ = if z >= 0 then 1 else -1
		-- 구르기의 끝 자리
		local ex, ey, ez = fx + 3, if void then -5 else 0.5, z + outZ * 5
		if since < Config.TUMBLE then
			local u = since / Config.TUMBLE
			x = fx + 3 * u
			z = z + outZ * 5 * u
			y = if void then fy - 5 * u * u else fy + (ey - fy) * u + 7 * 4 * u * (1 - u)
			state, spin = "tumble", u * 3
		elseif dt < release then
			local v = smooth((since - Config.TUMBLE) / math.max(0.05, release - fallT - Config.TUMBLE))
			x = ex + (RESPAWN_X - ex) * v
			z = ez + (0 - ez) * v
			y = ey + (0 - ey) * v + 3 * math.sin(math.pi * v)
			state = "glide"
		else
			x = RESPAWN_X + Config.WALK * (dt - release)
			z = 0
		end
	else
		x, y = Motion.sample(pathOf(record.plan), dt)
		z = record.z0 + (record.z - record.z0) * smooth(x / 5)
		if record.side then
			z += (Config.SIDE_Z - record.z) * (smooth(x / Config.SIDE_RAMP) - smooth(
				(x - Config.CELL_LEN + Config.SIDE_RAMP) / Config.SIDE_RAMP
			))
		end
		if y > 0 then
			state = "air"
		end
	end
	local wx, wz, heading = Track.along(record.cell, x, z)
	return { x = x, y = y, z = z, wx = wx, wz = wz, heading = heading, state = state, spin = spin }
end

return Bots
