-- 처음부터 끝까지: 흉내 엔진 위에서 서버와 화면을 함께 돌린다.

local Check = require("../harness/Check")
local Play = require("../harness/Play")
local test = Check.test
local Sim = Check.Sim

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
	t.eq(client:state().castle, 20, "성 체력이 돌아왔다")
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
	-- 아무도 '다시'를 누르지 않으면 새 판은 열리지 않는다(켜 두기만 한 판이 저절로 되풀이되지 않는다).
	local id = client:state().id
	sim:run(40)
	t.eq(client:state().id, id, "40초를 기다려도 결과 화면 그대로")
	local runs = entry.profile.runs
	client:click(Play.HUD .. "Result.Again")
	t.ok(
		sim:runUntil(function()
			return client:state().id ~= id
		end, 5),
		"'다시'를 누르면 새 판"
	)
	t.eq(entry.profile.runs, runs, "판 수는 그대로")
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

Check.group("화면 준비·재접속·가만히 있기")

test(
	"새 판은 누군가의 화면이 준비될 때까지 0틱에서 기다린다(준비가 0~5초 늦어도 첫 장면을 놓치지 않는다)",
	function(t)
		for _, delay in { 0, 1.5, 3, 5 } do
			local sim = t.sim({
				patch = function(Config)
					Config.SEED = 7
				end,
			})
			sim:startServer({ store = Sim.newStore("ok") })
			local client = sim:addClient({ scripts = false })
			sim:run(1 + delay) -- 저장 자료는 0.1초면 온다. 그 뒤로 화면(스크립트)이 delay 초 늦게 뜬다.
			local label = "지연 " .. delay .. "초: "
			t.eq(Play.slotOf(sim, client), 1, label .. "자리는 이미 받았다")
			t.eq(Play.match(sim).tick, 0, label .. "화면이 뜨기 전에는 판이 가지 않는다")
			t.eq(#(sim.engine.funnel or {}), 0, label .. "첫걸음 기록도 아직 없다")
			client:startScripts()
			t.ok(
				sim:runUntil(function()
					return client:state().live
				end, 3),
				label .. "화면이 판을 받았다"
			)
			local m = Play.match(sim)
			t.ok(m.tick <= 5, label .. "화면이 뜬 때 판은 막 시작했다(틱 " .. m.tick .. ")")
			t.eq(client:state().wave, 0, label .. "정찰대부터 본다")
			t.eq(m.board.castle, m.rules.board.castleHp, label .. "성은 아직 맞지 않았다")
			local log = sim.engine.funnel or {}
			t.eq(#log, 1, label .. "첫걸음 1단계는 화면이 뜬 때 적는다")
			t.eq(log[1] and log[1].step, 1, label .. "1단계")
			-- 화면이 뜬 뒤 3초 안에 첫 보상(처치)을 본다.
			local kills = 0
			local Signal = client:require("ReplicatedStorage.Client.ClientState").event
			Signal:Connect(function(event)
				if event[1] == "kill" then
					kills += 1
				end
			end)
			sim:run(4)
			t.ok(kills >= 1, label .. "화면이 뜬 뒤 4초 안에 첫 처치를 본다")
		end
	end
)

test("화면이 끝내 준비되지 않아도 15초 뒤에는 판이 간다", function(t)
	local sim = t.sim({})
	sim:startServer({ store = Sim.newStore("ok") })
	local client = sim:addClient({ scripts = false })
	sim:run(14)
	t.eq(Play.slotOf(sim, client), 1, "자리를 받았다")
	t.eq(Play.match(sim).tick, 0, "14초까지는 기다린다")
	sim:run(3)
	t.ok(Play.match(sim).tick > 0, "15초가 지나면 시작한다")
end)

test(
	"첫걸음 3·6단계는 내가 놓은 탑이 잡았을 때만 적는다(처음부터 있던 탑의 처치는 세지 않는다)",
	function(t)
		local sim, client = Play.start(t, { data = Play.easy })
		sim:run(6) -- 시작 화살탑이 정찰대를 잡는다. 나는 아무것도 하지 않았다.
		local m = Play.match(sim)
		t.ok(next(m.board.kills) ~= nil, "시작 탑이 이미 잡았다")
		local steps = {}
		for _, row in sim.engine.funnel or {} do
			steps[row.step] = true
		end
		t.eq(steps[1], true, "1단계(화면 준비)")
		t.eq(steps[3], nil, "남의 처치로는 3단계를 적지 않는다")
		t.eq(steps[2], nil, "아직 놓지 않았다")
	end
)

test("첫걸음 3단계는 탑의 주인에게만 적는다(옆 사람의 처치로 내 기록이 서지 않는다)", function(t)
	local sim, clients = Play.start(t, { count = 2, data = Play.easy })
	sim:run(0.5)
	t.ok(Play.autoplay(sim, { clients[1] }), "첫 사람만 두는 한 판")
	local mine, theirs = {}, {}
	for _, row in sim.engine.funnel or {} do
		if row.player == clients[1].serverPlayer then
			mine[row.step] = true
		elseif row.player == clients[2].serverPlayer then
			theirs[row.step] = true
		end
	end
	t.eq(mine[3], true, "탑을 놓은 사람은 첫 처치가 적힌다")
	t.eq(theirs[1], true, "옆 사람도 화면은 준비됐다")
	t.eq(theirs[3], nil, "옆 사람은 탑을 놓지 않았으니 첫 처치가 없다")
	t.eq(theirs[6], nil, "옆 사람은 첫 받아침도 없다")
end)

test("앞자리가 나간 뒤에도 결과 화면의 조각 수가 맞게 온다", function(t)
	local sim, clients = Play.start(t, { count = 2, data = Play.easy })
	sim:run(0.5)
	Play.cmd(clients[2], "place", "arrow", 8 + 16)
	sim:run(0.3)
	sim:removeClient(clients[1]) -- 자리 1이 빈다. 자리 2만 남는다.
	sim:run(0.5)
	t.eq(Play.slotOf(sim, clients[2]), 2, "둘째 자리 그대로")
	t.ok(Play.autoplay(sim, { clients[2] }), "결과 화면까지")
	sim:run(0.5)
	local entry = Play.entryOf(sim, clients[2])
	local result = clients[2]:state().result
	t.ok(result ~= nil, "결과를 받았다")
	t.ok(entry.profile.shards > 0, "서버가 조각을 줬다")
	t.eq(result.shards, entry.profile.shards, "화면의 조각 수가 서버와 같다(0 으로 나오지 않는다)")
	t.ok(clients[2]:sees("기억 조각 +" .. entry.profile.shards), "화면 글")
end)

test(
	"나갔다 들어와도 골드가 불지 않는다: 나갈 때의 골드와 탑을 돌려받고, 지원군 보상은 한 번뿐",
	function(t)
		local sim, first = Play.start(t, {})
		Play.autoplay(sim, { first }, { timeout = 30 })
		local late = sim:addClient({ userId = 4242, name = "Late" })
		sim:runUntil(function()
			return late:state().live and late:state().you == 2
		end, 10)
		sim:run(0.3)
		local m = Play.match(sim)
		local bonus = m.board.gold[2]
		t.ok(bonus >= 60, "늦게 온 사람의 지원군 보상 " .. bonus)
		Play.untilPhase(sim, "prep", 90)
		local cell
		for index = 1, m.board.g.cells do
			if Play.shared(sim, "Sim.Board").canPlace(m.board, 2, "arrow", index) then
				cell = index
				break
			end
		end
		Play.cmd(late, "place", "arrow", cell)
		sim:run(0.3)
		t.eq(m.board.grid[cell] and m.board.grid[cell].owner, 2, "탑을 지었다")
		local gold = m.board.gold[2]
		sim:removeClient(late)
		sim:run(1)
		t.eq(m.board.grid[cell].owner, 0, "나간 사람의 탑은 주인 없이 남는다")
		-- 같은 사람이 다시 들어온다.
		local back = sim:addClient({ userId = 4242, name = "Late" })
		t.ok(
			sim:runUntil(function()
				return back:state().live and back:state().you ~= 0
			end, 10),
			"다시 자리를 받았다"
		)
		sim:run(0.3)
		local slot = Play.slotOf(sim, back)
		t.ok(
			m.board.gold[slot] <= gold + 30,
			string.format(
				"골드는 나갈 때(%d)에서 이어진다: %d (지원군 보상 %d 을 다시 받지 않는다)",
				gold,
				m.board.gold[slot],
				bonus
			)
		)
		t.ok(m.board.gold[slot] < gold + bonus, "보상을 두 번 받지 않았다")
		t.eq(m.board.grid[cell].owner, slot, "내 탑의 주인이 돌아왔다")
		t.ok(not back:state().seats[slot].free, "공짜 대포도 다시 주지 않는다")
	end
)

test(
	"가만히 있는 사람은 조각을 받지 못하고, 결과 화면은 누군가 누를 때까지 넘어가지 않는다",
	function(t)
		local sim, clients = Play.start(t, { count = 2, data = Play.hard })
		-- 첫째만 한다. 둘째는 한 번도 누르지 않는다.
		t.ok(Play.autoplay(sim, { clients[1] }, { timeout = 400 }), "결과 화면까지")
		sim:run(0.5)
		local active, idle = Play.entryOf(sim, clients[1]), Play.entryOf(sim, clients[2])
		t.ok(active.profile.shards >= 20, "한 사람은 조각을 받는다: " .. active.profile.shards)
		t.eq(idle.profile.shards, 0, "한 번도 누르지 않은 사람은 0")
		t.eq(idle.profile.runs, 0, "판 수에도 넣지 않는다")
		t.eq(clients[2]:state().result.shards, 0, "화면에도 0")
		local id = clients[1]:state().id
		sim:run(30)
		t.eq(clients[1]:state().id, id, "아무도 누르지 않으면 새 판이 열리지 않는다")
	end
)

test("준비의 끝 4초에 '선언이 굳었다'고 알리고, 그 뒤로는 화면의 선언도 바뀌지 않는다", function(t)
	local sim, client = Play.start(t, {})
	Play.untilPhase(sim, "card", 60)
	sim:run(0.2)
	Play.input(client).card(1)
	Play.untilPhase(sim, "prep", 30)
	sim:run(0.5)
	local m = Play.match(sim)
	t.eq(client:state().frozen, false, "준비의 앞부분은 굳지 않았다")
	t.ok(not client:sees("선언이 굳었다"), "아직 알림 없음")
	t.ok(
		sim:runUntil(function()
			return m.frozen
		end, 8),
		"굳는다"
	)
	sim:run(0.3)
	t.eq(m.phase, "prep", "아직 준비 중")
	t.ok(m.timer <= 40 and m.timer >= 30, "남은 시간 4초쯤(틱 " .. m.timer .. ")")
	t.eq(client:state().frozen, true, "화면도 안다")
	t.ok(client:sees("선언이 굳었다"), "알림 글")
	local text = client:state().plan.text
	m.board.gold[1] = 500
	local Board = Play.shared(sim, "Sim.Board")
	local built = 0
	for cell = 1, m.board.g.cells do
		if built < 3 and Board.canPlace(m.board, 1, "sniper", cell) then
			Play.cmd(client, "place", "sniper", cell)
			sim:run(0.2)
			built += 1
		end
	end
	t.eq(built, 3, "저격탑 셋을 지었다")
	t.eq(client:state().plan.text, text, "굳은 선언은 그대로")
	Play.untilPhase(sim, "raid", 10)
	sim:run(0.2)
	t.eq(client:state().frozen, true, "습격 중에도 굳은 선언을 본다")
	-- 늦게 들어온 사람도 굳었는지 안다.
	local late = sim:addClient({})
	sim:runUntil(function()
		return late:state().live
	end, 10)
	t.eq(late:state().frozen, true, "늦게 온 화면도 안다")
end)
