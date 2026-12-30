--!strict
-- 수정자: 판의 숫자를 바꾸는 작은 규칙들. 강화 카드와 영구 강화(기억의 나무)가 이 모양으로 들어온다.
-- 규칙 코드는 Data 를 바로 읽지 않고, 여기서 만든 "규칙표"만 읽는다.
--
-- 수정자 하나: { target, kind, stat, op, value }
--   target  "tower" | "unit" | "econ" | "board" | "resist" | "flag"
--   kind    탑·유닛 이름. "*" 는 전부. resist 는 "유닛/탑"(예: "armor/arrow"). econ/board/flag 에서는 쓰지 않는다
--   stat    숫자 이름(dmg, range, cooldown, cost, hp, speed, bounty, startGold, castleHp …). flag 는 특수 효과의 이름
--   op      "mul"(곱하기) | "add"(더하기) | "set"
-- 더하기를 먼저 다 하고, 곱하기를 하고, set 은 마지막이다(들어온 순서와 상관없이 결과가 같다).

local Data = require(script.Parent:WaitForChild("Data"))

local Mods = {}

export type Mod = { target: string, kind: string?, stat: string, op: string, value: number }

export type Rules = {
	mode: Data.Mode,
	modeId: string,
	waves: number,
	maxLevel: number,
	towers: { [string]: Data.TowerDef },
	units: { [string]: Data.UnitDef },
	resist: { [string]: { [string]: number } },
	econ: typeof(Data.Econ),
	board: typeof(Data.Board),
	flags: { [string]: number }, -- 특수 효과(카드). 없으면 0
	mods: { Mod },
}

local OPS = { add = 1, mul = 2, set = 3 }

-- 쓸 수 있는 특수 효과의 이름(Board 가 읽는다).
Mods.FLAGS = {
	arrowMulti = true, -- 화살이 옆의 적 몇에게 더 날아간다(피해 60%)
	shrapnel = true, -- 폭발로 죽은 적이 작은 폭발을 낸다(피해 비율)
	stun = true, -- 폭발에 맞은 적이 이 시간만큼 멈춘다
	curse = true, -- 마법에 맞은 적이 받는 피해가 이만큼 는다
	chain = true, -- 마법이 몇 마리에게 더 튄다
	crit = true, -- 저격탑이 몇 발째마다 세 배로 쏜다
	sniperBounty = true, -- 저격탑으로 잡으면 골드 몇 배
	execute = true, -- 저격탑에 맞은 적의 체력이 이 비율 아래면 죽는다
	spikes = true, -- 벽 옆을 지나는 적이 받는 초당 피해(붙은 벽마다)
	mazeLord = true, -- 길이 열 칸 길어질 때마다 모든 탑의 피해가 이만큼 는다
	vsDeclared = true, -- 선언된 유닛에게 모든 탑의 피해가 이만큼 는다
	dmgAll = true, -- 모든 탑의 피해가 이만큼 는다(영구 강화)
}

local function copy<T>(t: T): T
	local out: any = table.clone(t :: any)
	for key, value in out do
		if type(value) == "table" then
			out[key] = copy(value)
		end
	end
	return out
end

-- 수정자 하나가 올바른 모양인가.
function Mods.valid(mod: any): boolean
	if type(mod) ~= "table" or type(mod.stat) ~= "string" or OPS[mod.op] == nil then
		return false
	end
	if type(mod.value) ~= "number" or mod.value ~= mod.value or math.abs(mod.value) > 1e6 then
		return false
	end
	local target = mod.target
	if target == "tower" then
		return mod.kind == "*" or Data.Towers[mod.kind] ~= nil
	elseif target == "unit" then
		return mod.kind == "*" or Data.Units[mod.kind] ~= nil
	elseif target == "resist" then
		local unit: any, tower: any = string.match(tostring(mod.kind), "^(%w+)/(%w+)$")
		return unit ~= nil and Data.RESIST[unit] ~= nil and Data.RESIST[unit][tower] ~= nil
	elseif target == "flag" then
		return (Mods.FLAGS :: any)[mod.stat] == true
	end
	return (target == "econ" and (Data.Econ :: any)[mod.stat] ~= nil) or (target == "board" and (Data.Board :: any)[mod.stat] ~= nil)
end

local function compute(old: number, mod: Mod): number
	if mod.op == "add" then
		return old + mod.value
	elseif mod.op == "mul" then
		return old * mod.value
	end
	return mod.value
end

local function applyTo(row: any, mod: Mod)
	local old = row[mod.stat]
	if type(old) == "number" then -- 그 숫자가 없는 종류는 건너뛴다(예: 벽의 dmg 는 0 이라 곱해도 0)
		row[mod.stat] = compute(old, mod)
	end
end

function Mods.resolve(modeId: string?, mods: { Mod }?): Rules
	local id = if modeId and Data.Modes[modeId] then modeId else Data.DEFAULT_MODE
	local mode = Data.Modes[id]
	local rules: Rules = {
		mode = mode,
		modeId = id,
		waves = mode.waves,
		maxLevel = mode.maxLevel,
		towers = copy(Data.Towers),
		units = copy(Data.Units),
		resist = copy(Data.RESIST),
		econ = copy(Data.Econ),
		board = copy(Data.Board),
		flags = {},
		mods = {},
	}
	for name in Mods.FLAGS :: { [string]: any } do
		rules.flags[name] = 0
	end
	local list: { Mod } = {}
	for _, mod in (mods or {}) :: { Mod } do
		if Mods.valid(mod) then
			table.insert(list, mod)
		end
	end
	rules.mods = list
	for pass = 1, 3 do
		for _, mod in list do
			if OPS[mod.op] ~= pass then
				continue
			end
			if mod.target == "tower" or mod.target == "unit" then
				local rows: any = if mod.target == "tower" then rules.towers else rules.units
				if mod.kind == "*" then
					for _, row in rows do
						applyTo(row, mod)
					end
				else
					applyTo(rows[mod.kind :: string], mod)
				end
			elseif mod.target == "resist" then
				local unit, tower = string.match(mod.kind :: string, "^(%w+)/(%w+)$")
				local row = rules.resist[unit :: string]
				row[tower :: string] = compute(row[tower :: string], mod)
			elseif mod.target == "flag" then
				rules.flags[mod.stat] = compute(rules.flags[mod.stat], mod)
			elseif mod.target == "econ" then
				applyTo(rules.econ, mod)
			else
				applyTo(rules.board, mod)
			end
		end
	end
	-- 규칙이 깨지지 않게 하는 바닥값.
	for _, tower in rules.towers do
		tower.cost = math.max(1, math.floor(tower.cost + 0.5))
		tower.cooldown = math.max(0.1, tower.cooldown)
		tower.range = math.clamp(tower.range, 0, 12)
	end
	rules.towers.wall.cooldown = 0
	for _, unit in rules.units do
		unit.cost = math.max(1, math.floor(unit.cost + 0.5))
		unit.hp = math.max(1, unit.hp)
		unit.speed = math.clamp(unit.speed, 0.2, 6)
		unit.bounty = math.max(0, math.floor(unit.bounty + 0.5))
		unit.leak = math.max(1, math.floor(unit.leak + 0.5))
	end
	rules.econ.sellRate = math.clamp(rules.econ.sellRate, 0, 1)
	rules.econ.startGold = math.max(0, math.floor(rules.econ.startGold + 0.5))
	rules.board.castleHp = math.max(1, math.floor(rules.board.castleHp + 0.5))
	rules.board.maxAlive = math.clamp(math.floor(rules.board.maxAlive), 1, Data.Board.maxAlive) -- 화면 한도를 넘지 못한다
	rules.board.maxWalls = math.clamp(math.floor(rules.board.maxWalls), 0, Data.Board.maxWalls)
	rules.board.maxTowers = math.clamp(math.floor(rules.board.maxTowers), 0, Data.Board.maxTowers)
	return rules
end

-- 습격마다의 예산(한 사람, 자비 배수 전).
function Mods.baseBudget(rules: Rules, wave: number): number
	local mode = rules.mode
	if wave <= mode.knee then
		return mode.base + mode.step * wave
	end
	return mode.base + mode.step * mode.knee + mode.late * (wave - mode.knee)
end

-- 이 습격에서 마왕이 살 수 있는 가장 비싼 유닛. 처음부터 센 유닛이 나오지 않게 한다.
function Mods.maxUnitCost(rules: Rules, wave: number): number
	return rules.mode.unitBase + rules.mode.unitStep * wave
end

-- 적이 다 나올 때까지의 시간(초).
function Mods.window(rules: Rules, wave: number): number
	return rules.mode.window + rules.mode.windowStep * wave
end

-- 습격마다 적이 단단해지는 배수.
function Mods.hpScale(rules: Rules, wave: number): number
	local curve = rules.mode.hp
	local n = #curve
	if wave <= n then
		return curve[math.max(1, wave)]
	end
	return curve[n] + rules.mode.hpStep * (wave - n)
end

function Mods.clearGold(rules: Rules, wave: number): number
	return rules.econ.clearBase + rules.econ.clearStep * wave
end

function Mods.upgradeCost(rules: Rules, kind: string, level: number): number
	local mul = Data.LEVEL_COST[level]
	if not mul or kind == "wall" or level >= rules.maxLevel then
		return 0
	end
	return math.floor(rules.towers[kind].cost * mul + 0.5)
end

function Mods.range(rules: Rules, kind: string, level: number): number
	return rules.towers[kind].range * (1 + Data.LEVEL_RANGE * (level - 1))
end

function Mods.damage(rules: Rules, kind: string, level: number): number
	return rules.towers[kind].dmg * Data.LEVEL_DMG[level]
end

function Mods.slowFactor(rules: Rules, kind: string, level: number): number
	local def = rules.towers[kind]
	local a = def.slow or 1
	local b = def.slowMax or a
	return a + (b - a) * (level - 1) / math.max(1, rules.maxLevel - 1)
end

-- 이 탑이 그 유닛의 상성 탑인가(받아침의 기준).
function Mods.counters(rules: Rules, tower: string, unit: string): boolean
	local row = rules.resist[unit]
	return row ~= nil and (row[tower] or 0) >= Data.COUNTER_AT
end

-- 그 유닛의 상성 탑들(잘 듣는 순서).
function Mods.answers(rules: Rules, unit: string): { string }
	local list = {}
	for _, tower in Data.ATTACKERS do
		if Mods.counters(rules, tower, unit) then
			table.insert(list, tower)
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = rules.resist[unit][a], rules.resist[unit][b]
		if ra ~= rb then
			return ra > rb
		end
		return rules.towers[a].cost < rules.towers[b].cost
	end)
	return list
end

return Mods
