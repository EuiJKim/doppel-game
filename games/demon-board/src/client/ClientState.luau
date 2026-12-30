--!strict
-- 서버가 보내 준 판의 모습을 들고 있는 곳. 화면의 모든 것은 여기서 읽는다.
-- 적의 걸음은 서버가 틱마다 보내지 않는다. 화면이 같은 길 찾기 코드(Sim/Grid, Sim/Motion)로 스스로 걷게 하고,
-- 서버가 가끔 보내는 자리(key)로 맞춘다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Signal"))
local SimFolder = Shared:WaitForChild("Sim")
local Cards = require(SimFolder:WaitForChild("Cards"))
local Data = require(SimFolder:WaitForChild("Data"))
local Grid = require(SimFolder:WaitForChild("Grid"))
local Meta = require(SimFolder:WaitForChild("Meta"))
local Mods = require(SimFolder:WaitForChild("Mods"))
local Motion = require(SimFolder:WaitForChild("Motion"))

local ClientState = {}

export type Structure = { cell: number, kind: string, level: number, owner: number }

export type Enemy = Motion.Mover & {
	id: number,
	kind: string,
	hp: number,
	maxHp: number,
	slowUntil: number, -- os.clock 기준
	slowFactor: number,
	gone: boolean,
}

export type Seat = { slot: number, id: number, name: string, ready: boolean, free: string?, again: boolean }

export type Advice = { action: string, kind: string, cell: number, free: boolean, counter: boolean }

export type State = {
	synced: boolean, -- 저장 자료를 받았는가
	live: boolean, -- 판의 모습을 받았는가
	profile: any,
	passes: { [string]: boolean },
	saveOk: boolean,
	studio: boolean,
	id: number,
	mode: string,
	g: Grid.Grid,
	rules: Mods.Rules,
	tree: { [string]: number },
	cards: { string },
	phase: string,
	phaseEnd: number, -- 이 단계가 끝나는 때(os.clock 기준)
	wave: number,
	castle: number,
	grid: { [number]: Structure },
	rubble: { [number]: boolean },
	gridVersion: number,
	ctx: Motion.Ctx,
	pathLen: number,
	enemies: { [number]: Enemy },
	count: number, -- 살아 있는 적의 수
	seats: { [number]: Seat },
	you: number, -- 내 자리(0 이면 구경)
	gold: number,
	plan: any,
	declared: { [string]: boolean },
	offers: { string }?,
	advice: Advice?,
	combo: number,
	result: any,
	firstRun: boolean,
	frozen: boolean, -- 선언이 굳었다(준비의 끝부분)
	cursors: { [number]: number },
	serverTick: number,
}

local state: State = {
	synced = false,
	live = false,
	profile = nil,
	passes = {},
	saveOk = true,
	studio = false,
	id = 0,
	mode = Data.DEFAULT_MODE,
	g = Grid.new(Data.DEFAULT_MODE),
	rules = Mods.resolve(Data.DEFAULT_MODE, {}),
	tree = {},
	cards = {},
	phase = "",
	phaseEnd = 0,
	wave = 0,
	castle = 0,
	grid = {},
	rubble = {},
	gridVersion = 0,
	ctx = nil :: any,
	pathLen = 0,
	enemies = {},
	count = 0,
	seats = {},
	you = 0,
	gold = 0,
	plan = nil,
	declared = {},
	offers = nil,
	advice = nil,
	combo = 0,
	result = nil,
	firstRun = false,
	frozen = false,
	cursors = {},
	serverTick = 0,
}

-- 화면이 다시 그려야 할 때 알린다.
ClientState.reset = Signal.new() -- 판 전체가 바뀌었다(새 판, 처음 들어옴)
ClientState.changed = Signal.new() -- 위쪽 표시(골드, 단계, 자리, 선언, 카드, 추천)가 바뀌었다
ClientState.gridChanged = Signal.new() :: Signal.Signal<number> -- 칸 하나가 바뀌었다
ClientState.event = Signal.new() :: Signal.Signal<{ any }> -- 한 번의 사건(연출용)
ClientState.profileChanged = Signal.new()

function ClientState.get(): State
	return state
end

local function refreshFields()
	local g = state.g
	local wallCost = state.rules.units.breaker.wallCost or 6
	local field = Grid.field(g, state.grid)
	state.ctx = { g = g, field = field, bfield = Grid.breakField(g, state.grid, wallCost), grid = state.grid, wallCost = wallCost }
	state.pathLen = Grid.pathLength(g, field)
	state.gridVersion += 1
end

local function refreshRules()
	local mods = Meta.mods(state.tree)
	for _, id in state.cards do
		local card = Cards.get(id)
		if card then
			for _, mod in card.mods do
				table.insert(mods, mod)
			end
		end
	end
	state.rules = Mods.resolve(state.mode, mods)
end

local function readSeats(list: any)
	table.clear(state.seats)
	if type(list) ~= "table" then
		return
	end
	for _, item in list do
		state.seats[item[1]] =
			{ slot = item[1], id = item[2], name = item[3], ready = item[4] == true, free = item[5] or nil, again = item[6] == true }
	end
end

local function readEnemies(flat: any)
	local now = os.clock()
	local seen: { [number]: boolean } = {}
	local count = 0
	for index = 1, #flat, 10 do
		local id = flat[index]
		local enemy = state.enemies[id]
		if not enemy then
			enemy = {
				id = id,
				kind = flat[index + 1],
				hp = 0,
				maxHp = 1,
				from = 1,
				to = nil,
				frac = 0,
				variant = 0,
				breaker = false,
				blocked = nil,
				slowUntil = 0,
				slowFactor = 1,
				gone = false,
			}
			state.enemies[id] = enemy
		end
		local def = state.rules.units[enemy.kind]
		enemy.hp = flat[index + 2]
		enemy.maxHp = flat[index + 3]
		enemy.from = flat[index + 4]
		enemy.to = if flat[index + 5] > 0 then flat[index + 5] else nil
		enemy.frac = flat[index + 6]
		enemy.variant = flat[index + 7]
		enemy.breaker = def ~= nil and def.wallDps ~= nil
		enemy.blocked = nil
		enemy.slowUntil = now + flat[index + 8] * Data.TICK
		enemy.slowFactor = flat[index + 9]
		seen[id] = true
		count += 1
	end
	for id in state.enemies do
		if not seen[id] then
			state.enemies[id] = nil
		end
	end
	state.count = count
end

function ClientState.applySync(data: any)
	if type(data) ~= "table" or type(data.profile) ~= "table" then
		return
	end
	state.profile = data.profile
	state.passes = if type(data.passes) == "table" then data.passes else {}
	state.saveOk = data.saveOk ~= false
	state.studio = data.studio == true
	state.synced = true
	ClientState.profileChanged:Fire()
end

function ClientState.applySnapshot(data: any)
	if type(data) ~= "table" or not Data.Modes[data.mode] then
		return
	end
	state.id = data.id
	state.mode = data.mode
	state.g = Grid.new(data.mode)
	state.tree = data.tree or {}
	state.cards = table.clone(data.cards or {})
	refreshRules()
	state.phase = data.phase
	state.phaseEnd = os.clock() + (data.timer or 0) * Data.TICK
	state.wave = data.wave
	state.castle = data.castle
	state.serverTick = data.tick
	table.clear(state.grid)
	local flat = data.grid or {}
	for index = 1, #flat, 5 do
		state.grid[flat[index]] = { cell = flat[index], kind = flat[index + 1], level = flat[index + 2], owner = flat[index + 3] }
	end
	table.clear(state.rubble)
	for _, cell in data.rubble or {} do
		state.rubble[cell] = true
	end
	refreshFields()
	table.clear(state.enemies)
	readEnemies(data.enemies or {})
	readSeats(data.seats)
	state.you = data.you or 0
	state.gold = data.gold or 0
	state.plan = data.plan or nil
	table.clear(state.declared)
	for _, kind in data.declared or {} do
		state.declared[kind] = true
	end
	state.offers = data.offers or nil
	state.advice = nil
	state.combo = data.combo or 0
	state.result = nil
	state.firstRun = data.firstRun == true
	state.frozen = data.frozen == true
	table.clear(state.cursors)
	state.live = true
	ClientState.reset:Fire()
	ClientState.changed:Fire()
end

local function removeEnemy(id: number)
	local enemy = state.enemies[id]
	if enemy then
		enemy.gone = true
		state.enemies[id] = nil
		state.count -= 1
	end
end

-- 느려짐을 화면에서도 바로 흉내 낸다(다음 key 에서 서버 값으로 맞춰진다).
local function applySlow(cell: number, enemy: Enemy)
	local tower = state.grid[cell]
	local def = tower and state.rules.towers[tower.kind]
	local unit = state.rules.units[enemy.kind]
	if not tower or not def or not def.slow or not unit or unit.slowImmune then
		return
	end
	local factor = Mods.slowFactor(state.rules, tower.kind, math.min(tower.level, state.rules.maxLevel))
	if unit.slowResist then
		factor = 1 - (1 - factor) * (1 - unit.slowResist)
	end
	enemy.slowFactor = factor
	enemy.slowUntil = os.clock() + (def.slowTime or 1)
end

-- 결과의 조각 표는 { {자리, 조각}, … } 로 온다.
local function shardsFor(list: any, slot: number): number
	if type(list) == "table" then
		for _, pair in list do
			if type(pair) == "table" and pair[1] == slot then
				return tonumber(pair[2]) or 0
			end
		end
	end
	return 0
end

local function applyEvent(event: { any })
	local name = event[1]
	if name == "frozen" then
		state.frozen = true
	elseif name == "phase" and event[2] ~= "raid" then
		state.frozen = false
	end
	if name == "spawn" then
		local def = state.rules.units[event[3]]
		if def and not state.enemies[event[2]] then
			state.enemies[event[2]] = {
				id = event[2],
				kind = event[3],
				hp = event[5],
				maxHp = event[5],
				from = event[4],
				to = nil,
				frac = 0,
				variant = event[2] % 2,
				breaker = def.wallDps ~= nil,
				blocked = nil,
				slowUntil = 0,
				slowFactor = 1,
				gone = false,
			}
			state.count += 1
		end
	elseif name == "shot" then
		local enemy = state.enemies[event[3]]
		if enemy then
			enemy.hp = event[4]
			applySlow(event[2], enemy)
		end
	elseif name == "boom" then
		local hits = event[5]
		for index = 1, #hits, 2 do
			local enemy = state.enemies[hits[index]]
			if enemy then
				enemy.hp = hits[index + 1]
			end
		end
	elseif name == "kill" then
		state.combo = event[5]
	elseif name == "leak" then
		state.castle = event[4]
	elseif name == "wallgone" then
		state.grid[event[2]] = nil
		state.rubble[event[2]] = true
		refreshFields()
		ClientState.gridChanged:Fire(event[2])
	elseif name == "grid" then
		local cell = event[2]
		if event[5] then
			state.grid[cell] = { cell = cell, kind = event[5], level = event[6], owner = event[7] }
			state.rubble[cell] = nil
		else
			state.grid[cell] = nil
		end
		if event[3] ~= "upgrade" and event[3] ~= "owner" then
			refreshFields()
		end
		ClientState.gridChanged:Fire(cell)
	elseif name == "key" then
		readEnemies(event[2])
		state.castle = event[3] or state.castle
	elseif name == "phase" then
		state.phase = event[2]
		state.phaseEnd = os.clock() + (event[3] or 0) * Data.TICK
		state.wave = event[4] or state.wave
		if event[2] == "raid" then
			table.clear(state.declared)
			if state.plan then
				for _, kind in state.plan.declared do
					state.declared[kind] = true
				end
			end
		elseif event[2] == "declare" then
			state.combo = 0
		end
	elseif name == "declare" then
		state.plan = event[2] or nil
		-- 선발대가 준비 중에 나오므로, 받아침의 대상은 선언이 나올 때부터 안다.
		table.clear(state.declared)
		if state.plan then
			for _, kind in state.plan.declared do
				state.declared[kind] = true
			end
		end
	elseif name == "cards" then
		if event[2] == state.you then
			state.offers = { event[3], event[4], event[5] }
		end
	elseif name == "picked" then
		if event[2] == state.you then
			state.offers = nil
		end
		table.insert(state.cards, event[3])
		refreshRules()
		refreshFields()
	elseif name == "seats" then
		readSeats(event[2])
	elseif name == "result" then
		state.result = {
			won = event[2] == true,
			wave = event[3],
			shards = shardsFor(event[4], state.you),
			cleared = event[5],
			counters = event[6],
			perfects = event[7],
		}
		state.offers = nil
	elseif name == "cursor" then
		state.cursors[event[2]] = event[3]
	end
end

function ClientState.applyTick(tick: any, events: any, gold: any, advice: any)
	if not state.live or type(events) ~= "table" then
		return
	end
	if type(tick) == "number" then
		state.serverTick = tick
	end
	for _, event in events do
		if type(event) == "table" then
			applyEvent(event)
			ClientState.event:Fire(event)
			-- 처치와 누수는 연출이 자리를 읽은 뒤에 지운다.
			if event[1] == "kill" or event[1] == "leak" then
				removeEnemy(event[2])
			end
		end
	end
	if type(gold) == "number" then
		state.gold = gold
	end
	if advice ~= nil then
		state.advice = if type(advice) == "table"
			then { action = advice[1], kind = advice[2], cell = advice[3], free = advice[4] == true, counter = advice[5] == true }
			else nil
	end
	ClientState.changed:Fire()
end

-- 프레임마다: 적을 걷게 한다.
function ClientState.step(dt: number)
	if not state.live or state.count == 0 then
		return
	end
	local now = os.clock()
	local units = state.rules.units
	local ctx = state.ctx
	for _, enemy in state.enemies do
		local def = units[enemy.kind]
		if def then
			local speed = def.speed
			if now < enemy.slowUntil then
				speed *= enemy.slowFactor
			end
			Motion.advance(enemy, speed * dt, ctx)
		end
	end
end

-- 남은 시간(초).
function ClientState.timeLeft(): number
	return math.max(0, state.phaseEnd - os.clock())
end

function ClientState.mySeat(): Seat?
	return state.seats[state.you]
end

return ClientState
