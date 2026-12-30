--!strict
-- 마왕: 판을 읽고 → 예산 안에서 편성하고 → 선언하고 → 선언한 그대로 보낸다.
-- 웹 게임의 game/td/director.js 를 옮기고 넓혔다(벽과 길 읽기, 사람 수, 사람별 회귀 기억, 준비 중 다시 읽기).
-- 엔진을 부르지 않는다. compose 는 받은 값만으로 정해진다(같은 판·같은 씨앗이면 같은 선언). 그래서 준비 동안
-- 판이 바뀔 때마다 다시 불러 "지금 굳으면 이렇게 온다"를 보여 줄 수 있고, 준비가 끝날 때의 것이 그대로 실행된다.
--
-- 지키는 약속(시험 tests/suites/director.luau 가 모든 습격에서 확인한다)
--   (가) 보낸 유닛의 값의 합 ≤ 예산. 우두머리의 몸값도 예산에서 나간다.
--   (나) 선언한 유닛(declared)의 값이 예산의 절반 이상.
--   (다) 선언문에 들어간 수와 이름은 facts 에 적히고, 그 값은 판의 실제 값과 같다.

local Shared = script.Parent
local Korean = require(Shared:WaitForChild("Korean"))
local SimFolder = Shared:WaitForChild("Sim")
local Board = require(SimFolder:WaitForChild("Board"))
local Data = require(SimFolder:WaitForChild("Data"))
local Mods = require(SimFolder:WaitForChild("Mods"))
local Rng = require(SimFolder:WaitForChild("Rng"))

local Lines = require(script:WaitForChild("Lines"))

local Director = {}

Director.Lines = Lines

export type Read = {
	invest: { [string]: number },
	counts: { [string]: number },
	focus: { [string]: number },
	total: number, -- 공격하는 탑에 들인 골드
	top: string?, -- 가장 투자가 많은 탑 종류
	walls: number,
	pathLen: number,
	maze: boolean, -- 사람이 벽을 더 지어 길을 눈에 띄게 늘렸는가
	longMaze: boolean,
	players: number,
}

export type Fact = { what: string, value: number?, text: string, tower: string?, unit: string?, n: number?, total: number? }

export type Plan = {
	wave: number,
	budget: number, -- 이 습격의 한도
	spent: number,
	units: { string }, -- 나오는 순서
	gap: number,
	declared: { string }, -- 선언한 유닛 종류
	primary: string,
	second: string?, -- 나머지 예산에서 가장 많이 산 유닛(미리 보기용)
	text: string,
	facts: { Fact },
	top: string?,
	focus: number?, -- 표적이 찍히는 칸
	mood: string, -- "calm" | "smirk" | "angry"
	boss: string?, -- 우두머리 종류
	bossScale: number,
	bossCost: number,
	pattern: string, -- "normal" | "spread" | "rush"
	doubled: boolean,
	picks: { [string]: number }, -- 이번에 고른 대사 번호(굳을 때 기억한다)
	vanguard: number, -- units 의 앞에서 이만큼은 선발대로 준비 중에 먼저 걸어 나왔다(굳을 때 정해진다)
}

export type Memory = { name: string, runs: number, wins: number, openers: { string }, mains: { string } }

export type DState = {
	lastPrimary: string?,
	repeats: number,
	hist: { [string]: number },
}

export type Extra = {
	mercyRun: number?, -- 봐주기 표의 몇째 칸인가(자리에서 가장 적게 해 본 사람의 판 수 + 1). 없으면 봐주지 않는다
	opening: Memory?, -- 첫 습격에서 짚을 사람
	seed: { name: string, tower: string }?, -- 둘째 습격에 심는 "네 첫 수는 …"
	lastLeaks: { [string]: number }?, -- 지난 습격에서 뚫은 수
	lastDeclared: { string }?,
	runLeaks: { [string]: number }?, -- 이번 판에서 뚫은 수
	sent: { string }?, -- 이 습격의 선발대로 이미 걸어 나온 유닛. 편성에 반드시 들어 있어야 한다(예산 안에서 미리 쓴 것이다)
}

function Director.newRun(): DState
	return { lastPrimary = nil, repeats = 0, hist = {} }
end

function Director.read(board: Board.State): Read
	local invest, counts, focus = Board.census(board)
	local total = 0
	local top: string? = nil
	local best = 0
	for _, kind in Data.ATTACKERS do
		total += invest[kind]
		if invest[kind] > best then
			best = invest[kind]
			top = kind
		end
	end
	local pathLen = board.pathLen
	local built = counts.wall - board.startWalls
	return {
		invest = invest,
		counts = counts,
		focus = focus,
		total = total,
		top = top,
		walls = counts.wall,
		pathLen = pathLen,
		maze = built >= 4 and pathLen >= board.startPath * 1.3,
		longMaze = built >= 4 and pathLen >= board.startPath * 1.8,
		players = math.max(1, board.players),
	}
end

-- 이 습격의 예산 한도. 사람 수와 첫 습격의 자비, 첫 판의 자비가 모두 들어간 값이다.
function Director.budget(rules: Mods.Rules, wave: number, players: number, mercyRun: number?): number
	local pm = Data.PLAYER_MUL[math.clamp(players, 1, Data.MAX_PLAYERS)]
	local mercy = (rules.mode.mercy[wave] or 1) * (if mercyRun then rules.mode.firstRun[mercyRun] or 1 else 1)
	return math.floor(Mods.baseBudget(rules, wave) * pm * mercy + 0.5)
end

local function costOf(rules: Mods.Rules, units: { string }, bossCost: number): number
	local sum = 0
	for _, kind in units do
		local def = rules.units[kind]
		sum += if def.boss then bossCost else def.cost
	end
	return sum
end
Director.costOf = costOf

-- pool 의 유닛을 무작위로 골라 amount 까지 채운다.
local function fill(rules: Mods.Rules, rng: Rng.Rng, out: { string }, pool: { string }, amount: number)
	if #pool == 0 then
		return
	end
	local cheapest = math.huge
	for _, kind in pool do
		cheapest = math.min(cheapest, rules.units[kind].cost)
	end
	local left = amount
	local guard = 0
	while left >= cheapest and guard < 2000 do
		guard += 1
		local kind = Rng.pick(rng, pool)
		local cost = rules.units[kind].cost
		if cost <= left then
			table.insert(out, kind)
			left -= cost
		end
	end
end

-- 한 종류만 amount 이상이 될 때까지(한도 limit 안에서) 넣는다.
local function fillAtLeast(rules: Mods.Rules, out: { string }, kind: string, amount: number, limit: number): number
	local cost = rules.units[kind].cost
	local spent = 0
	while spent < amount and spent + cost <= limit do
		table.insert(out, kind)
		spent += cost
	end
	return spent
end

local function dominant(hist: { string }): (string?, number, number)
	local counts: { [string]: number } = {}
	local top: string? = nil
	local best = 0
	for _, kind in hist do
		if Data.Towers[kind] then
			counts[kind] = (counts[kind] or 0) + 1
			if counts[kind] > best then
				best = counts[kind]
				top = kind
			end
		end
	end
	return top, best, #hist
end
Director.dominant = dominant

local function fact(what: string, value: number?, text: string, more: { [string]: any }?): Fact
	local f: any = { what = what, value = value, text = text }
	for key, item in (more or {}) :: { [string]: any } do
		f[key] = item
	end
	return f
end

local function mixPool(rules: Mods.Rules, read: Read, maxCost: number, except: string?): { string }
	local pool = {}
	for _, kind in Data.UNIT_ORDER do
		local def = rules.units[kind]
		if def.boss or kind == except or def.cost > maxCost then
			continue
		end
		if kind == "breaker" and read.walls == 0 then
			continue -- 부술 벽이 없다
		end
		table.insert(pool, kind)
	end
	return pool
end

function Director.compose(d: DState, rules: Mods.Rules, wave: number, read: Read, seed: number, extra: Extra?): Plan
	local x: Extra = extra or {}
	local rng = Rng.new(seed * 131 + wave * 7919)
	local budget = Director.budget(rules, wave, read.players, x.mercyRun)
	local maxCost = Mods.maxUnitCost(rules, wave)
	local pm = Data.PLAYER_MUL[math.clamp(read.players, 1, Data.MAX_PLAYERS)]
	local parts: { string } = {}
	local facts: { Fact } = {}
	local units: { string } = {}
	local picks: { [string]: number } = {}
	local top = read.top
	local plan: Plan = {
		wave = wave,
		budget = budget,
		spent = 0,
		units = units,
		gap = 0.5,
		declared = {},
		primary = "grunt",
		second = nil,
		text = "",
		facts = facts,
		top = top,
		focus = if top then read.focus[top] else nil,
		mood = "smirk",
		boss = nil,
		bossScale = 1,
		bossCost = 0,
		pattern = "normal",
		doubled = false,
		picks = picks,
		vanguard = 0,
	}

	-- 같은 상황의 대사 묶음에서 바로 앞(지난 습격)과 다른 것을 뽑는다.
	local function line(key: string, pool: { string }): string
		local index = Rng.int(rng, #pool)
		if #pool > 1 and index == d.hist[key] then
			index = index % #pool + 1
		end
		picks[key] = index
		return pool[index]
	end

	-- 지난 습격의 주력이 하나도 못 뚫었으면 화가 나 있다.
	if x.lastDeclared and #x.lastDeclared > 0 then
		local leaked = 0
		for _, kind in x.lastDeclared do
			leaked += (x.lastLeaks or {})[kind] or 0
		end
		if leaked == 0 then
			plan.mood = "angry"
		end
	end

	-- 첫 습격: 사람을 짚고, 여럿이면 머릿수를 말한다.
	local opened = false
	if wave == 1 then
		local memory = x.opening
		if memory then
			table.insert(facts, fact("name", nil, memory.name))
			if memory.runs <= 0 then
				table.insert(parts, memory.name .. ". " .. line("first", Lines.FIRST_MEET))
			else
				local runs = tostring(memory.runs + 1)
				table.insert(parts, Lines.fill(line("return", Lines.RETURN), { name = memory.name, runs = runs }))
				table.insert(facts, fact("runs", memory.runs + 1, runs))
				local habit, n, total = dominant(memory.openers)
				local pool, what = Lines.OPENER, "opener"
				if not habit or n < 2 then
					habit, n, total = dominant(memory.mains)
					pool, what = Lines.FAVORITE, "main"
				end
				if habit and n >= 2 then
					local name = rules.towers[habit].name
					table.insert(parts, Lines.fill(line(what, pool), { total = tostring(total), n = tostring(n), tower = Korean.by(name) }))
					table.insert(facts, fact(what, n, tostring(n), { tower = habit, n = n, total = total }))
					table.insert(facts, fact(what .. "Total", total, tostring(total), { tower = habit }))
					table.insert(facts, fact("towerName", nil, name, { tower = habit }))
					opened = true
				else
					table.insert(parts, line("nohabit", Lines.NO_HABIT))
				end
			end
		end
		if read.players > 1 then
			local word = Korean.number(read.players)
			table.insert(parts, Lines.fill(line("party", Lines.PARTY), { n = word }))
			table.insert(facts, fact("players", read.players, word))
		end
	elseif wave == 2 and x.seed and Data.Towers[x.seed.tower] then
		local towerName = rules.towers[x.seed.tower].name
		table.insert(
			parts,
			Lines.fill(line("seed", Lines.SEED), { name = x.seed.name, tower = Korean.with(towerName, "이었다", "였다") })
		)
		table.insert(facts, fact("name", nil, x.seed.name))
		table.insert(facts, fact("firstTower", nil, towerName, { tower = x.seed.tower }))
	end

	-- 나오는 시간: 대포가 많으면 흩어서, 한 발씩 쏘는 탑이 많으면 몰아서.
	local window = Mods.window(rules, wave)
	local spacing: string? = nil
	if wave >= 3 and read.total > 0 then
		local cannon = read.invest.cannon / read.total
		local single = (read.invest.arrow + read.invest.sniper) / read.total
		if cannon >= 0.4 then
			window *= 1.25
			plan.pattern = "spread"
			spacing = line("spread", Lines.SPREAD)
		elseif single >= 0.6 then
			window *= 0.75
			plan.pattern = "rush"
			spacing = line("rush", Lines.RUSH)
		end
	end

	if wave >= rules.waves then
		-- 마지막 습격: 우두머리가 온다. 몸값도 예산에서 나간다. 호위는 이번 판에서 가장 잘 뚫은 유닛이 앞장선다.
		local bossKind = rules.mode.boss
		local boss = rules.units[bossKind]
		local scale = pm
		local bossCost = math.floor(boss.cost * scale + 0.5)
		if bossCost > budget * 0.6 then
			bossCost = math.floor(budget * 0.6)
			scale = bossCost / boss.cost
		end
		plan.boss = bossKind
		plan.bossScale = scale
		plan.bossCost = bossCost
		local escort: string? = nil
		local most = 0
		for _, kind in Data.UNIT_ORDER do
			local n = (x.runLeaks or {})[kind] or 0
			local def = rules.units[kind]
			if n > most and not def.boss and def.cost <= maxCost then
				most = n
				escort = kind
			end
		end
		local leaked = escort ~= nil
		if not escort then
			escort = if top then Data.COUNTER[top][1] else "grunt"
			if rules.units[escort :: any].cost > maxCost then
				escort = "grunt"
			end
		end
		local escortKind = escort :: string
		local rest = budget - bossCost
		fillAtLeast(rules, units, escortKind, rest * 0.6, rest)
		fill(rules, rng, units, mixPool(rules, read, maxCost, escortKind), rest - costOf(rules, units, bossCost))
		if plan.pattern ~= "rush" then
			Rng.shuffle(rng, units)
		end
		-- 우두머리는 앞쪽 호위 몇 뒤에 나온다(싸움이 늘어지지 않게 일찍 나온다).
		table.insert(units, math.max(1, #units // 4), bossKind)
		plan.declared = { bossKind, escortKind }
		plan.primary = escortKind
		local escortName = rules.units[escortKind].name
		table.insert(parts, line("boss", Lines.BOSS[bossKind] or Lines.BOSS.king))
		table.insert(
			parts,
			Lines.fill(
				line("escort", if leaked then Lines.BOSS_ESCORT_LEAKED else Lines.BOSS_ESCORT),
				{ escort = Korean.subject(escortName) }
			)
		)
		table.insert(facts, fact("unit", nil, boss.name, { unit = bossKind }))
		table.insert(facts, fact("unit", nil, escortName, { unit = escortKind }))
		if spacing then
			table.insert(parts, spacing)
		end
		plan.mood = "angry"
	elseif not top then
		-- 공격하는 탑이 하나도 없다.
		plan.primary = "grunt"
		plan.declared = { "grunt" }
		plan.mood = "calm"
		local half = fillAtLeast(rules, units, "grunt", budget * 0.6, budget)
		fill(rules, rng, units, mixPool(rules, read, maxCost, "grunt"), budget - half)
		table.insert(parts, line("empty", Lines.EMPTY))
		table.insert(facts, fact("unit", nil, rules.units.grunt.name, { unit = "grunt" }))
		table.insert(facts, fact("count", 0, "", { tower = "*" }))
	else
		-- 후보: 상성표의 첫째·둘째. 사람이 미로를 지었으면 파괴병이 낀다.
		local counter = Data.COUNTER[top]
		local candidates: { string }
		if read.longMaze then
			candidates = { "breaker", counter[1], counter[2] }
		elseif read.maze then
			candidates = { counter[1], "breaker", counter[2] }
		else
			candidates = { counter[1], counter[2] }
		end
		local affordable: { string } = {}
		for _, kind in candidates do
			if rules.units[kind].cost <= maxCost then
				table.insert(affordable, kind)
			end
		end
		local primary: string
		local scout = false
		local doubled = false
		local switched = false
		if #affordable == 0 then
			primary = "grunt"
			scout = true
		else
			primary = affordable[1]
			if primary == d.lastPrimary then
				-- 같은 수는 두 번 쓰지 않는다. 다만 지난번에 그 유닛이 뚫었으면 한 번은 더 간다.
				local leakedLast = ((x.lastLeaks or {})[primary] or 0) > 0
				if leakedLast and d.repeats < 1 then
					doubled = true
				elseif #affordable > 1 then
					primary = affordable[2]
					switched = true
				end
			end
		end
		plan.primary = primary
		plan.declared = { primary }
		plan.doubled = doubled
		local share = if wave <= 2 then 0.55 else 0.65
		local spent = fillAtLeast(rules, units, primary, budget * share, budget)
		fill(rules, rng, units, mixPool(rules, read, maxCost, primary), budget - spent)
		-- 몰아칠 때는 주력이 앞에, 아니면 섞는다.
		if plan.pattern ~= "rush" then
			Rng.shuffle(rng, units)
		end

		local unitName = rules.units[primary].name
		if plan.mood == "angry" and not doubled and wave > 1 then
			table.insert(parts, line("angry", Lines.ANGRY))
		end
		if scout then
			table.insert(parts, line("scout", Lines.SCOUT))
		else
			if primary == "breaker" then
				local walls = Korean.number(read.walls)
				local len = tostring(read.pathLen)
				table.insert(parts, Lines.fill(line("maze", Lines.MAZE), { walls = walls, len = len }))
				table.insert(facts, fact("walls", read.walls, walls))
				table.insert(facts, fact("path", read.pathLen, len))
				plan.focus = nil
			elseif not opened then
				-- 회귀 대사를 한 첫 습격에서는 말이 길어지지 않게 읽기 문장을 줄인다.
				local count = read.counts[top]
				local word = Korean.number(count)
				local towerName = rules.towers[top].name
				table.insert(
					parts,
					Lines.fill(line("read_" .. top, Lines.READ[top]), {
						tower = towerName,
						n = word,
						be = if Korean.with(word, "1", "0") == word .. "1" then "이라" else "라",
					})
				)
				table.insert(facts, fact("count", count, word, { tower = top }))
				table.insert(facts, fact("towerName", nil, towerName, { tower = top }))
			end
			if doubled then
				table.insert(parts, Lines.fill(line("double", Lines.DOUBLE), { unit = Korean.subject(unitName) }))
			else
				if switched then
					table.insert(parts, line("switch", Lines.SWITCH))
				end
				table.insert(parts, line("send_" .. primary, Lines.SEND[primary]))
			end
		end
		table.insert(facts, fact("unit", nil, unitName, { unit = primary }))
		if spacing then
			table.insert(parts, spacing)
		end
	end

	-- 이미 걸어 나온 선발대는 편성 안에 있어야 한다. 준비 중에 판이 바뀌어 주력이 달라졌으면,
	-- 선언하지 않은 유닛을 값이 같거나 넘치게 빼고 그 자리에 넣는다(예산을 넘지 않는다).
	if x.sent and #x.sent > 0 then
		local need: { [string]: number } = {}
		for _, kind in x.sent do
			need[kind] = (need[kind] or 0) + 1
		end
		for _, kind in units do
			if need[kind] and need[kind] > 0 then
				need[kind] -= 1
			end
		end
		for _, kind in Data.UNIT_ORDER do
			for _ = 1, need[kind] or 0 do
				local owed = rules.units[kind].cost
				local index = #units
				while owed > 0 and index >= 1 do
					local other = units[index]
					local keep = other == plan.boss or table.find(plan.declared, other) ~= nil or table.find(x.sent, other) ~= nil
					if not keep then
						owed -= rules.units[other].cost
						table.remove(units, index)
					end
					index -= 1
				end
				index = #units
				while owed > 0 and index >= 1 do -- 그래도 모자라면 선언한 유닛에서 뺀다(우두머리는 빼지 않는다)
					if units[index] ~= plan.boss and table.find(x.sent, units[index]) == nil then
						owed -= rules.units[units[index]].cost
						table.remove(units, index)
					end
					index -= 1
				end
				table.insert(units, 1, kind)
			end
		end
	end

	-- 미리 보기용: 선언한 것 말고 가장 많이 산 유닛.
	local counts: { [string]: number } = {}
	local most = 0
	for _, kind in units do
		if not table.find(plan.declared, kind) then
			counts[kind] = (counts[kind] or 0) + 1
			if counts[kind] > most then
				most = counts[kind]
				plan.second = kind
			end
		end
	end
	-- 간격: 정해진 시간 안에 모두 나오게 한다(사람이 많아 마릿수가 늘어도 싸움의 길이는 비슷하다).
	plan.gap = math.clamp(window / math.max(1, #units), 0.12, 1.5)
	plan.spent = costOf(rules, units, plan.bossCost)
	plan.text = table.concat(parts, " ")
	return plan
end

-- 선언이 굳었다: 다음 습격의 "같은 수는 두 번 안 쓴다"와 대사 고르기에 쓸 것을 기억한다.
function Director.commit(d: DState, plan: Plan)
	d.repeats = if plan.doubled then d.repeats + 1 else 0
	d.lastPrimary = plan.primary
	for key, index in plan.picks do
		d.hist[key] = index
	end
end

return Director
