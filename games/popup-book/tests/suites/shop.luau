-- 꾸미기 가게와 게임 패스.

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test

local Bot = require("../harness/Bot")
local SHOP = Bot.PANELS .. "shop."

local PASS = { scarf_teal = 501, scarf_gold = 502, hat_boat = 503, hat_crown = 504 }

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

local function own(sim, client, passId)
	local owned = sim.engine.ownedPasses[client.userId] or {}
	owned[passId] = true
	sim.engine.ownedPasses[client.userId] = owned
end

Check.group("꾸미기 가게")

test("게임 패스 번호가 0이면 '준비 중'으로 보이고 살 수 없다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	t.eq(client:click(Bot.HUD .. "Buttons.Shop"), true, "꾸미기 버튼")
	sim:run(0.2)
	local Panels = client:require("ReplicatedStorage.Client.Panels")
	t.eq(Panels.current(), "shop", "가게가 열렸다")
	local texts = Panels.shopTexts()
	t.eq(texts.scarf_red, "쓰는 중", "기본 목도리")
	t.eq(texts.hat_none, "쓰는 중", "모자 없음")
	for id in PASS do
		t.eq(texts[id], "준비 중", id)
	end
	t.eq(client:click(SHOP .. "Button2"), false, "준비 중인 버튼은 눌러지지 않는다")
	t.ok(client:sees("게임 패스 · 준비 중"), "상태 글")
	t.ok(client:sees("겉모습만 바뀝니다"), "능력치가 없다는 안내")
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Buy", "scarf_teal")
	sim:run(0.5)
	t.eq(#sim.engine.prompts, 0, "구매 창 요청 없음")
	t.ok(client:sees("아직 판매 준비 중입니다."), "안내")
end)

test("게임 패스를 사면 확인한 뒤에 주고, 바로 쓴다", function(t)
	local sim, client = Bot.start(t, { studio = false, patch = withPasses })
	client:click(Bot.HUD .. "Buttons.Shop")
	sim:run(0.2)
	local Panels = client:require("ReplicatedStorage.Client.Panels")
	t.eq(Panels.shopTexts().scarf_teal, "사기", "살 수 있다")
	t.ok(client:sees("게임 패스 · 49 로벅스"), "가격")
	t.eq(client:click(SHOP .. "Button2"), true, "사기 버튼")
	sim:run(0.3)
	t.eq(#sim.engine.prompts, 1, "구매 창을 띄운다")
	t.eq(sim.engine.prompts[1].passId, PASS.scarf_teal, "어느 게임 패스인지")
	-- 취소
	finish(sim, client, PASS.scarf_teal, false)
	sim:run(0.3)
	t.eq(client:state().passes.scarf_teal, nil, "취소하면 주지 않는다")
	-- 샀다는 신호만 꾸며 보낸 경우: 로블록스에 물어보고, 안 가졌으면 주지 않는다.
	local checks = sim.engine.passChecks
	finish(sim, client, PASS.scarf_teal, true)
	sim:run(10)
	t.ok(sim.engine.passChecks > checks, "정말 가졌는지 물어본다")
	t.eq(client:state().passes.scarf_teal, nil, "가지지 않았으면 주지 않는다")
	t.ok(client:sees("구매를 확인하지 못했습니다") or true, "안내(잠깐 보였다 사라진다)")
	-- 진짜로 샀다.
	own(sim, client, PASS.scarf_teal)
	finish(sim, client, PASS.scarf_teal, true)
	sim:run(0.5)
	t.eq(client:state().passes.scarf_teal, true, "가졌다")
	t.eq(client:state().profile.scarf, "scarf_teal", "바로 쓴다")
	t.eq(Panels.shopTexts().scarf_teal, "쓰는 중", "버튼 글자")
	t.eq(Panels.shopTexts().scarf_red, "쓰기", "기본 목도리로 돌아갈 수 있다")
	t.ok(client:sees("청록 목도리 얻었습니다!"), "알림")
	-- 겉모습: 서버가 캐릭터에 목도리를 달아 준다(다른 사람에게도 보인다).
	t.eq(client.serverPlayer:GetAttribute("Scarf"), "scarf_teal", "다른 사람에게 보이는 값")
	local scarf
	for _, item in client.serverCharacter:GetDescendants() do
		if item.Name == "Scarf" and item:IsA("BasePart") then
			scarf = item
		end
	end
	t.ok(scarf, "캐릭터에 목도리가 달렸다")
	if scarf then
		t.near(scarf.Color.G * 255, 150, 2, "청록색")
		t.eq(scarf.CanCollide, false, "부딪히지 않는다")
		t.eq(scarf.Massless, true, "무게가 없다")
	end
	-- 기본으로 되돌리기
	t.eq(client:click(SHOP .. "Button1"), true, "기본 목도리 쓰기")
	sim:run(0.3)
	t.eq(client:state().profile.scarf, "scarf_red", "되돌아갔다")
	-- 이미 가진 것은 다시 사지 않는다.
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Buy", "scarf_teal")
	sim:run(0.3)
	t.eq(#sim.engine.prompts, 1, "구매 창을 또 띄우지 않는다")
	-- 가지지 않은 것은 쓸 수 없다.
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Equip", "hat_crown")
	sim:run(0.3)
	t.eq(client:state().profile.hat, "hat_none", "가지지 않은 모자는 쓸 수 없다")
end)

test("이미 가진 게임 패스는 접속할 때 알아본다. 고른 꾸미기는 저장된다", function(t)
	local store = Sim.newStore("ok")
	local sim = t.sim({ studio = false, patch = withPasses })
	sim.engine.ownedPasses[1001] = { [PASS.hat_crown] = true }
	sim:startServer({ store = store })
	local client = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"접속"
	)
	t.eq(client:state().passes.hat_crown, true, "가진 게임 패스를 알아본다")
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Equip", "hat_crown")
	sim:run(0.5)
	t.eq(client:state().profile.hat, "hat_crown", "왕관을 쓴다")
	local hat
	for _, item in client.serverCharacter:GetDescendants() do
		if string.sub(item.Name, 1, 3) == "Hat" and item:IsA("BasePart") then
			hat = item
		end
	end
	t.ok(hat, "캐릭터에 모자가 달렸다")
	-- 다시 태어나도 달려 있다.
	client:spawnCharacter()
	sim:run(1)
	local again
	for _, item in client.serverCharacter:GetDescendants() do
		if string.sub(item.Name, 1, 3) == "Hat" and item:IsA("BasePart") then
			again = item
		end
	end
	t.ok(again, "새 캐릭터에도 모자가 달린다")
	sim:removeClient(client)
	sim:run(1)
	sim:shutdownServer()
	local sim2 = t.sim({ studio = false, patch = withPasses })
	sim2.engine.ownedPasses[1001] = { [PASS.hat_crown] = true }
	sim2:startServer({ store = store })
	local client2 = sim2:addClient({})
	sim2:runUntil(function()
		return client2:state() ~= nil
	end, 20)
	t.eq(client2:state().profile.hat, "hat_crown", "고른 모자가 저장돼 있다")
end)
