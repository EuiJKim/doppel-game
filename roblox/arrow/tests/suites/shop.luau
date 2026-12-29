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

local SKINS = HUD .. "SkinPanel."
local PASS = { sky = 1111, rose = 2222, rainbow = 3333 }

-- 게임패스 번호를 채운 설정.
local function withPasses(Config)
	for _, def in Config.Skins do
		if PASS[def.id] then
			def.passId = PASS[def.id]
		end
	end
end

local function finishPurchase(sim, client, passId, purchased)
	local market = sim.server.dm:GetService("MarketplaceService")
	sim.engine:fire(market, "PromptGamePassPurchaseFinished", sim.engine:wrap(client.serverPlayer), passId, purchased)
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
	t.ok(client:sees("아직 판매 준비 중인 스킨입니다."), "안내")
end)

test("사면 바로 쓰게 되고, 취소하면 아무 일도 없다", function(t)
	local sim, client = start(t, {
		patch = withPasses,
		before = function(sim)
			sim.engine.passPrices[PASS.sky] = 75 -- 로블록스에 등록된 실제 가격(설정의 49와 다르게)
		end,
	})
	local entry = entryOf(sim, client)
	client:keyPress(Enum.KeyCode.K)
	t.eq(client:text(SKINS .. "Skin_rose.Button"), "R$ 49", "가격을 읽지 못한 스킨은 설정의 가격")
	sim:run(1)
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "R$ 75", "읽어 온 실제 가격으로 바뀐다")
	t.eq(client:text(SKINS .. "Skin_rainbow.Button"), "R$ 99", "설정의 가격")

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
	finishPurchase(sim, client, PASS.sky, true)
	sim:run(0.3)
	t.eq(entry.paidSkins.sky, true, "스킨을 얻는다")
	t.eq(entry.profile.skin, "sky", "바로 쓴다")
	t.eq(client:state().paidSkins.sky, true, "클라이언트도 안다")
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "사용 중", "버튼 글자")
	t.ok(client:sees("하늘빛 꼬리 스킨을 얻었습니다!"), "알림")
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
	t.ok(client:sees("이미 가진 스킨입니다."), "안내")

	-- 스킨을 쓴 화살은 꼬리 색이 다르다
	faceStage(client, 1)
	client:mouseDown()
	sim:run(0.6)
	local fx = client.world.dm:GetService("Workspace"):FindFirstChild("ArrowFx")
	local arrow = fx and fx:FindFirstChild("Arrow")
	t.ok(arrow, "날아가는 화살")
	local trail = arrow and arrow:FindFirstChildWhichIsA("Trail", true)
	local Theme = client:require("ReplicatedStorage.Shared.Theme")
	t.ok(trail and trail.Color == Theme.skin("sky").trail, "하늘빛 꼬리")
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
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "R$ 49", "안 가진 스킨")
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
	t.eq(entryOf(sim, client).paidSkins, {}, "확인하지 못했으므로 없는 것으로 본다")
	t.eq(#sim.engine.warnings, 3, "출력 창에 남긴다(스킨마다)")
	client:keyPress(Enum.KeyCode.K)
	sim:run(1)
	t.eq(client:text(SKINS .. "Skin_sky.Button"), "R$ 49", "가격은 설정의 값을 쓴다")
	faceStage(client, 1)
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	sim:run(0.3)
	t.ok((client.world.stats.received.Hit or 0) >= 3, "플레이는 된다")
end)
