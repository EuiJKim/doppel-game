--!strict
-- 한 판의 규칙. 엔진을 부르지 않는다(시각은 늘 밖에서 넣어 준다).
-- 서버(MatchService)와 로봇(Bots)과 시험이 같은 코드를 쓴다.
--
-- 자리 8개. 자리 k(0..7)의 문은 칸 0 또는 5, 내 칸은 맞은편 줄의 (문 + 5 + k % 4).
-- 내 문을 지나면 내 칸에 함정이 솟는다(항아리 2). 남이 걸리면 +2.
-- 내 함정 앞에서: 건너면 통째로, 떨어지면 4분의 1, 옆길로 가면 한 단계 올리고 한 바퀴 더(두 번까지).

local Config = require(script.Parent:WaitForChild("Config"))
local Rng = require(script.Parent:WaitForChild("Rng"))
local Track = require(script.Parent:WaitForChild("Track"))
local Traps = require(script.Parent:WaitForChild("Traps"))

local Rules = {}

export type Stats = {
	falls: number, -- 떨어진 횟수(자폭 포함)
	hits: number, -- 내 함정에 남이 걸린 횟수
	lays: number,
	collects: number,
	booms: number,
	rides: number,
	crossPots: { number }, -- 건너려고 들어갔을 때의 항아리(거둠·자폭)
	facePots: { number }, -- 내 함정 앞에 설 때마다의 항아리(옆길 포함)
	bestPot: number, -- 가장 크게 거둔 항아리
	boomLost: number, -- 자폭으로 가장 크게 쏟은 항아리
	rewards: { number }, -- 보상을 받은 시각들(칸 동전까지)
	moments: { number }, -- 그 가운데 동전이 아닌 것(걸렸다, 피함, 거둠, 자폭)
}

export type Seat = {
	id: number,
	key: string?, -- 사람이면 그 사람의 열쇠(UserId 글자열)
	userId: number,
	name: string,
	bot: boolean,
	skill: number,
	ride: number,
	gate: number,
	mine: number,
	pos: number?, -- 가장 최근에 들어간 칸
	posT: number,
	fellT: number?, -- 이 칸에서 떨어진 시각
	resolved: boolean, -- 이 칸의 함정을 이미 겪었다
	immune: boolean, -- 이 칸의 함정이 솟기 전에 들어왔다(해가 없다)
	leaked: number,
	noRide: boolean, -- 첫 판의 첫 함정에는 옆길이 없다
	lastKind: string?,
	offer: { string }, -- 다음에 내 문 셋에 걸릴 함정
	score: number,
	stats: Stats,
}

export type Trap = {
	id: number,
	owner: number,
	cell: number,
	pot: number,
	rides: number,
	lastVictim: number?, -- 마지막으로 걸린 자리(같은 사람이 이어서 걸리면 1점)
	motion: Traps.Trap,
}

export type Human = { key: string, userId: number, name: string, first: boolean }

export type Match = {
	seed: number,
	rng: Rng.Rng,
	t0: number,
	endT: number,
	phase: string, -- "run" | "result"
	seats: { Seat },
	cells: { [number]: Trap },
	events: { any },
	nextTrapId: number,
	result: any,
	forceHit: { [number]: number }, -- [함정 번호] = 꼭 걸리게 할 로봇의 수(첫 판의 연출)
}

local RIDE_MIN = Track.LAP_TIME * 1.25
local CLEAR_MIN = (Config.CELL_LEN - Config.PAD) / Config.WALK * Config.SPEED_SLACK

Rules.RIDE_MIN = RIDE_MIN
Rules.EARLY = "너무 빠르다" -- 조금 기다리면 받아 줄 수 있는 거절(MatchService 가 잠깐 들고 있는다)

local function emit(m: Match, event: any)
	table.insert(m.events, event)
end

local function newStats(): Stats
	return {
		falls = 0,
		hits = 0,
		lays = 0,
		collects = 0,
		booms = 0,
		rides = 0,
		crossPots = {},
		facePots = {},
		bestPot = 0,
		boomLost = 0,
		rewards = {},
		moments = {},
	}
end

local function reward(seat: Seat, t: number, coin: boolean?)
	table.insert(seat.stats.rewards, t)
	if not coin then
		table.insert(seat.stats.moments, t)
	end
end

-- 문 셋에 걸 함정: 직전에 깐 종류를 뺀 셋(처음에는 아무거나 하나를 뺀다).
local function makeOffer(m: Match, seat: Seat)
	local skip = seat.lastKind or Config.KINDS[m.rng:int(#Config.KINDS)]
	local offer = {}
	for _, kind in Config.KINDS do
		if kind ~= skip then
			table.insert(offer, kind)
		end
	end
	seat.offer = m.rng:shuffle(offer)
end

function Rules.newMatch(seed: number, t: number, humans: { Human }): Match
	local rng = Rng.new(seed)
	local m: Match = {
		seed = seed,
		rng = rng,
		t0 = t,
		endT = t + Config.ROUND,
		phase = "run",
		seats = {},
		cells = {},
		events = {},
		nextTrapId = 1,
		result = nil,
		forceHit = {},
	}
	-- 자리 섞기: 처음 온 사람은 문에서 가장 가까운 칸(k % 4 == 3)을 받는다.
	local free = rng:shuffle({ 0, 1, 2, 3, 4, 5, 6, 7 })
	local function take(near: boolean): number
		for index, k in free do
			if not near or k % 4 == 3 then
				table.remove(free, index)
				return k
			end
		end
		return table.remove(free, 1) :: number
	end
	-- 사람은 보통 실력(1.0)의 자리부터 받는다.
	local skillOrder = { 4, 5, 6, 2, 3, 1, 7, 8 }
	local who: { [number]: Human } = {}
	local skillOf: { [number]: number } = {}
	for index, human in humans do
		if index > 8 then
			break
		end
		local k = take(human.first)
		who[k] = human
		skillOf[k] = skillOrder[index]
	end
	local used = {}
	for _, s in skillOf do
		used[s] = true
	end
	local botSkills = {}
	for s = 1, 8 do
		if not used[s] then
			table.insert(botSkills, s)
		end
	end
	rng:shuffle(botSkills)
	for k = 0, 7 do
		local human = who[k]
		local slot = skillOf[k] or table.remove(botSkills) :: number
		local gate = 5 * (k // 4)
		local seat: Seat = {
			id = k + 1,
			key = if human then human.key else nil,
			userId = if human then human.userId else 0,
			name = if human then human.name else Config.BOT_NAMES[slot],
			bot = human == nil,
			skill = Config.BOT_SKILL[slot],
			ride = Config.BOT_RIDE[slot],
			gate = gate,
			mine = (gate + 5 + k % 4) % Config.CELLS,
			pos = nil,
			posT = t,
			fellT = nil,
			resolved = false,
			immune = false,
			leaked = 0,
			noRide = human ~= nil and human.first,
			lastKind = nil,
			offer = {},
			score = 0,
			stats = newStats(),
		}
		makeOffer(m, seat)
		m.seats[k + 1] = seat
	end
	return m
end

function Rules.seatOf(m: Match, key: string): Seat?
	for _, seat in m.seats do
		if seat.key == key then
			return seat
		end
	end
	return nil
end

function Rules.trapOf(m: Match, seat: Seat): Trap?
	local trap = m.cells[seat.mine]
	if trap and trap.owner == seat.id then
		return trap
	end
	return nil
end

-- 문을 지난 뒤 내 칸에 닿기까지 걸리는 시간에 조금 더한 값. 이보다 적게 남았으면 깔지 않는다.
function Rules.layMin(seat: Seat): number
	local cells = (seat.mine - seat.gate) % Config.CELLS
	return cells * Config.CELL_LEN / Config.WALK + Track.TURN_LEN / Config.WALK + 4
end

-- 옆길이 열려 있는가(화면도 같은 식을 쓴다).
function Rules.rideOpen(rides: number, noRide: boolean, timeLeft: number): boolean
	return rides < Config.MAX_RIDES and not noRide and timeLeft > RIDE_MIN
end

-- 떨어진 사람이 그 칸 끝 발판에서 다시 움직일 수 있는 시각.
function Rules.releaseTime(enterT: number, fallT: number): number
	return math.max(fallT + Config.TUMBLE + Config.GLIDE_MIN, enterT + Config.CELL_LEN / Config.WALK + Config.FALL_COST)
end

-- 함정이 솟기 전에 칸에 들어왔으면 해가 없다.
function Rules.immuneAt(born: number, enterT: number): boolean
	return enterT < born + Config.RISE
end

local function publicTrap(trap: Trap): any
	return { id = trap.id, owner = trap.owner, cell = trap.cell, pot = trap.pot, rides = trap.rides, motion = trap.motion }
end

local function publicSeat(seat: Seat): any
	return {
		id = seat.id,
		name = seat.name,
		bot = seat.bot,
		userId = seat.userId,
		gate = seat.gate,
		mine = seat.mine,
		score = seat.score,
		noRide = seat.noRide,
		offer = seat.offer,
	}
end

Rules.publicSeat = publicSeat

-- 화면에 보내는 판 전체.
function Rules.snapshot(m: Match): any
	local seats, traps = {}, {}
	for index, seat in m.seats do
		seats[index] = publicSeat(seat)
	end
	for _, trap in m.cells do
		table.insert(traps, publicTrap(trap))
	end
	return { t0 = m.t0, endT = m.endT, phase = m.phase, seats = seats, traps = traps, result = m.result }
end

local function removeTrap(m: Match, trap: Trap, why: string)
	m.cells[trap.cell] = nil
	m.forceHit[trap.id] = nil
	emit(m, { e = "gone", cell = trap.cell, id = trap.id, why = why })
end

local function lay(m: Match, seat: Seat, door: number?, t: number)
	local kind = seat.offer[math.clamp(math.floor(door or 2), 1, 3)]
	local trap: Trap = {
		id = m.nextTrapId,
		owner = seat.id,
		cell = seat.mine,
		pot = Config.POT_SEED,
		rides = 0,
		motion = Traps.new(kind, m.seed * 31 + m.nextTrapId * 977, t),
	}
	m.nextTrapId += 1
	m.cells[seat.mine] = trap
	seat.lastKind = kind
	seat.stats.lays += 1
	makeOffer(m, seat)
	-- 지금 그 칸에 있는 사람에게는 해가 없다.
	for _, other in m.seats do
		if other.pos == seat.mine then
			other.immune = true
		end
	end
	if not seat.bot and seat.noRide and seat.stats.lays == 1 then
		m.forceHit[trap.id] = 1
	end
	emit(m, { e = "lay", seat = seat.id, trap = publicTrap(trap), offer = seat.offer })
end

local function boom(m: Match, seat: Seat, trap: Trap, t: number)
	local pot = trap.pot
	local kept = pot * Config.BOOM_KEEP
	seat.score += kept
	seat.stats.booms += 1
	seat.stats.falls += 1
	seat.stats.boomLost = math.max(seat.stats.boomLost, pot)
	table.insert(seat.stats.crossPots, pot)
	seat.noRide = false
	reward(seat, t)
	emit(m, { e = "boom", seat = seat.id, cell = trap.cell, pot = pot, kept = kept, score = seat.score })
	removeTrap(m, trap, "boom")
end

local function ride(m: Match, seat: Seat, trap: Trap, t: number)
	trap.rides += 1
	trap.motion = Traps.levelUp(trap.motion, t)
	seat.stats.rides += 1
	emit(m, { e = "level", seat = seat.id, cell = trap.cell, id = trap.id, rides = trap.rides, motion = trap.motion, pot = trap.pot })
end

-- 이 칸에 들어설 때 옆길이 열려 있었는가. 지나는 도중에 시간이 넘어가도 닫지 않는다(소식이 늦는 만큼 1초를 봐준다).
local function rideOpenFor(m: Match, seat: Seat, trap: Trap): boolean
	return Rules.rideOpen(trap.rides, seat.noRide, m.endT - seat.posT + 1)
end

-- 칸에 들어왔다. door 는 내 문을 지날 때 고른 문(1..3).
function Rules.enterCell(m: Match, seat: Seat, cell: number, t: number, door: number?): (boolean, string?)
	if m.phase ~= "run" or t >= m.endT then
		return false, "판이 끝났다"
	end
	if cell ~= cell or cell < 0 or cell >= Config.CELLS or cell % 1 ~= 0 then
		return false, "없는 칸"
	end
	local prev = seat.pos
	if prev == nil then
		if cell ~= seat.gate then
			return false, "내 문에서 시작해야 한다"
		end
	else
		if cell ~= Track.nextCell(prev) then
			return false, "칸 순서가 아니다"
		end
		local need = Track.minCellTime(prev)
		if seat.fellT then
			need = math.max(need, Rules.releaseTime(seat.posT, seat.fellT) - seat.posT - 0.25)
		end
		if t - seat.posT < need then
			return false, Rules.EARLY
		end
		-- 내 함정을 겪지 않고 넘어왔다: 옆길로 친다. 옆길이 닫혀 있었으면 자폭으로 친다.
		local own = m.cells[prev]
		if own and own.owner == seat.id and not seat.resolved and not seat.immune then
			table.insert(seat.stats.facePots, own.pot)
			if rideOpenFor(m, seat, own) then
				ride(m, seat, own, t)
			else
				boom(m, seat, own, t)
			end
		end
	end
	seat.pos = cell
	seat.posT = t
	seat.fellT = nil
	seat.resolved = false
	seat.leaked = 0
	local trap = m.cells[cell]
	seat.immune = trap ~= nil and Rules.immuneAt(trap.motion.born, t)
	seat.score += Config.STEP
	reward(seat, t, true)
	emit(m, { e = "step", seat = seat.id, cell = cell, score = seat.score })
	if cell == seat.gate and Rules.trapOf(m, seat) == nil and m.cells[seat.mine] == nil and m.endT - t > Rules.layMin(seat) then
		lay(m, seat, door, t)
	end
	return true, nil
end

-- 함정을 겪은 결과. outcome: "clear" 건넜다, "hit" 떨어졌다, "ride" 옆길(내 함정만), "fall" 함정 없는 곳에서 떨어졌다.
function Rules.trapResult(m: Match, seat: Seat, cell: number, outcome: string, t: number): (boolean, string?)
	if m.phase ~= "run" or t >= m.endT then
		return false, "판이 끝났다"
	end
	if seat.pos ~= cell then
		return false, "그 칸에 있지 않다"
	end
	if seat.resolved then
		return false, "이미 겪었다"
	end
	local trap = m.cells[cell]
	local since = t - seat.posT
	-- 살아 있는 함정 앞에서 "그냥 떨어졌다"고 해도 걸린 것으로 친다(자폭을 피하는 길이 되지 않게).
	if outcome == "fall" and trap and not seat.immune and not Traps.rising(trap.motion, t) then
		outcome = "hit"
	end
	if outcome == "fall" or (outcome == "hit" and (trap == nil or seat.immune)) then
		-- 함정과 상관없이 떨어졌다. 항아리는 그대로다.
		seat.resolved = true
		seat.fellT = t
		seat.stats.falls += 1
		emit(m, { e = "fall", seat = seat.id, cell = cell })
		return true, nil
	end
	if trap == nil then
		-- 건너는 사이에 주인이 거둬 갔다. 잘못이 아니다(얻는 것도 없다).
		seat.resolved = true
		return true, "함정이 없다"
	end
	if seat.immune then
		seat.resolved = true
		return true, "해 없음"
	end
	if outcome == "hit" then
		if Traps.rising(trap.motion, t) then
			return false, "솟는 중이다"
		end
		seat.resolved = true
		seat.fellT = t
		if trap.owner == seat.id then
			table.insert(seat.stats.facePots, trap.pot)
			boom(m, seat, trap, t)
		else
			local owner = m.seats[trap.owner]
			local add = if trap.lastVictim == seat.id then Config.POT_REPEAT else Config.POT_HIT
			trap.lastVictim = seat.id
			trap.pot += add
			seat.stats.falls += 1
			owner.stats.hits += 1
			reward(owner, t)
			emit(m, { e = "hit", victim = seat.id, owner = trap.owner, cell = cell, id = trap.id, pot = trap.pot, add = add })
		end
		return true, nil
	elseif outcome == "clear" then
		if since < CLEAR_MIN then
			return false, Rules.EARLY
		end
		seat.resolved = true
		if trap.owner == seat.id then
			local pot = trap.pot
			seat.score += pot
			seat.stats.collects += 1
			seat.stats.bestPot = math.max(seat.stats.bestPot, pot)
			table.insert(seat.stats.crossPots, pot)
			table.insert(seat.stats.facePots, pot)
			seat.noRide = false
			reward(seat, t)
			emit(m, { e = "collect", seat = seat.id, cell = cell, pot = pot, score = seat.score })
			removeTrap(m, trap, "collect")
		else
			reward(seat, t)
			emit(m, { e = "dodge", seat = seat.id, cell = cell })
		end
		return true, nil
	elseif outcome == "ride" then
		if trap.owner ~= seat.id then
			return false, "남의 함정에는 옆길이 없다"
		end
		if not rideOpenFor(m, seat, trap) then
			return false, "옆길이 닫혀 있다"
		end
		if since < CLEAR_MIN then
			return false, Rules.EARLY
		end
		seat.resolved = true
		table.insert(seat.stats.facePots, trap.pot)
		ride(m, seat, trap, t)
		return true, nil
	end
	return false, "모르는 결과"
end

-- 시간이 흘렀다: 오래 서 있으면 항아리가 샌다. 판 시간이 다 되면 끝낸다. 끝났으면 true.
function Rules.tick(m: Match, t: number): boolean
	if m.phase ~= "run" then
		return true
	end
	for _, trap in m.cells do
		local owner = m.seats[trap.owner]
		if owner.pos ~= nil then
			local target = math.floor((t - owner.posT - Config.IDLE_LEAK) * Config.LEAK_PER_SEC)
			if target > owner.leaked and trap.pot > 0 then
				trap.pot = math.max(0, trap.pot - (target - owner.leaked))
				owner.leaked = target
				emit(m, { e = "leak", cell = trap.cell, id = trap.id, pot = trap.pot })
			end
		end
	end
	if t >= m.endT then
		Rules.finish(m)
		return true
	end
	return false
end

-- 판을 끝낸다: 남은 항아리는 절반만 받는다.
function Rules.finish(m: Match)
	if m.phase ~= "run" then
		return
	end
	local leftovers = {}
	for _, trap in m.cells do
		local owner = m.seats[trap.owner]
		local kept = trap.pot * Config.END_KEEP
		owner.score += kept
		table.insert(leftovers, { seat = owner.id, pot = trap.pot, kept = kept })
	end
	m.cells = {}
	m.phase = "result"
	local order = table.clone(m.seats)
	table.sort(order, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.id < b.id
	end)
	local ranks = {}
	local best, bestSeat, lost, lostSeat = 0, 0, 0, 0
	for rank, seat in order do
		ranks[rank] =
			{ seat = seat.id, name = seat.name, bot = seat.bot, score = seat.score, hits = seat.stats.hits, falls = seat.stats.falls }
		if seat.stats.bestPot > best then
			best, bestSeat = seat.stats.bestPot, seat.id
		end
		if seat.stats.boomLost > lost then
			lost, lostSeat = seat.stats.boomLost, seat.id
		end
	end
	m.result = { ranks = ranks, bestPot = best, bestSeat = bestSeat, boomPot = lost, boomSeat = lostSeat, leftovers = leftovers }
	emit(m, { e = "end", result = m.result })
end

-- 사람이 나갔다: 함정이 사라지고 로봇이 자리를 받는다.
function Rules.leave(m: Match, key: string): Seat?
	local seat = Rules.seatOf(m, key)
	if not seat then
		return nil
	end
	local trap = Rules.trapOf(m, seat)
	if trap then
		removeTrap(m, trap, "leave")
	end
	seat.key = nil
	seat.userId = 0
	seat.bot = true
	seat.noRide = false
	seat.name = "대타" .. seat.id
	seat.pos = nil
	emit(m, { e = "seat", seat = publicSeat(seat) })
	return seat
end

-- 사람이 들어왔다: 로봇 자리를 받는다. 자리가 없거나 판이 얼마 안 남았으면 nil(구경).
function Rules.join(m: Match, human: Human, t: number): Seat?
	if m.phase ~= "run" or m.endT - t < Config.LATE_JOIN then
		return nil
	end
	local pick: Seat? = nil
	for _, seat in m.seats do
		if seat.bot and (pick == nil or math.abs(seat.skill - 1) < math.abs(pick.skill - 1)) then
			pick = seat
		end
	end
	if not pick then
		return nil
	end
	local trap = Rules.trapOf(m, pick)
	if trap then
		removeTrap(m, trap, "join")
	end
	pick.key = human.key
	pick.userId = human.userId
	pick.name = human.name
	pick.bot = false
	pick.noRide = human.first
	pick.pos = nil
	pick.posT = t
	pick.fellT = nil
	pick.resolved = false
	pick.immune = false
	pick.stats = newStats()
	emit(m, { e = "seat", seat = publicSeat(pick) })
	return pick
end

return Rules
