-- 마왕의 무결성: 아무렇게나 만든 판 수백 개에서 선언이 약속을 지키는지 본다.
--   (가) 쓴 값이 예산을 넘지 않는다.  (나) 선언한 유닛의 값이 예산의 절반 이상이다.
--   (다) 선언문에 들어간 수와 이름이 판의 실제 값과 같다.

local Check = require("../harness/Check")
local Fun = require("../harness/Fun")
local Pure = require("../harness/Pure")
local Runner = require("../harness/Runner")
local test = Check.test

local P = Pure.load()
local Data, Mods, Grid, Board, Director = P.Data, P.Mods, P.Grid, P.Board, P.Director

local function ri(rng, low, high)
	return low + P.Rng.int(rng, high - low + 1) - 1
end

local KINDS = { "wall", "wall", "wall", "arrow", "cannon", "magic", "sniper" }

-- 아무렇게나 지은 판.
local function randomBoard(rng, mode)
	local rules = Mods.resolve(mode, {})
	local board = Board.new(rules)
	local players = ri(rng, 1, 4)
	for slot = 1, players do
		Board.addPlayer(board, slot, 0)
	end
	board.gold[1] = ri(rng, 0, 900)
	if ri(rng, 1, 5) == 1 then
		-- 가끔은 시작 탑도 판다(탑이 하나도 없는 판).
		for cell, s in table.clone(board.grid) do
			if s.kind ~= "wall" then
				Board.sell(board, 1, cell)
			end
		end
		board.gold[1] = ri(rng, 0, 60)
	end
	for _ = 1, ri(rng, 0, 40) do
		local kind = KINDS[ri(rng, 1, #KINDS)]
		local cell = ri(rng, 1, board.g.cells)
		if Board.place(board, 1, kind, cell) and kind ~= "wall" and ri(rng, 1, 3) == 1 then
			Board.upgrade(board, 1, cell)
		end
	end
	return board, rules, players
end

local function countKind(board, kind)
	local n = 0
	for _, s in board.grid do
		if s.kind == kind then
			n += 1
		end
	end
	return n
end

local function checkPlan(t, label, board, rules, players, wave, plan, firstRun, memory)
	-- (가)
	t.eq(plan.budget, Director.budget(rules, wave, players, firstRun), label .. " 예산 한도")
	t.eq(plan.spent, Director.costOf(rules, plan.units, plan.bossCost), label .. " 쓴 값은 보낸 유닛 값의 합")
	t.ok(plan.spent <= plan.budget, label .. string.format(" 예산 초과 %d > %d", plan.spent, plan.budget))
	t.ok(#plan.units >= 1, label .. " 한 마리는 온다")
	-- (나)
	local declared, bosses = 0, 0
	for _, kind in plan.units do
		local def = rules.units[kind]
		t.ok(def ~= nil, label .. " 있는 유닛")
		if def.boss then
			bosses += 1
		end
		if table.find(plan.declared, kind) then
			declared += if def.boss then plan.bossCost else def.cost
		end
	end
	t.ok(declared * 2 >= plan.budget, label .. string.format(" 선언 유닛이 절반에 못 미침 %d / %d", declared, plan.budget))
	t.eq(bosses, if wave == rules.waves then 1 else 0, label .. " 우두머리는 마지막 습격에만 하나")
	t.ok(table.find(plan.declared, plan.primary) ~= nil, label .. " 주력은 선언에 든다")
	-- (다)
	t.ok(#plan.text > 0, label .. " 선언문")
	t.ok(not string.find(plan.text, "[{}]"), label .. " 채우지 않은 빈칸이 없다: " .. plan.text)
	for _, fact in plan.facts do
		if fact.text ~= "" then
			t.ok(string.find(plan.text, fact.text, 1, true) ~= nil, label .. " 사실이 글에 있다: " .. fact.what .. "=" .. fact.text)
		end
		if fact.what == "count" then
			if fact.tower == "*" then
				local towers = 0
				for _, kind in Data.ATTACKERS do
					towers += countKind(board, kind)
				end
				t.eq(towers, fact.value, label .. " 탑이 하나도 없다는 말")
			else
				t.eq(countKind(board, fact.tower), fact.value, label .. " 탑의 수")
				t.eq(fact.text, P.Korean.number(fact.value), label .. " 수를 읽는 말")
			end
		elseif fact.what == "walls" then
			t.eq(countKind(board, "wall"), fact.value, label .. " 벽의 수")
		elseif fact.what == "path" then
			t.eq(Grid.pathLength(board.g, Grid.field(board.g, board.grid)), fact.value, label .. " 길의 길이")
		elseif fact.what == "players" then
			t.eq(players, fact.value, label .. " 사람 수")
		elseif fact.what == "unit" then
			t.ok(table.find(plan.units, fact.unit) ~= nil, label .. " 말한 유닛이 실제로 온다: " .. tostring(fact.unit))
			t.eq(fact.text, rules.units[fact.unit].name, label .. " 유닛 이름")
		elseif fact.what == "towerName" then
			t.eq(fact.text, rules.towers[fact.tower].name, label .. " 탑 이름")
		elseif fact.what == "name" and memory then
			t.eq(fact.text, memory.name, label .. " 사람 이름")
		elseif fact.what == "runs" and memory then
			t.eq(fact.value, memory.runs + 1, label .. " 몇 번째 판")
		elseif (fact.what == "opener" or fact.what == "main") and memory then
			local list = if fact.what == "opener" then memory.openers else memory.mains
			local n = 0
			for _, kind in list do
				if kind == fact.tower then
					n += 1
				end
			end
			t.eq(fact.n, n, label .. " 버릇의 횟수")
			t.eq(fact.total, #list, label .. " 지난 판의 수")
		end
	end
	if plan.focus then
		local s = board.grid[plan.focus]
		t.ok(s ~= nil and s.kind == plan.top, label .. " 표적은 가장 믿는 탑에 찍힌다")
	end
end

Check.group("마왕의 무결성")

test("아무 판 400개 × 모든 습격: 예산·선언 절반·선언문의 사실", function(t)
	local rng = P.Rng.new(2024)
	local plans = 0
	local primaries = {}
	for trial = 1, 400 do
		local mode = if trial % 8 == 0 then "king" else "quick"
		local board, rules, players = randomBoard(rng, mode)
		local read = Director.read(board)
		t.eq(read.players, players, "읽은 사람 수")
		local d = Director.newRun()
		local firstRun = trial % 3 == 0
		local towers = { "arrow", "cannon", "magic", "sniper" }
		local memory = { name = "시험" .. trial, runs = trial % 4, wins = 0, openers = {}, mains = {} }
		for _ = 1, trial % 6 do
			table.insert(memory.openers, towers[ri(rng, 1, 2)])
			table.insert(memory.mains, towers[ri(rng, 1, 4)])
		end
		for wave = 1, rules.waves do
			local seed = trial * 100 + wave
			local extra = {
				firstRun = firstRun,
				opening = if wave == 1 then memory else nil,
				seed = if wave == 2 and trial % 2 == 0 then { name = memory.name, tower = "cannon" } else nil,
				lastLeaks = if trial % 5 == 0 then { grunt = 3, runner = 1 } else {},
				lastDeclared = { "grunt" },
				runLeaks = if trial % 5 == 0 then { grunt = 3, runner = 1 } else {},
			}
			local plan = Director.compose(d, rules, wave, read, seed, extra)
			local again = Director.compose(d, rules, wave, read, seed, extra)
			t.eq(again.units, plan.units, "같은 판·같은 씨앗이면 같은 선언")
			t.eq(again.text, plan.text, "같은 글")
			checkPlan(t, string.format("[%d/%s/습격%d]", trial, mode, wave), board, rules, players, wave, plan, firstRun, memory)
			Director.commit(d, plan)
			plans += 1
			primaries[plan.primary] = (primaries[plan.primary] or 0) + 1
		end
	end
	t.ok(plans >= 2000, "선언 " .. plans .. "개")
	local kinds = 0
	for _ in primaries do
		kinds += 1
	end
	t.ok(kinds >= 4, "판에 따라 주력이 달라진다(" .. kinds .. "종)")
end)

test("판을 읽는다: 한 탑에 몰면 그 탑이 약한 유닛을 보낸다", function(t)
	local hits, total = 0, 0
	for _, tower in { "arrow", "cannon", "magic", "sniper" } do
		for seed = 1, 10 do
			local rules = Mods.resolve("quick", {})
			local board = Board.new(rules)
			Board.addPlayer(board, 1, 2000)
			for cell, s in table.clone(board.grid) do
				if s.kind ~= "wall" then
					Board.sell(board, 1, cell)
				end
			end
			for row = 1, 3 do
				Board.place(board, 1, tower, Grid.index(board.g, 7, row))
				Board.place(board, 1, tower, Grid.index(board.g, 8, row))
			end
			local read = Director.read(board)
			t.eq(read.top, tower, "가장 많이 투자한 탑")
			local plan = Director.compose(Director.newRun(), rules, 3, read, seed, {})
			total += 1
			if (rules.resist[plan.primary][tower] or 1) < 1 then
				hits += 1
			end
			t.eq(plan.top, tower, "선언이 그 탑을 짚는다")
		end
	end
	t.ok(hits >= total * 0.9, string.format("주력이 그 탑에 강하다 %d/%d", hits, total))
end)

test("선언 = 실행: 굳은 선언과 똑같은 순서로 나온다(로봇 네 종류 × 씨앗 12)", function(t)
	local raids = 0
	for _, bot in { "relaxed", "normal", "calc", "ignore" } do
		for seed = 1, 12 do
			local game = Runner.play(P, { seed = seed, bots = { bot }, runs = seed % 2 })
			t.ok(game.honest, bot .. " 씨앗 " .. seed .. ": " .. tostring(game.honestNote))
			raids += #game.plans
		end
	end
	for seed = 1, 6 do
		local game = Runner.play(P, { seed = seed, bots = { "normal", "calc", "relaxed", "ignore" }, runs = 1 })
		t.ok(game.honest, "네 명 씨앗 " .. seed .. ": " .. tostring(game.honestNote))
		raids += #game.plans
	end
	t.ok(raids >= 150, "습격 " .. raids .. "번")
end)

Check.group("재미의 대리 지표(씨앗을 줄인 빠른 확인. 정식 표는 tools/funmetrics.sh)")

test("씨앗 6개: 흔들리지 않아야 하는 줄은 모두 합격이다", function(t)
	local rows = Fun.measure(P, 6)
	t.eq(#rows, 16, "표의 줄 수")
	local must = {
		"첫 보상까지",
		'첫 "내 행동',
		"첫 카드까지",
		"분당 보상",
		"선언 = 실행",
		"상성 탑을 살 수",
		"쓸모없는 3장",
		"기억 조각",
		"읽기가 살아",
	}
	for _, fragment in must do
		local found = false
		for _, row in rows do
			if string.find(row.name, fragment, 1, true) then
				found = true
				t.ok(row.pass, row.name .. ": " .. row.value)
			end
		end
		t.ok(found, "표에 줄이 있다: " .. fragment)
	end
end)
