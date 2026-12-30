-- 시험용 로봇. 규칙(Match)에 요청만 넣는다. 사람이 누를 수 있는 것만 누른다.
--   느긋(relaxed): 추천(금빛으로 뛰는 칸과 단추)만, 2초에 한 번 누른다. 카드는 가장 왼쪽.
--   보통(normal):  선언에 맞는 탑을 짓고 올린다. 카드는 지은 탑의 것을 먼저. 할 일이 없으면 "덤벼".
--   계산(calc):    보통처럼 하되 더 빠르고, 카드를 값(희귀도와 그 탑을 지은 수)으로 고른다.
--   선언 무시(ignore): 보통과 같은 손놀림. 상성을 보지 않고 네 종류를 값싼 것부터 고르게 짓는다.
--                      새로 지을지 올릴지는 추천과 같은 셈으로 고르고, 골드가 모자라면 기다린다.
--   눈가림(blind):     보통과 똑같이 추천을 따른다. 다만 추천이 선언을 못 본다(읽기만 뺀 같은 솜씨).
--   반대로(contrary): 보통과 같은 손놀림. 선언된 유닛에게 가장 안 듣는 탑만 짓는다.
--   미로(maze):     보통처럼 하되 준비 때마다 벽을 먼저 놓아 길을 늘린다.
--   늦게 짓기(late): 준비 때는 "덤벼"만 누르고 습격 중에 짓는다. 느린 사람(slow): 첫 입력 8초, 1.5초에 한 번.
--   가만(idle):    아무것도 누르지 않는다.

local Bots = {}

local RARITY = { common = 1, rare = 2, epic = 3 }

-- 선언을 안 보는 로봇이 탑을 고르는 순서(값싼 것부터).
local EVEN_ORDER = { "arrow", "magic", "cannon", "sniper" }

local function tryAdvice(P, m, slot, readyToo)
	local advice = P.Advisor.suggest(m, slot)
	if not advice then
		return false
	end
	if advice.action == "place" then
		return (P.Match.command(m, slot, "place", advice.kind, advice.cell))
	elseif advice.action == "ready" then
		if not readyToo then
			return false
		end
		return (P.Match.command(m, slot, "ready"))
	end
	return (P.Match.command(m, slot, "upgrade", advice.cell))
end

-- 눈가림: 보통 로봇과 똑같이 추천을 따르되, 추천이 선언을 못 보게 한다(잡졸만 온다고 여긴다).
-- "읽기"만 뺀 같은 솜씨의 사람이다.
local function tryBlind(P, m, slot)
	local saved = m.plan
	m.plan = nil
	local advice = P.Advisor.suggest(m, slot)
	m.plan = saved
	if not advice then
		return false
	end
	if advice.action == "place" then
		return (P.Match.command(m, slot, "place", advice.kind, advice.cell))
	elseif advice.action == "ready" then
		return (P.Match.command(m, slot, "ready"))
	end
	return (P.Match.command(m, slot, "upgrade", advice.cell))
end

-- 가장 낮은 단계의 탑 가운데 올리는 값이 가장 싼 것.
local function cheapestUpgrade(P, m, only)
	local board, rules = m.board, m.rules
	local best, bestCost = nil, math.huge
	for _, tower in board.towers do
		if tower.level < rules.maxLevel and (only == nil or tower.kind == only) then
			local cost = P.Mods.upgradeCost(rules, tower.kind, tower.level) + tower.level * 1000 -- 낮은 단계부터
			if cost < bestCost then
				best, bestCost = tower.cell, cost
			end
		end
	end
	return best, bestCost % 1000
end

-- 선언 무시: 상성을 보지 않는다. 네 종류에 골드를 고르게 쓴다(가장 적게 들인 종류부터, 같으면 싼 것).
-- 그 종류를 새로 지을지 올릴지는 추천과 같은 셈(자리가 덮는 길, 강화의 값)으로 고른다. 골드가 모자라면 기다린다.
local function tryIgnore(P, m, slot, _self)
	local seat = m.seats[slot]
	local board = m.board
	local rules = m.rules
	if seat.free then
		return tryAdvice(P, m, slot) -- 공짜 탑은 똑같이 받는다
	end
	local gold = board.gold[slot] or 0
	local invest = P.Board.census(board)
	local order = table.clone(EVEN_ORDER)
	table.sort(order, function(a, b)
		if invest[a] ~= invest[b] then
			return invest[a] < invest[b]
		end
		return rules.towers[a].cost < rules.towers[b].cost
	end)
	local only = _self.style.only -- 수치를 맞춰 볼 때: 한 종류만 짓는다(BOT_SET="ignore.only=sniper")
	if only then
		order = { only }
	end
	for index, kind in order do
		local options = {}
		if board.towerCount < P.Board.towerLimit(board) then
			local cell, cover = P.Advisor.bestSpot(board, slot, kind)
			if cell then
				table.insert(options, {
					value = math.min(1, cover / (2 * rules.towers[kind].range + 1)),
					cost = rules.towers[kind].cost,
					run = function()
						return (P.Match.command(m, slot, "place", kind, cell))
					end,
				})
			end
		end
		local upCell, upCost = cheapestUpgrade(P, m, kind)
		if upCell then
			local level = board.grid[upCell].level
			table.insert(options, {
				value = (P.Data.LEVEL_DMG[level + 1] - P.Data.LEVEL_DMG[level]) * rules.towers[kind].cost / upCost,
				cost = upCost,
				run = function()
					return (P.Match.command(m, slot, "upgrade", upCell))
				end,
			})
		end
		table.sort(options, function(a, b)
			return a.value > b.value
		end)
		local first = options[1]
		if first and gold >= first.cost then
			return first.run()
		end
		-- 가장 좋은 것을 살 골드가 모자라면 기다린다. 골드가 넘칠 때만 다음 종류로 넘어간다.
		if first and gold < 150 and index == 1 then
			return false
		end
	end
	return false
end

-- 반대로: 선언된 유닛에게 가장 안 듣는 탑만 짓고 올린다(일부러 틀리게 두는 사람).
local function tryContrary(P, m, slot, _self)
	local seat = m.seats[slot]
	local board = m.board
	local rules = m.rules
	if seat.free then
		return tryAdvice(P, m, slot)
	end
	local gold = board.gold[slot] or 0
	local unit = m.plan and (m.plan.boss or m.plan.primary) or "grunt"
	local kind, worst = nil, math.huge
	for _, name in EVEN_ORDER do
		local value = rules.resist[unit][name]
		if value < worst then
			kind, worst = name, value
		end
	end
	if board.towerCount < P.Board.towerLimit(board) and gold >= rules.towers[kind].cost then
		local cell = P.Advisor.bestSpot(board, slot, kind)
		if cell and P.Match.command(m, slot, "place", kind, cell) then
			return true
		end
	end
	local cell, cost = cheapestUpgrade(P, m, kind)
	if cell and gold >= cost then
		return (P.Match.command(m, slot, "upgrade", cell))
	end
	return false
end

-- 탑들이 길을 얼마나 덮는가: 길의 칸마다, 그 칸을 사거리에 둔 탑의 (피해 ÷ 쏘는 간격)을 더한다.
local function coverage(P, board, path)
	local g = board.g
	local sum = 0
	for _, cell in path do
		local x, y = P.Grid.center(g, cell)
		for _, tower in board.towers do
			local tx, ty = P.Grid.center(g, tower.cell)
			local range = P.Mods.range(board.rules, tower.kind, tower.level)
			if (tx - x) ^ 2 + (ty - y) ^ 2 <= range * range then
				sum += P.Mods.damage(board.rules, tower.kind, tower.level) / board.rules.towers[tower.kind].cooldown
			end
		end
	end
	return sum
end

-- 길 위에 벽을 하나 놓아 길을 늘린다. 탑이 덮는 길이 가장 많이 늘어나는 칸을 고른다(덮는 길이 안 늘면 놓지 않는다).
local function tryWall(P, m, slot, cap)
	local board = m.board
	local g = board.g
	if (board.gold[slot] or 0) < m.rules.towers.wall.cost or board.walls - board.startWalls >= (cap or 16) then
		return false
	end
	local path = P.Grid.path(g, board.field, g.gate[1], 0)
	local best, bestGain = nil, coverage(P, board, path) * 1.02
	for _, cell in path do
		if board.grid[cell] or g.reserved[cell] or not P.Board.canPlace(board, slot, "wall", cell) then
			continue
		end
		local blocked = table.clone(board.grid)
		blocked[cell] = true
		local field = P.Grid.field(g, blocked)
		if P.Grid.pathLength(g, field) >= P.Grid.FAR then
			continue
		end
		local value = coverage(P, board, P.Grid.path(g, field, g.gate[1], 0))
		if value > bestGain then
			best, bestGain = cell, value
		end
	end
	if best then
		return (P.Match.command(m, slot, "place", "wall", best))
	end
	return false
end

local function chooseCard(P, m, slot, style)
	local seat = m.seats[slot]
	local offers = seat.offers
	if style == "left" then
		return 1
	end
	local _, counts = P.Board.census(m.board)
	local best, bestScore = 1, -1
	for index, id in offers do
		local card = P.Cards.get(id)
		local score = 0
		if P.Cards.useful(card, counts) then
			score = 10 + RARITY[card.rarity]
			if style == "value" then
				-- 많이 지은 탑의 카드일수록, 희귀할수록.
				score = 10 + RARITY[card.rarity] * 2 + (if card.about == "wall" then 0 else math.min(4, counts[card.about] or 2))
			end
		end
		if card.gold then
			score = 5
		end
		if score > bestScore then
			best, bestScore = index, score
		end
	end
	return best
end

local STYLES = {
	idle = { every = math.huge, first = math.huge },
	relaxed = { every = 2.0, first = 5, card = "left", cardAfter = 4, followReady = true },
	normal = { every = 0.6, first = 4, card = "useful", cardAfter = 3, followReady = true },
	calc = { every = 0.3, first = 3, card = "value", cardAfter = 2, followReady = true, walls = "always", wallCap = 12 },
	maze = { every = 0.6, first = 4, card = "useful", cardAfter = 3, followReady = true, walls = "always", wallCap = 12 },
	ignore = { every = 0.6, first = 4, card = "useful", cardAfter = 3, ready = true, ignore = true },
	blind = { every = 0.6, first = 4, card = "useful", cardAfter = 3, blind = true },
	late = { every = 0.6, first = 4, card = "useful", cardAfter = 3, followReady = true, raidOnly = true },
	slow = { every = 1.5, first = 8, card = "useful", cardAfter = 5, followReady = true },
	contrary = { every = 0.6, first = 4, card = "useful", cardAfter = 3, ready = true, contrary = true },
}

-- 수치를 맞춰 볼 때: BOT_SET="calc.walls=0,calc.every=0.6"
do
	local ok, process = pcall(require, "@lune/process")
	local set = ok and process.env.BOT_SET
	if set and set ~= "" then
		for _, item in string.split(set, ",") do
			local bot, key, value = string.match(item, "^(%w+)%.(%w+)=(.+)$")
			local parsed: any = tonumber(value)
			if parsed == nil then
				parsed = if value == "true" then true elseif value == "false" then false else value
			end
			STYLES[bot][key] = parsed
		end
	end
end

Bots.NAMES = {
	relaxed = "느긋",
	normal = "보통",
	calc = "계산",
	ignore = "선언 무시",
	contrary = "반대로",
	blind = "눈가림",
	maze = "미로",
	late = "늦게 짓기",
	slow = "느린 사람",
	idle = "가만",
}

function Bots.new(kind, seed)
	local style = assert(STYLES[kind], "없는 로봇: " .. tostring(kind))
	return { kind = kind, style = style, seed = seed or 0, turn = 0, nextAt = style.first, cardAt = nil, idleSince = nil, inputs = 0 }
end

-- 틱마다 부른다. now = 판이 시작한 뒤의 초.
function Bots.act(P, self, m, slot, now)
	local style = self.style
	local seat = m.seats[slot]
	if not seat or style.every == math.huge then
		return
	end
	-- 카드는 단계가 아니다: 습격 끝 무렵에 뜨고 판은 계속 간다. 뜬 뒤 cardAfter 초에 고른다.
	if seat.offers and m.phase ~= "result" then
		self.cardAt = self.cardAt or now + style.cardAfter
		if now >= self.cardAt then
			self.cardAt = nil
			self.inputs += 1
			P.Match.command(m, slot, "card", chooseCard(P, m, slot, style.card))
			return
		end
	else
		self.cardAt = nil
	end
	if m.phase ~= "prep" then
		self.idleSince = nil
	end
	if m.phase == "result" then
		return
	end
	if now < self.nextAt then
		return
	end
	local did
	if style.raidOnly and (m.phase == "prep" or m.phase == "declare") and m.wave >= 1 then
		-- 준비 때는 "덤벼"만 누르고, 굳은 선언을 본 뒤 습격 중에 짓는다.
		did = false
		if m.phase == "prep" and not seat.ready then
			did = (P.Match.command(m, slot, "ready"))
		end
	elseif style.ignore then
		did = tryIgnore(P, m, slot, self)
	elseif style.blind then
		did = tryBlind(P, m, slot)
	elseif style.contrary then
		did = tryContrary(P, m, slot, self)
	else
		-- 미로: 준비 때 벽부터 놓아 길을 늘린다(습격마다 wallsPerRaid 개까지). 벽 카드를 들었을 때만 하는 로봇도 있다.
		did = false
		local wantWalls = style.walls == "always" or (style.walls == "cards" and (m.taken.spikes or m.taken.mazelord))
		if wantWalls and m.phase == "prep" and not m.frozen then
			if self.wallWave ~= m.wave then
				self.wallWave = m.wave
				self.wallsNow = 0
			end
			if self.wallsNow < (style.wallsPerRaid or 3) and tryWall(P, m, slot, style.wallCap) then
				self.wallsNow += 1
				did = true
			end
		end
		if not did then
			did = tryAdvice(P, m, slot, style.followReady)
		end
	end
	if did then
		self.inputs += 1
		self.nextAt = now + style.every
		self.idleSince = nil
		return
	end
	self.nextAt = now + 0.3
	if style.ready and m.phase == "prep" and not seat.ready then
		self.idleSince = self.idleSince or now
		if now - self.idleSince >= 1 then
			self.inputs += 1
			P.Match.command(m, slot, "ready")
		end
	end
end

return Bots
