-- 2D 판의 대표 장면을 JSON 으로 뽑는다(그림 쪽에서 미리 보기 그림을 만들 때 쓴다).
--   lune run tools/dump_board.luau [씨앗=4]      (먼저 rojo build 를 해야 한다. tools/dump_board.sh 가 대신 해 준다)
-- 게임에 들어가는 바로 그 규칙 코드로 로봇이 한 판을 두고, 정해 둔 순간의 판을 적는다.
-- 형식은 tools/BOARD_SCENE_FORMAT.md 에 있다.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Bots = require("../tests/harness/Bots")
local Pure = require("../tests/harness/Pure")

local P = Pure.load()
local Data, Grid, Motion, Match, Mods, Cards, Meta = P.Data, P.Grid, P.Motion, P.Match, P.Mods, P.Cards, P.Meta

local CELL = 16
local MARGIN = { 0, 40, 0, 64 } -- 왼, 위, 오른, 아래(픽셀). 위에는 골드·체력·습격, 아래에는 마왕의 선언.
local OUT = "docs/scenes"

local WHITE, GOLD, RED, DIM, GREEN = { 244, 236, 216 }, { 242, 179, 61 }, { 230, 80, 70 }, { 170, 160, 190 }, { 96, 190, 120 }

local TOWER = { arrow = "TowerArrow", cannon = "TowerCannon", magic = "TowerMagic", sniper = "TowerSniper" }
local LEVEL = { "1", "3", "5" }
local ENEMY = {
	grunt = "EnemyGrunt",
	armor = "EnemyArmor",
	runner = "EnemyRunner",
	shield = "EnemyShield",
	breaker = "EnemyBreaker",
	lieutenant = "EnemyLieutenant",
	king = "EnemyDemonKing",
}

local sizes = {}
local function sizeOf(name)
	if not sizes[name] then
		local ok, sprite = pcall(P.get, "Sprites." .. name)
		sizes[name] = if ok and type(sprite) == "table" then { sprite.w, sprite.h, #sprite.frames } else { 16, 16, 1 }
	end
	return sizes[name][1], sizes[name][2], sizes[name][3]
end

local function newGame(seed)
	local m = Match.new({ seed = seed, mode = "quick" })
	local memory = { name = "별이", runs = 1, wins = 0, openers = {}, mains = {} }
	local seat = Match.join(m, 1001, memory.name, memory)
	return m, Bots.new("normal", seed + 1), seat
end

local function step(m, bot)
	Bots.act(P, bot, m, 1, m.tick * Data.TICK)
	table.clear(m.board.events)
	Match.step(m)
end

-- 판 한 장.
local function boardScene(name, note, m)
	local board = m.board
	local g = board.g
	local layers, texts = {}, {}
	local function put(sprite, x, y, frame)
		table.insert(layers, { sprite = sprite, x = x, y = y, frame = frame })
	end
	local function say(x, y, text, size, color)
		table.insert(texts, { x = x, y = y, text = text, size = size or 8, color = color or WHITE })
	end
	for cell = 1, g.cells do
		local col, row = Grid.colRow(g, cell)
		put("TileGround" .. ((col * 7 + row * 13) % 3 + 1), (col - 1) * CELL, (row - 1) * CELL)
	end
	for _, gate in g.gate do
		for _, cell in Grid.path(g, board.field, gate, 0) do
			if not g.reserved[cell] then
				local col, row = Grid.colRow(g, cell)
				put("TilePath", (col - 1) * CELL, (row - 1) * CELL)
			end
		end
	end
	for _, pair in { { "Gate", g.gate }, { "Castle", g.castle } } do
		for _, cell in pair[2] do
			local col, row = Grid.colRow(g, cell)
			put(pair[1], (col - 1) * CELL, (row - 2) * CELL)
		end
	end
	for cell = 1, g.cells do
		local s = board.grid[cell]
		local col, row = Grid.colRow(g, cell)
		if s then
			put(if s.kind == "wall" then "Wall" else TOWER[s.kind] .. LEVEL[math.clamp(s.level, 1, 3)], (col - 1) * CELL, (row - 1) * CELL)
		elseif board.rubble[cell] then
			put("WallBroken", (col - 1) * CELL, (row - 1) * CELL)
		end
	end
	-- 적은 위에 있는 것부터 그린다(아래 것이 위를 덮는다).
	local enemies = table.clone(board.enemies)
	local at = {}
	for _, enemy in enemies do
		local x, y = Motion.position(g, enemy)
		at[enemy] = { x * CELL, y * CELL }
	end
	table.sort(enemies, function(a, b)
		if at[a][2] ~= at[b][2] then
			return at[a][2] < at[b][2]
		end
		return a.id < b.id
	end)
	for _, enemy in enemies do
		local sprite = ENEMY[enemy.kind]
		local w, h, frames = sizeOf(sprite)
		put(sprite, math.floor(at[enemy][1] - w / 2 + 0.5), math.floor(at[enemy][2] - h / 2 + 0.5), (m.tick // 3 + enemy.id) % frames)
	end
	local plan = m.plan
	if (m.phase == "declare" or m.phase == "prep") and plan and plan.focus then
		local col, row = Grid.colRow(g, plan.focus)
		put("Target", (col - 1) * CELL, (row - 1) * CELL)
	end

	-- 위쪽 줄.
	local top = -MARGIN[2]
	put("IconGold", 2, top + 4)
	say(20, top + 8, tostring(board.gold[1] or 0), 10, GOLD)
	put("IconHeart", 64, top + 4)
	say(82, top + 8, string.format("%d/%d", board.castle, m.rules.board.castleHp), 10, if board.castle <= 3 then RED else WHITE)
	put("IconWave", 128, top + 4)
	say(146, top + 8, if m.wave == 0 then "정찰대" else string.format("%d/%d", m.wave, m.rules.waves), 10)
	local phase = ({
		raid = "습격 중",
		declare = "마왕이 판을 읽는다",
		prep = "준비",
		card = "강화 고르기",
		result = "결과",
	})[m.phase] or ""
	say(196, top + 8, phase, 8, DIM)
	if board.combo >= 3 and m.phase == "raid" then
		say(196, top + 22, board.combo .. "연속!", 8, GOLD)
	end

	-- 아래쪽: 마왕의 얼굴과 선언.
	local bottom = g.rows * CELL
	local mood = if plan then plan.mood else "calm"
	put(({ calm = "DemonCalm", smirk = "DemonSmirk", angry = "DemonAngry" })[mood] or "DemonCalm", 2, bottom + 8)
	if m.wave == 0 then
		say(56, bottom + 10, "정찰대가 먼저 간다. 어디 막아 보아라.", 8)
	elseif plan then
		-- 글이 길면 28자쯤에서 줄을 나눈다.
		local line, lines = "", {}
		for word in string.gmatch(plan.text, "%S+") do
			if utf8.len(line .. " " .. word) > 30 then
				table.insert(lines, line)
				line = word
			else
				line = if line == "" then word else line .. " " .. word
			end
		end
		table.insert(lines, line)
		for index = 1, math.min(3, #lines) do
			say(56, bottom + 6 + (index - 1) * 11, lines[index], 8)
		end
		local x = 56
		local counts = {}
		for _, kind in plan.units do
			counts[kind] = (counts[kind] or 0) + 1
		end
		for _, kind in Data.UNIT_ORDER do
			if counts[kind] then
				local w = sizeOf(ENEMY[kind])
				put(ENEMY[kind], x, bottom + 42 + (16 - w) // 2, 0)
				say(x + w + 1, bottom + 48, "×" .. counts[kind], 8, if table.find(plan.declared, kind) then RED else DIM)
				x += w + 26
			end
		end
	end
	return {
		name = name,
		note = note,
		cols = g.cols,
		rows = g.rows,
		cell = CELL,
		unit = "px",
		margin = MARGIN,
		layers = layers,
		texts = texts,
	}
end

local function cardNumber(id)
	for index, card in Cards.LIST do
		if card.id == id then
			return index
		end
	end
	return nil
end

-- 판 위에 카드 석 장을 얹는다.
local function withCards(scene, offers)
	for index, id in offers do
		local card = Cards.get(id)
		if card then
			local x = 40 + (index - 1) * 64
			local frame = if card.rarity == "epic" then "CardEpic" elseif card.rarity == "rare" then "CardRare" else "CardCommon"
			table.insert(scene.layers, { sprite = frame, x = x, y = 34 })
			local number = cardNumber(id)
			table.insert(scene.layers, { sprite = if number then string.format("CardIcon%02d", number) else "IconGold", x = x + 8, y = 42 })
			table.insert(scene.texts, { x = x - 6, y = 82, text = card.name, size = 8, color = WHITE })
			table.insert(scene.texts, { x = x - 6, y = 93, text = Cards.RARITY_NAME[card.rarity] or "", size = 6, color = DIM })
		end
	end
	table.insert(scene.texts, { x = 70, y = 18, text = "강화를 하나 고르세요", size = 10, color = GOLD })
	return scene
end

local function withResult(scene, m)
	local result = m.result
	local shards = Meta.shards(result.tally, {})
	local title = if result.won
		then "마왕의 부관을 막아냈다!"
		else string.format("성이 무너졌다 (습격 %d/%d)", result.wave, m.rules.waves)
	table.insert(scene.texts, { x = 44, y = 30, text = title, size = 12, color = if result.won then GOLD else RED })
	table.insert(scene.layers, { sprite = "Shard", x = 60, y = 54 })
	table.insert(scene.texts, { x = 80, y = 58, text = string.format("기억 조각 +%d", shards), size = 10, color = { 120, 200, 230 } })
	local buy, goal, short = Meta.next({}, shards)
	local line = if buy
		then string.format('지금 찍을 수 있다: "%s"', buy.name)
		elseif goal then string.format('조각 %d개만 더 모으면 "%s"', short, goal.name)
		else ""
	table.insert(scene.texts, { x = 44, y = 80, text = line, size = 8, color = GREEN })
	table.insert(scene.texts, { x = 100, y = 104, text = "다시!", size = 12, color = WHITE })
	return scene
end

local function save(scene)
	fs.writeFile(OUT .. "/" .. scene.name .. ".json", serde.encode("json", scene, true) .. "\n")
	print(string.format("  %s.json  그림 %d개, 글 %d개", scene.name, #scene.layers, #scene.texts))
end

local seed = tonumber(process.args[1]) or 4

-- 첫 번째로 돌려서 "가장 붐빈 순간"을 찾는다.
local busiest = {} -- [습격] = { 틱, 마릿수 }
local bossTick = nil
do
	local m, bot = newGame(seed)
	while m.phase ~= "result" and m.phase ~= "over" and m.tick < 12000 do
		step(m, bot)
		if m.phase == "raid" then
			local n = #m.board.enemies
			if not busiest[m.wave] or n > busiest[m.wave][2] then
				busiest[m.wave] = { m.tick, n }
			end
			if m.wave == m.rules.waves and not bossTick then
				for _, enemy in m.board.enemies do
					local x = Motion.position(m.board.g, enemy)
					if m.rules.units[enemy.kind].boss and x >= 7 then
						bossTick = m.tick
					end
				end
			end
		end
	end
end

-- 두 번째로 똑같이 돌리면서 그 순간들을 적는다(같은 씨앗이면 판이 똑같이 흐른다).
if not fs.isDir(OUT) then
	fs.writeDir(OUT)
end
print("장면을 " .. OUT .. " 에 적는다 (씨앗 " .. seed .. ")")
local m, bot, seat = newGame(seed)
local done = {}
local function once(key)
	if done[key] then
		return false
	end
	done[key] = true
	return true
end
while m.phase ~= "over" and m.tick < 12000 do
	if m.phase == "result" then
		if once("result") then
			save(withResult(boardScene("board_result", "결과 화면: 조각과 다음 목표 한 줄", m), m))
		end
		break
	end
	step(m, bot)
	if m.phase == "raid" and m.wave == 0 and m.tick == 25 and once("start") then
		save(boardScene("board_start", "들어온 지 2.5초: 시작 판이 이미 정찰대와 싸우고 있다", m))
	elseif m.phase == "card" and m.wave == 0 and seat.offers and once("cards") then
		save(withCards(boardScene("board_cards", "정찰대 뒤의 첫 카드 석 장", m), seat.offers))
	elseif m.phase == "prep" and m.wave == 1 and once("declare") then
		save(boardScene("board_declare", "첫 선언(준비가 막 시작된 때): 표적과 다음 습격 미리 보기", m))
	elseif m.phase == "raid" and busiest[3] and m.wave == 3 and m.tick == busiest[3][1] and once("raid3") then
		save(boardScene("board_raid3", "셋째 습격에서 적이 가장 많은 순간(" .. busiest[3][2] .. "마리)", m))
	elseif m.phase == "raid" and bossTick and m.tick == bossTick and once("boss") then
		save(boardScene("board_boss", "다섯째 습격: 부관이 판 가운데를 지난다", m))
	end
end
for _, key in { "start", "cards", "declare", "raid3", "boss", "result" } do
	if not done[key] then
		print("  (이 씨앗에서는 없는 장면: " .. key .. ")")
	end
end
