-- 저장(영구 성장)과 꾸미기 가게.

local serde = require("@lune/serde")

local Check = require("../harness/Check")
local Play = require("../harness/Play")
local Sim = Check.Sim
local test = Check.test

local function saved(store, userId)
	local raw = store.data["u_" .. userId]
	return raw and serde.decode("json", raw)
end

local function put(store, userId, profile)
	store.data["u_" .. userId] = serde.encode("json", profile)
end

local function veteran()
	return {
		v = 1,
		runs = 7,
		wins = 3,
		shards = 500,
		earned = 900,
		tree = { gold = 2, dmg = 1 },
		openers = { "cannon", "cannon", "arrow", "cannon" },
		mains = { "sniper", "sniper", "cannon" },
		guide = true,
		frame = "iron",
		seconds = 1200,
	}
end

Check.group("저장")

test("판이 끝나면 조각·나무·버릇이 저장되고, 새 서버에서 그대로 이어진다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = Play.start(t, { store = store, data = Play.easy })
	t.eq(store.gets, 1, "접속할 때 한 번 읽는다")
	t.eq(store.name, "DemonBoard_v1", "저장소 이름")
	t.ok(Play.autoplay(sim, { client }), "한 판")
	sim:run(0.3)
	client:click(Play.HUD .. "Result.Node_gold.Buy")
	sim:run(0.3)
	local profile = Play.entryOf(sim, client).profile
	local shards = profile.shards
	t.ok(shards > 0, "조각이 남았다")
	sim:removeClient(client)
	sim:run(2)
	t.ok(store.sets >= 1, "나갈 때 쓴다")
	local data = saved(store, client.userId)
	t.eq(data.shards, shards, "조각")
	t.eq(data.tree, { gold = 1 }, "나무")
	t.eq(data.runs, 1, "판 수")
	t.eq(data.wins, 1, "승리")
	t.eq(#data.openers, 1, "첫 수가 적혔다")
	t.eq(sim:shutdownServer(), true, "서버가 제때 닫힌다")

	-- 새 서버.
	local sim2, again = Play.start(t, { store = store, client = { userId = client.userId, name = client.name } })
	sim2:run(0.3)
	local state = again:state()
	t.eq(state.profile.shards, shards, "조각이 이어진다")
	t.eq(state.tree.gold, 1, "나무가 판에 든다")
	t.eq(state.gold, 40, "시작 골드 +10")
	t.eq(state.firstRun, false, "첫 판이 아니다")
	t.eq(state.seats[1].free, nil, "공짜 대포는 처음 온 사람만")
	local m = Play.match(sim2)
	t.eq(m.rules.econ.startGold, 40, "서버의 규칙에도 들었다")
end)

test("다시 온 사람에게 마왕은 지난 판의 버릇을 말한다(저장된 기록 그대로)", function(t)
	local store = Sim.newStore("ok")
	put(store, 1001, veteran())
	local sim, client = Play.start(t, { store = store })
	Play.autoplay(sim, { client }, { timeout = 40 })
	local m = Play.match(sim)
	local plan = m.plans[1] or m.plan
	t.ok(plan ~= nil, "첫 선언")
	t.ok(string.find(plan.text, "8", 1, true) ~= nil, "여덟 번째 판이라고 말한다: " .. plan.text)
	t.ok(string.find(plan.text, "대포", 1, true) ~= nil, "첫 수 버릇(대포 4판 중 3판): " .. plan.text)
	t.ok(string.find(plan.text, "3", 1, true) ~= nil, "횟수")
	t.eq(m.rules.econ.startGold, 50, "나무: 시작 골드 2칸")
	t.eq(client:find(Play.HUD .. "Guide").Visible, false, "안내를 이미 본 사람에게는 안 뜬다")
	t.eq(#(sim.engine.funnel or {}), 0, "다시 온 사람의 첫걸음 단계는 분석에 적지 않는다")
end)

test("깨진 저장 자료는 고쳐서 읽는다", function(t)
	local store = Sim.newStore("ok")
	put(store, 1001, {
		v = 1,
		runs = -5,
		wins = "many",
		shards = 1e300,
		tree = { gold = 99, nope = 3, dmg = 1.7 },
		openers = { "cannon", "wall", "laser", 5 },
		mains = "x",
		frame = "gold",
	})
	local sim, client = Play.start(t, { store = store })
	local profile = Play.entryOf(sim, client).profile
	t.eq(profile.runs, 0, "음수 판 수")
	t.eq(profile.wins, 0, "글자 승리")
	t.ok(profile.shards <= 1e12, "터무니없는 조각")
	t.eq(profile.tree.gold, 3, "나무의 단계는 한도까지")
	t.eq(profile.tree.nope, nil, "없는 칸")
	t.eq(profile.tree.dmg, 1, "소수 단계")
	t.eq(profile.openers, { "cannon" }, "없는 탑과 벽은 뺀다")
	t.eq(profile.mains, {}, "모양이 틀린 목록")
	t.eq(profile.frame, "iron", "가지지 않은 꾸미기는 기본으로")
end)

test("불러오기에 실패하면 저장하지 않는다(옛 자료를 덮어쓰지 않는다)", function(t)
	local store = Sim.newStore("ok")
	put(store, 1001, veteran())
	store.mode = "failing"
	t.allowWarnings = true
	local sim, client = Play.start(t, { store = store, data = Play.hard })
	sim:run(0.5)
	t.eq(client:state().saveOk, false, "화면이 안다")
	t.ok(client:find(Play.HUD .. "SaveWarning").Visible, "저장 안 됨 표시")
	t.eq(client:state().you, 1, "놀 수는 있다")
	store.mode = "ok"
	t.ok(Play.autoplay(sim, { client }, { idle = true }), "한 판을 끝내 조각을 받는다(저장할 것이 생긴다)")
	sim:run(0.5)
	t.ok(Play.entryOf(sim, client).profile.shards >= 20, "조각")
	sim:removeClient(client)
	sim:run(3)
	t.eq(sim:shutdownServer(), true, "서버 닫기")
	t.eq(store.sets, 0, "한 번도 쓰지 않는다")
	t.eq(saved(store, 1001).shards, 500, "옛 자료가 그대로다")
end)

test("저장소를 열 수 없으면(게시 전의 스튜디오) 읽지도 쓰지도 않고 판은 돈다", function(t)
	local store = Sim.newStore("noaccess")
	t.allowWarnings = true
	local sim, client = Play.start(t, { store = store, data = Play.hard })
	t.ok(Play.autoplay(sim, { client }, { idle = true }), "한 판이 끝까지 간다")
	sim:removeClient(client)
	sim:run(2)
	t.eq(sim:shutdownServer(), true, "서버 닫기")
	t.eq(store.sets, 0, "쓰기 요청 없음")
	t.eq(store.gets, 0, "읽기 요청 없음")
end)

test("저장이 한두 번 실패해도 다시 해 보고, 서버가 닫힐 때 남은 사람도 저장한다", function(t)
	local store = Sim.newStore("ok")
	t.allowWarnings = true
	local sim, clients = Play.start(t, { store = store, count = 2, data = Play.hard })
	t.ok(Play.autoplay(sim, clients, { idle = true }), "한 판")
	sim:run(0.3)
	store.failNext = 2
	sim:removeClient(clients[1])
	sim:run(8)
	t.ok(saved(store, clients[1].userId) ~= nil, "두 번 실패하고 다시 해서 저장했다")
	t.eq(saved(store, clients[2].userId), nil, "남은 사람은 아직")
	t.eq(sim:shutdownServer(), true, "서버가 제때 닫힌다")
	t.ok(saved(store, clients[2].userId).shards >= 20, "닫힐 때 저장")
end)

test("자동 저장: 바뀐 것이 있을 때만, 같은 사람 자료는 1분쯤마다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = Play.start(t, { store = store, data = Play.hard })
	sim:run(5)
	t.ok(Play.autoplay(sim, { client }, { idle = true }), "한 판")
	local wrote = sim:runUntil(function()
		return store.sets >= 1
	end, 130)
	t.ok(wrote, "판이 끝난 뒤 자동 저장")
	sim:run(200)
	t.ok(
		store.minInterval >= 55 or store.sets <= 1,
		string.format("너무 자주 쓰지 않는다(가장 짧은 간격 %.1f초)", store.minInterval)
	)
end)

Check.group("꾸미기 가게")

local PASS = { ember = 601, gold = 602 }

local function withPasses(Config)
	for _, def in Config.Cosmetics do
		if PASS[def.id] then
			def.passId = PASS[def.id]
		end
	end
end

local function finish(sim, client, passId, purchased)
	local market = sim.server.dm:GetService("MarketplaceService")
	sim.engine:fire(market, "PromptGamePassPurchaseFinished", sim.engine:wrap(client.serverPlayer), passId, purchased)
end

test("게임 패스 번호가 0이면 가게가 보이지 않고 살 수도 없다", function(t)
	local sim, client = Play.start(t, { studio = false, data = Play.hard })
	Play.autoplay(sim, { client }, { idle = true })
	sim:run(0.3)
	t.ok(client:find(Play.HUD .. "Result").Visible, "결과 화면")
	t.eq(client:find(Play.HUD .. "Result.Shop").Visible, false, "가게 줄이 없다")
	Play.cmd(client, "buy", "ember")
	Play.cmd(client, "equip", "ember")
	sim:run(0.5)
	t.eq(#sim.engine.prompts, 0, "구매 창 요청 없음")
	t.eq(Play.entryOf(sim, client).profile.frame, "iron", "못 쓴다")
end)

test("게임 패스를 사면 로블록스에 확인한 뒤에 주고, 겉모습(판 테두리)만 바뀐다", function(t)
	local sim, client = Play.start(t, { studio = false, patch = withPasses, data = Play.hard })
	Play.autoplay(sim, { client }, { idle = true })
	sim:run(0.3)
	-- 판이 끝난 때의 규칙(이 판에 고른 카드까지 든 것)을 적어 두고, 구매 뒤와 견준다.
	local rulesBefore = serde.encode("json", Play.match(sim).rules.towers)
	t.ok(client:find(Play.HUD .. "Result.Shop").Visible, "가게 줄이 보인다")
	t.ok(client:sees("불씨 테두리 (구매)"), "살 수 있는 것")
	t.eq(client:click(Play.HUD .. "Result.Shop.Frame_ember"), true, "누른다")
	sim:run(0.3)
	t.eq(#sim.engine.prompts, 1, "구매 창을 띄운다")
	t.eq(sim.engine.prompts[1].passId, PASS.ember, "어느 게임 패스인지")
	finish(sim, client, PASS.ember, false)
	sim:run(0.5)
	t.eq(client:state().passes.ember, nil, "취소하면 주지 않는다")
	-- 샀다는 신호만 꾸며 보낸 경우.
	finish(sim, client, PASS.ember, true)
	sim:run(10)
	t.eq(client:state().passes.ember, nil, "로블록스가 안 가졌다고 하면 주지 않는다")
	-- 정말 샀다.
	sim.engine.ownedPasses[client.userId] = { [PASS.ember] = true }
	finish(sim, client, PASS.ember, true)
	sim:run(1)
	t.eq(client:state().passes.ember, true, "받았다")
	t.eq(client:click(Play.HUD .. "Result.Shop.Frame_ember"), true, "쓴다")
	sim:run(0.5)
	t.eq(Play.entryOf(sim, client).profile.frame, "ember", "쓰는 중")
	local line = client:find("DemonBoard.Area.FrameLine")
	t.near(line.Color.R * 255, 196, 1, "판 테두리 색이 바뀌었다")
	Play.cmd(client, "equip", "gold")
	sim:run(0.5)
	t.eq(Play.entryOf(sim, client).profile.frame, "ember", "안 산 것은 못 쓴다")
	t.eq(serde.encode("json", Play.match(sim).rules.towers), rulesBefore, "규칙 수치는 그대로(돈으로 세지지 않는다)")
end)

test("저장은 고쳐 쓰기(UpdateAsync)로 하고, 저장소의 자료가 더 앞서 있으면 덮어쓰지 않는다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = Play.start(t, { store = store, data = Play.easy })
	t.ok(Play.autoplay(sim, { client }), "한 판")
	sim:run(0.3)
	-- 그사이 다른 서버가 더 뒤의 자료를 저장했다고 하자(판 수와 받은 조각이 더 많다).
	local profile = Play.entryOf(sim, client).profile
	local ahead = veteran()
	ahead.shards = 999
	ahead.runs = profile.runs + 3
	ahead.earned = profile.earned + 500
	put(store, client.userId, ahead)
	local kept = store.kept or 0
	sim:removeClient(client)
	sim:run(3)
	t.ok((store.kept or 0) > kept, "뒤로 가는 저장은 버렸다")
	local data = saved(store, client.userId)
	t.eq(data.runs, profile.runs + 3, "더 앞선 자료가 그대로 남았다")
	t.eq(data.shards, 999, "조각도 그대로")
	-- 보통 때는 그대로 쓴다.
	local store2 = Sim.newStore("ok")
	local sim2, client2 = Play.start(t, { store = store2, data = Play.easy })
	t.ok(Play.autoplay(sim2, { client2 }), "한 판")
	sim2:removeClient(client2)
	sim2:run(3)
	t.eq(saved(store2, client2.userId).runs, 1, "앞선 자료가 없으면 저장된다")
	t.eq(store2.kept or 0, 0, "버린 저장 없음")
end)
