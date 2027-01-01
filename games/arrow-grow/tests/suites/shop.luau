-- 스킨 판매(게임패스). 로블록스의 구매 창과 "가지고 있는지" 확인은 흉내 낸 것을 쓴다.

local serde = require("@lune/serde")

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local Enum = Sim.R.Enum

local Bot = require("../harness/Bot")
local HUD = Bot.HUD
local entryOf, start = Bot.entryOf, Bot.start
local faceStage = Bot.faceStage

local SKINS = HUD .. "SkinPanel.List."
local PASS = { sky = 1111, rose = 2222, rainbow = 3333 }

-- 게임패스 번호를 채운 설정.
local function withPasses(Config)
	for id, pass in PASS do
		Config.Passes[id] = pass
	end
end

-- 구매 창이 닫혔다는 신호를 서버에 울린다.
local function signalPurchase(sim, client, passId, purchased)
	local market = sim.server.dm:GetService("MarketplaceService")
	sim.engine:fire(market, "PromptGamePassPurchaseFinished", sim.engine:wrap(client.serverPlayer), passId, purchased)
end

-- 구매 창을 닫는다. 정말 샀다면 로블록스가 "가지고 있다"고 기억한다.
local function finishPurchase(sim, client, passId, purchased)
	if purchased then
		local owned = sim.engine.ownedPasses[client.userId] or {}
		owned[passId] = true
		sim.engine.ownedPasses[client.userId] = owned
	end
	signalPurchase(sim, client, passId, purchased)
end

Check.group("스킨 판매")

test("게임패스 번호가 없으면 '준비 중'이고 구매 창을 띄우지 않는다", function(t)
	local sim, client = start(t)
	client:keyPress(Enum.KeyCode.K)
	for id in PASS do
		t.eq(client:text(SKINS .. "Skin_" .. id .. ".Button"), "준비 중", id)
		t.eq(client:click(SKINS .. "Skin_" .. id .. ".Button"), false, "눌러지지 않는다 " .. id)
	end
	-- 버튼을 거치지 않고 요청을 보내도 구매 창은 뜨지 않는다
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("BuySkin", "sky")
	sim:run(0.5)
	t.eq(#sim.engine.prompts, 0, "구매 창 요청 없음")
	t.ok(client:sees("아직 판매 준비 중인 꾸미기입니다."), "안내")
end)

test("사면 바로 쓰게 되고, 취소하면 아무 일도 없다", function(t)
	local sim, client = start(t, {
		studio = false, -- 실제 서버처럼: 샀다는 신호가 오면 로블록스에 한 번 더 확인한다
		patch = withPasses,
		before = function(sim)
			sim.engine.passPrices[PASS.sky] = 75 -- 로블록스에 등록된 실제 가격
		end,
	})
	local entry = entryOf(sim, client)
	client:keyPress(Enum.KeyCode.K)
	t.eq(client:text(SKINS .. "Skin_rose.Button"), "값 보기", "값을 읽지 못했으면 적지 않는다(구매 창이 알려 준다)")
	sim:run(1)
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "R$ 75", "읽어 온 실제 가격으로 바뀐다")
	t.eq(client:text(SKINS .. "Skin_rainbow.Button"), "값 보기", "값을 읽지 못한 것")

	-- 취소
	t.eq(client:click(SKINS .. "Skin_sky.Button"), true, "구매 버튼")
	sim:run(0.3)
	t.eq(#sim.engine.prompts, 1, "구매 창을 띄운다")
	t.eq(sim.engine.prompts[1].passId, PASS.sky, "어느 게임패스인지")
	t.eq(sim.engine.prompts[1].player, client.serverPlayer, "누구에게 띄우는지")
	finishPurchase(sim, client, PASS.sky, false)
	sim:run(0.3)
	t.eq(entry.paidSkins.sky, nil, "취소하면 얻지 못한다")
	t.eq(entry.profile.skin, "default", "스킨 그대로")
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "R$ 75", "버튼도 그대로")

	-- 구매
	client:click(SKINS .. "Skin_sky.Button")
	sim:run(0.3)
	t.eq(#sim.engine.prompts, 2, "다시 구매 창")
	local checksBefore = sim.engine.passChecks
	finishPurchase(sim, client, PASS.sky, true)
	sim:run(0.3)
	t.eq(sim.engine.passChecks, checksBefore + 1, "정말 가졌는지 한 번 확인한다")
	t.eq(entry.paidSkins.sky, true, "스킨을 얻는다")
	t.eq(entry.profile.skin, "sky", "바로 쓴다")
	t.eq(client:state().paidSkins.sky, true, "클라이언트도 안다")
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "사용 중", "버튼 글자")
	t.ok(client:sees("하늘빛 꼬리를 얻었습니다!"), "알림")
	t.eq(client.serverPlayer:GetAttribute("ArrowSkin"), "sky", "다른 사람에게 보이는 스킨")

	-- 기본으로 돌렸다가 다시 쓰기(이제는 구매 창이 아니라 바로 바뀐다)
	t.eq(client:click(SKINS .. "Skin_default.Button"), true, "기본 스킨으로")
	sim:run(0.3)
	t.eq(entry.profile.skin, "default", "바뀜")
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "사용", "가진 스킨은 '사용'")
	client:click(SKINS .. "Skin_sky.Button")
	sim:run(0.3)
	t.eq(entry.profile.skin, "sky", "다시 씀")
	t.eq(#sim.engine.prompts, 2, "가진 스킨에는 구매 창을 띄우지 않는다")

	-- 이미 가진 스킨을 또 사 달라는 요청
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("BuySkin", "sky")
	sim:run(0.3)
	t.eq(#sim.engine.prompts, 2, "구매 창을 또 띄우지 않는다")
	t.ok(client:sees("이미 가진 꾸미기입니다."), "안내")

	-- 스킨을 쓴 화살은 꼬리 색이 다르다
	faceStage(client, 1)
	client:mouseDown()
	sim:run(0.6)
	local fx = client.world.dm:GetService("Workspace"):FindFirstChild("ArrowFx")
	local stats = client:require("ReplicatedStorage.Client.ArrowFx").stats()
	t.ok(stats.arrows + stats.bodies >= 1, "날아가는 화살")
	local trail
	for _, item in fx and fx:GetDescendants() or {} do
		if item:IsA("Trail") and item.Enabled then
			trail = item
		end
	end
	local Theme = client:require("ReplicatedStorage.Shared.Theme")
	t.ok(trail and trail.Color == Theme.skin("sky").trail, "하늘빛 꼬리")
	t.eq(trail and trail.FaceCamera, true, "꼬리 빛은 늘 카메라를 본다(뒤에서 봐도 보이게)")
	client:mouseUp()
	sim:run(1)

	-- 모르는 게임패스 번호, 이미 나간 사람
	finishPurchase(sim, client, 999999, true)
	sim:run(0.3)
	t.eq(entry.profile.skin, "sky", "모르는 게임패스는 무시")
	sim:removeClient(client)
	sim:run(1)
	finishPurchase(sim, client, PASS.rose, true)
	sim:run(0.3)
end)

test("꾸며 낸 '샀다' 신호로는 스킨을 얻지 못한다", function(t)
	local sim, client = start(t, { studio = false, patch = withPasses })
	local entry = entryOf(sim, client)
	local checksBefore = sim.engine.passChecks

	-- 사지 않았는데 "샀다"는 신호만 온다
	signalPurchase(sim, client, PASS.rainbow, true)
	sim:run(1)
	t.eq(entry.paidSkins.rainbow, nil, "아직 주지 않는다(다시 확인하는 중)")
	t.ok(client:sees("구매를 확인하는 중입니다. 확인되면 바로 드립니다."), "안내")
	sim:run(8)
	t.eq(sim.engine.passChecks, checksBefore + 3, "세 번 물어본다")
	t.eq(entry.paidSkins.rainbow, nil, "스킨을 주지 않는다")
	t.eq(entry.profile.skin, "default", "쓰는 스킨도 그대로")
	t.eq(client:state().paidSkins.rainbow, nil, "클라이언트에도 없다")
	sim:run(280)
	t.ok(
		sim:runUntil(function()
			return client:sees("구매를 확인하지 못했습니다. 다시 접속하면 반영됩니다.")
		end, 60),
		"다섯 분 뒤에는 그만 묻고 알린다"
	)
	t.eq(entry.paidSkins.rainbow, nil, "끝까지 주지 않는다")
	local stopped = sim.engine.passChecks
	t.ok(stopped - checksBefore <= 16, "다섯 분 동안 물은 수 " .. stopped - checksBefore)
	sim:run(120)
	t.eq(sim.engine.passChecks, stopped, "더 묻지 않는다")
	t.eq(#sim.engine.warnings, 0, "경고 없음")
end)

test("구매가 조금 늦게 반영돼도 스킨을 준다", function(t)
	local sim, client = start(t, { studio = false, patch = withPasses })
	local entry = entryOf(sim, client)
	sim.engine.passLag = 2 -- 처음 두 번은 "안 가졌다"고 답한다
	finishPurchase(sim, client, PASS.rose, true)
	sim:run(1)
	t.eq(entry.paidSkins.rose, nil, "아직은 아니다")
	sim:run(8)
	t.eq(entry.paidSkins.rose, true, "다시 물어서 확인하고 준다")
	t.eq(entry.profile.skin, "rose", "바로 쓴다")
	t.ok(client:sees("장미 꼬리를 얻었습니다!"), "알림")
end)

test("구매 확인 요청이 실패하면 주지 않고 '확인하는 중'으로 두었다가, 답이 오면 준다", function(t)
	local sim, client = start(t, { studio = false, patch = withPasses })
	local entry = entryOf(sim, client)
	t.allowWarnings = true
	sim.engine.marketFails = true -- 로블록스에 물어볼 수 없다
	finishPurchase(sim, client, PASS.sky, true)
	sim:run(5)
	t.eq(entry.paidSkins.sky, nil, "신호만으로는 주지 않는다")
	t.eq(client:state().waitSkins.sky, true, "확인하는 중")
	client:keyPress(Enum.KeyCode.K)
	sim:run(0.3)
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "확인하는 중", "단추")
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("BuySkin", "sky")
	sim:run(0.3)
	t.eq(#sim.engine.prompts, 0, "두 번 사지 않게 구매 창을 띄우지 않는다")
	sim.engine.marketFails = false -- 로블록스가 돌아왔다
	sim:run(12)
	t.eq(entry.paidSkins.sky, true, "산 사람은 받는다")
	t.eq(entry.profile.skin, "sky", "바로 쓴다")
	t.eq(#sim.engine.warnings, 1, "확인에 실패했다는 것은 출력 창에 남긴다")
end)

test("스튜디오의 시험 구매는 확인 없이 스킨을 준다", function(t)
	local sim, client = start(t, { patch = withPasses })
	local entry = entryOf(sim, client)
	local checksBefore = sim.engine.passChecks
	-- 스튜디오의 시험 구매: 신호는 "샀다"지만 실제로 가진 것으로 기록되지는 않는다
	signalPurchase(sim, client, PASS.sky, true)
	sim:run(0.5)
	t.eq(sim.engine.passChecks, checksBefore, "확인하지 않는다")
	t.eq(entry.paidSkins.sky, true, "스킨을 얻는다")
	t.eq(entry.profile.skin, "sky", "바로 쓴다")
end)

test("전에 산 스킨은 다시 들어와도 가지고 있다", function(t)
	local store = Sim.newStore("ok")
	local sim = t.sim({ patch = withPasses })
	sim.engine.ownedPasses[1001] = { [PASS.rainbow] = true }
	sim:startServer({ store = store })
	local client = sim:addClient({ userId = 1001 })
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"접속"
	)
	local entry = entryOf(sim, client)
	t.eq(entry.paidSkins, { rainbow = true }, "가진 게임패스를 확인했다")
	client:keyPress(Enum.KeyCode.K)
	t.eq(client:text(SKINS .. "Skin_rainbow.Button"), "사용", "가진 스킨")
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "값 보기", "안 가진 스킨")
	client:click(SKINS .. "Skin_rainbow.Button")
	sim:run(0.3)
	t.eq(entry.profile.skin, "rainbow", "쓴다")
	sim:removeClient(client)
	sim:run(1)
	local saved = serde.decode("json", store.data["u_1001"])
	t.eq(saved.skin, "rainbow", "쓰던 스킨을 기억한다")
	t.eq(saved.skins, { "default" }, "산 스킨 목록은 저장하지 않는다(로블록스가 기억한다)")

	-- 다시 들어오면 그대로 쓰고 있다
	local again = sim:addClient({ userId = 1001 })
	t.ok(
		sim:runUntil(function()
			return again:state() ~= nil
		end, 20),
		"다시 접속"
	)
	t.eq(again:state().profile.skin, "rainbow", "쓰던 스킨 그대로")
	t.eq(again.serverPlayer:GetAttribute("ArrowSkin"), "rainbow", "겉으로 보이는 스킨")
end)

test("가지지 않은 스킨이 저장 자료에 적혀 있으면 기본으로 되돌린다", function(t)
	for _, skin in { "sky", "ember" } do
		local store = Sim.newStore("ok")
		store.data["u_1001"] = serde.encode("json", { skin = skin })
		local sim, client = start(t, { store = store, patch = withPasses, client = { userId = 1001 } })
		t.eq(entryOf(sim, client).profile.skin, "default", skin .. " -> 기본")
		t.eq(client.serverPlayer:GetAttribute("ArrowSkin"), "default", "겉으로 보이는 스킨")
		client:keyPress(Enum.KeyCode.K)
		t.eq(client:text(SKINS .. "Skin_default.Button"), "사용 중", "화면")
	end
end)

test("게임패스 확인이 실패해도 접속은 된다", function(t)
	t.allowWarnings = true
	local sim = t.sim({ patch = withPasses })
	sim.engine.marketFails = true
	sim:startServer({ store = Sim.newStore("ok") })
	local client = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"접속"
	)
	local entry = entryOf(sim, client)
	t.eq(entry.paidSkins, {}, "확인하지 못했으므로 새로 쓸 수는 없다")
	t.eq(entry.unknownSkins, { sky = true, rose = true, rainbow = true }, "'안 샀다'가 아니라 '모름'으로 적어 둔다")
	t.eq(sim.engine.passChecks, 9, "스킨마다 세 번까지 물어본다")
	t.eq(#sim.engine.warnings, 3, "출력 창에 남긴다(스킨마다 한 번)")
	client:keyPress(Enum.KeyCode.K)
	sim:run(1)
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "확인하는 중", "가졌는지 모르는 것은 팔지 않는다")
	faceStage(client, 1)
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	sim:run(0.3)
	t.ok((client.world.stats.received.Hit or 0) >= 3, "플레이는 된다")
end)

test("게임패스 확인이 한두 번 실패해도 다시 물어서 알아낸다", function(t)
	local sim = t.sim({ patch = withPasses })
	sim.engine.ownedPasses[1001] = { [PASS.sky] = true }
	sim.engine.marketFailCount = 2 -- 처음 두 번만 실패
	sim:startServer({ store = Sim.newStore("ok") })
	local client = sim:addClient({ userId = 1001 })
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"접속"
	)
	local entry = entryOf(sim, client)
	t.eq(entry.paidSkins, { sky = true }, "세 번째에 알아냈다")
	t.eq(entry.unknownSkins, {}, "모르는 스킨이 없다")
	t.eq(sim.engine.passChecks, 5, "실패한 것만 다시 물었다(3 + 1 + 1)")
	t.eq(#sim.engine.warnings, 0, "끝내 알아냈으면 경고를 남기지 않는다")
end)

test("산 스킨인지 확인하지 못했으면 쓰던 스킨을 벗기지 않는다", function(t)
	t.allowWarnings = true
	local store = Sim.newStore("ok")
	local saved = serde.encode("json", { skin = "sky", gold = 77 })
	store.data["u_1001"] = saved
	local sim = t.sim({ patch = withPasses })
	sim.engine.marketFails = true -- 로블록스 상점이 계속 답하지 않는다
	sim:startServer({ store = store })
	local client = sim:addClient({ userId = 1001 })
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"접속"
	)
	local entry = entryOf(sim, client)
	t.eq(entry.profile.skin, "sky", "쓰던 스킨을 그대로 둔다")
	t.eq(client.serverPlayer:GetAttribute("ArrowSkin"), "sky", "겉으로 보이는 스킨도 그대로")
	client:keyPress(Enum.KeyCode.K)
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "사용 중", "화면에도 쓰는 중으로 나온다")
	-- 다른 유료 스킨으로 바꿔 끼울 수는 없다(가졌는지 모르므로)
	t.eq(client:text(SKINS .. "Skin_rose.Button"), "확인하는 중", "확인하지 못한 다른 스킨은 아직 팔지 않는다")
	sim:removeClient(client)
	sim:run(1)
	t.eq(store.data["u_1001"], saved, "저장 자료의 스킨을 기본으로 덮어쓰지 않는다")
end)

test("확인하지 못한 날에도, 보스에게서 얻지 않은 보스 스킨은 기본으로 되돌린다", function(t)
	t.allowWarnings = true
	local store = Sim.newStore("ok")
	store.data["u_1001"] = serde.encode("json", { skin = "ember" })
	local sim = t.sim({ patch = withPasses })
	sim.engine.marketFails = true
	sim:startServer({ store = store })
	local client = sim:addClient({ userId = 1001 })
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"접속"
	)
	t.eq(entryOf(sim, client).profile.skin, "default", "게임패스와 상관없는 스킨은 평소대로 확인한다")
end)
