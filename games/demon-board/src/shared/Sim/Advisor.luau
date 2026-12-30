--!strict
-- 추천: "지금 무엇을 어디에 놓으면 좋은가"를 하나 알려 준다. 화면은 이 칸을 금빛으로 띄우고,
-- 시험의 느긋한 로봇은 이것만 누른다. 엔진을 부르지 않는다.

local Board = require(script.Parent:WaitForChild("Board"))
local Data = require(script.Parent:WaitForChild("Data"))
local Grid = require(script.Parent:WaitForChild("Grid"))
local Match = require(script.Parent:WaitForChild("Match"))
local Mods = require(script.Parent:WaitForChild("Mods"))

local Advisor = {}

Advisor.SETTLE = 0.75 -- 가장 좋은 것의 이 비율은 되어야 대신 산다
Advisor.RICH = 150

-- action: "place" | "upgrade" | "ready"
export type Advice = { action: string, kind: string, cell: number, free: boolean, counter: boolean }

local ranked: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any

-- 길을 가장 많이 덮는 빈 칸(그 탑의 사거리로)과 덮는 칸 수. 없으면 nil.
function Advisor.bestSpot(board: Board.State, slot: number, kind: string, free: boolean?): (number?, number)
	-- 칸의 순서는 판의 모양이 바뀔 때만 다시 센다. 지을 수 있는지는 그때그때 본다(적이 서 있을 수 있다).
	local perBoard = ranked[board]
	if not perBoard or perBoard.version ~= board.gridVersion or perBoard.rules ~= board.rules then
		perBoard = { version = board.gridVersion, rules = board.rules, kinds = {}, found = {} }
		ranked[board] = perBoard
	end
	local list = perBoard.kinds[kind]
	if not list then
		list = {}
		perBoard.kinds[kind] = list
		local g = board.g
		local onPath: { [number]: boolean } = {}
		local path: { number } = {}
		for _, gate in g.gate do
			for _, cell in Grid.path(g, board.field, gate, 0) do
				if not onPath[cell] then
					onPath[cell] = true
					table.insert(path, cell)
				end
			end
		end
		local range = Mods.range(board.rules, kind, 1)
		for cell = 1, g.cells do
			if board.grid[cell] or onPath[cell] or g.reserved[cell] then
				continue
			end
			local x, y = Grid.center(g, cell)
			local score = 0
			for _, p in path do
				local px, py = Grid.center(g, p)
				local dx, dy = px - x, py - y
				if dx * dx + dy * dy <= range * range then
					score += 1
				end
			end
			if score > 0 then
				table.insert(list, { cell, score })
			end
		end
		table.sort(list, function(a, b)
			if a[2] ~= b[2] then
				return a[2] > b[2]
			end
			return a[1] < b[1]
		end)
	end
	-- 적이 없을 때의 답은 판의 모양만으로 정해지므로 적어 둔다(값을 안 받는 물음일 때만).
	local quiet = free == true and #board.enemies == 0
	if quiet and perBoard.found[kind] then
		local found = perBoard.found[kind]
		return found[1], found[2]
	end
	for _, item in list do
		if Board.canPlace(board, slot, kind, item[1], free) then
			if quiet then
				perBoard.found[kind] = item
			end
			return item[1], item[2]
		end
	end
	return nil, 0
end

-- 이번에 오는 것들에게 그 탑이 골드 1 만큼 얼마나 듣는가(클수록 좋다). 선언된 편성을 그대로 읽는다.
function Advisor.worth(m: Match.State, kind: string, against: any?): number
	local rules = m.rules
	local plan = against or m.plan
	local def = rules.towers[kind]
	local dmg = Mods.damage(rules, kind, 1)
	local scale = Mods.hpScale(rules, math.max(1, m.wave))
	local area = 1
	if def.splash then
		area = 1 + def.splash * 0.6 -- 한 발에 여럿이 맞는다
	elseif def.slow then
		area = 1.25 -- 느려진 적은 다른 탑에도 더 맞는다
	end
	local sum, weight = 0, 0
	local function add(unit: string, n: number)
		local u = rules.units[unit]
		local hp = u.hp * scale
		local hit = if def.splash then dmg * rules.resist[unit][kind] else math.min(dmg * rules.resist[unit][kind], hp)
		sum += hit * u.cost * n
		weight += u.cost * n
	end
	if plan then
		for _, unit in plan.units do
			add(unit, 1)
		end
	else
		add("grunt", 1)
	end
	return sum / math.max(1, weight) / def.cooldown / def.cost * area
end

-- 가장 낮은 단계의 그 종류 탑.
local function upgradable(board: Board.State, kind: string): number?
	local best: number? = nil
	local bestLevel = board.rules.maxLevel
	for _, tower in board.towers do
		if tower.kind == kind and tower.level < bestLevel then
			best, bestLevel = tower.cell, tower.level
		end
	end
	return best
end

-- 선언된 주력(우두머리가 오면 우두머리)에 맞서는 탑 종류들.
function Advisor.answers(m: Match.State): { string }
	local plan = m.plan
	if not plan then
		return {}
	end
	return Mods.answers(m.rules, plan.boss or plan.primary)
end

function Advisor.suggest(m: Match.State, slot: number): Advice?
	local seat = m.seats[slot]
	if not seat or m.phase == "result" or m.phase == "over" or m.phase == "card" then
		return nil
	end
	local board = m.board
	local rules = m.rules
	local gold = board.gold[slot] or 0
	-- 공짜 탑이 있으면 그것부터. 정해 둔 자리가 비어 있으면 거기에.
	if seat.free then
		for _, at in rules.mode.freeSpots do
			local cell = Grid.index(board.g, at[1], at[2])
			if Board.canPlace(board, slot, seat.free, cell, true) then
				return { action = "place", kind = seat.free, cell = cell, free = true, counter = false }
			end
		end
		local cell = Advisor.bestSpot(board, slot, seat.free, true)
		if cell then
			return { action = "place", kind = seat.free, cell = cell, free = true, counter = false }
		end
	end
	-- 처음 하는 판의 정찰대 동안에는 공짜 대포 말고는 권하지 않는다(첫 선언이 "화살 → 철갑"으로 읽히게 둔다).
	if m.wave == 0 and Match.firstRun(m) then
		return nil
	end
	-- 지을 것과 올릴 것 가운데, 이번에 오는 것들에게 골드 값을 가장 잘하는 하나.
	local answers = Advisor.answers(m)
	-- 내다보기: 선언이 아직 살아 있을 때는 "이것을 사면 선언이 무엇으로 바뀌는가"까지 보고 값을 매긴다.
	-- (가장 많이 투자한 탑이 바뀌면 마왕이 다른 것을 보낸다. 권한 탑이 그 바뀐 선언에 무력해지면 안 된다.)
	local live = m.plan ~= nil and not m.frozen and (m.phase == "declare" or m.phase == "prep")
	local read = if live then Match.read(m) else nil
	local after: { [string]: any } = {}
	local function planAfter(kind: string, cost: number): any
		if not read then
			return m.plan
		end
		local invest = table.clone(read.invest)
		invest[kind] += cost
		local newTop, most = read.top, 0
		for _, name in Data.ATTACKERS do
			if invest[name] > most then
				most = invest[name]
				newTop = name
			end
		end
		if newTop == read.top or not newTop then
			return m.plan
		end
		if not after[newTop] then
			local changed = table.clone(read)
			changed.invest = invest
			changed.top = newTop
			changed.total += cost
			after[newTop] = Match.preview(m, changed)
		end
		return after[newTop]
	end
	-- 첫 판의 첫 선언(철갑병)에는 대포를 먼저 권한다(첫 60초 각본: "철갑엔 대포!").
	local scripted = m.wave == 1 and Match.firstRun(m)
	-- 가장 좋은 것을 살 골드가 모자라면, 그보다 많이 못한 것을 사지 않고 기다린다(싼 탑만 쌓이지 않게).
	local best: Advice? = nil
	local bestValue = 0
	local top = 0
	local function consider(value: number, cost: number, action: string, kind: string, cell: number, counter: boolean)
		top = math.max(top, value)
		if gold >= cost and value > bestValue then
			bestValue = value
			best = { action = action, kind = kind, cell = cell, free = false, counter = counter }
		end
	end
	for _, kind in Data.ATTACKERS do
		local counter = table.find(answers, kind) ~= nil
		local bias = if scripted and kind == "cannon" then 1.3 else 1
		if board.towerCount < Board.towerLimit(board) then
			local cell, cover = Advisor.bestSpot(board, slot, kind, true)
			if cell then
				local worth = Advisor.worth(m, kind, planAfter(kind, rules.towers[kind].cost)) * bias
				consider(
					worth * math.min(1, cover / (2 * rules.towers[kind].range + 1)),
					rules.towers[kind].cost,
					"place",
					kind,
					cell,
					counter
				)
			end
		end
		local cell = upgradable(board, kind)
		if cell then
			local level = board.grid[cell].level
			local cost = Mods.upgradeCost(rules, kind, level)
			local worth = Advisor.worth(m, kind, planAfter(kind, cost)) * bias
			consider(
				worth * (Data.LEVEL_DMG[level + 1] - Data.LEVEL_DMG[level]) * rules.towers[kind].cost / cost,
				cost,
				"upgrade",
				kind,
				cell,
				counter
			)
		end
	end
	if best and bestValue >= top * Advisor.SETTLE then
		return best
	end
	if gold >= Advisor.RICH then
		return best -- 골드가 넘치면 무엇이든 짓는 편이 낫다
	end
	-- 살 것이 없으면 "덤벼!" 단추를 권한다(남은 준비 시간만큼 골드를 받는다).
	if m.phase == "prep" and not seat.ready then
		return { action = "ready", kind = "", cell = 0, free = false, counter = false }
	end
	return nil
end

return Advisor
