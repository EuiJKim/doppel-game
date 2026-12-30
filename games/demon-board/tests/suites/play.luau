-- 처음부터 끝까지: 흉내 엔진 위에서 서버와 화면을 함께 돌린다.

local Check = require("../harness/Check")
local Play = require("../harness/Play")
local test = Check.test

Check.group("한 판")

test("혼자: 들어오면 판이 이미 싸우고 있고, 추천을 따르면 결과 화면까지 간다", function(t)
	local sim, client = Play.start(t, {})
	local state = client:state()
	t.eq(state.you, 1, "첫 자리")
	t.eq(state.phase, "raid", "정찰대와 싸우는 중")
	t.eq(state.wave, 0, "정찰대")
	t.ok(next(state.grid) ~= nil, "시작 판에 벽과 탑이 있다")
	t.eq(state.firstRun, true, "처음 온 사람의 판")
	t.eq(client:state().seats[1].free, "cannon", "공짜 대포")
	t.ok(client:sees("공짜 대포"), "처음 안내가 떠 있다")
	local done = Play.autoplay(sim, { client })
	t.ok(done, "결과 화면까지")
	sim:run(0.3)
	local m = Play.match(sim)
	t.ok(m.result ~= nil, "결과가 있다")
	t.ok(client:state().result ~= nil, "화면도 결과를 받았다")
	t.eq(client:state().result.won, m.result.won, "이겼는지가 같다")
	t.ok(client:find(Play.HUD .. "Result").Visible, "결과 창")
	t.ok(Play.sameGrid(sim, client), "화면의 판이 서버와 같다")
	t.eq(client:state().castle, m.board.castle, "성 체력이 같다")
end)

test("이기는 판: 부관을 막으면 승리가 적히고 조각을 받고, '다시'를 누르면 3초 안에 새 판", function(t)
	local sim, client = Play.start(t, { data = Play.easy })
	t.ok(Play.autoplay(sim, { client }), "결과 화면까지")
	sim:run(0.3)
	local m = Play.match(sim)
	t.eq(m.result.won, true, "이겼다")
	t.eq(m.result.wave, 5, "다섯째 습격까지")
	local entry = Play.entryOf(sim, client)
	t.eq(entry.profile.wins, 1, "승리 1")
	t.eq(entry.profile.runs, 1, "한 판")
	t.ok(entry.profile.shards >= 5 * 8 + 30, "조각: 습격 다섯 + 승리")
	t.eq(client:state().result.shards, entry.profile.shards, "화면에 뜬 조각 수")
	t.eq(client:state().profile.shards, entry.profile.shards, "저장 자료도 화면에 왔다")
	t.ok(client:sees("막아냈다"), "승리 글")
	t.ok(client:sees("기억 조각 +"), "조각 글")
	local goal = client:text(Play.HUD .. "Result.Goal")
	t.ok(#goal > 0, "다음 목표 한 줄: " .. goal)
	local stats = sim.server.dm:GetService("Players"):FindFirstChild(client.name):FindFirstChild("leaderstats")
	t.eq(stats:FindFirstChild("승리").Value, 1, "순위표")
	-- 나무를 하나 찍는다.
	t.eq(client:click(Play.HUD .. "Result.Node_gold.Buy"), true, "시작 골드 칸")
	sim:run(0.3)
	t.eq(entry.profile.tree.gold, 1, "찍혔다")
	t.ok(entry.profile.shards < client:state().result.shards, "조각이 빠졌다")
	-- 다시.
	local id = client:state().id
	t.eq(client:click(Play.HUD .. "Result.Again"), true, "다시 단추")
	local again = sim:runUntil(function()
		return client:state().id ~= id and client:state().phase == "raid"
	end, 3)
	t.ok(again, "3초 안에 다음 판이 시작된다")
	t.eq(client:state().wave, 0, "새 판의 정찰대")
	t.eq(client:state().castle, 10, "성 체력이 돌아왔다")
	t.eq(client:state().firstRun, false, "이제 첫 판이 아니다")
	t.eq(client:state().gold, 40, "나무의 시작 골드 +10 이 들었다")
	t.eq(client:find(Play.HUD .. "Result").Visible, false, "결과 창이 닫혔다")
end)

test(
	"처음 온 사람의 일곱 단계를 한 번씩, 차례대로 분석에 적는다(다시 온 사람은 적지 않는다)",
	function(t)
		local sim, client = Play.start(t, { data = Play.easy })
		t.ok(Play.autoplay(sim, { client }), "한 판")
		sim:run(0.5)
		local log = sim.engine.funnel or {}
		local steps = {}
		for _, row in log do
			table.insert(steps, row.step)
			t.eq(row.player, client.serverPlayer, "그 사람의 기록")
		end
		t.eq(
			table.concat(steps, " "),
			"1 2 3 4 5 6",
			"조작 가능 → 첫 놓기 → 첫 처치 → 첫 카드 → 첫 선언 → 첫 받아침"
		)
		t.eq(log[6].name, "첫 받아침", "단계 이름")
		t.eq(client:click(Play.HUD .. "Result.Node_gold.Buy"), true, "판 끝 강화 구매")
		sim:run(0.5)
		t.eq(#log, 7, "일곱째 단계")
		t.eq(log[7].step, 7, "일곱째 단계의 번호")
		-- 같은 사람이 한 판을 더 해도 다시 적지 않는다.
		client:click(Play.HUD .. "Result.Again")
		sim:run(4)
		t.ok(Play.autoplay(sim, { client }), "둘째 판")
		sim:run(0.5)
		t.eq(#sim.engine.funnel, 7, "한 단계는 한 번만")
	end
)

test("지는 판: 성이 무너지면 그 자리에서 결과가 뜨고, 진 판에도 조각 20 이상", function(t)
	local sim, client = Play.start(t, { data = Play.hard })
	t.ok(Play.autoplay(sim, { client }, { idle = true }), "결과 화면까지")
	sim:run(0.3)
	local m = Play.match(sim)
	t.eq(m.result.won, false, "졌다")
	t.eq(m.board.castle, 0, "성 체력 0")
	local entry = Play.entryOf(sim, client)
	t.ok(entry.profile.shards >= 20, "조각 " .. entry.profile.shards)
	t.eq(entry.profile.wins, 0, "승리 없음")
	t.eq(entry.profile.runs, 1, "한 판으로 센다")
	t.ok(client:sees("성이 무너졌다"), "패배 글")
	t.ok(client:sees("시작 골드"), "나무가 보인다")
	-- 아무도 '다시'를 누르지 않아도 15초 뒤에는 새 판이 열린다.
	local id = client:state().id
	t.ok(
		sim:runUntil(function()
			return client:state().id ~= id
		end, 17),
		"기다리면 새 판"
	)
end)

test("넷이서: 한 판을 함께 쓰고, 골드는 따로, 습격은 커진다", function(t)
	local sim, clients = Play.start(t, { count = 4 })
	sim:run(0.3)
	local m = Play.match(sim)
	for index, client in clients do
		t.eq(client:state().you, index, "자리 " .. index)
		t.eq(client:state().gold, m.board.gold[index], "내 골드")
	end
	t.eq(m.board.players, 4, "네 명")
	Play.cmd(clients[2], "place", "cannon", 8 + 16 * 1)
	sim:run(0.3)
	for _, client in clients do
		local s = client:state().grid[8 + 16]
		t.ok(s ~= nil and s.owner == 2, "2번이 놓은 대포가 모두에게 보인다")
	end
	t.eq(clients[2]:state().seats[2].free, nil, "공짜 대포를 썼다")
	t.eq(clients[1]:state().seats[1].free, "cannon", "남의 공짜 대포는 그대로")
	t.ok(Play.autoplay(sim, clients), "결과 화면까지")
	sim:run(0.3)
	m = Play.match(sim)
	t.ok(m.plans[1].budget > 96, "네 명의 예산")
	for index, client in clients do
		t.ok(client:state().result ~= nil, index .. "번 화면의 결과")
		t.ok(Play.sameGrid(sim, client), index .. "번 화면의 판이 서버와 같다")
		t.ok(Play.entryOf(sim, client).profile.shards >= 20, index .. "번의 조각")
	end
	-- 한 명만 '다시'를 눌러서는 바로 넘어가지 않는다.
	local id = clients[1]:state().id
	clients[1]:click(Play.HUD .. "Result.Again")
	sim:run(3)
	t.eq(clients[1]:state().id, id, "아직 같은 판")
	for index = 2, 4 do
		clients[index]:click(Play.HUD .. "Result.Again")
	end
	t.ok(
		sim:runUntil(function()
			return clients[1]:state().id ~= id
		end, 3),
		"모두 누르면 3초 안에 새 판"
	)
end)

test("마왕은 사람을 표시 이름으로만 부른다", function(t)
	local sim, client = Play.start(t, { client = { name = "login_name_77", displayName = "별이" } })
	t.ok(Play.autoplay(sim, { client }, { timeout = 60 }) == false, "첫 선언까지")
	local plan = Play.match(sim).plans[1] or Play.match(sim).plan
	t.ok(plan ~= nil, "첫 선언")
	t.ok(string.find(plan.text, "별이", 1, true) ~= nil, "표시 이름을 부른다: " .. plan.text)
	for _, text in client:visibleTexts() do
		t.ok(not string.find(text, "login_name_77", 1, true), "접속 이름은 어디에도 없다")
	end
end)

Check.group("들고 남")

test("늦게 들어온 사람은 판 전체를 한 번에 받고 바로 낄 수 있다", function(t)
	local sim, first = Play.start(t, {})
	Play.autoplay(sim, { first }, { timeout = 45 })
	local m = Play.match(sim)
	t.ok(m.wave >= 1, "첫 습격 뒤")
	local late = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return late:state().live and late:state().you == 2
		end, 10),
		"둘째 자리를 받았다"
	)
	sim:run(0.2)
	local state = late:state()
	m = Play.match(sim)
	t.ok(Play.sameGrid(sim, late), "판이 서버와 같다")
	t.eq(state.wave, m.wave, "몇째 습격인지")
	t.eq(state.phase, m.phase, "단계")
	t.eq(state.castle, m.board.castle, "성 체력")
	t.eq(state.cards, m.cards, "붙은 카드")
	t.ok(state.gold >= 60, "따라잡는 골드 " .. state.gold)
	t.eq(state.seats[2].free, "cannon", "공짜 대포")
	t.eq(first:state().seats[2] ~= nil, true, "먼저 온 사람에게도 보인다")
	Play.input(late).select("cannon")
	local advice = late:state().advice
	local cell = if advice and advice.action == "place" then advice.cell else 8 + 16
	Play.input(late).cell(cell)
	sim:run(0.3)
	t.eq(m.board.grid[cell] ~= nil and m.board.grid[cell].owner, 2, "늦게 온 사람이 지었다")
	-- 습격 중에 들어와도 적의 자리가 맞는다.
	Play.untilPhase(sim, "raid", 60)
	sim:run(3)
	local third = sim:addClient({})
	sim:runUntil(function()
		return third:state().live and third:state().you == 3
	end, 10)
	sim:run(1.2)
	t.eq(third:state().count, #Play.match(sim).board.enemies, "살아 있는 적의 수")
end)

test("중간에 나가도 판은 이어지고, 나간 사람의 탑은 남는다", function(t)
	local sim, clients = Play.start(t, { count = 2 })
	Play.cmd(clients[2], "place", "cannon", 8 + 16)
	sim:run(0.3)
	sim:removeClient(clients[2])
	sim:run(0.5)
	local m = Play.match(sim)
	t.eq(m.board.grid[8 + 16].owner, 0, "주인 없는 탑으로 남는다")
	t.eq(clients[1]:state().seats[2], nil, "자리 목록에서 빠졌다")
	t.eq(m.board.players, 1, "한 명")
	t.ok(Play.autoplay(sim, { clients[1] }), "남은 사람이 끝까지 간다")
	t.ok(Play.sameGrid(sim, clients[1]), "화면의 판이 서버와 같다")
end)

test("모두 나가면 판은 멈추고, 다음 사람은 새 판에서 시작한다", function(t)
	local sim, client = Play.start(t, {})
	Play.autoplay(sim, { client }, { timeout = 30 })
	local ticks = Play.stats(sim).ticks
	t.ok(ticks > 100, "판이 흘렀다")
	sim:removeClient(client)
	sim:run(5)
	t.ok(Play.stats(sim).ticks - ticks <= 2, "아무도 없으면 흐르지 않는다")
	local next = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return next:state().live and next:state().you == 1
		end, 10),
		"새 사람"
	)
	t.eq(next:state().wave, 0, "새 판의 정찰대부터")
	t.eq(Play.match(sim).tick < 50, true, "새 판")
end)

test("다섯째 사람은 구경만 한다", function(t)
	local sim, clients = Play.start(t, { count = 4 })
	local fifth = sim:addClient({})
	sim:runUntil(function()
		return fifth:state().live
	end, 10)
	sim:run(0.5)
	t.eq(fifth:state().you, 0, "자리가 없다")
	t.eq(fifth:find(Play.HUD .. "TowerBar").Visible, false, "탑 고르기 줄이 없다")
	local rejected = Play.stats(sim).rejected
	Play.cmd(fifth, "place", "wall", 8 + 16)
	sim:run(0.3)
	t.eq(Play.match(sim).board.grid[8 + 16], nil, "구경꾼은 못 짓는다")
	t.ok(Play.sameGrid(sim, fifth), "판은 보인다")
	t.ok(clients[1]:state().you == 1 and Play.stats(sim).rejected >= rejected, "다른 사람은 그대로")
end)

Check.group("화면의 흉내")

test("화면이 스스로 걷게 한 적의 자리가 서버와 한 칸 넘게 벌어지지 않는다", function(t)
	local sim, client = Play.start(t, {})
	local Motion = Play.shared(sim, "Sim.Motion")
	local worst, samples = 0, 0
	for _ = 1, 240 do
		sim:run(0.25)
		Play.autoplay(sim, { client }, { timeout = 0.25, every = 0.25 })
		local m = Play.match(sim)
		if m.phase == "result" then
			break
		end
		local state = client:state()
		for _, enemy in m.board.enemies do
			local mine = state.enemies[enemy.id]
			if mine then
				local sx, sy = Motion.position(m.board.g, enemy)
				local cx, cy = Motion.position(state.g, mine)
				worst = math.max(worst, math.abs(sx - cx) + math.abs(sy - cy))
				samples += 1
			end
		end
	end
	t.ok(samples > 300, "잰 수 " .. samples)
	t.ok(worst <= 1.0, string.format("가장 크게 벌어진 거리 %.2f칸", worst))
end)
