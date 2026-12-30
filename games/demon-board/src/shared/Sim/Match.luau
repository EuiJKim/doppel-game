--!strict
-- 한 판의 흐름: (정찰대) → 카드 → 선언 → 준비 → 습격 → 카드 → … → 결과.
-- 사람의 들고 남, 요청의 처리, 카드 뽑기와 고르기, 선언의 실시간 갱신.
-- 엔진을 부르지 않는다. step 한 번이 Data.TICK 초다. 서버는 이것을 감싸 통신만 맡는다.
--
-- 사건(Board 의 사건과 같은 목록에 쌓인다)
--   phase 이름 / declare(선언이 새로 나왔거나 바뀌었다) / seat 자리 / ready 자리 / clear 습격 골드 / perfect 습격 골드
--   cards 자리(카드 석 장을 받았다) / picked 자리 카드id / early 골드 / result 이겼는가 / again 자리
--   frozen(선언이 굳었다. 이제 지어도 바뀌지 않는다)

local Shared = script.Parent.Parent
assert(Shared, "Sim 폴더는 Shared 안에 있어야 한다")
local Director = require(Shared:WaitForChild("Director"))

local Board = require(script.Parent:WaitForChild("Board"))
local Cards = require(script.Parent:WaitForChild("Cards"))
local Data = require(script.Parent:WaitForChild("Data"))
local Meta = require(script.Parent:WaitForChild("Meta"))
local Mods = require(script.Parent:WaitForChild("Mods"))
local Rng = require(script.Parent:WaitForChild("Rng"))

local Match = {}

export type Seat = {
	slot: number,
	id: number, -- 사람을 가리키는 번호(서버에서는 UserId)
	name: string, -- 표시 이름
	memory: Director.Memory,
	ready: boolean,
	again: boolean, -- 결과 화면에서 "다시"를 눌렀다
	free: string?, -- 값 없이 한 번 놓을 수 있는 탑
	offers: { string }?, -- 지금 받은 카드 석 장
	first: string?, -- 이번 판에 처음 지은 탑
	built: { [string]: number }, -- 탑 종류별로 지은 수
	picks: { string }, -- 이번 판에 고른 카드
	inputs: number, -- 이번 판에 받아들여진 요청 수(한 번도 없으면 조각을 받지 못한다)
	since: { number }, -- 들어올 때의 집계 {막은 습격, 받아침, 완벽}. 조각은 들어온 뒤의 것만 센다
}

export type Record = {
	id: number,
	first: string?,
	main: string?,
	picks: { string },
	inputs: number,
	tally: Meta.Tally, -- 이 사람이 자리에 있던 동안의 집계
	gold: number?, -- 나갈 때 들고 있던 골드(같은 판에 돌아오면 돌려받는다)
}

export type Result = {
	won: boolean,
	wave: number, -- 끝났을 때의 습격 번호
	castle: number,
	ticks: number,
	tally: Meta.Tally,
	seats: { [number]: Record },
}

export type State = {
	rules: Mods.Rules,
	modeId: string,
	seed: number,
	baseMods: { Mods.Mod }, -- 영구 강화에서 온 수정자
	cardMods: { Mods.Mod },
	taken: { [string]: boolean }, -- 이번 판에 누군가 고른 카드
	cards: { string },
	offered: { { string } }, -- 이번 판에 나온 카드 묶음들(시험이 본다)
	board: Board.State,
	director: Director.DState,
	phase: string, -- "raid" | "declare" | "prep" | "result" | "over". 카드는 단계가 아니다(습격 끝 무렵에 뜨고 판은 계속 간다)
	timer: number, -- 이 단계가 끝날 때까지 남은 틱
	wave: number, -- 0 은 정찰대
	tick: number,
	seats: { [number]: Seat },
	plan: Director.Plan?,
	planVersion: number, -- 선언을 만든 때의 판 모양 번호
	frozen: boolean, -- 선언이 굳었다(준비의 끝부분)
	sent: { string }, -- 다음 습격의 선발대로 이미 걸어 나온 유닛
	vanIn: number, -- 다음 선발대까지 남은 틱
	vanMissing: number, -- 굳은 편성에 없는데 이미 나온 선발대의 수. 늘 0 이어야 한다
	dealt: boolean, -- 이번 습격의 카드를 나눠 줬다
	plans: { Director.Plan }, -- 이번 판에 굳은 선언들(시험이 본다)
	lastLeaks: { [string]: number }?,
	lastDeclared: { string }?,
	cleared: number,
	perfects: number,
	counterShards: number, -- 조각으로 세는 받아침 수(습격마다 한도)
	result: Result?,
	left: { [number]: Record }, -- 판 도중에 나간 사람의 기록
}

local function ticks(seconds: number): number
	return math.floor(seconds / Data.TICK + 0.5)
end

local function emit(m: State, ...: any)
	if m.board.record then
		table.insert(m.board.events, { ... })
	end
end

export type Options = { seed: number, mode: string?, mods: { Mods.Mod }? }

function Match.new(options: Options): State
	local baseMods = options.mods or {}
	local rules = Mods.resolve(options.mode, baseMods)
	local board = Board.new(rules)
	local m: State = {
		rules = rules,
		modeId = rules.modeId,
		seed = options.seed,
		baseMods = baseMods,
		cardMods = {},
		taken = {},
		cards = {},
		offered = {},
		board = board,
		director = Director.newRun(),
		phase = "raid",
		timer = 0,
		wave = 0,
		tick = 0,
		seats = {},
		plan = nil,
		planVersion = -1,
		frozen = false,
		sent = {},
		vanIn = 0,
		vanMissing = 0,
		dealt = false,
		plans = {},
		lastLeaks = nil,
		lastDeclared = nil,
		cleared = 0,
		perfects = 0,
		counterShards = 0,
		result = nil,
		left = {},
	}
	-- 들어오자마자 싸우고 있는 판: 정찰대 몇이 이미 걷고 있고, 무리가 뒤따라 나온다.
	local mode = rules.mode
	if #mode.scoutAhead > 0 or #mode.scoutGroups > 0 then
		local queue: { string } = {}
		for _, group in mode.scoutGroups do
			for _ = 1, math.floor(group[1] / mode.scoutGap + 0.5) do
				table.insert(queue, "")
			end
			for _ = 1, group[2] do
				table.insert(queue, "grunt")
			end
		end
		Board.startWave(board, queue, mode.scoutGap, 1, {}, mode.scoutHp)
		for _, steps in mode.scoutAhead do
			Board.spawnAhead(board, "grunt", steps)
		end
	end
	return m
end

function Match.count(m: State): number
	local n = 0
	for _ in m.seats do
		n += 1
	end
	return n
end

function Match.seatOf(m: State, id: number): Seat?
	for _, seat in m.seats do
		if seat.id == id then
			return seat
		end
	end
	return nil
end

local function emptyMemory(name: string): Director.Memory
	return { name = name, runs = 0, wins = 0, openers = {}, mains = {} }
end

-- 사람이 들어온다. 자리가 없으면 nil.
function Match.join(m: State, id: number, name: string, memory: Director.Memory?): Seat?
	if m.phase == "over" or m.phase == "result" or Match.seatOf(m, id) then
		return nil
	end
	local slot: number? = nil
	for index = 1, Data.MAX_PLAYERS do
		if not m.seats[index] then
			slot = index
			break
		end
	end
	if not slot then
		return nil
	end
	local seat: Seat = {
		slot = slot,
		id = id,
		name = name,
		memory = memory or emptyMemory(name),
		ready = false,
		again = false,
		free = nil,
		offers = nil,
		first = nil,
		built = {},
		picks = {},
		inputs = 0,
		since = { m.cleared, m.counterShards, m.perfects },
	}
	m.seats[slot] = seat
	local board = m.board
	Board.addPlayer(board, slot, 0)
	if m.tick == 0 then
		-- 판이 시작할 때 함께 들어온 사람들: 사람 수에 맞는 몫으로 다시 나눈다.
		for other in m.seats do
			board.gold[other] = math.floor(m.rules.econ.startGold * Board.share100(board) / 100)
		end
		if seat.memory.runs <= 0 then
			seat.free = "cannon" -- 처음 하는 사람: 첫 대포는 공짜(첫 60초 각본)
		end
	elseif m.left[id] then
		-- 이 판에서 나갔다 돌아온 사람: 나갈 때의 골드와 탑을 돌려받는다. 지원군 보상은 다시 주지 않는다.
		local old = m.left[id]
		board.gold[slot] = old.gold or 0
		seat.first = old.first
		seat.picks = table.clone(old.picks)
		seat.inputs = old.inputs
		for cell, s in board.grid do
			if s.leftId == id then
				s.leftId = nil
				s.owner = slot
				if s.kind ~= "wall" then
					seat.built[s.kind] = (seat.built[s.kind] or 0) + 1
				end
				emit(m, "grid", cell, "owner", slot)
			end
		end
		m.left[id] = nil
	else
		-- 지원군: 습격 번호만큼의 골드와 공짜 탑 하나.
		board.gold[slot] = math.max(m.rules.econ.startGold, m.rules.econ.lateGold * m.wave)
		seat.free = "cannon"
	end
	emit(m, "seat", slot)
	emit(m, "gold")
	return seat
end

local function mainOf(seat: Seat): string?
	local best, top = 0, nil
	for _, kind in Data.ATTACKERS do
		local n = seat.built[kind] or 0
		if n > best then
			best = n
			top = kind
		end
	end
	return top
end

local function recordOf(m: State, seat: Seat, won: boolean): Record
	return {
		id = seat.id,
		first = seat.first,
		main = mainOf(seat),
		picks = table.clone(seat.picks),
		inputs = seat.inputs,
		tally = {
			cleared = m.cleared - seat.since[1],
			counters = m.counterShards - seat.since[2],
			perfects = m.perfects - seat.since[3],
			won = won,
		},
		gold = m.board.gold[seat.slot],
	}
end

local function refreshRules(m: State)
	local all = table.clone(m.baseMods)
	for _, mod in m.cardMods do
		table.insert(all, mod)
	end
	m.rules = Mods.resolve(m.modeId, all)
	Board.setRules(m.board, m.rules)
end

local function setPhase(m: State, phase: string, seconds: number)
	m.phase = phase
	m.timer = ticks(seconds)
	emit(m, "phase", phase)
end

-- 첫 습격에서 마왕이 짚을 사람: 가장 많이 겨뤄 본 사람(같으면 앞자리).
local function openingTarget(m: State): Director.Memory?
	local best: Seat? = nil
	for slot = 1, Data.MAX_PLAYERS do
		local seat = m.seats[slot]
		if seat and (not best or seat.memory.runs > best.memory.runs) then
			best = seat
		end
	end
	return if best then best.memory else nil
end

function Match.firstRun(m: State): boolean
	for _, seat in m.seats do
		if seat.memory.runs > 0 then
			return false
		end
	end
	return true
end

-- 봐주기 표의 몇째 칸인가: 자리의 사람들 가운데 가장 적게 해 본 사람의 판 수 + 1.
function Match.mercyRun(m: State): number
	local least = math.huge
	for _, seat in m.seats do
		least = math.min(least, math.max(0, seat.memory.runs))
	end
	return if least == math.huge then 1 else least + 1
end

-- 지금 판을 읽어 선언을 만든다(굳히지 않는다). 판이 그대로면 같은 선언이 나온다.
local function extraOf(m: State): Director.Extra
	local seedLine: { name: string, tower: string }? = nil
	if m.wave == 2 then
		for slot = 1, Data.MAX_PLAYERS do
			local seat = m.seats[slot]
			if seat and seat.memory.runs <= 0 and seat.first then
				seedLine = { name = seat.name, tower = seat.first }
				break
			end
		end
	end
	return {
		mercyRun = Match.mercyRun(m),
		opening = if m.wave == 1 then openingTarget(m) else nil,
		seed = seedLine,
		lastLeaks = m.lastLeaks,
		lastDeclared = m.lastDeclared,
		runLeaks = m.board.leaks,
		sent = m.sent,
	}
end

local function compose(m: State): Director.Plan
	return Director.compose(m.director, m.rules, m.wave, Director.read(m.board), m.seed, extraOf(m))
end

function Match.read(m: State): Director.Read
	return Director.read(m.board)
end

-- 판이 read 처럼 읽힌다면 선언이 무엇이 되는가(추천이 "이것을 지으면 선언이 어떻게 바뀌나"를 내다볼 때 쓴다).
function Match.preview(m: State, read: Director.Read): Director.Plan
	return Director.compose(m.director, m.rules, m.wave, read, m.seed, extraOf(m))
end

-- 이번 습격의 적 체력 배수. 예산 밖의 배수 셋(습격, 봐주기, 사람 수)을 곱한 것이다.
local function waveHp(m: State): number
	return Mods.hpScale(m.rules, m.wave)
		* (m.rules.mode.firstRunHp[Match.mercyRun(m)] or 1)
		* Data.PLAYER_HP[math.clamp(m.board.players, 1, Data.MAX_PLAYERS)]
end

local function redeclare(m: State)
	local old = m.plan
	local plan = compose(m)
	m.plan = plan
	m.planVersion = m.board.gridVersion
	Board.setDeclared(m.board, plan.declared) -- 선발대를 상성 탑으로 잡으면 준비 중에도 받아침이다
	if not old or old.text ~= plan.text or old.primary ~= plan.primary or old.wave ~= plan.wave then
		emit(m, "declare")
	end
end

local function finish(m: State, won: boolean)
	local seats = table.clone(m.left)
	for _, seat in m.seats do
		seats[seat.id] = recordOf(m, seat, won)
		seat.again = false
	end
	m.result = {
		won = won,
		wave = m.wave,
		castle = m.board.castle,
		ticks = m.tick,
		tally = { cleared = m.cleared, counters = m.counterShards, perfects = m.perfects, won = won },
		seats = seats,
	}
	setPhase(m, "result", Data.Flow.result)
	emit(m, "result", won)
end

-- 카드 석 장씩을 나눠 준다. 판은 멈추지 않는다. 다음 습격이 시작할 때까지 고르면 된다.
local function dealCards(m: State)
	m.dealt = true
	local _, counts = Board.census(m.board)
	local shown = table.clone(m.taken)
	for slot = 1, Data.MAX_PLAYERS do
		local seat = m.seats[slot]
		if not seat then
			continue
		end
		local offers: { string }
		local scripted = m.wave == 0 and seat.memory.runs <= 0
		for _, id in Cards.FIRST do
			scripted = scripted and not shown[id]
		end
		if scripted then
			offers = table.clone(Cards.FIRST) -- 처음 하는 사람의 첫 카드는 정해져 있다(첫 60초 각본)
		else
			offers = Cards.draw(Rng.new(m.seed * 977 + m.wave * 31 + slot), m.wave, shown, counts)
		end
		for _, id in offers do
			shown[id] = true -- 다른 사람에게 같은 카드가 나오지 않게 한다
		end
		seat.offers = offers
		table.insert(m.offered, offers)
		emit(m, "cards", slot)
	end
end

local function pick(m: State, seat: Seat, index: number): boolean
	local offers = seat.offers
	local id = offers and offers[index]
	local card = Cards.get(id)
	if not offers or not card then
		return false
	end
	seat.offers = nil
	table.insert(seat.picks, card.id)
	table.insert(m.cards, card.id)
	if card.gold then
		Board.give(m.board, seat.slot, card.gold)
	elseif not m.taken[card.id] then
		m.taken[card.id] = true
		for _, mod in card.mods do
			table.insert(m.cardMods, mod)
		end
		refreshRules(m)
	end
	emit(m, "picked", seat.slot, card.id)
	return true
end

local function toDeclare(m: State)
	m.wave += 1
	m.plan = nil
	m.frozen = false
	m.sent = {}
	m.vanIn = 0
	for _, seat in m.seats do
		seat.ready = false
	end
	setPhase(m, "declare", Data.Flow.declare)
	redeclare(m)
end

-- 사람이 나간다. 그 사람의 탑은 남고, 누구나 팔 수 있게 된다.
function Match.leave(m: State, slot: number)
	local seat = m.seats[slot]
	if not seat then
		return
	end
	m.left[seat.id] = recordOf(m, seat, false)
	m.seats[slot] = nil
	Board.removePlayer(m.board, slot)
	for cell, s in m.board.grid do
		if s.owner == slot then
			s.owner = 0
			s.leftId = seat.id
			emit(m, "grid", cell, "owner", 0)
		end
	end
	emit(m, "seat", slot)
end

-- 요청을 처리한다. 돌려주는 값: 됐는가, 안 됐으면 까닭.
--   "place" 종류 칸 / "upgrade" 칸 / "sell" 칸 / "ready" / "card" 몇째 / "again"
function Match.command(m: State, slot: number, name: any, a: any, b: any): (boolean, string?)
	local seat = m.seats[slot]
	if not seat then
		return false, "seat"
	end
	local phase = m.phase
	if name == "again" then
		if phase ~= "result" then
			return false, "phase"
		end
		seat.again = true
		emit(m, "again", slot)
		return true, nil
	elseif name == "ready" then
		if phase ~= "prep" then
			return false, "phase"
		end
		if seat.offers then
			return false, "card" -- 카드를 먼저 고른다(안 고른 채 습격이 시작하면 가장 왼쪽이 골라진다)
		end
		seat.ready = true
		seat.inputs += 1
		emit(m, "ready", slot)
		return true, nil
	elseif name == "card" then
		if phase == "result" or phase == "over" or type(a) ~= "number" then
			return false, "phase"
		end
		local picked = pick(m, seat, a)
		if picked then
			seat.inputs += 1
		end
		return picked, "card"
	end
	if phase == "result" or phase == "over" then
		return false, "phase"
	end
	if name == "place" then
		local free = seat.free ~= nil and seat.free == a
		local ok, reason = Board.place(m.board, slot, a, b, free)
		if ok then
			seat.inputs += 1
			if free then
				seat.free = nil
				emit(m, "seat", slot) -- 공짜 탑을 썼다는 것을 화면에 알린다
			end
			if a ~= "wall" then
				seat.first = seat.first or a
				seat.built[a] = (seat.built[a] or 0) + 1
			end
			if #m.board.enemies > 0 then
				emit(m, "key") -- 길이 바뀌었다: 화면의 적 자리를 서버와 다시 맞춘다
			end
		end
		return ok, reason
	elseif name == "upgrade" then
		local ok, reason = Board.upgrade(m.board, slot, a)
		if ok then
			seat.inputs += 1
		end
		return ok, reason
	elseif name == "sell" then
		if phase == "raid" then
			return false, "phase" -- 습격 중에 팔고 다시 지어 길을 흔드는 것을 막는다
		end
		return Board.sell(m.board, slot, a)
	end
	return false, "name"
end

local function all(m: State, test: (Seat) -> boolean): boolean
	local any = false
	for _, seat in m.seats do
		any = true
		if not test(seat) then
			return false
		end
	end
	return any
end

-- 한 틱 나아간다.
function Match.step(m: State)
	if m.phase == "over" then
		return
	end
	m.tick += 1
	local phase = m.phase
	local board = m.board
	if phase == "raid" then
		Board.step(board)
		if board.castle <= 0 then
			finish(m, false)
			return
		end
		if not m.dealt and m.wave < m.rules.waves and next(m.seats) ~= nil then
			-- 마지막 무리가 아직 걷는 동안 카드가 뜬다(카드를 고르는 동안 판이 비지 않게).
			local total = #board.queue
			if total == 0 or board.queueAt - 1 >= total * Data.Flow.cardAt then
				dealCards(m)
			end
		end
		if not Board.raidActive(board) then
			local leaks = 0
			for _, n in board.waveLeaks do
				leaks += n
			end
			local waveLeaks, waveCounters = board.waveLeaks, board.waveCounters
			Board.endWave(board)
			emit(m, "clear", m.wave, Board.pay(board, Mods.clearGold(m.rules, m.wave)))
			if m.wave > 0 then
				m.cleared += 1
				m.counterShards += math.min(Meta.COUNTER_CAP, waveCounters)
				if leaks == 0 then
					m.perfects += 1
					emit(m, "perfect", m.wave, Board.pay(board, m.rules.econ.perfectStep * m.wave))
				end
				m.lastLeaks = waveLeaks
				m.lastDeclared = if m.plan then m.plan.declared else nil
			end
			if m.wave >= m.rules.waves then
				finish(m, true)
			else
				if not m.dealt and next(m.seats) ~= nil then
					dealCards(m)
				end
				toDeclare(m)
			end
		end
	elseif phase == "declare" or phase == "prep" then
		if next(m.seats) == nil and phase == "prep" then
			return -- 아무도 없으면 기다린다
		end
		if not m.frozen and m.planVersion ~= board.gridVersion then
			redeclare(m) -- 준비의 앞부분에 지으면 선언이 바뀐다
		end
		-- 선발대: 선언한 유닛이 드문드문 먼저 걸어 나온다. 습격 예산에서 미리 쓰는 것이라 편성 안에 든다.
		local plan = m.plan :: Director.Plan
		m.vanIn -= 1
		if m.vanIn <= 0 and #m.sent < Data.Flow.vanMax and #board.enemies < m.rules.board.maxAlive then
			local kind = plan.primary
			local def = m.rules.units[kind]
			local inPlan, already, spent = 0, 0, 0
			for _, other in plan.units do
				inPlan += if other == kind then 1 else 0
			end
			for _, other in m.sent do
				already += if other == kind then 1 else 0
				spent += m.rules.units[other].cost
			end
			if not def.boss and inPlan > already and spent + def.cost <= plan.budget * Data.Flow.vanShare then
				table.insert(m.sent, kind)
				Board.spawnOne(board, kind, waveHp(m) * Data.Flow.vanHp)
				m.vanIn = ticks(Data.Flow.vanGap)
			end
		end
		Board.step(board)
		if board.castle <= 0 then
			finish(m, false)
			return
		end
		m.timer -= 1
		if m.phase == "prep" and not m.frozen and m.timer <= ticks(Data.Flow.freeze) then
			m.frozen = true -- 여기서부터는 지어도 선언이 바뀌지 않는다. 굳은 선언을 보고 받아칠 시간이다
			emit(m, "frozen")
		end
		if phase == "declare" then
			if m.timer <= 0 then
				setPhase(m, "prep", Data.Flow.prep)
			end
			return
		end
		local early = all(m, function(seat)
			return seat.ready
		end)
		if m.timer <= 0 or early then
			if early and m.timer > 0 then
				local bonus = math.floor(m.timer * Data.TICK) * m.rules.econ.earlyCall
				if bonus > 0 then
					emit(m, "early", Board.pay(board, bonus))
				end
			end
			for _, seat in m.seats do
				if seat.offers then
					pick(m, seat, 1) -- 습격이 시작할 때까지 안 골랐으면 가장 왼쪽
				end
			end
			-- 선언이 굳는다. 굳은 그대로 온다. 선발대로 이미 나온 것은 편성의 앞자리로 옮겨 적고, 나머지가 이제 나온다.
			local rest = table.clone(plan.units)
			for _, kind in m.sent do
				local index = table.find(rest, kind)
				if index then
					table.remove(rest, index)
				else
					m.vanMissing += 1 -- 있어서는 안 되는 일: 굳은 편성에 없는 것이 이미 나왔다(시험이 0 인지 본다)
				end
			end
			local order = table.clone(m.sent)
			table.move(rest, 1, #rest, #order + 1, order)
			plan.units = order
			plan.vanguard = #m.sent
			Director.commit(m.director, plan)
			table.insert(m.plans, plan)
			m.dealt = false
			Board.startWave(board, rest, plan.gap, plan.bossScale, plan.declared, waveHp(m), m.rules.mode.ramp)
			m.phase = "raid"
			emit(m, "phase", "raid")
		end
	elseif phase == "result" then
		-- 새 판은 누군가 "다시"를 눌러야 시작한다(가만히 켜 둔 판이 저절로 되풀이되지 않게).
		local someone = false
		for _, seat in m.seats do
			someone = someone or seat.again
		end
		if not someone then
			return
		end
		m.timer -= 1
		local again = all(m, function(seat)
			return seat.again
		end)
		if again then
			m.timer = math.min(m.timer, ticks(Data.Flow.restart))
		end
		if m.timer <= 0 then
			m.phase = "over"
			emit(m, "phase", "over")
		end
	end
end

return Match
