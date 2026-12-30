-- 규칙(Sim)의 단위 시험. 엔진 없이 돈다.

local fs = require("@lune/fs")

local Check = require("../harness/Check")
local Pure = require("../harness/Pure")
local Runner = require("../harness/Runner")
local test = Check.test

local P = Pure.load()
local Data, Mods, Grid, Board, Cards, Meta, Match = P.Data, P.Mods, P.Grid, P.Board, P.Cards, P.Meta, P.Match

local function newBoard(gold, mods)
	local rules = Mods.resolve("quick", mods or {})
	local board = Board.new(rules)
	Board.addPlayer(board, 1, gold or 0)
	return board, rules
end

local function cell(board, col, row)
	return Grid.index(board.g, col, row)
end

-- 시험용: 처음부터 있던 탑을 치운다(규칙으로는 못 판다. 표시를 지우고 판다).
local function removeStart(board, at)
	local s = board.grid[at]
	if s then
		s.start = nil
		Board.sell(board, 1, at)
	end
end

-- 습격 한 번을 끝까지 돌리고 사건을 모은다.
local function runWave(board, units, declared, hpScale)
	local events = {}
	Board.startWave(board, units, 0.5, 1, declared or {}, hpScale or 1, 1)
	for _ = 1, 3000 do
		table.clear(board.events)
		Board.step(board)
		for _, event in board.events do
			table.insert(events, event)
		end
		if not Board.raidActive(board) then
			break
		end
	end
	return events
end

local function count(events, name, where)
	local n = 0
	for _, event in events do
		if event[1] == name and (not where or where(event)) then
			n += 1
		end
	end
	return n
end

Check.group("규칙")

test("규칙과 마왕의 코드는 엔진을 부르지 않는다(순수 함수)", function(t)
	local banned = {
		"game[%.:]",
		"workspace",
		"Instance%.new",
		"task%.",
		"os%.time",
		"os%.clock",
		"math%.random",
		"tick%(",
		"wait%(",
		"Vector3",
		"CFrame",
	}
	local files = {}
	for _, dir in { "src/shared/Sim", "src/shared/Director" } do
		for _, name in fs.readDir(dir) do
			table.insert(files, dir .. "/" .. name)
		end
	end
	t.ok(#files >= 11, "파일을 찾았다")
	for _, path in files do
		local code = fs.readFile(path)
		code = string.gsub(code, "%-%-[^\n]*", "")
		for _, pattern in banned do
			t.ok(not string.find(code, pattern), path .. " 에 " .. pattern)
		end
	end
end)

test("같은 씨앗이면 판이 틱 단위까지 똑같이 흐른다", function(t)
	local a = Runner.play(P, { seed = 31, bots = { "normal" }, runs = 1 })
	local b = Runner.play(P, { seed = 31, bots = { "normal" }, runs = 1 })
	t.eq(a.seconds, b.seconds, "길이")
	t.eq(a.kills, b.kills, "처치")
	t.eq(a.leaks, b.leaks, "누수")
	t.eq(a.rewards, b.rewards, "보상 사건")
	t.eq(a.castle, b.castle, "성 체력")
	local c = Runner.play(P, { seed = 32, bots = { "normal" }, runs = 1 })
	t.ok(c.kills ~= a.kills or c.seconds ~= a.seconds or c.rewards ~= a.rewards, "씨앗이 다르면 다르다")
end)

test("시작 판: 벽 뼈대와 화살탑 둘이 이미 놓여 있고 길이 뚫려 있다", function(t)
	local board = newBoard(0)
	t.eq(board.walls, 12, "벽 12")
	t.eq(board.towerCount, 2, "화살탑 2")
	t.eq(board.grid[cell(board, 3, 6)].kind, "arrow", "화살탑 자리")
	t.eq(board.grid[cell(board, 3, 6)].owner, 0, "주인 없음")
	t.ok(board.pathLen > board.g.base, "벽 때문에 길이 돌아간다")
	t.eq(board.startPath, board.pathLen, "시작 길이를 적어 둔다")
	t.eq(board.castle, Data.Board.castleHp, "성 체력")
end)

test("놓기: 골드·칸·겹침·길 막기를 서버 규칙이 거른다", function(t)
	local board = newBoard(100)
	local ok, why = Board.place(board, 1, "sniper", cell(board, 8, 2))
	t.ok(ok, "저격탑 60")
	t.eq(board.gold[1], 40, "골드가 빠진다")
	ok, why = Board.place(board, 1, "sniper", cell(board, 8, 3))
	t.eq(ok, false, "골드 부족")
	t.eq(why, "gold", "까닭")
	ok, why = Board.place(board, 1, "wall", cell(board, 8, 2))
	t.eq(why, "taken", "이미 있는 칸")
	ok, why = Board.place(board, 1, "wall", board.g.gate[1])
	t.eq(why, "cell", "문에는 못 짓는다")
	ok, why = Board.place(board, 1, "wall", board.g.castle[1])
	t.eq(why, "cell", "성에는 못 짓는다")
	ok, why = Board.place(board, 1, "wall", 9999)
	t.eq(why, "cell", "판 밖")
	ok, why = Board.place(board, 1, "wall", 2.5)
	t.eq(why, "cell", "정수가 아닌 칸")
	ok, why = Board.place(board, 1, "laser", cell(board, 8, 3))
	t.eq(why, "kind", "없는 탑")
	-- 5열의 남은 세 칸을 다 막으면 길이 없어진다.
	t.ok(Board.place(board, 1, "wall", cell(board, 5, 7)), "벽 1")
	t.ok(Board.place(board, 1, "wall", cell(board, 5, 8)), "벽 2")
	local before = board.gold[1]
	ok, why = Board.place(board, 1, "wall", cell(board, 5, 9))
	t.eq(ok, false, "길을 다 막을 수 없다")
	t.eq(why, "block", "까닭")
	t.eq(board.gold[1], before, "거절된 요청은 골드를 쓰지 않는다")
	t.eq(board.grid[cell(board, 5, 9)], nil, "놓이지 않았다")
end)

test("적이 서 있는 칸에는 못 짓는다", function(t)
	local board = newBoard(500)
	Board.startWave(board, { "grunt" }, 0.5, 1, {}, 50, 1)
	for _ = 1, 12 do
		Board.step(board)
	end
	local enemy = board.enemies[1]
	t.ok(enemy ~= nil, "적이 나왔다")
	local ok, why = Board.place(board, 1, "wall", enemy.to or enemy.from)
	t.eq(ok, false, "거절")
	t.eq(why, "enemy", "까닭")
end)

test("팔기: 내 것만, 값의 70%. 처음부터 있던 것은 못 판다", function(t)
	local board = newBoard(100)
	Board.addPlayer(board, 2, 100)
	local at = cell(board, 8, 2)
	t.ok(Board.place(board, 1, "arrow", at), "1번이 놓는다")
	local ok, why = Board.sell(board, 2, at)
	t.eq(ok, false, "남의 탑은 못 판다")
	t.eq(why, "owner", "까닭")
	t.ok(board.grid[at] ~= nil, "그대로 있다")
	local before = board.gold[1]
	t.ok(Board.sell(board, 1, at), "내 탑은 판다")
	t.eq(board.gold[1] - before, math.floor(30 * Data.Econ.sellRate), "70%")
	-- 처음부터 있던 탑과 벽은 아무도 못 판다(한 사람이 팔아 치워 모두의 판을 망치지 못하게).
	local startGold = board.gold[2]
	ok, why = Board.sell(board, 2, cell(board, 3, 6))
	t.eq(ok, false, "시작 탑은 못 판다")
	t.eq(why, "start", "까닭")
	t.ok(board.grid[cell(board, 3, 6)] ~= nil, "시작 탑이 그대로 있다")
	t.eq(board.gold[2], startGold, "골드도 그대로")
	for at, s in board.grid do
		if s.kind == "wall" and s.start then
			t.eq(Board.sell(board, 1, at), false, "시작 벽도 못 판다")
			break
		end
	end
	ok, why = Board.sell(board, 1, cell(board, 9, 9))
	t.eq(ok, false, "빈 칸") -- 나간 사람의 것(주인 0)은 누구나 치울 수 있지만 값은 받지 못한다.
	local left = cell(board, 8, 3)
	t.ok(Board.place(board, 2, "arrow", left), "2번이 놓는다")
	board.grid[left].owner = 0
	before = board.gold[1]
	t.ok(Board.sell(board, 1, left), "나간 사람의 탑을 치운다")
	t.eq(board.gold[1], before, "골드는 그대로(나갔다 들어오며 골드를 불리지 못한다)")
	t.eq(board.grid[left], nil, "치워졌다")
end)

test("강화: 값이 오르고, 세 단계에서 멈춘다", function(t)
	local board, rules = newBoard(1000)
	local at = cell(board, 8, 2)
	Board.place(board, 1, "arrow", at)
	local gold = board.gold[1]
	t.ok(Board.upgrade(board, 1, at), "2단계")
	t.eq(gold - board.gold[1], Mods.upgradeCost(rules, "arrow", 1), "강화 값")
	t.ok(Board.upgrade(board, 1, at), "3단계")
	local ok, why = Board.upgrade(board, 1, at)
	t.eq(ok, false, "빠른 판은 3단계까지")
	t.eq(why, "max", "까닭")
	t.ok(Mods.damage(rules, "arrow", 3) > Mods.damage(rules, "arrow", 1) * 2, "3단계는 두 배 넘게 세다")
	ok, why = Board.upgrade(board, 1, cell(board, 5, 1))
	t.eq(ok, false, "벽은 강화가 없다")
	board.gold[1] = 0
	Board.addPlayer(board, 2, 0)
	Board.place(board, 1, "arrow", cell(board, 8, 3), true)
	ok, why = Board.upgrade(board, 2, cell(board, 8, 3))
	t.eq(why, "gold", "골드 없이는 못 올린다")
end)

test("받아침: 선언된 적을 상성 탑으로 잡으면 골드가 1.5배고 사건에 적힌다", function(t)
	local function bounty(declared)
		local board = newBoard(0)
		local events = runWave(board, { "runner" }, declared, 0.2)
		local gold, counter = 0, 0
		for _, event in events do
			if event[1] == "kill" then
				gold += event[4]
				if event[6] == true then
					counter += 1
				end
				t.eq(event[7], "arrow", "잡은 탑의 종류")
			end
		end
		return gold, counter, board
	end
	local plain, c0 = bounty({})
	local countered, c1, board = bounty({ "runner" })
	t.eq(c0, 0, "선언되지 않은 적은 받아침이 아니다")
	t.eq(c1, 1, "선언된 질주병을 화살탑(상성)으로 잡았다")
	t.near(countered, plain * Data.Econ.counterMul, 1e-6, "1.5배")
	t.eq(board.counters, 1, "판의 받아침 수")
	t.ok(Mods.counters(board.rules, "arrow", "runner"), "화살탑 → 질주병")
	t.ok(not Mods.counters(board.rules, "arrow", "armor"), "화살탑은 갑옷병의 상성이 아니다")
	t.eq(Mods.answers(board.rules, "armor"), { "magic", "cannon" }, "갑옷병의 상성 탑(잘 듣는 순서)")
end)

test("연속 처치·한 방 여럿·누수가 사건으로 나온다", function(t)
	local board = newBoard(1000)
	for row = 3, 7 do
		Board.place(board, 1, "cannon", cell(board, 2, row))
	end
	local units = {}
	for _ = 1, 24 do
		table.insert(units, "grunt")
	end
	local events = {}
	Board.startWave(board, units, 0.1, 1, {}, 0.3, 1)
	for _ = 1, 3000 do
		table.clear(board.events)
		Board.step(board)
		for _, event in board.events do
			table.insert(events, event)
		end
		if not Board.raidActive(board) then
			break
		end
	end
	t.eq(count(events, "spawn"), 24, "24마리")
	t.eq(count(events, "kill") + count(events, "leak"), 24, "모두 죽거나 샜다")
	t.ok(count(events, "combo") >= 1, "연속 처치 단계")
	t.ok(count(events, "multi") >= 1, "한 방에 셋 이상")
	-- 누수: 탑이 없으면 성이 깎인다.
	local empty = newBoard(0)
	removeStart(empty, cell(empty, 3, 6))
	removeStart(empty, cell(empty, 6, 6))
	local leaks = runWave(empty, { "grunt", "grunt" }, {}, 1)
	t.eq(count(leaks, "leak"), 2, "둘 다 샜다")
	t.eq(empty.castle, Data.Board.castleHp - 2, "성 체력 -2")
	local boss = newBoard(0)
	removeStart(boss, cell(boss, 3, 6))
	removeStart(boss, cell(boss, 6, 6))
	runWave(boss, { "lieutenant" }, {}, 1)
	t.eq(boss.castle, Data.Board.castleHp - Data.Units.lieutenant.leak, "부관은 성을 크게 깎는다")
end)

test("파괴병은 벽을 부수고, 부서진 자리는 길이 된다", function(t)
	local board = newBoard(0)
	removeStart(board, cell(board, 3, 6))
	removeStart(board, cell(board, 6, 6))
	board.gold[1] = 100
	-- 길을 훨씬 더 돌아가게 막는다(파괴병은 돌아가는 것보다 부수는 쪽이 빠를 때 부순다).
	-- 처음부터 있던 벽은 부서지지 않으므로, 내가 놓은 벽으로 한 줄을 거의 다 막는다.
	local startWalls = 0
	for _, s in board.grid do
		if s.kind == "wall" and s.start then
			startWalls += 1
		end
	end
	for _, col in { 9, 12 } do
		for row = 1, board.g.rows do
			Board.place(board, 1, "wall", cell(board, col, row))
		end
	end
	local walls = board.walls
	local events = runWave(board, { "breaker" }, {}, 1)
	t.ok(count(events, "wallgone") >= 1, "벽이 부서졌다")
	t.ok(board.walls < walls, "벽 수가 줄었다")
	t.eq(count(events, "leak"), 1, "성에 닿았다")
	local left = 0
	for _, s in board.grid do
		if s.kind == "wall" and s.start then
			left += 1
		end
	end
	t.ok(startWalls > 0, "시작 벽이 있다")
	t.eq(left, startWalls, "처음부터 있던 벽은 부서지지 않는다(시작 미로에 지름길이 뚫리지 않는다)")
end)

test("파괴병의 길 계산은 처음부터 있던 벽을 탑처럼(뚫을 수 없는 것으로) 본다", function(t)
	local board = newBoard(0)
	local g = board.g
	-- 벽 부수는 값을 0 으로 두면, 부술 수 있는 벽은 빈 칸과 같다.
	local real = Grid.breakField(g, board.grid, 0)
	local asTowers, asOwn = {}, {}
	local startWalls = 0
	for index, s in board.grid do
		if s.kind == "wall" and s.start then
			startWalls += 1
			asTowers[index] = { kind = "arrow", level = 1, owner = 0 }
			asOwn[index] = { kind = "wall", level = 1, owner = 1 }
		else
			asTowers[index] = s
			asOwn[index] = s
		end
	end
	t.ok(startWalls > 0, "시작 벽이 있다")
	local solid = Grid.breakField(g, asTowers, 0)
	local soft = Grid.breakField(g, asOwn, 0)
	local same, differs = true, false
	for index = 1, g.cells do
		same = same and real[index] == solid[index]
		differs = differs or real[index] ~= soft[index]
	end
	t.ok(same, "시작 벽은 탑과 똑같이 막는다")
	t.ok(differs, "내가 놓은 벽이었다면 길 계산이 달라진다(이 시험이 빈 시험이 아니다)")
end)

test("수정자: 카드와 영구 강화는 규칙의 사본만 바꾼다", function(t)
	local base = Mods.resolve("quick", {})
	local card = Cards.get("quick")
	t.ok(card ~= nil, "카드")
	local with = Mods.resolve("quick", card.mods)
	t.ok(with.towers.arrow.cooldown < base.towers.arrow.cooldown, "속사: 화살탑이 빨라진다")
	t.eq(Data.Towers.arrow.cooldown, base.towers.arrow.cooldown, "원본 수치는 그대로")
	local junk = Mods.resolve("quick", { { target = "tower", kind = "nope", field = "dmg", mul = 99 }, { target = "what" }, 5 })
	t.eq(junk.towers.arrow.dmg, base.towers.arrow.dmg, "잘못된 수정자는 버린다")
	local tree = { gold = 3, dmg = 3, castle = 2, shards = 2, counter = 2 }
	local full = Mods.resolve("quick", Meta.mods(tree))
	t.eq(full.econ.startGold, base.econ.startGold + 30, "시작 골드 +30")
	t.eq(full.board.castleHp, base.board.castleHp + 4, "성 체력 +4")
	t.near(full.econ.counterMul, base.econ.counterMul + 0.2, 1e-9, "받아침 +0.2")
	t.eq(Mods.resolve("king", {}).waves, 10, "마왕전 설정도 살아 있다")
	t.eq(Mods.resolve("king", {}).maxLevel, 5, "마왕전은 5단계")
end)

test("카드: 15장, 석 장은 서로 다르고 첫 장은 지은 탑의 것", function(t)
	t.eq(#Cards.LIST, 15, "15장")
	local per = {}
	for _, card in Cards.LIST do
		per[card.about or "?"] = (per[card.about or "?"] or 0) + 1
	end
	t.eq(per.arrow, 3, "화살탑 3")
	t.eq(per.cannon, 3, "대포 3")
	t.eq(per.magic, 3, "마법탑 3")
	t.eq(per.sniper, 3, "저격탑 3")
	t.eq(per.wall, 2, "벽 2")
	local useless = 0
	for seed = 1, 300 do
		local rng = P.Rng.new(seed)
		local counts = { arrow = 2, cannon = seed % 2, magic = 0, sniper = 0, wall = 12 }
		local taken = { split = seed % 3 == 0 }
		local offers = Cards.draw(rng, seed % 5, taken, counts)
		t.eq(#offers, 3, "석 장")
		t.ok(offers[1] ~= offers[2] and offers[2] ~= offers[3] and offers[1] ~= offers[3], "서로 다르다")
		local first = Cards.get(offers[1])
		if not (first and Cards.useful(first, counts)) then
			useless += 1
		end
		for _, id in offers do
			t.ok(not taken[id], "이미 고른 카드는 다시 안 나온다")
		end
	end
	t.eq(useless, 0, "첫 장은 늘 쓸모가 있다")
end)

test("기억의 나무: 15칸, 값은 점점 오르고, 진 판도 조각 20 이상", function(t)
	local slots = 0
	for _, node in Meta.NODES do
		slots += node.levels
	end
	t.eq(slots, 15, "15칸")
	for _, node in Meta.NODES do
		t.eq(#node.costs, node.levels, node.id .. " 칸마다 값이 있다")
		for level = 2, node.levels do
			t.ok(node.costs[level] > node.costs[level - 1], node.id .. " 값이 오른다")
		end
		t.ok(node.costs[node.levels] <= 170, node.id .. " 가장 비싼 칸도 한두 판의 조각으로 산다")
		t.ok(node.icon >= 1 and node.icon <= 12, node.id .. " 그림 번호가 있는 그림을 가리킨다")
	end
	-- 한 번도 누르지 않은 사람은 조각을 받지 못한다.
	t.eq(Meta.award({ cleared = 3, counters = 5, perfects = 1, won = false }, 0, {}), 0, "입력이 없으면 0")
	t.ok(Meta.award({ cleared = 3, counters = 5, perfects = 1, won = false }, 1, {}) >= 20, "한 번이라도 눌렀으면 받는다")
	t.eq(Meta.cost({}, "gold"), 20, "첫 칸 20")
	t.ok(Meta.cost({ gold = 1 }, "gold") > 20, "다음 칸은 더 비싸다")
	t.eq(Meta.cost({ gold = 3 }, "gold"), nil, "다 찍으면 값이 없다")
	t.eq(Meta.shards({ cleared = 0, counters = 0, perfects = 0, won = false }, {}), 20, "아무것도 못 해도 20")
	local win = Meta.shards({ cleared = 5, counters = 30, perfects = 2, won = true }, {})
	t.eq(win, 5 * Meta.PER_WAVE + 30 * Meta.PER_COUNTER + 2 * Meta.PER_PERFECT + Meta.WIN, "이긴 판")
	t.ok(Meta.shards({ cleared = 5, counters = 30, perfects = 2, won = true }, { shards = 2 }) > win, "조각 수입 칸")
	local buy, goal, short = Meta.next({}, 0)
	t.eq(buy, nil, "조각이 없으면 살 것이 없다")
	t.eq(goal.id, "gold", "가장 가까운 목표")
	t.eq(short, 20, "모자란 수")
	local merged = Meta.merge({ { gold = 1, dmg = 2 }, { gold = 3 } })
	t.eq(merged.gold, 3, "여럿이면 칸마다 가장 높은 단계")
	t.eq(merged.dmg, 2, "여럿이면 칸마다 가장 높은 단계")
end)

Check.group("판의 흐름")

local function seatIn(m, id, runs)
	return Match.join(m, id, "사람" .. id, { name = "사람" .. id, runs = runs or 0, wins = 0, openers = {}, mains = {} })
end

local function stepUntil(m, phase, limit)
	for _ = 1, limit or 5000 do
		if m.phase == phase then
			return true
		end
		table.clear(m.board.events)
		Match.step(m)
	end
	return m.phase == phase
end

test("흐름: 정찰대 → 카드 → 선언 → 준비 10초 → 습격, 선언은 준비 전에 나온다", function(t)
	local m = Match.new({ seed = 5, mode = "quick" })
	local seat = seatIn(m, 1)
	t.eq(m.phase, "raid", "들어오자마자 싸움")
	t.eq(m.wave, 0, "정찰대")
	t.eq(seat.free, "cannon", "처음 온 사람은 공짜 대포")
	t.eq(m.board.gold[1], Data.Econ.startGold, "시작 골드")
	t.ok(stepUntil(m, "card"), "정찰대 뒤에 카드")
	t.eq(#seat.offers, 3, "석 장")
	t.ok(Match.command(m, 1, "card", 2), "둘째 카드를 고른다")
	t.eq(seat.offers, nil, "골랐다")
	t.eq(#m.cards, 1, "판에 카드가 붙었다")
	t.ok(stepUntil(m, "declare"), "모두 고르면 바로 선언")
	t.ok(m.plan ~= nil and #m.plan.units > 0, "선언이 준비보다 먼저 나온다")
	t.eq(m.plan.wave, 1, "첫 습격")
	t.ok(stepUntil(m, "prep"), "준비")
	t.eq(m.timer, Data.Flow.prep / Data.TICK, "10초")
	local declared = table.clone(m.plan.units)
	t.ok(stepUntil(m, "raid"), "습격")
	t.eq(m.plans[1].units, declared, "굳은 선언")
end)

test("준비 중에 판을 바꾸면 선언이 따라 바뀌고, 준비가 끝나면 굳는다", function(t)
	local changed = 0
	for seed = 1, 12 do
		local m = Match.new({ seed = seed, mode = "quick" })
		seatIn(m, 1, 3)
		stepUntil(m, "card")
		Match.command(m, 1, "card", 1)
		stepUntil(m, "prep")
		local before = table.concat(m.plan.units, ",")
		m.board.gold[1] = 600
		for row = 1, 3 do
			Match.command(m, 1, "place", "sniper", Grid.index(m.board.g, 8, row))
			Match.command(m, 1, "place", "sniper", Grid.index(m.board.g, 9, row))
		end
		table.clear(m.board.events)
		Match.step(m)
		if table.concat(m.plan.units, ",") ~= before then
			changed += 1
		end
		local frozen = table.clone(m.plan.units)
		stepUntil(m, "raid")
		t.eq(m.plans[1].units, frozen, "씨앗 " .. seed .. ": 굳은 것이 그대로 나온다")
		t.eq(m.board.queue, frozen, "씨앗 " .. seed .. ": 보내는 줄이 선언과 같다")
	end
	t.ok(changed >= 6, "저격탑을 잔뜩 지으면 선언이 바뀐다(" .. changed .. "/12)")
end)

test("모두 '덤벼!'를 누르면 남은 시간만큼 골드를 받고 바로 시작한다", function(t)
	local m = Match.new({ seed = 5, mode = "quick" })
	seatIn(m, 1)
	seatIn(m, 2)
	stepUntil(m, "card")
	Match.command(m, 1, "card", 1)
	Match.command(m, 2, "card", 1)
	stepUntil(m, "prep")
	Match.command(m, 1, "ready")
	table.clear(m.board.events)
	Match.step(m)
	t.eq(m.phase, "prep", "한 명만 눌러서는 시작하지 않는다")
	local gold = m.board.gold[2]
	Match.command(m, 2, "ready")
	table.clear(m.board.events)
	Match.step(m)
	t.eq(m.phase, "raid", "둘 다 누르면 시작")
	t.ok(m.board.gold[2] > gold, "일찍 부른 값")
	local ok, why = Match.command(m, 1, "ready")
	t.eq(ok, false, "습격 중에는 누를 수 없다")
	ok, why = Match.command(m, 1, "sell", Grid.index(m.board.g, 3, 6))
	t.eq(why, "phase", "습격 중에는 못 판다")
end)

test("카드를 안 고르면 시간이 지나 첫 장이 골라진다", function(t)
	local m = Match.new({ seed = 9, mode = "quick" })
	local seat = seatIn(m, 1)
	stepUntil(m, "card")
	local first = seat.offers[1]
	t.ok(stepUntil(m, "declare", Data.Flow.card / Data.TICK + 5), "기다리면 넘어간다")
	t.eq(m.cards[1], first, "첫 장")
end)

test("늦게 온 사람은 따라잡는 골드와 공짜 대포를 받고, 나간 사람의 탑은 남는다", function(t)
	local m = Match.new({ seed = 3, mode = "quick" })
	seatIn(m, 1)
	stepUntil(m, "card")
	Match.command(m, 1, "card", 1)
	stepUntil(m, "raid")
	local late = seatIn(m, 2)
	t.eq(late.slot, 2, "둘째 자리")
	t.ok(m.board.gold[2] >= Data.Econ.lateGold, "따라잡는 골드")
	t.eq(late.free, "cannon", "공짜 대포")
	t.eq(Match.seatOf(m, 2), late, "자리 찾기")
	t.eq(seatIn(m, 2), nil, "같은 사람이 두 번 앉을 수 없다")
	local at = Grid.index(m.board.g, 8, 2)
	t.ok(Match.command(m, 2, "place", "cannon", at), "공짜 대포를 놓는다")
	t.eq(late.free, nil, "한 번만")
	Match.leave(m, 2)
	t.eq(m.board.grid[at].owner, 0, "나간 사람의 탑은 주인 없는 탑이 된다")
	t.eq(Match.count(m), 1, "한 명 남음")
	for id = 3, 6 do
		seatIn(m, id)
	end
	t.eq(Match.count(m), 4, "네 명까지")
end)

test("결과: 지면 그 자리에서 끝나고, 모두 '다시'를 누르면 2초 뒤에 판이 끝난다", function(t)
	local m = Match.new({ seed = 3, mode = "quick" })
	seatIn(m, 1)
	m.board.castle = 1
	removeStart(m.board, Grid.index(m.board.g, 3, 6))
	removeStart(m.board, Grid.index(m.board.g, 6, 6))
	t.ok(stepUntil(m, "result"), "성이 무너지면 결과")
	t.eq(m.result.won, false, "졌다")
	t.ok(P.Meta.shards(m.result.tally, {}) >= 20, "진 판에도 조각")
	t.eq(seatIn(m, 9), nil, "결과 화면에는 새로 못 앉는다")
	local ok = Match.command(m, 1, "place", "wall", Grid.index(m.board.g, 8, 8))
	t.eq(ok, false, "끝난 판에는 못 짓는다")
	t.ok(Match.command(m, 1, "again"), "다시")
	local ticks = 0
	while m.phase ~= "over" and ticks < 1000 do
		Match.step(m)
		ticks += 1
	end
	t.ok(ticks <= Data.Flow.restart / Data.TICK + 2, "3초 안에 다음 판(" .. ticks * Data.TICK .. "초)")
end)

test("사람이 많으면 습격이 커지고 처치 골드는 나뉜다", function(t)
	local rules = Mods.resolve("quick", {})
	local one = P.Director.budget(rules, 3, 1, nil)
	local four = P.Director.budget(rules, 3, 4, nil)
	t.near(four / one, Data.PLAYER_MUL[4], 0.02, "네 명이면 2.8배")
	local board = Board.new(rules)
	for slot = 1, 4 do
		Board.addPlayer(board, slot, 0)
	end
	t.eq(Board.share100(board), Data.SHARE100[4], "한 사람 몫 70%")
	local none = P.Director.budget(rules, 1, 1, nil)
	local first, second, third = P.Director.budget(rules, 1, 1, 1), P.Director.budget(rules, 1, 1, 2), P.Director.budget(rules, 1, 1, 3)
	t.ok(first < second and second < third and third < none, "첫 판을 가장 봐주고, 둘째·셋째 판에 걸쳐 푼다")
	t.eq(P.Director.budget(rules, 1, 1, 4), none, "넷째 판부터는 봐주지 않는다")
	t.ok(Data.PLAYER_HP[4] > Data.PLAYER_HP[1], "사람이 많으면 적의 체력도 는다")
end)
