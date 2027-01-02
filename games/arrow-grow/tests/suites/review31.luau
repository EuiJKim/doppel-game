-- 3-1 검토에서 나온 것들의 재현 시험: 환생 연출의 자리, 저장의 잠금, 2판 자료 옮기기, 작은 손질.

local serde = require("@lune/serde")

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local serverModule = Bot.serverModule
local entryOf, start, faceStage = Bot.entryOf, Bot.start, Bot.faceStage
local Enum, Vector3, CFrame = Sim.R.Enum, Sim.R.Vector3, Sim.R.CFrame
local HUD = Bot.HUD
local SKIP = "ArrowHud.RebirthTitle.Root.Skip"

local function modules(sim)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills" } do
		m[name] = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

-- n번 화살까지 가진 사람으로 바꾼다. ready 면 활시위가 다 닳았다.
local function give(sim, client, n, ready, gates)
	local entry, m = entryOf(sim, client), modules(sim)
	local fresh = m.Profile.new()
	for i = 1, math.min(n, 10) do
		fresh.owned[i], fresh.gates[i] = true, gates ~= false
	end
	if n > 10 then
		fresh.tier, fresh.gates[10] = n, false
	end
	fresh.equipped, fresh.best = n, n
	for key, value in fresh do
		entry.profile[key] = value
	end
	if ready then
		entry.profile.wear = m.Formulas.wearNeed(entry.profile.rebirths)
	end
	for key, value in m.Rules.newSession(entry.profile) do
		entry.session[key] = value
	end
	sim.sched:spawn(function()
		Bot.serverModule(sim, "PlayerService").changed(entry)
	end)
	sim:run(0.5)
	return entry, m
end

local function action(client, ...)
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer(...)
end

local function cameraOf(client)
	return client.world.dm:GetService("Workspace").CurrentCamera
end

local function keyOf(userId)
	return "u_" .. userId
end

local function stored(store, userId)
	local raw = store.data[keyOf(userId)]
	return raw and serde.decode("json", raw)
end

local function lockOf(store, userId)
	local meta = store.meta[keyOf(userId)]
	return (meta and meta.metadata) or {}
end

-- 서버를 하나 더 세우고 같은 사람이 들어온다. 상태를 받을 때까지 걸린 시간을 돌려준다.
local function joinAnother(t, sim, store, userId, limit)
	sim:startServer({ store = store })
	local client = sim:addClient({ userId = userId })
	local from = sim.sched.now
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, limit or 30),
		"다른 서버에서 상태를 받는다"
	)
	return client, sim.sched.now - from
end

-- 쏘지 않고 저장할 거리를 만든다.
local function earn(sim, client, gold)
	local entry = entryOf(sim, client)
	entry.profile.gold += gold
	entry.dirty = true
	return entry
end

local function serverSave(sim, server, entry)
	local done, ok = false, nil
	local service = sim.engine:requirePath(server, "ServerScriptService.Server.PlayerService")
	sim.sched:spawn(function()
		ok = service.save(entry)
		done = true
	end)
	sim:runUntil(function()
		return done
	end, 20)
	return ok
end

Check.group("3-1 검토")

-- H1. 소식이 먼저 오든, 옮겨진 자리가 먼저 오든 연출은 새 판의 성 앞에서 벌어진다.
for _, case in
	{
		{ name = "소식이 바로", latency = 0, move = 0, attribute = 0 },
		{ name = "자리가 먼저", latency = 0.15, move = 0, attribute = 0 },
		{ name = "자리가 늦게", latency = 0, move = 0.3, attribute = 0 },
		{ name = "표시만 늦게", latency = 0.05, move = 0, attribute = 0.3 },
		{ name = "자리만 늦게", latency = 0.05, move = 0.4, attribute = 0 },
		{ name = "계속 쏘며, 자리가 늦게", latency = 0, move = 0.2, attribute = 0.1, auto = true },
	}
do
	test("환생 연출은 새 판의 첫 성 앞에서: " .. case.name, function(t)
		local sim, client = start(t, {
			before = function(sim)
				sim.engine.latency = case.latency
			end,
		})
		local entry, m = give(sim, client, 6, true)
		faceStage(client, 6)
		sim:run(1)
		if case.auto then
			entry.session.bossHp[6] = 1e12
			client:keyPress(Enum.KeyCode.T)
			sim:run(2)
			entry.profile.wear = m.Formulas.wearNeed(0)
		end
		sim.moveLag, sim.attributeLag = case.move, case.attribute
		local camera = cameraOf(client)
		camera.CameraType = Enum.CameraType.Custom
		camera.CFrame = CFrame.lookAt(client:position() + Vector3.new(12, 6, 0), client:position()) -- 옆을 보고 있었다
		local Rubble = client:require("ReplicatedStorage.Client.Rubble")
		local Rebirth = client:require("ReplicatedStorage.Client.Rebirth")
		local fell = {}
		local collapse = Rubble.collapse
		Rubble.collapse = function(slot)
			table.insert(fell, slot)
			return collapse(slot)
		end
		action(client, "Rebirth")
		t.ok(
			sim:runUntil(function()
				return Rebirth.active()
			end, 2),
			"연출이 시작된다"
		)
		local home = m.Layout.stageX(1)
		t.near(client:position().X, home, 9, "시작할 때 몸은 첫 성 앞에 있다")
		local far = 0
		while Rebirth.active() do
			sim:run(1 / 60)
			far = math.max(far, math.abs(camera.CFrame.Position.X - client:position().X))
		end
		t.ok(far < 30, "카메라가 멀리 갔다 오지 않는다 " .. math.floor(far))
		t.eq(fell, { 1 }, "눈앞의 성이 무너진다")
		sim:run(0.2)
		local look = camera.CFrame.LookVector
		t.ok(look.Z < -0.9, "끝난 뒤 성 쪽을 본다 " .. string.format("%.2f", look.Z))
		t.near(camera.CFrame.Position.X, client:position().X, 1, "카메라는 몸 뒤에")
		t.near((camera.CFrame.Position - client:position()).Magnitude, m.Layout.CAMERA_ZOOM, 4, "가까이")
		t.eq(camera.CameraType, Enum.CameraType.Custom, "로블록스 카메라에 돌려준다")
		t.eq(client:find("ArrowHud.Root").Visible, true, "화면이 돌아온다")
	end, 3)
end

test("환생 연출: 도중에 죽어 다시 나거나 걸어가도 지금 몸의 자리에서 끝난다", function(t)
	local sim, client = start(t)
	local _, m = give(sim, client, 6, true)
	faceStage(client, 6)
	sim:run(1)
	local Rebirth = client:require("ReplicatedStorage.Client.Rebirth")
	action(client, "Rebirth")
	sim:runUntil(Rebirth.active, 2)
	sim:run(5)
	client:spawnCharacter()
	sim:run(1)
	client:moveTo(m.Layout.stageX(2), 0)
	sim:run(8)
	t.eq(Rebirth.active(), false, "끝났다")
	local camera = cameraOf(client)
	t.near(camera.CFrame.Position.X, m.Layout.stageX(2), 1, "몸을 따라간다")
	t.ok(camera.CFrame.LookVector.Z < -0.9, "성 쪽을 본다")
end, 2)

test("환생 연출: 몸이 없거나 자리가 끝내 오지 않아도 화면이 잠기지 않는다", function(t)
	for _, case in { "몸 없음", "자리 안 옴" } do
		local sim, client = start(t)
		local entry = give(sim, client, 6, true)
		faceStage(client, 6)
		sim:run(1)
		if case == "몸 없음" then
			client.serverCharacter.Parent = nil
			client.serverPlayer.Character = nil
			client.character.Parent = nil
			client.player.Character = nil
		else
			sim.moveLag = 1e6
		end
		action(client, "Rebirth")
		sim:run(16)
		t.eq(entry.profile.rebirths, 1, case .. ": 환생했다")
		t.eq(client:state().profile.rebirths, 1, case .. ": 화면도 안다")
		t.eq(client:find("ArrowHud.Root").Visible, true, case .. ": 화면이 돌아온다")
	end
end, 2)

-- M4
test("2판에서 쌓은 별똥별 꼬리의 횟수를 옮긴다", function(t)
	local sim = start(t)
	local m = modules(sim)
	local raw = serde.decode("json", serde.encode("json", m.Profile.pack(m.Profile.new())))
	raw.v, raw.tailPity = 2, nil
	for i = 1, 10 do
		raw.owned[i], raw.gates[i] = true, true
	end
	raw.pity = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 190 }
	local p = m.Profile.sanitize(raw)
	t.eq({ p.tailPity, p.pity[10] }, { 190, 0 }, "꼬리의 천장으로 옮기고, 11번 화살은 처음부터")
	local loot
	for _ = 1, 10 do
		loot = m.Rules.rollLoot(p, 10, function()
			return 0.99
		end, false)
	end
	t.eq({ loot.skin, loot.arrow }, { "meteor", 0 }, "열 마리를 더 잡으면 별똥별")
	raw.v = 3
	local q = m.Profile.sanitize(raw)
	t.eq({ q.tailPity, q.pity[10] }, { 0, 190 }, "3판 자료는 그대로 읽는다")
	local again = m.Profile.sanitize(serde.decode("json", serde.encode("json", m.Profile.pack(p))))
	t.eq({ again.tailPity, again.pity[10] }, { p.tailPity, p.pity[10] }, "저장했다 읽어도 두 번 옮기지 않는다")
end)

-- M5
test("환생하면 바로 저장한다: 서버가 곧 죽어도 환생과 별이 남는다", function(t)
	local sim, client, store = start(t)
	local entry = give(sim, client, 6, true)
	t.eq(store.sets, 0, "아직 쓰지 않았다")
	action(client, "Rebirth")
	sim:run(1)
	t.eq(store.sets, 1, "한 번 썼다")
	sim:crashServer()
	local again = joinAnother(t, sim, store, client.userId)
	local p = again:state().profile
	t.eq({ p.rebirths, p.stars, p.equipped }, { 1, entry.profile.stars, 1 }, "환생이 남아 있다")
end)

-- M6
test("잠금: 읽으면서 잠그고, 나가면 푼다. 다른 서버는 바로 이어받는다", function(t)
	local sim, client, store = start(t)
	local id = client.userId
	t.ok(lockOf(store, id).lock, "읽으면서 잠근다")
	t.eq(store.meta[keyOf(id)].userIds, { id }, "누구의 자료인지 함께 적는다")
	earn(sim, client, 500)
	sim:removeClient(client)
	sim:run(1)
	t.eq(lockOf(store, id).open, true, "나가면 푼다")
	local again, waited = joinAnother(t, sim, store, id)
	t.ok(waited < 1, "기다리지 않는다 " .. waited)
	t.eq(again:state().profile.gold, 500, "이어진다")
	-- 바뀐 것이 없어도 잠금은 푼다
	sim:removeClient(again)
	sim:run(1)
	t.eq(lockOf(store, id).open, true, "바뀐 것이 없어도 푼다")
	t.eq(store.sets, 1, "내용은 다시 쓰지 않는다")
end)

test("잠금: 앞 서버의 저장이 늦으면 기다렸다가 그 진행을 읽는다", function(t)
	t.allowWarnings = true
	local sim, client, store = start(t)
	earn(sim, client, 700)
	store.failNext = 2 -- 앞 서버는 1초, 2초 쉬고 다시 쓴다
	sim:removeClient(client)
	sim:run(0.5)
	store.failNext = 0
	store.setDelay = 3
	local again, waited = joinAnother(t, sim, store, client.userId)
	t.between(waited, 2, 8, "저장이 끝날 때까지만 기다린다")
	t.eq(again:state().profile.gold, 700, "방금 진행이 그대로다")
	t.eq(again:state().saveOk, true, "저장할 수 있는 접속")
end)

test("잠금: 서버가 죽어 풀리지 않아도 10초쯤이면 들어가고, 저장도 된다", function(t)
	local sim, client, store = start(t)
	local entry = earn(sim, client, 900)
	local old = sim.server
	t.eq(serverSave(sim, old, entry), true, "자동 저장")
	sim:crashServer()
	local again, waited = joinAnother(t, sim, store, client.userId)
	t.between(waited, 8, 13, "한도까지만 기다린다")
	t.eq({ again:state().profile.gold, again:state().saveOk }, { 900, true }, "마지막 저장에서 이어진다")
	earn(sim, again, 50)
	sim:removeClient(again)
	sim:run(1)
	t.eq(tonumber(stored(store, client.userId).gold), 950, "저장된다")
end)

test("잠금: 죽은 지 오래된 서버의 잠금은 기다리지 않는다. 살아 있으면 잠금을 새로 적는다", function(t)
	local sim, client, store = start(t)
	local first = lockOf(store, client.userId).at
	sim:run(400)
	t.ok(lockOf(store, client.userId).at - first >= 180, "가만히 있어도 잠금을 새로 적는다")
	t.eq(store.sets, 0, "내용은 쓰지 않는다")
	t.ok(store.claims <= 4, "자주 쓰지 않는다 " .. store.claims)
	sim:crashServer()
	sim:run(301)
	local _, waited = joinAnother(t, sim, store, client.userId)
	t.ok(waited < 1, "바로 들어간다 " .. waited)
end, 2)

test("늦은 저장은 새 서버의 저장을 덮지 못한다", function(t)
	t.allowWarnings = true
	local sim, client, store = start(t)
	local entry, old = earn(sim, client, 100), sim.server
	store.setDelay = 25 -- 앞 서버의 마지막 저장이 한참 밀려 있다
	sim:removeClient(client)
	sim:run(0.1)
	store.setDelay = nil
	local again = joinAnother(t, sim, store, client.userId)
	local mine = earn(sim, again, 5000)
	t.eq(serverSave(sim, sim.server, mine), true, "새 서버의 저장")
	sim:run(30)
	t.eq(tonumber(stored(store, client.userId).gold), 5000, "늦게 온 옛 저장은 버린다")
	entry.dirty, entry.saveOk = true, true
	t.eq(serverSave(sim, old, entry), false, "그 뒤로도 쓰지 못한다")
	t.eq(entry.saveOk, false, "저장하지 않는 접속으로 바뀐다")
	t.eq(entryOf(sim, again).saveOk, true, "새 서버는 그대로다")
end, 2)

test("옛 판 서버의 늦은 저장(잠금을 모른다): 더 오래 논 쪽이 남는다", function(t)
	local sim, client, store = start(t)
	local m = modules(sim)
	local id = client.userId
	local raw = m.Profile.pack(m.Profile.new())
	raw.v, raw.gold, raw.seconds = 2, 300, 40
	store.data[keyOf(id)], store.meta[keyOf(id)] = serde.encode("json", raw), nil
	local entry = earn(sim, client, 10)
	t.eq(serverSave(sim, sim.server, entry), false, "들어온 지 얼마 안 됐으면 덮지 않는다")
	t.eq(tonumber(stored(store, id).gold), 300, "옛 서버의 것이 남아 있다")
	t.eq({ entry.dirty, entry.saveOk }, { true, true }, "다음에 다시 쓴다")
	sim:run(65)
	t.eq(tonumber(stored(store, id).gold), 10, "더 오래 논 뒤에는 쓴다")
	t.ok(lockOf(store, id).lock, "다시 잠근다")
	-- 새 판의 서버가 쓴 것은 덮지 않는다
	raw.v = m.Config.SAVE_VERSION + 1
	store.data[keyOf(id)] = serde.encode("json", raw)
	earn(sim, client, 10)
	t.eq(serverSave(sim, sim.server, entry), false, "더 새로운 판은 덮지 않는다")
	t.eq(stored(store, id).v, m.Config.SAVE_VERSION + 1, "그대로다")
	t.eq(client:find(HUD .. "Toasts.SaveWarning").Visible, false, "곧 알린다")
	sim:run(0.5)
	t.eq(client:find(HUD .. "Toasts.SaveWarning").Visible, true, "저장되지 않는다고 알린다")
end, 2)

test("빠른 재접속: 같은 서버, 다른 서버, 불러오는 중에 나갔다가", function(t)
	local sim, client, store = start(t)
	local id = client.userId
	earn(sim, client, 10)
	sim:removeClient(client)
	local again = sim:addClient({ userId = id })
	t.ok(
		sim:runUntil(function()
			return again:state() ~= nil
		end, 5),
		"같은 서버로 바로"
	)
	t.eq(again:state().profile.gold, 10, "이어진다")
	-- 잇달아 나갔다 들어온다. 불러오는 중에 나가기도 한다.
	for round = 1, 6 do
		earn(sim, again, 10)
		sim:removeClient(again)
		store.getDelay = 0.4
		local quick = sim:addClient({ userId = id })
		sim:run(0.1 * round)
		sim:removeClient(quick)
		again = sim:addClient({ userId = id })
		t.ok(
			sim:runUntil(function()
				return again:state() ~= nil
			end, 8),
			"다시 " .. round
		)
		t.eq({ again:state().profile.gold, again:state().saveOk }, { 10 + round * 10, true }, "이어진다 " .. round)
	end
	earn(sim, again, 1000)
	sim:removeClient(again)
	sim:run(2)
	t.eq(tonumber(stored(store, id).gold), 1070, "마지막 진행도 저장된다")
	-- 불러오는 중에 나간 사람의 잠금도 풀린다
	local leaver = sim:addClient({ userId = id })
	sim:run(0.1)
	sim:removeClient(leaver)
	sim:run(2)
	t.eq(lockOf(store, id).open, true, "불러오다 나가도 잠금을 남기지 않는다")
	local _, waited = joinAnother(t, sim, store, id)
	t.ok(waited < 1.5, "다른 서버로 바로 " .. waited)
end, 2)

test("저장소 장애: 읽기만 되면 진행을 읽고 나중에 쓴다. 답을 잃은 쓰기는 두 번 세지 않는다", function(t)
	t.allowWarnings = true
	local store = Sim.newStore("ok")
	store.data[keyOf(1001)] = serde.encode("json", { v = 2, gold = 777, owned = { true, true }, equipped = 2, seconds = 90 })
	store.failUpdates = true
	local sim, client = start(t, { store = store, client = { userId = 1001 } })
	t.eq(
		{ client:state().profile.gold, client:state().saveOk },
		{ 777, true },
		"잠그지 못해도 읽고, 저장할 수 있는 접속이다"
	)
	store.failUpdates = nil
	local entry = earn(sim, client, 3)
	t.eq(serverSave(sim, sim.server, entry), true, "저장소가 살아나면 쓴다")
	t.ok(lockOf(store, 1001).lock, "그때 잠근다")
	store.loseReply = 1
	earn(sim, client, 20)
	t.eq(serverSave(sim, sim.server, entry), true, "쓰고도 답을 받지 못하면 다시 쓴다")
	t.eq(tonumber(stored(store, 1001).gold), 800, "한 번 쓴 것과 같다")
	-- 나가는 동안 저장소가 고장 나면 잠금이 남는다. 같은 서버로 돌아오면 기다리지 않는다.
	earn(sim, client, 5)
	store.mode = "failing"
	sim:removeClient(client)
	sim:run(5)
	store.mode = "ok"
	local again = sim:addClient({ userId = 1001 })
	sim:run(1)
	t.ok(again:state(), "자기 서버가 남긴 잠금은 바로 이어받는다")
	t.eq(again:state().profile.gold, 800, "마지막으로 저장된 진행")
end)

test("스튜디오: 게시했지만 API 접근이 꺼져 모든 요청이 거절되면 저장 없이 곧 시작한다", function(t)
	t.allowWarnings = true
	for _, mode in { "failing", "noaccess" } do
		local sim, client, store = start(t, { store = Sim.newStore(mode), studio = true })
		t.ok(sim.sched.now < 5, mode .. ": 오래 기다리지 않는다 " .. sim.sched.now)
		t.eq(client:state().saveOk, false, mode .. ": 저장하지 않는다")
		local asked = store.gets
		earn(sim, client, 5)
		give(sim, client, 6, true)
		action(client, "Rebirth")
		sim:run(200)
		sim:removeClient(client)
		t.eq(sim:shutdownServer(), true, mode .. ": 바로 닫힌다")
		t.eq({ store.gets, store.sets }, { asked, 0 }, mode .. ": 저장소를 더 부르지 않는다")
	end
end, 2)

test("서버 닫기: 모두의 잠금을 풀고, 곧바로 다른 서버에서 이어진다", function(t)
	local sim, client, store = start(t)
	earn(sim, client, 42)
	t.eq(sim:shutdownServer(), true, "닫힌다")
	t.eq(lockOf(store, client.userId).open, true, "풀렸다")
	local again, waited = joinAnother(t, sim, store, client.userId)
	t.ok(waited < 1, "바로")
	t.eq(again:state().profile.gold, 42, "그대로")
end)

test("불러오는 중에 서버가 닫혀도 잠금이 풀린다", function(t)
	for _, when in { 0.05, 1 } do -- 저장소를 읽는 중, 읽고 나서 게임 패스 답을 기다리는 중
		local store = Sim.newStore("ok")
		store.data["u_1001"] = serde.encode("json", { gold = 9 })
		local sim = t.sim({
			studio = false,
			patch = function(Config)
				Config.Passes.sky = 801
			end,
		})
		sim.engine.passSlow = 2.5
		sim:startServer({ store = store })
		sim:addClient({ userId = 1001 })
		sim:run(when)
		t.eq(sim:shutdownServer(), true, "닫힌다")
		sim:run(5)
		t.ok(lockOf(store, 1001).open ~= false, when .. "초에 닫힘: 잠겨 있지 않다")
		t.eq(stored(store, 1001).gold, 9, "자료는 그대로")
		local _, waited = joinAnother(t, sim, store, 1001)
		t.ok(waited < 4, string.format("다음 서버가 잠금을 기다리지 않는다 %.1f초", waited))
	end
end)

test("나갈 때의 저장이 실패하고 기다리던 자동 저장이 대신 써도 잠금은 풀린다", function(t)
	t.allowWarnings = true
	local sim, client, store = start(t, { studio = false })
	local entry = earn(sim, client, 700)
	local service = serverModule(sim, "PlayerService")
	entry.saving = true -- 앞선 저장이 아직 끝나지 않았다
	sim.engine:fire(sim.server.dm:GetService("Players"), "PlayerRemoving", sim.engine:wrap(client.serverPlayer))
	sim:run(0.05)
	local auto
	sim.sched:spawn(function()
		auto = service.save(entry)
	end)
	sim:run(0.3)
	store.failNext = 3 -- 먼저 쓰는 쪽은 끝내 실패한다
	entry.saving = false
	sim:run(30)
	t.eq(tonumber(stored(store, client.userId).gold), 700, "저장됐다")
	t.eq(lockOf(store, client.userId).open, true, "잠금도 풀렸다")
	t.ok(auto ~= nil, "자동 저장도 끝났다")
end)

test(
	"3-1이나 3-2의 서버는 지금 판의 저장을 덮어쓰지 못한다(도감, 거인, 상점 칸이 지워지지 않는다)",
	function(t)
		local store = Sim.newStore("ok")
		local sim, client = start(t, { store = store, client = { userId = 1001 } })
		local entry = earn(sim, client, 50)
		entry.profile.giant.stones = 7
		sim:removeClient(client)
		sim:run(2)
		local before = store.data["u_1001"]
		t.eq(stored(store, 1001).v, 6, "판 번호")
		-- 판 번호가 3인 서버: 같은 저장 규칙이고 번호만 낮다
		local old, visitor = start(t, {
			store = store,
			client = { userId = 1001 },
			patch = function(Config)
				Config.SAVE_VERSION = 3
			end,
		})
		t.eq(visitor:state().saveOk, false, "읽기만 한다")
		earn(old, visitor, 999)
		old:run(70)
		old:removeClient(visitor)
		old:run(2)
		t.eq(store.data["u_1001"], before, "그대로 남았다")
		local again = start(t, { store = store, client = { userId = 1001 } })
		t.eq(stored(store, 1001).giant.stones, 7, "거인의 돌")
		t.ok(again ~= nil, "다시 이어서 한다")
	end
)

-- 낮음
test("앞 성에 갔다 와도 깎던 성문과 보스의 체력이 그대로다", function(t)
	local sim, client = start(t)
	local entry, m = give(sim, client, 12, false)
	local p, s = entry.profile, entry.session
	s.gateHp[10] = 1234
	m.Rules.goStage(p, s, 11)
	t.eq(s.gateHp[10], m.Formulas.stageDef(11).gateHp, "처음 가는 성은 가득")
	m.Rules.goStage(p, s, 12)
	t.eq(s.gateHp[10], 1234, "깎던 성문 그대로")
	p.tierGate, p.gates[10], s.gateHp[10] = 12, true, 0
	s.bossHp[10], s.goldenEnd[10] = 777, 1e12
	m.Rules.goStage(p, s, 11)
	t.eq(s.goldenEnd[10], 0, "앞 성에는 보통 보스")
	m.Rules.goStage(p, s, 12)
	t.eq({ s.bossHp[10], s.goldenEnd[10] }, { 777, 1e12 }, "깎던 황금 보스 그대로")
	-- 보스를 잡아 새 번호로 넘어간 뒤 돌아오면 새 보스가 가득 찬 채로 선다
	s.goldenEnd[10], p.tierPity = 0, 1e6
	p.powerLv = 400
	s.bossHp[10] = 1
	m.Rules.resolveShot(p, s, 10, function()
		return 0.5
	end, 0)
	t.eq(s.deep, 13, "13번으로")
	m.Rules.goStage(p, s, 12)
	t.eq(s.bossHp[10], m.Formulas.bossHp(12, false), "쓰러진 보스는 새로 선다")
	-- 환생하면 잊는다
	m.Rules.goStage(p, s, 13)
	p.wear = m.Formulas.wearNeed(p.rebirths)
	m.Rules.rebirth(p, s, 0)
	t.eq(next(s.left), nil, "환생하면 모두 새것")
end)

test("조작이 없어 저절로 멈춘 것은 설정을 바꾸지 않는다", function(t)
	local sim, client = start(t)
	local entry, m = entryOf(sim, client), modules(sim)
	local FireControl = client:require("ReplicatedStorage.Client.FireControl")
	client:keyPress(Enum.KeyCode.T)
	sim:run(m.Config.AUTO_IDLE_SECONDS + 2)
	t.eq({ FireControl.auto(), entry.profile.autoFire }, { false, true }, "멈췄지만 설정은 켜져 있다")
	client:keyPress(Enum.KeyCode.T)
	sim:run(0.5)
	client:keyPress(Enum.KeyCode.T)
	sim:run(0.5)
	t.eq({ FireControl.auto(), entry.profile.autoFire }, { false, false }, "스스로 끈 것은 저장한다")
end)

test("연출 중에는 E, K, R 로 창이 열리지 않고, B 와 스페이스로 건너뛴다", function(t)
	for _, key in { "ButtonB", "Space" } do
		local sim, client = start(t)
		give(sim, client, 6, true)
		local Rebirth = client:require("ReplicatedStorage.Client.Rebirth")
		client:keyPress(Enum.KeyCode[key]) -- 연출이 아닐 때는 아무 일도 없다
		action(client, "Rebirth")
		sim:runUntil(Rebirth.active, 2)
		client:keyPress(Enum.KeyCode[key])
		t.eq(Rebirth.active(), true, "막 시작할 때 누른 것(뛰기)은 건너뛰기로 치지 않는다")
		sim:run(1.5)
		for _, other in { "E", "K", "R", "T" } do
			client:keyPress(Enum.KeyCode[other])
		end
		for _, panel in { "UpgradePanel", "SkinPanel", "RebirthPanel" } do
			t.eq(client:find(HUD .. panel).Visible, false, panel .. " 은 열리지 않는다")
		end
		t.ok(client:find(SKIP), "건너뛰기 단추")
		client:keyPress(Enum.KeyCode[key])
		sim:run(0.2)
		t.eq(Rebirth.active(), false, key .. " 로 건너뛴다")
		t.eq(client:find("ArrowHud.Root").Visible, true, "화면이 돌아온다")
		client:keyPress(Enum.KeyCode.E)
		t.eq(client:find(HUD .. "UpgradePanel").Visible, true, "끝나면 다시 열린다")
	end
end, 2)

test("기기의 움직임 줄이기만 켜도 화면이 흔들리거나 번쩍이지 않는다", function(t)
	local sim, client = start(t)
	local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
	local humanoid = client.character:FindFirstChildOfClass("Humanoid")
	local function moved()
		ArrowFx.shake(3)
		local most = 0
		for _ = 1, 20 do
			sim:run(1 / 60)
			most = math.max(most, humanoid.CameraOffset.Magnitude)
		end
		sim:run(1)
		return most
	end
	t.ok(moved() > 1e-4, "보통은 흔들린다")
	client.world.reducedMotion = true
	client:require("ReplicatedStorage.Client.ClientState").checkReduced()
	t.ok(moved() < 1e-6, "줄이기를 켜면 흔들리지 않는다")
end)
