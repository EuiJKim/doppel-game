-- 저장과 불러오기. 로블록스의 저장소(DataStore)는 흉내 낸 것을 쓴다:
-- 값을 JSON 으로 바꿔 담고, 원하는 때에 실패하거나 느려지게 할 수 있다.

local serde = require("@lune/serde")

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test

local Bot = require("../harness/Bot")
local HUD = Bot.HUD
local serverModule, entryOf, start = Bot.serverModule, Bot.entryOf, Bot.start
local faceStage, targetsFolder, shrink = Bot.faceStage, Bot.targetsFolder, Bot.shrink

local function stored(store, userId)
	local raw = store.data["u_" .. userId]
	local saved = raw and serde.decode("json", raw) or nil
	if saved then
		-- 커지는 둘은 글자로 적는다. 견주려고 수로 되돌린다.
		saved.gold, saved.peak = tonumber(saved.gold), tonumber(saved.peak)
	end
	return saved
end

-- 시각에 따라 저절로 바뀌는 것(논 시간, 쌓인 짐)을 빼고 견준다. 짐의 저장은 field 묶음이 따로 본다.
local function withoutTime(profile)
	local copy = table.clone(profile)
	copy.seconds, copy.paceNow, copy.load, copy.loadAt = nil, nil, nil, nil
	copy.wear = math.floor(copy.wear) -- 활시위는 초 단위로 저장한다
	return copy
end

-- 성문 하나를 부수고 보스를 몇 마리 잡아 저장할 거리를 만든다.
local function playABit(t, sim, client, kills)
	faceStage(client, 1)
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			return client:state().profile.kills[1] >= (kills or 1)
		end, 300),
		"보스를 잡는다"
	)
	client:mouseUp()
	sim:run(0.5)
end

Check.group("저장")

test("나가면 저장되고, 새 서버에서 그대로 이어진다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = start(t, { store = store, patch = shrink(10) })
	local entry = entryOf(sim, client)
	t.eq(entry.saveOk, true, "저장소에서 읽었다")
	t.eq(store.gets, 1, "접속할 때 한 번 읽는다")
	t.eq(client:find(HUD .. "Toasts.SaveWarning").Visible, false, "저장 경고 없음")

	-- 강철 화살을 얻고 강화도 조금 한다
	faceStage(client, 1)
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			return client:state().profile.owned[2] == true
		end, 300),
		"강철 화살을 얻는다"
	)
	client:mouseUp()
	Bot.buyUpgrades(sim, client)
	sim:run(0.5)
	local before = sim.sched.now
	local profile = entry.profile
	t.ok(profile.gold >= 0 and profile.kills[1] >= 1, "진행이 있다")
	local snapshot = withoutTime(serverModule(sim, "PlayerService").get(sim.engine:wrap(client.serverPlayer)).profile)
	snapshot = serde.decode("json", serde.encode("json", snapshot)) -- 깊은 복사

	sim:removeClient(client)
	sim:run(1)
	local saved = stored(store, client.userId)
	t.ok(saved, "나갈 때 저장소에 쓴다")
	t.eq(withoutTime(saved), snapshot, "쓴 내용 = 서버가 들고 있던 자료")
	t.between(saved.seconds, math.floor(before) - 2, math.floor(before) + 1, "플레이 시간(초)도 쌓인다")
	t.eq(store.name, "ArrowGrow_v1", "저장소 이름")
	t.eq(
		serverModule(sim, "PlayerService").get(sim.engine:wrap(client.serverPlayer)),
		nil,
		"나간 사람의 자료는 서버에서 지운다"
	)

	-- 서버가 닫히고, 나중에 새 서버로 들어온다
	t.eq(sim:shutdownServer(), true, "서버가 제때 닫힌다")
	local sim2 = t.sim({ patch = shrink(10) })
	sim2:startServer({ store = store })
	local again = sim2:addClient({ userId = client.userId })
	t.ok(
		sim2:runUntil(function()
			return again:state() ~= nil
		end, 20),
		"다시 접속"
	)
	sim2:run(1)
	local state = again:state()
	t.eq(withoutTime(state.profile), snapshot, "진행이 그대로다")
	t.eq(state.saveOk, true, "저장 가능")
	t.eq(again:text(HUD .. "ArrowCard.ArrowName"):sub(1, #"2. 강철 화살"), "2. 강철 화살", "화면에 든 화살")
	t.eq(again.serverPlayer.leaderstats["화살"].Value, 2, "순위표")
	-- 부순 성문은 열린 채로, 보스가 바로 서 있다
	local targets = targetsFolder(again)
	t.eq(targets:FindFirstChild("Door1"), nil, "1번 문짝은 없다")
	t.ok(targets:FindFirstChild("Boss1"), "1번 보스가 서 있다")
	t.ok(targets:FindFirstChild("Door2"), "2번 문짝은 닫혀 있다")
	local session = entryOf(sim2, again).session
	t.eq(session.bossHp[1], 36, "보스 체력은 가득 찬 채로 시작")
	local Layout = Bot.layoutOf(again)
	t.near(again:position().X, Layout.stageX(2), 9, "가장 높은 화살의 성 앞에서 시작한다")
	t.near(again.serverCharacter.HumanoidRootPart.CFrame.Position.X, again:position().X, 0.5, "서버가 아는 자리도 같다")
	t.ok(again.world.dm:GetService("Workspace").CurrentCamera.CFrame.LookVector.Z < -0.9, "시점이 성 쪽을 본다")
	t.eq(session.gateHp[2], 390, "다음 성문도 가득 찬 채로")

	-- 이어서 플레이가 된다
	faceStage(again, 2)
	again:mouseDown()
	t.ok(
		sim2:runUntil(function()
			return again:state().profile.gates[2] == true
		end, 300),
		"강철 화살로 2번 성문을 부순다"
	)
	again:mouseUp()
end)

test("바뀐 것이 없으면 저장하지 않는다", function(t)
	local sim, client, store = start(t)
	local Layout = Bot.layoutOf(client)
	-- 돌아다니고, 창을 여닫는다(쏘면 활시위가 닳으므로 쏘지 않는다)
	client:moveTo(Layout.stageX(1), 0)
	sim:run(2)
	faceStage(client, 2)
	sim:run(2)
	client:keyPress(Sim.R.Enum.KeyCode.E)
	client:keyPress(Sim.R.Enum.KeyCode.K)
	sim:run(130) -- 자동 저장 시각을 두 번 지난다
	t.eq(store.sets, 0, "자동 저장이 쓰지 않는다")
	sim:removeClient(client)
	sim:run(2)
	t.eq(sim:shutdownServer(), true, "서버 닫기")
	t.eq(store.sets, 0, "나갈 때도 쓰지 않는다")
	t.eq(stored(store, client.userId), { v = 4 }, "저장소에는 잠그느라 만든 빈 자료뿐이다")
end)

test("자동 저장: 1분마다, 바뀐 것이 있을 때만", function(t)
	local sim, client, store = start(t)
	local entry = entryOf(sim, client)
	faceStage(client, 1)
	client:mouseDown()
	sim:run(0.3)
	t.eq(entry.dirty, true, "한 발만 쏴도 활시위가 닳아 저장할 것이 생긴다")
	sim:run(19.3)
	t.eq(store.sets, 0, "아직 쓰지 않았다")
	sim:runUntil(function()
		return store.sets >= 1
	end, 70)
	t.between(sim.sched.now, 59, 62, "1분쯤에 첫 자동 저장")
	client:mouseUp()
	sim:run(1)
	local first = stored(store, client.userId)
	t.ok(first and first.gates[1] == true, "자동 저장에 진행이 담긴다")

	-- 그 뒤 2분 동안 계속 플레이
	client:mouseDown()
	sim:run(120)
	client:mouseUp()
	t.between(store.sets, 2, 3, "3분 동안 세 번쯤")
	t.ok(
		store.minInterval >= 55,
		string.format("같은 사람 자료를 너무 자주 쓰지 않는다(가장 짧은 간격 %.1f초)", store.minInterval)
	)

	-- 멈추면 한 번 더 쓰고는 조용하다
	sim:run(61)
	local sets = store.sets
	sim:run(180)
	t.eq(store.sets, sets, "바뀐 것이 없으면 더 쓰지 않는다")
	t.eq(withoutTime(stored(store, client.userId)), withoutTime(entry.profile), "마지막 저장 = 지금 자료")
end, 65)

test(
	"저장소를 쓸 수 없는 곳(게시하지 않은 스튜디오)에서는 경고를 보여 주고 게임은 계속된다",
	function(t)
		t.allowWarnings = true
		local store = Sim.newStore("noaccess")
		local sim, client = start(t, { store = store })
		local entry = entryOf(sim, client)
		sim:run(1)
		t.eq(entry.saveOk, false, "저장하지 않는 접속")
		t.eq(client:state().saveOk, false, "클라이언트도 안다")
		local warning = client:find(HUD .. "Toasts.SaveWarning")
		t.eq(warning.Visible, true, "화면에 계속 떠 있는 경고")
		t.eq(warning.Text, "이번 접속의 진행은 저장되지 않습니다", "경고 글")
		t.ok(
			client:sees("스튜디오에서는 게임을 게시하고 'API 서비스 접근'을 켜야 저장됩니다."),
			"접속할 때 알림(스튜디오용 설명)"
		)
		t.eq(#sim.engine.warnings, 1, "출력 창에는 한 번만 알린다")
		t.ok(string.find(sim.engine.warnings[1], "저장소를 열 수 없습니다", 1, true), "출력 창 알림 내용")

		playABit(t, sim, client, 2)
		t.ok(entry.profile.gold > 0, "플레이는 된다")
		sim:run(130)
		sim:removeClient(client)
		sim:run(2)
		t.eq(sim:shutdownServer(), true, "서버 닫기")
		t.eq(store.sets, 0, "쓰기 요청 없음")
		t.eq(store.gets, 0, "읽기 요청 없음")
		t.eq(#sim.engine.warnings, 1, "경고를 되풀이하지 않는다")
	end
)

-- 1판에서 저장한 자료(성 다섯 개, 폭풍 없음)
local function v1Profile()
	return {
		v = 1,
		gold = 123456,
		mats = { 50, 40, 30, 20, 10 },
		owned = { true, true, true, true, false },
		enh = { 10, 10, 5, 2, 0 },
		equipped = 4,
		speedLv = 12,
		critLv = 9,
		gates = { true, true, true, true, false },
		kills = { 8, 25, 31, 12, 0 },
		pity = { 0, 0, 0, 12, 0 },
		skins = { "default", "ember" },
		skin = "ember",
		seconds = 5000,
	}
end

test("1판에서 하던 사람은 그대로 이어서 한다(성 다섯 → 열)", function(t)
	local store = Sim.newStore("ok")
	store.data["u_1001"] = serde.encode("json", v1Profile())
	local sim, client = start(t, { store = store, client = { userId = 1001 } })
	local entry = entryOf(sim, client)
	sim:run(1)
	local p = entry.profile
	t.eq(entry.saveOk, true, "저장할 수 있는 접속")
	t.eq(p.v, 4, "새 저장 버전")
	t.eq({ p.best, p.rebirths, p.stars, p.wear }, { 4, 0, 0, 0 }, "환생 자료는 처음부터")
	t.eq({ p.gold, p.equipped, p.speedLv, p.critLv, p.stormLv, p.seconds >= 5000 }, { 123456, 4, 12, 9, 0, true }, "진행")
	t.eq(p.mats, { 50, 40, 30, 20, 10, 0, 0, 0, 0, 0 }, "재료")
	t.eq(p.owned, { true, true, true, true, false, false, false, false, false, false }, "화살")
	t.eq(p.enh, { 10, 10, 5, 2, 0, 0, 0, 0, 0, 0 }, "강화")
	t.eq(p.gates, { true, true, true, true, false, false, false, false, false, false }, "성문")
	t.eq(p.kills, { 8, 25, 31, 12, 0, 0, 0, 0, 0, 0 }, "잡은 수")
	t.eq(p.pity, { 0, 0, 0, 12, 0, 0, 0, 0, 0, 0 }, "천장까지 쌓은 수")
	t.eq({ p.skins, p.skin }, { { "default", "ember" }, "ember" }, "보스에게서 얻은 꼬리")
	t.near(client:position().X, Bot.layoutOf(client).stageX(4), 9, "4번 성 앞에서 시작한다")
	t.eq(store.sets, 0, "읽기만 해서는 쓰지 않는다")

	-- 이어서 하고 나가면 새 버전으로 쓴다
	faceStage(client, 4)
	client:mouseDown()
	sim:run(10)
	client:mouseUp()
	sim:run(1)
	t.ok(p.gold > 123456, "조각 골드를 받는다")
	sim:removeClient(client)
	sim:run(1)
	local saved = stored(store, 1001)
	t.eq({ saved.v, #saved.owned, saved.kills[2], saved.stormLv }, { 4, 10, 25, 0 }, "새 버전으로 저장")
end)

test("더 새로운 버전이 저장한 자료는 이 서버가 덮어쓰지 않는다", function(t)
	t.allowWarnings = true
	local store = Sim.newStore("ok")
	local future = v1Profile()
	future.v = 5
	future.pets = 7 -- 이 버전이 모르는 진행
	store.data["u_1001"] = serde.encode("json", future)
	local original = store.data["u_1001"]
	local sim, client = start(t, { store = store, client = { userId = 1001 } })
	local entry = entryOf(sim, client)
	sim:run(1)
	t.eq(entry.saveOk, false, "저장하지 않는 접속")
	t.ok(client:sees("더 새로운 버전에서 저장한 진행입니다. 다시 접속해 보세요."), "까닭을 알린다")
	t.eq(client:find(HUD .. "Toasts.SaveWarning").Visible, true, "경고가 보인다")
	playABit(t, sim, client, 9) -- 이미 여덟 마리를 잡은 자료다
	t.eq(entry.dirty, true, "바뀐 것은 있다")
	sim:run(130)
	sim:removeClient(client)
	sim:run(2)
	t.eq(sim:shutdownServer(), true, "서버 닫기")
	t.eq(store.sets, 0, "한 번도 쓰지 않는다")
	t.eq(store.data["u_1001"], original, "새 버전의 자료가 그대로다")
end)

test("불러오기에 실패한 접속은 기존 자료를 덮어쓰지 않는다", function(t)
	t.allowWarnings = true
	-- 먼저 진행이 많이 쌓인 자료를 저장소에 넣어 둔다
	local store = Sim.newStore("ok")
	local rich = {
		v = 1,
		gold = 123456,
		mats = { 50, 40, 30, 20, 10 },
		owned = { true, true, true, true, false },
		enh = { 10, 10, 5, 2, 0 },
		equipped = 4,
		speedLv = 12,
		critLv = 9,
		gates = { true, true, true, true, false },
		kills = { 8, 25, 31, 12, 0 },
		pity = { 0, 0, 0, 12, 0 },
		skins = { "default" },
		skin = "default",
		seconds = 5000,
	}
	store.data["u_1001"] = serde.encode("json", rich)
	local original = store.data["u_1001"]

	-- 접속하는 동안 저장소가 고장 나 있다
	store.mode = "failing"
	local sim = t.sim({})
	sim:startServer({ store = store })
	local client = sim:addClient({ userId = 1001 })
	sim:run(1)
	t.eq(client:state(), nil, "다시 시도하는 동안은 기다린다")
	t.eq(client:text(HUD .. "Hint"), "불러오는 중…", "기다리는 동안의 안내")
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"결국 새 자료로 시작한다"
	)
	t.between(sim.sched.now, 3, 5, "1초, 2초 쉬어 가며 세 번 시도")
	t.eq(store.gets, 3, "세 번 읽으려 했다")
	local entry = entryOf(sim, client)
	t.eq(entry.saveOk, false, "저장하지 않는 접속")
	t.eq(entry.profile.gold, 0, "빈 자료")
	t.eq(client:find(HUD .. "Toasts.SaveWarning").Visible, true, "경고가 보인다")

	-- 저장소는 곧 되살아나지만, 이 접속은 끝까지 쓰지 않아야 한다
	store.mode = "ok"
	playABit(t, sim, client, 2)
	t.eq(entry.dirty, true, "바뀐 것은 있다")
	sim:run(130)
	sim:removeClient(client)
	sim:run(2)
	t.eq(sim:shutdownServer(), true, "서버 닫기")
	t.eq(store.sets, 0, "한 번도 쓰지 않았다")
	t.eq(store.data["u_1001"], original, "예전 자료가 그대로 남아 있다")

	-- 다음에 들어오면 예전 진행이 그대로다
	local sim2 = t.sim({})
	sim2:startServer({ store = store })
	local again = sim2:addClient({ userId = 1001 })
	t.ok(
		sim2:runUntil(function()
			return again:state() ~= nil
		end, 20),
		"다시 접속"
	)
	local moved = table.clone(rich) -- 1판 자료는 성이 다섯이었다. 나머지 칸만 채워진다
	local Profile = again:require("ReplicatedStorage.Shared.Profile")
	for key, value in Profile.new() do
		if moved[key] == nil then
			moved[key] = value -- 1판에 없던 것은 모두 처음 값이다
		end
	end
	moved.v, moved.best = 4, 4
	moved.daily = again:state().profile.daily -- 들어온 날의 카드가 온다
	moved.loadAt = again:state().profile.loadAt -- 처음 들어온 때부터 짐을 센다
	moved.peak = again:require("ReplicatedStorage.Shared.Formulas").dps(again:state().profile)
	for _, key in { "mats", "enh", "kills", "pity", "owned", "gates" } do
		moved[key] = table.clone(rich[key])
		for i = 6, 10 do
			moved[key][i] = if type(rich[key][1]) == "boolean" then false else 0
		end
	end
	t.eq(again:state().profile, moved, "예전 진행 그대로")
	t.eq(again:text(HUD .. "Resources.Gold"), "12.3만", "화면의 골드")
	t.eq(again:text(HUD .. "ArrowCard.ArrowName"), "4. 다이아몬드 화살 +2", "화면의 화살")
end)

test("잠깐 실패해도 다시 시도해서 읽고 쓴다", function(t)
	t.allowWarnings = true
	local store = Sim.newStore("ok")
	store.data["u_1001"] = serde.encode("json", { gold = 777, owned = { true, true }, equipped = 2 })
	store.failNext = 2
	local sim, client = start(t, { store = store, client = { userId = 1001 } })
	local entry = entryOf(sim, client)
	t.eq(store.gets, 3, "세 번째에 읽었다")
	t.eq(entry.saveOk, true, "읽었으니 저장해도 된다")
	t.eq(entry.profile.gold, 777, "읽은 자료")
	t.eq(client:find(HUD .. "Toasts.SaveWarning").Visible, false, "경고 없음")

	playABit(t, sim, client, 1)
	store.failNext = 2
	sim:removeClient(client)
	sim:run(6)
	t.eq(store.sets, 3, "세 번째에 썼다")
	local saved = stored(store, 1001)
	t.ok(saved and saved.gold > 777, "진행이 저장됐다")
	t.eq(#sim.engine.warnings, 4, "실패할 때마다 출력 창에 남긴다")
end)

test("저장이 끝내 실패하면 다음 자동 저장 때 다시 쓴다", function(t)
	t.allowWarnings = true
	local sim, client, store = start(t)
	local entry = entryOf(sim, client)
	playABit(t, sim, client, 1)
	store.failNext = 3
	sim:runUntil(function()
		return store.sets >= 3
	end, 70)
	sim:run(1)
	t.eq(stored(store, client.userId), { v = 4 }, "세 번 다 실패")
	t.eq(entry.dirty, true, "저장할 것이 남아 있다고 기억한다")
	t.eq(entry.saving, false, "저장 중 표시는 풀린다")
	sim:run(62)
	t.eq(store.sets, 4, "다음 자동 저장 때 다시 쓴다")
	t.eq(withoutTime(stored(store, client.userId)), withoutTime(entry.profile), "이번에는 저장됐다")
	t.eq(entry.dirty, false, "저장 끝")
end)

test("나갔다가 바로 돌아와도 방금 진행이 그대로다(저장이 느릴 때)", function(t)
	local store = Sim.newStore("ok")
	store.setDelay = 4 -- 쓰기는 4초, 읽기는 0.1초
	local sim, client = start(t, { store = store })
	playABit(t, sim, client, 2)
	local gold = entryOf(sim, client).profile.gold
	t.ok(gold > 0, "진행이 있다")

	sim:removeClient(client)
	local again = sim:addClient({ userId = client.userId })
	sim:run(2)
	t.eq(again:state(), nil, "앞선 저장이 끝날 때까지 불러오기를 미룬다")
	t.eq(store.gets, 1, "아직 다시 읽지 않았다")
	t.ok(
		sim:runUntil(function()
			return again:state() ~= nil
		end, 20),
		"저장이 끝나면 불러온다"
	)
	t.eq(again:state().profile.gold, gold, "방금 진행이 그대로다")
	t.eq(again:state().profile.gates[1], true, "부순 성문도 그대로다")
	t.eq(store.sets, 1, "한 번 썼다")
	t.eq(store.gets, 2, "그 뒤에 읽었다")
end)

test("불러오는 중에 나가면 아무것도 쓰지 않는다", function(t)
	local store = Sim.newStore("ok")
	store.getDelay = 5
	local sim = t.sim({})
	sim:startServer({ store = store })
	local client = sim:addClient({})
	sim:run(1)
	t.eq(client:state(), nil, "아직 불러오는 중")
	local PlayerService = serverModule(sim, "PlayerService")
	t.eq(PlayerService.get(sim.engine:wrap(client.serverPlayer)).loaded, false, "불러오는 중 표시")
	-- 불러오는 중에는 쏴도, 강화를 눌러도 아무 일이 없다
	local Net = client:require("ReplicatedStorage.Shared.Net")
	Net.Shoot:FireServer(1, Sim.R.Vector3.new(96, 5, -50))
	Net.Action:FireServer("Speed")
	Net.Action:FireServer("DebugGold")
	sim:run(0.5)
	t.eq(client.world.stats.received.Hit, nil, "불러오기 전에는 화살을 받지 않는다")

	sim:removeClient(client)
	sim:run(10)
	t.eq(PlayerService.get(sim.engine:wrap(client.serverPlayer)), nil, "자료를 남기지 않는다")
	local count = 0
	for _ in PlayerService.all() do
		count += 1
	end
	t.eq(count, 0, "남은 사람 없음")
	t.eq(sim:shutdownServer(), true, "서버 닫기")
	t.eq(store.sets, 0, "쓰지 않았다")
end)

test("서버가 닫힐 때 남아 있던 모두를 한 번씩 저장한다", function(t)
	local sim, alice, store = start(t)
	local bob = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return bob:state() ~= nil
		end, 20),
		"둘째 사람 접속"
	)
	faceStage(alice, 1)
	faceStage(bob, 1)
	alice:mouseDown()
	bob:mouseDown()
	t.ok(
		sim:runUntil(function()
			return alice:state().profile.gates[1] and bob:state().profile.gates[1]
		end, 60),
		"둘 다 성문을 부순다"
	)
	alice:mouseUp()
	bob:mouseUp()
	sim:run(0.5)
	t.eq(store.sets, 0, "아직 쓰기 전")
	t.eq(sim:shutdownServer(), true, "서버가 저장을 마치고 닫힌다")
	t.eq(store.sets, 2, "한 사람에 한 번씩만 쓴다")
	t.ok(stored(store, alice.userId).gates[1], "첫째 사람 자료")
	t.ok(stored(store, bob.userId).gates[1], "둘째 사람 자료")
end)

test("깨진 저장 자료도 고쳐서 불러온다", function(t)
	t.allowWarnings = true -- 빈 칸이 있는 배열은 잠그며 되쓰지 못한다. 그때는 읽기만 하고, 첫 저장 때 고친 자료로 쓴다
	for index, raw in
		{
			'"hello"',
			"12345",
			"[]",
			'{"gold":"lots","mats":"x","owned":[false],"equipped":9,"skin":42,"enh":{"a":1},"gates":[1,2,3]}',
			'{"gold":1e300,"mats":[-5,3.7,null,2],"owned":[true,true,true,true,true,true,true],"equipped":3.5,"speedLv":-2,"critLv":1e9,"skins":"x"}',
		}
	do
		local store = Sim.newStore("ok")
		store.data["u_1001"] = raw
		local sim, client = start(t, { store = store, client = { userId = 1001 } })
		local entry = entryOf(sim, client)
		local Profile = client:require("ReplicatedStorage.Shared.Profile")
		t.eq(entry.profile, Profile.sanitize(entry.profile), "고친 자료는 다시 고쳐도 그대로다 " .. index)
		t.eq(entry.saveOk, true, "읽기는 됐으므로 저장한다 " .. index)
		faceStage(client, entry.profile.equipped)
		client:mouseDown()
		sim:run(3)
		client:mouseUp()
		sim:run(0.5)
		t.ok((client.world.stats.received.Hit or 0) >= 5, "플레이가 된다 " .. index)
		client:click(HUD .. "StudioTools.DebugGold") -- 저장할 거리를 만든다
		sim:run(0.3)
		sim:removeClient(client)
		sim:run(2)
		local saved = stored(store, 1001)
		t.ok(saved and type(saved.gold) == "number", "고친 자료로 다시 저장한다 " .. index)
	end
end)
