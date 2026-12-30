--!strict
-- 판의 규칙: 놓기·강화·판매, 적의 걸음, 탑의 조준과 공격, 벽 부수기, 골드와 보상 사건, 성의 체력.
-- 엔진을 부르지 않는다. 같은 씨앗과 같은 입력이면 같은 결과가 나온다. step 한 번이 Data.TICK 초다.
--
-- 사건(state.events 에 쌓인다. 서버가 화면으로 보낸다)
--   spawn id 종류 칸 체력 / shot 탑칸 적id 남은체력 치명타 / shell 탑칸 x y 떨어지는틱 / boom 탑칸 x y {id,체력,…}
--   kill id 종류 골드 연속수 받아침 탑종류 탑칸 / combo 단계 골드 / multi 마릿수 골드 / leak id 종류 성체력
--   stagger id 골드(우두머리가 휘청임) / crack id 골드(튼튼한 적의 갑옷이 깨짐) / break id 벽칸 / wallgone 칸 / grid 칸 / gold / key(적의 자리를 다시 맞춰라)

local Data = require(script.Parent:WaitForChild("Data"))
local Grid = require(script.Parent:WaitForChild("Grid"))
local Mods = require(script.Parent:WaitForChild("Mods"))
local Motion = require(script.Parent:WaitForChild("Motion"))

local Board = {}

export type Structure = {
	cell: number,
	kind: string,
	level: number,
	owner: number, -- 놓은 사람의 자리 번호(1~4). 0 은 주인 없음(처음부터 있던 것, 나간 사람의 것)
	invested: number,
	hp: number, -- 벽의 남은 내구도
	cd: number, -- 다음 공격까지 남은 시간
	shots: number,
	start: boolean?, -- 처음부터 놓여 있던 것(팔 수 없다)
	leftId: number?, -- 나간 사람의 것이면 그 사람의 번호(돌아오면 주인을 되돌린다)
}

export type Enemy = Motion.Mover & {
	stunFree: number, -- 이 틱부터 다시 멈출 수 있다
	id: number,
	kind: string,
	hp: number,
	maxHp: number,
	slowUntil: number, -- 이 틱까지 느리다
	slowFactor: number,
	cursed: boolean,
	dead: boolean,
}

export type Shell = { land: number, x: number, y: number, kind: string, level: number, cell: number }

export type State = {
	rules: Mods.Rules,
	g: Grid.Grid,
	tick: number,
	grid: { [number]: Structure },
	rubble: { [number]: boolean }, -- 부서진 벽의 자리(그림용)
	towers: { Structure }, -- 공격하는 탑(칸 번호 순)
	walls: number,
	towerCount: number,
	field: { number },
	bfield: { number },
	ctx: Motion.Ctx,
	pathLen: number,
	dmgMul: number, -- 모든 탑에 곱해지는 피해 배수(영구 강화, 미로의 주인)
	gold: { [number]: number },
	frac: { [number]: number },
	players: number,
	castle: number,
	enemies: { Enemy },
	nextId: number,
	queue: { string },
	queueAt: number,
	gap: number,
	spawnIn: number,
	bossScale: number,
	hpScale: number, -- 이번 습격의 적 체력 배수
	ramp: number, -- 이번 습격의 맨 앞 적의 체력 배수(1 이면 모두 같다)
	declared: { [string]: boolean }, -- 이번 습격에 선언된 유닛
	shells: { Shell },
	events: { { any } },
	record: boolean, -- 사건을 모을지
	combo: number,
	comboUntil: number,
	shotKills: number, -- 지금 처리 중인 한 발이 잡은 수
	shooter: number, -- 지금 쏘고 있는 탑의 칸(처치 사건에 적는다)
	earned100: number, -- 처음부터 있던 한 사람이 번 골드(백분의 일 단위)
	kills: { [string]: number },
	leaks: { [string]: number },
	waveKills: { [string]: number },
	waveLeaks: { [string]: number },
	waveCounters: number, -- 이번 습격의 받아침 수
	counters: number,
	gridVersion: number,
	startPath: number, -- 시작 판(벽 뼈대)의 길 길이와 벽 수. 마왕이 "사람이 지은 미로"를 가릴 때 쓴다
	startWalls: number,
}

local TICK = Data.TICK
local EPS = 1e-6

local function emit(state: State, ...: any)
	if state.record then
		table.insert(state.events, { ... })
	end
end

local function refreshFields(state: State)
	local g = state.g
	state.field = Grid.field(g, state.grid)
	state.bfield = Grid.breakField(g, state.grid, state.ctx.wallCost)
	state.ctx.field = state.field
	state.ctx.bfield = state.bfield
	state.pathLen = Grid.pathLength(g, state.field)
	local flags = state.rules.flags
	local extra = math.max(0, state.pathLen - g.base)
	state.dmgMul = (1 + flags.dmgAll) * (1 + math.min(0.48, flags.mazeLord * (extra // 10)))
	state.gridVersion += 1
end

local function refreshTowers(state: State)
	local list: { Structure } = {}
	local walls = 0
	for _, s in state.grid do
		if s.kind == "wall" then
			walls += 1
		else
			table.insert(list, s)
		end
	end
	table.sort(list, function(a, b)
		return a.cell < b.cell
	end)
	state.towers = list
	state.walls = walls
	state.towerCount = #list
end

function Board.new(rules: Mods.Rules): State
	local g = Grid.new(rules.modeId)
	local grid = {}
	local wallCost = rules.units.breaker.wallCost or 6
	local field = Grid.field(g, grid)
	local bfield = Grid.breakField(g, grid, wallCost)
	local state: State = {
		rules = rules,
		g = g,
		tick = 0,
		grid = grid,
		rubble = {},
		towers = {},
		walls = 0,
		towerCount = 0,
		field = field,
		bfield = bfield,
		ctx = { g = g, field = field, bfield = bfield, grid = grid, wallCost = wallCost },
		pathLen = Grid.pathLength(g, field),
		dmgMul = 1,
		gold = {},
		frac = {},
		players = 0,
		castle = rules.board.castleHp,
		enemies = {},
		nextId = 1,
		queue = {},
		queueAt = 1,
		gap = 0.3,
		spawnIn = 0,
		bossScale = 1,
		hpScale = 1,
		ramp = 1,
		declared = {},
		shells = {},
		events = {},
		record = true,
		combo = 0,
		comboUntil = -1,
		shotKills = 0,
		shooter = 0,
		earned100 = 0,
		kills = {},
		leaks = {},
		waveKills = {},
		waveLeaks = {},
		waveCounters = 0,
		counters = 0,
		gridVersion = 0,
		startPath = 0,
		startWalls = 0,
	}
	-- 시작할 때 놓여 있는 벽 뼈대와 탑(주인 없음).
	local mode = rules.mode
	for _, at in mode.startWalls do
		local cell = Grid.index(g, at[1], at[2])
		grid[cell] = {
			cell = cell,
			kind = "wall",
			level = 1,
			owner = 0,
			invested = rules.towers.wall.cost,
			hp = rules.towers.wall.hp or 60,
			cd = 0,
			shots = 0,
			start = true,
		}
	end
	for _, at in mode.startTowers do
		local cell = Grid.index(g, at[2], at[3])
		grid[cell] = {
			cell = cell,
			kind = at[1],
			level = 1,
			owner = 0,
			invested = rules.towers[at[1]].cost,
			hp = 0,
			cd = mode.startDelay,
			shots = 0,
			start = true,
		}
	end
	refreshTowers(state)
	refreshFields(state)
	state.startPath = state.pathLen
	state.startWalls = state.walls
	return state
end

-- 수정자가 바뀌었을 때(카드를 골랐을 때) 규칙표를 갈아 끼운다.
function Board.setRules(state: State, rules: Mods.Rules)
	local grew = rules.board.castleHp - state.rules.board.castleHp
	state.rules = rules
	state.ctx.wallCost = rules.units.breaker.wallCost or 6
	state.castle = math.clamp(state.castle + math.max(0, grew), 0, rules.board.castleHp)
	refreshFields(state)
end

-- 탑 한도. 사람이 늘면 는다.
function Board.towerLimit(state: State): number
	return state.rules.board.maxTowers + Data.TOWER_CAP_ADD[math.clamp(state.players, 1, Data.MAX_PLAYERS)]
end

function Board.share100(state: State): number
	return Data.SHARE100[math.clamp(state.players, 1, Data.MAX_PLAYERS)]
end

function Board.addPlayer(state: State, slot: number, gold: number)
	if state.gold[slot] == nil then
		state.players += 1
	end
	state.gold[slot] = gold
	state.frac[slot] = 0
	emit(state, "gold")
end

function Board.removePlayer(state: State, slot: number)
	if state.gold[slot] ~= nil then
		state.players -= 1
		state.gold[slot] = nil
		state.frac[slot] = nil
	end
end

-- 모두에게 같은 골드를 준다(amount 는 혼자일 때의 값. 사람 수에 따른 몫을 곱한다). 한 사람이 받은 골드를 돌려준다.
local function pay(state: State, amount: number): number
	local add = math.floor(amount * Board.share100(state) + 0.5)
	state.earned100 += add
	for slot in state.gold do
		local total = state.frac[slot] + add
		local whole = total // 100
		state.gold[slot] += whole
		state.frac[slot] = total - whole * 100
	end
	emit(state, "gold")
	return add / 100
end
Board.pay = pay

-- 한 사람에게만 골드를 준다(카드의 골드 주머니).
function Board.give(state: State, slot: number, amount: number)
	if state.gold[slot] ~= nil then
		state.gold[slot] += amount
		emit(state, "gold")
	end
end

function Board.raidActive(state: State): boolean
	return state.queueAt <= #state.queue or #state.enemies > 0
end

----------------------------------------------------------------------------------------------------
-- 놓기, 강화, 판매

-- 이 칸에 새로 지어도 길이 남는가(문과 걷고 있는 적 모두에게).
local function keepsPath(state: State, cell: number): boolean
	local blocked: { [number]: any } = table.clone(state.grid)
	blocked[cell] = true
	local field = Grid.field(state.g, blocked)
	for _, gate in state.g.gate do
		if field[gate] >= Grid.FAR then
			return false
		end
	end
	for _, enemy in state.enemies do
		if field[enemy.to or enemy.from] >= Grid.FAR then
			return false
		end
	end
	return true
end

-- 지을 수 있는가. 안 되면 까닭: "kind" "cell" "taken" "gold" "limit" "enemy" "block". free 면 값을 받지 않는다.
function Board.canPlace(state: State, slot: number, kind: any, cell: any, free: boolean?): (boolean, string?)
	local def = if type(kind) == "string" then state.rules.towers[kind] else nil
	if not def then
		return false, "kind"
	end
	if not Grid.inside(state.g, cell) or Grid.reserved(state.g, cell) then
		return false, "cell"
	end
	if state.grid[cell] then
		return false, "taken"
	end
	if not free and (state.gold[slot] or 0) < def.cost then
		return false, "gold"
	end
	if kind == "wall" then
		if state.walls >= state.rules.board.maxWalls then
			return false, "limit"
		end
	elseif state.towerCount >= Board.towerLimit(state) then
		return false, "limit"
	end
	for _, enemy in state.enemies do
		if enemy.from == cell or enemy.to == cell then
			return false, "enemy"
		end
	end
	if not keepsPath(state, cell) then
		return false, "block"
	end
	return true, nil
end

function Board.place(state: State, slot: number, kind: any, cell: any, free: boolean?): (boolean, string?)
	local ok, reason = Board.canPlace(state, slot, kind, cell, free)
	if not ok then
		return false, reason
	end
	local def = state.rules.towers[kind]
	if not free then
		state.gold[slot] -= def.cost
	end
	state.grid[cell] =
		{ cell = cell, kind = kind, level = 1, owner = slot, invested = if free then 0 else def.cost, hp = def.hp or 0, cd = 0, shots = 0 }
	state.rubble[cell] = nil
	refreshTowers(state)
	refreshFields(state)
	emit(state, "grid", cell, "place", slot)
	emit(state, "gold")
	return true, nil
end

-- 누가 놓은 탑이든 강화할 수 있다. 까닭: "cell" "wall" "max" "gold"
function Board.upgrade(state: State, slot: number, cell: any): (boolean, string?)
	local s = if Grid.inside(state.g, cell) then state.grid[cell] else nil
	if not s then
		return false, "cell"
	end
	if s.kind == "wall" then
		return false, "wall"
	end
	if s.level >= state.rules.maxLevel then
		return false, "max"
	end
	local cost = Mods.upgradeCost(state.rules, s.kind, s.level)
	if (state.gold[slot] or 0) < cost then
		return false, "gold"
	end
	state.gold[slot] -= cost
	s.level += 1
	s.invested += cost
	emit(state, "grid", cell, "upgrade", slot)
	emit(state, "gold")
	return true, nil
end

function Board.sellValue(state: State, s: Structure): number
	return math.floor(s.invested * state.rules.econ.sellRate)
end

-- 판매는 놓은 사람만 한다. 나간 사람의 것(owner 0)은 누구나 치울 수 있지만 값은 받지 못한다. 처음부터 있던 것은 못 판다. 까닭: "cell" "owner" "start"
function Board.sell(state: State, slot: number, cell: any): (boolean, string?)
	local s = if Grid.inside(state.g, cell) then state.grid[cell] else nil
	if not s then
		return false, "cell"
	end
	if s.start then
		return false, "start"
	end
	if (s.owner ~= slot and s.owner ~= 0) or state.gold[slot] == nil then
		return false, "owner"
	end
	-- 나간 사람의 것은 치울 수만 있다(값을 받지 못한다. 나갔다 들어오며 골드를 불리는 길을 막는다).
	if s.owner == slot then
		state.gold[slot] += Board.sellValue(state, s)
	end
	state.grid[cell] = nil
	refreshTowers(state)
	refreshFields(state)
	emit(state, "grid", cell, "sell", slot)
	emit(state, "gold")
	return true, nil
end

----------------------------------------------------------------------------------------------------
-- 습격

-- 유닛 목록을 문 뒤에 세운다. gap 초마다 하나씩 나온다("" 는 쉬는 칸). bossScale 은 우두머리의 체력 배수.
function Board.startWave(
	state: State,
	units: { string },
	gap: number,
	bossScale: number?,
	declared: { string }?,
	hpScale: number?,
	ramp: number?
)
	state.queue = table.clone(units)
	state.queueAt = 1
	state.gap = math.max(TICK, gap)
	state.spawnIn = 0.2
	state.bossScale = bossScale or 1
	state.hpScale = hpScale or 1
	state.ramp = ramp or 1
	Board.setDeclared(state, declared or {})
end

-- 선언된 유닛(받아침의 대상)을 정한다. 준비 중에 선언이 바뀌면 다시 부른다.
function Board.setDeclared(state: State, declared: { string })
	state.declared = {}
	for _, kind in declared do
		state.declared[kind] = true
	end
end

local function spawn(state: State)
	local kind = state.queue[state.queueAt]
	state.queueAt += 1
	if kind == "" then
		return -- 쉬는 칸: 아무것도 나오지 않는다
	end
	local def = state.rules.units[kind]
	local id = state.nextId
	state.nextId += 1
	local hp = def.hp * state.hpScale
	if def.boss then
		hp *= state.bossScale
	elseif state.ramp < 1 and #state.queue > 1 then
		-- 앞은 무르고 뒤는 단단하다(평균은 그대로).
		local t = (state.queueAt - 2) / (#state.queue - 1)
		hp *= state.ramp + (1 - state.ramp) * 2 * t
	end
	local gates = state.g.gate
	local gate = gates[id % #gates + 1]
	local enemy: Enemy = {
		id = id,
		kind = kind,
		hp = hp,
		maxHp = hp,
		from = gate,
		to = nil,
		frac = 0,
		variant = id % 2,
		breaker = def.wallDps ~= nil,
		blocked = nil,
		slowUntil = -1,
		slowFactor = 1,
		stunFree = 0,
		cursed = false,
		dead = false,
	}
	table.insert(state.enemies, enemy)
	emit(state, "spawn", id, kind, gate, hp)
end

-- 줄 밖에서 한 마리를 문에 내보낸다(선발대). 체력 배수는 따로 받는다. 습격의 줄과 간격은 건드리지 않는다.
function Board.spawnOne(state: State, kind: string, hpScale: number)
	local queue, at, scale = state.queue, state.queueAt, state.hpScale
	state.queue = { kind }
	state.queueAt = 1
	state.hpScale = hpScale
	spawn(state)
	state.queue = queue
	state.queueAt = at
	state.hpScale = scale
end

-- 미리 걷고 있는 적을 놓는다(들어오자마자 싸우고 있는 판). 문에서 steps 걸음 나아간 자리.
function Board.spawnAhead(state: State, kind: string, steps: number)
	local queue, at = state.queue, state.queueAt
	state.queue = { kind }
	state.queueAt = 1
	spawn(state)
	local enemy = state.enemies[#state.enemies]
	Motion.advance(enemy, steps, state.ctx)
	state.queue = queue
	state.queueAt = at
end

local function kill(state: State, enemy: Enemy, towerKind: string)
	enemy.dead = true
	local rules = state.rules
	local econ = rules.econ
	local def = rules.units[enemy.kind]
	state.kills[enemy.kind] = (state.kills[enemy.kind] or 0) + 1
	state.waveKills[enemy.kind] = (state.waveKills[enemy.kind] or 0) + 1
	state.shotKills += 1
	if state.tick <= state.comboUntil then
		state.combo += 1
	else
		state.combo = 1
	end
	state.comboUntil = state.tick + math.floor(econ.comboWindow / TICK + 0.5)
	local bounty = def.bounty * econ.bountyMul
	if towerKind == "sniper" then
		bounty *= 1 + rules.flags.sniperBounty
	end
	-- 받아침: 선언된 유닛을 상성 탑으로 잡았다.
	local counter = state.declared[enemy.kind] == true and Mods.counters(rules, towerKind, enemy.kind)
	if counter then
		bounty *= econ.counterMul
		state.waveCounters += 1
		state.counters += 1
	end
	-- 사건을 먼저 내보낸다(화면이 "골드가 튄다 → 골드가 오른다" 순서로 받는다).
	local got = math.floor(bounty * Board.share100(state) + 0.5) / 100
	emit(state, "kill", enemy.id, enemy.kind, got, state.combo, counter, towerKind, state.shooter)
	pay(state, bounty)
	for tier, row in Data.COMBO_TIERS do
		if state.combo == row[1] then
			emit(state, "combo", tier, pay(state, row[2]), state.combo)
		end
	end
end

local function hurt(state: State, enemy: Enemy, towerKind: string, amount: number): number
	if enemy.dead then
		return 0
	end
	local rules = state.rules
	local dmg = amount
	if towerKind ~= "wall" then
		dmg *= rules.resist[enemy.kind][towerKind] * state.dmgMul
		if state.declared[enemy.kind] then
			dmg *= 1 + rules.flags.vsDeclared
		end
	end
	if enemy.cursed then
		dmg *= 1 + rules.flags.curse
	end
	local before = enemy.hp
	enemy.hp -= dmg
	-- 튼튼한 적은 체력이 절반이 되는 순간 갑옷이 깨진다(골드를 조금 흘린다). 잘 안 죽는 무리와 싸울 때도 손에 들어오는 것이 있다.
	local half = enemy.maxHp / 2
	if rules.units[enemy.kind].tough and before > half and enemy.hp <= half and enemy.hp > EPS then
		emit(state, "crack", enemy.id, pay(state, rules.econ.crackGold))
	end
	-- 우두머리는 체력이 25분의 1(Data.STAGGER_PARTS) 깎일 때마다 휘청인다(골드를 흘린다).
	if rules.units[enemy.kind].boss and enemy.hp > EPS then
		local step = enemy.maxHp / Data.STAGGER_PARTS
		local crossed = math.floor((enemy.maxHp - enemy.hp) / step) - math.floor((enemy.maxHp - before) / step)
		if crossed > 0 then
			emit(state, "stagger", enemy.id, pay(state, rules.econ.staggerGold * crossed))
		end
	end
	if enemy.hp <= EPS then
		enemy.hp = 0
		kill(state, enemy, towerKind)
	end
	return enemy.hp
end

-- 한 발(또는 한 번의 폭발)이 끝났다: 셋 이상 잡았으면 "한 방 여럿".
local function endShot(state: State)
	local n = state.shotKills
	state.shotKills = 0
	if n >= Data.MULTI_MIN then
		emit(state, "multi", n, pay(state, n * state.rules.econ.multiBonus))
	end
end

local function moveEnemies(state: State)
	local ctx = state.ctx
	local rules = state.rules
	local units = rules.units
	local spikes = rules.flags.spikes
	local neigh = state.g.neigh[1]
	local changed = false
	for _, enemy in state.enemies do
		if enemy.dead then
			continue
		end
		local def = units[enemy.kind]
		local speed = def.speed
		if state.tick <= enemy.slowUntil then
			speed *= enemy.slowFactor
		end
		local wasBlocked = enemy.blocked
		local result = Motion.advance(enemy, speed * TICK, ctx)
		if result == "leak" then
			enemy.dead = true
			state.castle = math.max(0, state.castle - def.leak)
			state.leaks[enemy.kind] = (state.leaks[enemy.kind] or 0) + 1
			state.waveLeaks[enemy.kind] = (state.waveLeaks[enemy.kind] or 0) + 1
			emit(state, "leak", enemy.id, enemy.kind, state.castle)
			continue
		elseif result == "wall" then
			local cell = enemy.blocked :: number
			if wasBlocked ~= cell then
				emit(state, "break", enemy.id, cell)
			end
			local wall = state.grid[cell]
			wall.hp -= (def.wallDps or 0) * TICK
			if wall.hp <= EPS then
				state.grid[cell] = nil
				state.rubble[cell] = true
				refreshTowers(state)
				refreshFields(state)
				emit(state, "wallgone", cell)
				changed = true
			end
		end
		if spikes > 0 then
			local near = 0
			for _, n in neigh[enemy.from] do
				local s = state.grid[n]
				if s and s.kind == "wall" then
					near += 1
				end
			end
			if near > 0 then
				state.shooter = 0
				hurt(state, enemy, "wall", spikes * near * TICK)
			end
		end
	end
	state.shotKills = 0 -- 가시 벽은 한 방으로 치지 않는다
	if changed then
		emit(state, "key")
	end
end

local function blast(state: State, shell: Shell, x: number, y: number, radius: number, amount: number, depth: number, hits: { number })
	local rules = state.rules
	local g = state.g
	local stun = rules.flags.stun
	local died: { Enemy } = {}
	for _, enemy in state.enemies do
		if enemy.dead then
			continue
		end
		local ex, ey = Motion.position(g, enemy)
		local dx, dy = ex - x, ey - y
		if dx * dx + dy * dy <= radius * radius then
			-- 멈춤은 풀린 뒤 STUN_REST 초 동안 다시 걸리지 않는다(대포 여럿이 번갈아 쏴 적을 끝없이 세워 두지 못하게).
			if stun > 0 and state.tick >= enemy.stunFree then
				local resist = rules.units[enemy.kind].slowResist or 0
				enemy.slowFactor = 0.05
				enemy.slowUntil = math.max(enemy.slowUntil, state.tick + math.floor(stun * (1 - resist) / TICK + 0.5))
				enemy.stunFree = enemy.slowUntil + math.floor(Data.STUN_REST / TICK + 0.5)
			end
			local hp = hurt(state, enemy, shell.kind, amount)
			table.insert(hits, enemy.id)
			table.insert(hits, hp)
			if enemy.dead then
				table.insert(died, enemy)
			end
		end
	end
	-- 파편탄: 폭발로 죽은 적이 작은 폭발을 낸다(한 번만 이어진다).
	if depth == 0 and rules.flags.shrapnel > 0 then
		for _, enemy in died do
			local ex, ey = Motion.position(g, enemy)
			blast(state, shell, ex, ey, radius * 0.8, amount * rules.flags.shrapnel, 1, hits)
		end
	end
end

local function landShells(state: State)
	local shells = state.shells
	local index = 1
	while index <= #shells do
		local shell = shells[index]
		if shell.land > state.tick then
			index += 1
			continue
		end
		table.remove(shells, index)
		local def = state.rules.towers[shell.kind]
		local hits: { number } = {}
		state.shooter = shell.cell
		blast(state, shell, shell.x, shell.y, def.splash or 0, Mods.damage(state.rules, shell.kind, shell.level), 0, hits)
		emit(state, "boom", shell.cell, shell.x, shell.y, hits)
		endShot(state)
	end
end

-- 사거리 안에서 성에 가장 가까운 적부터 n 마리(except 는 뺀다).
local function nearest(state: State, x: number, y: number, range: number, n: number, except: Enemy?): { Enemy }
	local list: { { any } } = {}
	for _, enemy in state.enemies do
		if enemy.dead or enemy == except then
			continue
		end
		local ex, ey = Motion.position(state.g, enemy)
		local dx, dy = ex - x, ey - y
		if dx * dx + dy * dy <= range * range then
			table.insert(list, { Motion.remaining(enemy, state.field), enemy } :: { any })
		end
	end
	table.sort(list, function(a, b)
		if a[1] ~= b[1] then
			return a[1] < b[1]
		end
		return a[2].id < b[2].id
	end)
	local out = {}
	for index = 1, math.min(n, #list) do
		table.insert(out, list[index][2])
	end
	return out
end

local function applySlow(state: State, tower: Structure, enemy: Enemy)
	local rules = state.rules
	local def = rules.towers[tower.kind]
	local unit = rules.units[enemy.kind]
	if def.slow and not unit.slowImmune and not enemy.dead then
		local factor = Mods.slowFactor(rules, tower.kind, tower.level)
		if unit.slowResist then
			factor = 1 - (1 - factor) * (1 - unit.slowResist)
		end
		local untilTick = state.tick + math.floor((def.slowTime or 1) / TICK + 0.5)
		if state.tick <= enemy.slowUntil and enemy.slowFactor < factor and enemy.stunFree > enemy.slowUntil then
			-- 지진포로 멈춰 있는 동안에는 느려짐이 그 멈춤을 늘이지 못한다(늘이면 마법탑 곁에서 끝없이 서 있게 된다).
			return
		end
		if state.tick > enemy.slowUntil or factor <= enemy.slowFactor then
			enemy.slowFactor = factor
		end
		enemy.slowUntil = math.max(enemy.slowUntil, untilTick)
	end
end

local function fireTowers(state: State)
	local rules = state.rules
	local flags = rules.flags
	local g = state.g
	local enemies = state.enemies
	local field = state.field
	for _, tower in state.towers do
		if tower.cd > EPS then
			tower.cd -= TICK
			if tower.cd > EPS then
				continue
			end
		end
		if #enemies == 0 then
			tower.cd = 0
			continue
		end
		local def = rules.towers[tower.kind]
		local range = Mods.range(rules, tower.kind, tower.level)
		local tx, ty = Grid.center(g, tower.cell)
		local best: Enemy? = nil
		local bestKey = math.huge
		local bestHp = -1
		for _, enemy in enemies do
			if enemy.dead then
				continue
			end
			local x, y = Motion.position(g, enemy)
			local dx, dy = x - tx, y - ty
			if dx * dx + dy * dy > range * range then
				continue
			end
			local key = Motion.remaining(enemy, field)
			if def.strongest then
				if enemy.hp > bestHp + EPS or (math.abs(enemy.hp - bestHp) <= EPS and key < bestKey) then
					best, bestKey, bestHp = enemy, key, enemy.hp
				end
			elseif key < bestKey then
				best, bestKey = enemy, key
			end
		end
		if not best then
			tower.cd = 0
			continue
		end
		tower.cd += def.cooldown
		tower.shots += 1
		state.shooter = tower.cell
		local dmg = Mods.damage(rules, tower.kind, tower.level)
		if def.shell then
			local x, y = Motion.position(g, best)
			local land = state.tick + math.max(1, math.floor(def.shell / TICK + 0.5))
			table.insert(state.shells, { land = land, x = x, y = y, kind = tower.kind, level = tower.level, cell = tower.cell })
			emit(state, "shell", tower.cell, x, y, land - state.tick)
			continue
		end
		local crit = false
		if tower.kind == "sniper" and flags.crit > 0 and tower.shots % flags.crit == 0 then
			dmg *= 3
			crit = true
		end
		if def.slow then
			applySlow(state, tower, best)
			if flags.curse > 0 then
				best.cursed = true
			end
		end
		local hp = hurt(state, best, tower.kind, dmg)
		if tower.kind == "sniper" and flags.execute > 0 and not best.dead then
			local unit = rules.units[best.kind]
			if not unit.boss and best.hp <= best.maxHp * flags.execute then
				hp = hurt(state, best, "sniper", best.hp * 100)
			end
		end
		emit(state, "shot", tower.cell, best.id, hp, crit)
		-- 갈래 화살과 번개 사슬: 다른 적에게 더 맞는다.
		local extra = 0
		local ratio = 1
		local fromX, fromY, reach = tx, ty, range
		if tower.kind == "arrow" and flags.arrowMulti > 0 then
			extra, ratio = flags.arrowMulti, 0.6
		elseif def.slow and flags.chain > 0 then
			extra, ratio = flags.chain, 0.7
			fromX, fromY = Motion.position(g, best)
			reach = 2
		end
		if extra > 0 then
			for _, other in nearest(state, fromX, fromY, reach, extra, best) do
				if def.slow then
					applySlow(state, tower, other)
					if flags.curse > 0 then
						other.cursed = true
					end
				end
				local otherHp = hurt(state, other, tower.kind, dmg * ratio)
				emit(state, "shot", tower.cell, other.id, otherHp, false, best.id)
			end
		end
		endShot(state)
	end
end

local function sweep(state: State)
	local enemies = state.enemies
	local keep = 0
	for index = 1, #enemies do
		local enemy = enemies[index]
		if not enemy.dead then
			keep += 1
			enemies[keep] = enemy
		end
	end
	for index = #enemies, keep + 1, -1 do
		enemies[index] = nil
	end
end

-- 한 틱 나아간다.
function Board.step(state: State)
	state.tick += 1
	if state.queueAt <= #state.queue then
		state.spawnIn -= TICK
		if state.spawnIn <= EPS and #state.enemies < state.rules.board.maxAlive then
			spawn(state)
			state.spawnIn = state.gap
		end
	end
	if #state.enemies > 0 then
		moveEnemies(state)
	end
	if #state.shells > 0 then
		landShells(state)
	end
	if #state.towers > 0 then
		fireTowers(state)
	end
	sweep(state)
end

-- 습격 사이에 남은 것을 치운다(날아가던 포탄, 탑의 쉬는 시간).
function Board.endWave(state: State)
	table.clear(state.shells)
	for _, tower in state.towers do
		tower.cd = 0
	end
	state.declared = {}
	-- 습격마다 세는 것은 여기서 비운다(다음 습격의 선발대가 준비 중에 나오므로, 습격이 시작할 때 비우면 늦다).
	state.waveKills = {}
	state.waveLeaks = {}
	state.waveCounters = 0
	state.combo = 0
	state.comboUntil = -1
end

-- 탑 종류별 투자액과 개수, 종류마다 가장 많이 투자한 탑의 칸.
function Board.census(state: State): ({ [string]: number }, { [string]: number }, { [string]: number })
	local invest: { [string]: number } = {}
	local counts: { [string]: number } = {}
	local focus: { [string]: number } = {}
	local focusBest: { [string]: number } = {}
	for _, kind in Data.TOWER_ORDER do
		invest[kind] = 0
		counts[kind] = 0
	end
	for cell = 1, state.g.cells do
		local s = state.grid[cell]
		if s then
			invest[s.kind] += s.invested
			counts[s.kind] += 1
			if s.invested > (focusBest[s.kind] or 0) then
				focusBest[s.kind] = s.invested
				focus[s.kind] = cell
			end
		end
	end
	return invest, counts, focus
end

return Board
