-- 시험용 로봇. 규칙(Match)에 요청만 넣는다. 사람이 누를 수 있는 것만 누른다.
--   느긋(relaxed): 추천(금빛으로 뛰는 칸과 단추)만, 2초에 한 번 누른다. 카드는 가장 왼쪽.
--   보통(normal):  선언에 맞는 탑을 짓고 올린다. 카드는 지은 탑의 것을 먼저. 할 일이 없으면 "덤벼".
--   계산(calc):    보통처럼 하되 더 빠르고, 카드를 값(희귀도와 그 탑을 지은 수)으로 고른다.
--   선언 무시(ignore): 보통과 같은 손놀림. 다만 무엇을 지을지를 선언과 상관없이 정해진 순서로 고른다.
--   가만(idle):    아무것도 누르지 않는다.

local Bots = {}

local RARITY = { common = 1, rare = 2, epic = 3 }

-- 선언을 안 보는 로봇이 탑을 고르는 순서(씨앗마다 시작이 다르다).
local ROTATION = { "arrow", "cannon", "magic", "sniper" }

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

-- 선언과 상관없이: 차례인 종류를 짓고, 못 지으면 아무 탑이나 올린다.
local function tryIgnore(P, m, slot, self)
	local seat = m.seats[slot]
	local board = m.board
	local rules = m.rules
	if seat.free then
		return tryAdvice(P, m, slot) -- 공짜 탑은 똑같이 받는다
	end
	local gold = board.gold[slot] or 0
	local kind = ROTATION[(self.turn + self.seed) % #ROTATION + 1]
	if gold >= rules.towers[kind].cost then
		local cell = P.Advisor.bestSpot(board, slot, kind)
		if cell and P.Match.command(m, slot, "place", kind, cell) then
			self.turn += 1
			return true
		end
	end
	-- 차례인 탑을 살 골드가 모자라면, 지금 올릴 수 있는 탑을 올린다(선언은 보지 않는다).
	for offset = 0, #ROTATION - 1 do
		local other = ROTATION[(self.turn + self.seed + offset) % #ROTATION + 1]
		local best, bestLevel = nil, rules.maxLevel
		for _, tower in board.towers do
			if tower.kind == other and tower.level < bestLevel then
				best, bestLevel = tower.cell, tower.level
			end
		end
		if best and gold >= P.Mods.upgradeCost(rules, other, bestLevel) and gold < rules.towers[kind].cost then
			return (P.Match.command(m, slot, "upgrade", best))
		end
	end
	return false
end

-- 길 옆에 벽을 하나 놓아 길을 늘린다(가장 많이 늘어나는 칸). 계산 로봇만 쓴다.
local function tryWall(P, m, slot, cap)
	local board = m.board
	local g = board.g
	if (board.gold[slot] or 0) < m.rules.towers.wall.cost or board.walls - board.startWalls >= (cap or 16) then
		return false
	end
	local best, bestLen = nil, board.pathLen + 1
	for _, cell in P.Grid.path(g, board.field, g.gate[1], 0) do
		if board.grid[cell] or g.reserved[cell] then
			continue
		end
		local blocked = table.clone(board.grid)
		blocked[cell] = true
		local len = P.Grid.pathLength(g, P.Grid.field(g, blocked))
		if len < P.Grid.FAR and len > bestLen and P.Board.canPlace(board, slot, "wall", cell) then
			best, bestLen = cell, len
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
	calc = { every = 0.3, first = 3, card = "value", cardAfter = 2, followReady = true },
	ignore = { every = 0.6, first = 4, card = "useful", cardAfter = 3, ready = true, ignore = true },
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

Bots.NAMES = { relaxed = "느긋", normal = "보통", calc = "계산", ignore = "선언 무시", idle = "가만" }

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
	if m.phase == "card" then
		if seat.offers then
			self.cardAt = self.cardAt or now + style.cardAfter
			if now >= self.cardAt then
				self.cardAt = nil
				self.inputs += 1
				P.Match.command(m, slot, "card", chooseCard(P, m, slot, style.card))
			end
		end
		return
	end
	self.cardAt = nil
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
	if style.ignore then
		did = tryIgnore(P, m, slot, self)
	else
		did = tryAdvice(P, m, slot, style.followReady)
		if not did and style.walls and m.phase == "prep" and (m.taken.spikes or m.taken.mazelord) then
			did = tryWall(P, m, slot, style.wallCap)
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
