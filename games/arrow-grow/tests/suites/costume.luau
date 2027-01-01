-- 꾸미기 상점(docs/design-shop.md): 입어 보기, 사기와 실패, 되돌아온 것, 다른 곳에서 산 것, 저장 칸, 말과 화면.
-- 그림이 아직 없는 물건도 여기서는 있는 것으로 치고 규칙만 본다.

local serde = require("@lune/serde")

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local R = Sim.R
local test = Check.test
local HUD = Bot.HUD
local ITEM = HUD .. "ShopPanel.List.Item_"

Check.group("꾸미기 상점")

local PASS = { blast_flower = 501, bow_wing = 502, cape_wave = 503, stand = 504, slots = 505, sky = 506, floor_petal = 507 }

local function open(Config, shared)
	for id, pass in PASS do
		Config.Passes[id] = pass
	end
	for _, item in shared("Shop").Items do
		item.drawn = true
	end
end

local function own(sim, userId, ids)
	local owned = {}
	for _, id in ids do
		owned[PASS[id]] = true
	end
	sim.engine.ownedPasses[userId] = owned
end

local function buy(sim, client, id, really)
	if really then
		local owned = sim.engine.ownedPasses[client.userId] or {}
		owned[PASS[id]] = true
		sim.engine.ownedPasses[client.userId] = owned
	end
	sim.engine:fire(
		sim.server.dm:GetService("MarketplaceService"),
		"PromptGamePassPurchaseFinished",
		sim.engine:wrap(client.serverPlayer),
		PASS[id],
		really
	)
end

local function act(sim, client, name, arg)
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer(name, arg)
	sim:run(0.5)
end

local function openShop(sim, client)
	client:require("ReplicatedStorage.Client.ShopPanel").toggle()
	sim:run(0.5)
end

-- 상점이 있는 서버에 userId 로 들어온다. ids 는 이미 산 것.
local function visit(t, ids, options)
	options = options or {}
	local sim = t.sim({ studio = false, patch = open })
	own(sim, 1001, ids or {})
	if options.before then
		options.before(sim)
	end
	sim:startServer({ store = options.store or Sim.newStore("ok") })
	local client = sim:addClient({ userId = 1001, touch = options.touch, viewport = options.viewport })
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"접속"
	)
	return sim, client, Bot.entryOf(sim, client)
end

test("물건: 열두 가지, 자리와 번호가 맞고, 팔면 안 되는 것이 없다", function(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local Shop = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Shop")
	local Config = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Config")
	t.eq(#Shop.Items, 12, "열두 가지")
	local ids, numbers = {}, {}
	for _, item in Shop.Items do
		ids[item.id] = true
		local pass = Config.Passes[item.id]
		t.ok(type(pass) == "number" and pass >= 0 and pass % 1 == 0, item.id .. " 게임 패스 번호")
		t.ok(pass == 0 or not numbers[pass], item.id .. " 번호가 다른 물건과 겹치지 않는다")
		t.ok(pass == 0 or item.drawn, item.id .. " 그림이 없는 것은 번호를 넣지 않는다")
		numbers[pass] = true
		t.ok(table.find({ "tail", "blast", "bow", "floor", "cape", "stand", "slots" }, item.slot) ~= nil, "자리 " .. item.slot)
		for _, word in { "골드", "재료", "확률", "배", "행운", "오늘만", "마지막", "지금", "한정", "남은" } do
			t.eq(string.find(item.name .. item.desc, word, 1, true), nil, item.id .. ": 쓰지 않는 말 " .. word)
		end
	end
	for id in Config.Passes do
		t.ok(ids[id], "번호마다 물건이 있다 " .. id)
	end
	for _, def in Config.Skins do
		t.eq(def.source == "pass", Shop.item(def.id) ~= nil, "파는 꼬리는 상점에 있고, 얻는 꼬리는 없다 " .. def.id)
	end
	-- 그림이 없으면 번호를 넣어도 팔지 않는다
	Config.Passes.bow_wing = 77
	Shop.item("bow_wing").drawn = false
	t.eq({ Shop.pass("bow_wing"), Shop.canTry("bow_wing") }, { 0, false }, "그림이 없는 것")
	Shop.item("bow_wing").drawn = true
	t.eq({ Shop.pass("bow_wing"), Shop.canTry("bow_wing") }, { 77, true }, "그림이 있는 것")
end)

test(
	"입어 보기: 10초 동안 나에게만 보이고, 서버는 모르고, 끝나면 원래대로. 사라는 창은 뜨지 않는다",
	function(t)
		local sim, client, entry = visit(t, { "cape_wave" })
		local other = sim:addClient({ userId = 2002 })
		sim:run(5)
		act(sim, client, "Wear", "cape_wave")
		local Look = client:require("ReplicatedStorage.Client.Look")
		local me = sim.engine:wrap(client.world.dm:GetService("Players")).LocalPlayer
		local seenByOther = other:require("ReplicatedStorage.Client.Look")
		local function otherSees(slot)
			for _, player in sim.engine:wrap(other.world.dm:GetService("Players")):GetPlayers() do
				if player.UserId == 1001 then
					return seenByOther.of(player, slot)
				end
			end
			return "?"
		end
		t.eq(Look.of(me, "cape"), "cape_wave", "입고 있는 것")
		t.eq(otherSees("cape"), "cape_wave", "남에게도 보인다")
		local before = serde.encode("json", entry.profile.shop)

		openShop(sim, client)
		t.eq(client:click(ITEM .. "bow_wing.Try"), true, "입어 보기")
		sim:run(0.3)
		t.eq(client:find(HUD .. "ShopPanel").Visible, false, "창이 닫혀 내 모습이 보인다")
		t.eq(Look.of(me, "bow"), "bow_wing", "입었다")
		t.eq(Look.of(me, "cape"), "cape_wave", "다른 자리는 그대로")
		t.eq(otherSees("bow"), "", "남에게는 안 보인다")
		t.ok(string.find(client:text(HUD .. "Hint"), "날개 활을 입어 보는 중", 1, true), "안내")
		t.eq(client:find(HUD .. "Hint").Visible, true, "안내가 보인다")
		sim:run(9)
		t.eq(Look.of(me, "bow"), "bow_wing", "9초에도 입고 있다")
		sim:run(1.5)
		t.eq(Look.of(me, "bow"), "", "원래대로")
		t.ok(client:sees("원래 모습으로 돌아왔습니다"), "한 줄 알림")
		t.eq(string.find(client:text(HUD .. "Hint"), "입어 보는", 1, true), nil, "안내도 돌아온다")
		t.eq(client:find(HUD .. "ShopPanel").Visible, false, "상점이 저절로 열리지 않는다")
		t.eq(#sim.engine.prompts, 0, "구매 창을 띄우지 않는다")
		t.eq(serde.encode("json", entry.profile.shop), before, "서버의 자료는 그대로")

		-- 입은 자리에 다른 것을 입어 보면, 끝난 뒤 앞의 것으로 돌아온다. 몇 번이든 된다
		for _ = 1, 3 do
			t.eq(Look.try("cape_star"), true, "또 입어 본다")
			t.eq(Look.of(me, "cape"), "cape_star", "입어 보는 것")
			sim:run(10.5)
			t.eq(Look.of(me, "cape"), "cape_wave", "입던 것으로")
		end
		-- 이어서 다른 것을 누르면 앞의 것은 벗는다
		Look.try("bow_wing")
		sim:run(5)
		Look.try("blast_flower")
		t.eq({ Look.of(me, "bow"), Look.of(me, "blast") }, { "", "blast_flower" }, "하나씩만")
		sim:run(9.5)
		t.eq(Look.of(me, "blast"), "blast_flower", "새로 10초를 센다")
		t.eq(Look.try("slots"), false, "저장 칸은 입어 볼 것이 없다")
		t.eq(Look.try("없는 것"), false, "모르는 것")
	end
)

test(
	"입어 보기: 꼬리는 내 화살에 바로 붙고, 불꽃은 기다리지 않고 세 번 터진다. 환생하면 끝난다",
	function(t)
		local sim, client, entry = visit(t)
		Bot.faceStage(client, 1)
		local Look = client:require("ReplicatedStorage.Client.Look")
		local ShopFx = client:require("ReplicatedStorage.Client.ShopFx")
		local bursts = {}
		local was = ShopFx.blast
		ShopFx.blast = function(point, id, outer, inner, size)
			table.insert(bursts, { id, outer, inner })
			was(point, id, outer, inner, size)
		end
		Look.try("sky")
		t.eq(Look.tail(), "sky", "꼬리")
		t.eq(entry.profile.skin, "default", "서버는 그대로")
		sim:run(10.5)
		t.eq(Look.tail(), "default", "원래 꼬리")
		entry.profile.daily.colors, entry.profile.daily.flame = 1, 1
		act(sim, client, "ShopOpen")
		Bot.serverModule(sim, "PlayerService").changed(entry)
		sim:run(0.5)
		Look.try("blast_flower")
		sim:run(10.5)
		t.eq(#bursts, 3, "세 번")
		local outer = client:require("ReplicatedStorage.Client.RareFx").flame(1)
		t.eq({ bursts[1][1], bursts[1][2] }, { "blast_flower", outer }, "모양은 산 것, 색은 놀이로 얻은 것")

		for i = 1, 10 do
			entry.profile.owned[i], entry.profile.gates[i] = true, true
		end
		entry.profile.wear = 1e9
		Bot.serverModule(sim, "PlayerService").changed(entry)
		sim:run(0.5)
		Look.try("bow_wing")
		act(sim, client, "Rebirth")
		t.eq(Look.trying(), nil, "환생하면 그 자리에서 끝난다")
	end
)

test("사기: 취소, 성공, 꾸며 낸 신호, 늦은 답, 이미 가진 것, 벗기와 입기", function(t)
	local sim, client, entry = visit(t, {}, {
		before = function(sim)
			sim.engine.passPrices[PASS.bow_wing] = 133
		end,
	})
	openShop(sim, client)
	t.eq(client:text(ITEM .. "bow_wing.Button"), "R$ 133", "로블록스의 값")
	t.eq(client:text(ITEM .. "stand.Button"), "값 보기", "값을 모르면 지어내지 않는다")
	t.eq(client:text(ITEM .. "bow_moon.Button"), "준비 중", "번호가 없는 것")
	t.eq(client:click(ITEM .. "bow_moon.Button"), false, "눌러지지 않는다")
	act(sim, client, "ShopTest", "bow_moon")
	t.eq(entry.paidSkins.bow_moon, nil, "시험으로 켜기는 실제 서버에서 통하지 않는다")

	client:click(ITEM .. "bow_wing.Button")
	sim:run(0.3)
	t.eq(sim.engine.prompts[1].passId, PASS.bow_wing, "구매 창")
	buy(sim, client, "bow_wing", false)
	sim:run(0.3)
	t.eq({ entry.paidSkins.bow_wing, entry.profile.shop.bow }, {}, "취소하면 그대로")
	t.eq(client:text(ITEM .. "bow_wing.Button"), "R$ 133", "단추도 그대로")

	buy(sim, client, "bow_wing", true)
	sim:run(0.5)
	t.eq({ entry.paidSkins.bow_wing, entry.profile.shop.bow }, { true, "bow_wing" }, "사면 바로 입는다")
	t.eq(client.serverPlayer:GetAttribute("LookBow"), "bow_wing", "남에게 보인다")
	t.ok(client:sees("날개 활을 얻었습니다!"), "알림")
	t.eq(client:text(ITEM .. "bow_wing.Button"), "벗기", "단추")
	client:click(ITEM .. "bow_wing.Button")
	sim:run(0.5)
	t.eq(entry.profile.shop.bow, nil, "벗는다")
	t.eq(client.serverPlayer:GetAttribute("LookBow"), "", "남에게도")
	client:click(ITEM .. "bow_wing.Button")
	sim:run(0.5)
	t.eq(entry.profile.shop.bow, "bow_wing", "다시 입는다")
	act(sim, client, "BuySkin", "bow_wing")
	t.eq(#sim.engine.prompts, 1, "이미 가진 것은 다시 팔지 않는다")
	t.ok(client:sees("이미 가진 꾸미기입니다."), "안내")

	-- 사지 않았는데 신호만 왔다
	local market = sim.server.dm:GetService("MarketplaceService")
	sim.engine:fire(market, "PromptGamePassPurchaseFinished", sim.engine:wrap(client.serverPlayer), PASS.stand, true)
	sim:run(1)
	t.eq(entry.paidSkins.stand, nil, "주지 않는다")
	t.ok(client:sees("구매를 확인하는 중입니다. 확인되면 바로 드립니다."), "알려 준다")
	-- 로블록스의 답이 늦다
	sim.engine.passLag = 2
	buy(sim, client, "stand", true)
	sim:run(20)
	t.eq(entry.paidSkins.stand, true, "늦어도 준다")
	t.eq(client.serverPlayer:GetAttribute("LookStand"), "1r0", "진열대에는 내가 얻은 화살이 놓인다")

	-- 남의 것, 이상한 값
	for _, arg in { "cape_star", "slots", "tail", 5, {}, "" } do
		act(sim, client, "Wear", arg)
		act(sim, client, "TakeOff", arg)
	end
	t.eq(entry.profile.shop, { bow = "bow_wing", stand = "stand" }, "가지지 않은 것은 못 입는다")
end)

test(
	"다른 곳에서 산 것은 상점을 열면 보이고, 되돌려받은 것은 벗겨진다. 방금 산 것은 빼앗지 않는다",
	function(t)
		local sim, client, entry = visit(t, { "cape_wave" })
		act(sim, client, "Wear", "cape_wave")
		sim:run(21)
		own(sim, 1001, { "cape_wave", "blast_flower" }) -- 웹에서 샀다
		openShop(sim, client)
		sim:run(0.5)
		t.eq(entry.paidSkins.blast_flower, true, "찾았다")
		t.eq(entry.profile.shop.blast, nil, "저절로 입히지는 않는다")
		t.ok(client:sees("꽃 불꽃을 이제 쓸 수 있습니다"), "알림")
		t.eq(client:text(ITEM .. "blast_flower.Button"), "입기", "단추")

		local checks = sim.engine.passChecks
		openShop(sim, client)
		openShop(sim, client)
		t.eq(sim.engine.passChecks, checks, "여닫아도 자주 묻지 않는다")

		openShop(sim, client)
		sim:run(21)
		buy(sim, client, "bow_wing", true)
		sim:run(0.5)
		own(sim, 1001, { "blast_flower" }) -- 망토는 되돌려받았다. 방금 산 활은 답이 아직 안 바뀌었다
		openShop(sim, client)
		sim:run(0.5)
		t.eq({ entry.paidSkins.cape_wave, entry.profile.shop.cape }, {}, "되돌려받은 것은 벗겨진다")
		t.eq(entry.profile.shop.bow, "bow_wing", "방금 산 것은 그대로")

		-- 답이 없으면 아무것도 빼앗지 않는다
		t.allowWarnings = true
		sim:run(21)
		sim.engine.marketFails = true
		openShop(sim, client)
		openShop(sim, client)
		sim:run(4)
		t.eq({ entry.paidSkins.blast_flower, entry.profile.shop.bow }, { true, "bow_wing" }, "그대로")
	end
)

test("저장: 입은 것과 저장 칸이 남고, 산 목록은 적지 않는다. 다시 왔을 때 없는 것은 벗긴다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = visit(t, { "bow_wing", "cape_wave", "slots" }, { store = store })
	act(sim, client, "Wear", "bow_wing")
	act(sim, client, "Wear", "cape_wave")
	act(sim, client, "LookSave", 1)
	act(sim, client, "TakeOff", "cape")
	act(sim, client, "LookSave", 4) -- 가운데가 빈 칸
	sim:removeClient(client)
	sim:run(1)
	local saved = serde.decode("json", store.data["u_1001"])
	t.eq(saved.shop, { bow = "bow_wing" }, "입은 것")
	t.eq(saved.looks.L1.shop, { bow = "bow_wing", cape = "cape_wave" }, "첫 칸")
	t.eq(saved.looks.L4.shop, { bow = "bow_wing" }, "넷째 칸")
	t.eq(saved.paidSkins, nil, "산 목록은 적지 않는다")

	own(sim, 1001, { "cape_wave" }) -- 활과 저장 칸을 되돌려받았다
	local again = sim:addClient({ userId = 1001 })
	sim:runUntil(function()
		return again:state() ~= nil
	end, 20)
	local entry = Bot.entryOf(sim, again)
	t.eq(entry.profile.shop, {}, "없는 활은 벗긴다")
	t.ok(entry.profile.looks.L4 ~= nil, "담아 둔 칸은 지우지 않는다")
	act(sim, again, "LookWear", 4)
	t.ok(again:sees("비어 있는 저장 칸입니다"), "잠긴 칸은 입지 못한다")
	act(sim, again, "LookWear", 1)
	t.eq(entry.profile.shop, { cape = "cape_wave" }, "첫 칸은 누구나. 없는 것만 빠진다")
end)

test("로블록스가 답하지 않는 접속: 입던 것을 벗기지 않는다", function(t)
	t.allowWarnings = true
	local store = Sim.newStore("ok")
	store.data["u_1001"] = serde.encode("json", { shop = { bow = "bow_wing" } })
	local sim, _, entry = visit(t, {}, {
		store = store,
		before = function(sim)
			sim.engine.marketFails = true
		end,
	})
	t.eq(entry.profile.shop, { bow = "bow_wing" }, "그대로")
	t.eq(entry.paidSkins, {}, "새로 줄 수는 없다")
	t.ok(sim.sched.now > 0, "접속은 된다")
end)

test("망가진 저장: 모르는 물건, 안 맞는 자리, 이상한 칸은 버리고 세기는 그대로다", function(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local function shared(name)
		return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	local Profile, Shop, Formulas = shared("Profile"), shared("Shop"), shared("Formulas")
	for _, raw in
		{
			{ shop = 5, looks = "x" },
			{ shop = { bow = "cape_wave", cape = 3, tail = "sky", ["없는 자리"] = "bow_wing" }, looks = { L1 = 3, L9 = {} } },
			{
				shop = { bow = {} },
				looks = { { skin = "sky" }, L2 = { skin = {}, shop = { bow = "stand" }, wear = { bow = "a", x = 1 }, flame = 0 / 0 } },
			},
		}
	do
		local p = Profile.sanitize(raw)
		t.eq(p.shop, {}, "입은 것이 없다")
		t.eq(p.looks.L1, nil, "첫 칸은 비었다")
		if p.looks.L2 then
			t.eq(p.looks.L2, { skin = "default", shop = {}, wear = {}, flame = 0 }, "안전한 모양")
		end
		Profile.sanitize(Profile.pack(p))
	end
	local p = Profile.new()
	local owned = {}
	local power = Formulas.dps(p)
	for _, item in Shop.Items do
		owned[item.id] = true
		Shop.wear(p, owned, item.id)
	end
	t.eq(Formulas.dps(p), power, "모두 입어도 세기는 같다")
	t.eq(Formulas.goldScale(p), Formulas.goldScale(Profile.new()), "골드도 같다")
	local copy = Profile.copy(p)
	copy.shop.bow = "bow_wing"
	t.eq(p.shop.bow, "bow_moon", "복사본을 고쳐도 원본은 그대로다")
end)

test("진열대: 별난 화살부터, 모자라면 최고 기록부터. 이상한 글자도 읽는다", function(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local Profile = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Profile")
	local Shop = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Shop")
	local p = Profile.new()
	t.eq(Shop.trophies(p), "1r0", "처음에는 나무 화살 하나")
	p.best = 27
	t.eq(Shop.trophies(p), "27r0,26r0,25r0", "기록")
	p.codex.rare = { 1, 2, 8 }
	t.eq(Shop.trophies(p), "4r3,2r2,1r1", "은하, 무지개, 반짝")
	p.codex.rare = { 0, 0, 8 }
	t.eq(Shop.readTrophies(Shop.trophies(p)), { { arrow = 4, rare = 3 }, { arrow = 27, rare = 0 }, { arrow = 26, rare = 0 } }, "읽기")
	t.eq(Shop.readTrophies("999r9,xx,0r0"), { { arrow = 120, rare = 3 }, { arrow = 1, rare = 0 } }, "한도")
	t.eq(Shop.readTrophies(nil), {}, "없음")
end)

test("저장 칸: 한 벌(꼬리, 산 것, 도감의 상, 불꽃 색)을 통째로 갈아입는다. 사면 다섯 칸", function(t)
	local sim, client, entry = visit(t, { "bow_wing", "sky" })
	local p = entry.profile
	p.peak, p.daily.colors = 1e60, 3
	act(sim, client, "Wear", "bow_wing")
	act(sim, client, "Wear", "sky")
	act(sim, client, "floor", 1)
	act(sim, client, "Flame", 2)
	openShop(sim, client)
	local looks = HUD .. "ShopPanel.List.Looks."
	t.eq(client:find(looks .. "Look1").Visible, true, "한 칸은 누구나")
	t.eq(client:find(looks .. "Look2").Visible, false, "나머지는 산 사람만")
	client:click(looks .. "Save")
	client:click(looks .. "Look1")
	sim:run(0.5)
	act(sim, client, "TakeOff", "bow")
	act(sim, client, "Skin", "default")
	act(sim, client, "floor", 3)
	act(sim, client, "Flame", 1)
	t.eq(client:text(looks .. "Look1"), "1 · 입기", "담겼다")
	client:click(looks .. "Look1")
	sim:run(0.5)
	t.eq({ p.skin, p.shop.bow, p.codex.wear.floor, p.daily.flame }, { "sky", "bow_wing", 1, 2 }, "한 번에 돌아온다")
	act(sim, client, "LookSave", 2)
	t.eq(p.looks.L2, nil, "잠긴 칸")
	buy(sim, client, "slots", true)
	sim:run(0.5)
	t.eq(client:find(looks .. "Look5").Visible, true, "사면 다섯 칸")
	act(sim, client, "LookSave", 5)
	t.ok(p.looks.L5 ~= nil, "담는다")
	for _, arg in { 0, 6, 1.5, "1", {}, 0 / 0 } do
		act(sim, client, "LookSave", arg)
		act(sim, client, "LookWear", arg)
	end
	local count = 0
	for _ in p.looks do
		count += 1
	end
	t.eq(count, 2, "이상한 번호는 버린다")
	-- 환생해도 꾸미기는 남는다
	for i = 1, 10 do
		p.owned[i] = true
	end
	p.wear = 1e9
	act(sim, client, "Rebirth")
	t.eq({ p.rebirths, p.shop.bow, p.looks.L5 ~= nil }, { 1, "bow_wing", true }, "환생해도 남는다")
end)

test("남의 큰 한 방도 산 모양으로 보인다. 먼 사람과 산 적 없는 사람은 안 보인다", function(t)
	local sim, client, entry = visit(t, { "blast_flower" })
	local other = sim:addClient({ userId = 2002 })
	sim:run(6)
	act(sim, client, "Wear", "blast_flower")
	local count = { 0, 0 }
	for index, who in { client, other } do
		who:require("ReplicatedStorage.Client.ShopFx").blast = function(_, id)
			t.eq(id, "blast_flower", "모양")
			count[index] += 1
		end
	end
	Bot.faceStage(client, 1)
	Bot.faceStage(other, 1)
	entry.profile.kills[1] = 1
	entry.session.charge = 1
	client:mouseDown()
	sim:run(12)
	client:mouseUp()
	sim:run(2)
	t.ok(count[1] >= 1, "내 화면 " .. count[1])
	t.eq(count[2], count[1], "옆 사람 화면에도 같은 수")
end)

test("상점 단추: 첫 환생 전에는 없고, 그 뒤에도 수수하다. 저절로 열리지 않는다", function(t)
	local sim, client, entry = visit(t)
	sim:run(1)
	t.eq(client:find(HUD .. "ShopButton").Visible, false, "처음에는 없다")
	client:keyPress(R.Enum.KeyCode.K)
	sim:run(0.3)
	t.eq(client:click(HUD .. "SkinPanel.ToShop"), true, "스킨·설정 창에서는 늘 열 수 있다")
	sim:run(0.3)
	t.eq({ client:find(HUD .. "ShopPanel").Visible, client:find(HUD .. "SkinPanel").Visible }, { true, false }, "상점")
	client:click(HUD .. "ShopPanel.Close")
	entry.profile.rebirths = 1
	Bot.serverModule(sim, "PlayerService").sync(entry)
	sim:run(25)
	local button = client:find(HUD .. "ShopButton")
	local Theme = client:require("ReplicatedStorage.Shared.Theme")
	t.eq({ button.Visible, button.BackgroundColor3 }, { true, Theme.Ui.panel }, "회색 단추")
	t.eq(client:find(HUD .. "ShopPanel").Visible, false, "저절로 열리지 않는다")
	local said = 0
	for _, text in client:visibleTexts() do
		if string.find(text, "상점", 1, true) then
			said += 1
		end
	end
	t.eq(said, 1, "상점이라는 말은 그 단추 하나뿐이다(알림 없음)")
end)

test("휴대전화와 PC: 상점 창이 화면 안에 들어가고 단추가 손가락 크기이며 서로 겹치지 않는다", function(t)
	for _, size in { { 568, 320, true }, { 667, 375, true }, { 844, 390, true }, { 1280, 720, false } } do
		local sim, client = visit(t, { "slots" }, { touch = size[3], viewport = R.Vector2.new(size[1], size[2]) })
		openShop(sim, client)
		local label = size[1] .. "x" .. size[2]
		local scale = client:find("ArrowHud.Root"):FindFirstChildOfClass("UIScale").Scale
		local function rect(path)
			local item = client:find(path)
			local wide, at = sim.engine:absolute(item)
			return at.X * scale, at.Y * scale, (at.X + wide.X) * scale, (at.Y + wide.Y) * scale
		end
		local x1, y1, x2, y2 = rect(HUD .. "ShopPanel")
		t.ok(x1 >= -1 and y1 >= -1 and x2 <= size[1] + 1 and y2 <= size[2] - Sim.Engine.TOPBAR_INSET + 1, label .. " 창이 화면 안")
		local a1, b1, a2, b2 = rect(ITEM .. "sky.Try")
		local c1 = rect(ITEM .. "sky.Button")
		t.ok(a2 <= c1, label .. " 두 단추가 떨어져 있다")
		if size[3] then
			t.ok(a2 - a1 >= 40 and b2 - b1 >= 40, string.format("%s 손가락 크기 %.0fx%.0f", label, a2 - a1, b2 - b1))
		end
		local looks = HUD .. "ShopPanel.List.Looks."
		local _, _, last = rect(looks .. "Look5")
		t.ok(last <= rect(looks .. "Save"), label .. " 저장 칸 다섯이 담기 단추와 겹치지 않는다")
	end
end)

test("상점 단추는 어느 화면에서도 다른 단추와 겹치지 않는다", function(t)
	for _, size in { { 568, 320, true }, { 844, 390, true }, { 1024, 768, true }, { 1024, 600, false }, { 1280, 720, false } } do
		local sim, client, entry = visit(t, {}, { touch = size[3], viewport = R.Vector2.new(size[1], size[2]) })
		local p = entry.profile
		for i = 1, 10 do
			p.owned[i], p.gates[i] = true, true
		end
		p.rebirths, p.wear, p.gold, p.best = 3, 1e9, 1e12, 10
		Bot.serverModule(sim, "PlayerService").changed(entry)
		sim:run(3)
		local label = size[1] .. "x" .. size[2]
		local function rect(item)
			local wide, at = sim.engine:absolute(item)
			return at.X, at.Y, at.X + wide.X, at.Y + wide.Y
		end
		local shop = client:find(HUD .. "ShopButton")
		local x1, y1, x2, y2 = rect(shop)
		t.eq(shop.Visible, true, label .. " 보인다")
		local seen = 0
		-- 거인 단추는 거인이 와 있을 때만 보이지만 그 자리도 비워 둔다
		for _, item in client:find("ArrowHud.Root"):GetChildren() do
			if item ~= shop and item:IsA("TextButton") and (item.Visible or item.Name == "GiantButton") then
				seen += 1
				local a1, b1, a2, b2 = rect(item)
				t.ok(
					a2 <= x1 + 1 or a1 >= x2 - 1 or b2 <= y1 + 1 or b1 >= y2 - 1,
					string.format("%s: %s 와 겹친다 (%d,%d)-(%d,%d)", label, item.Name, a1, b1, a2, b2)
				)
			end
		end
		t.ok(seen >= 3, label .. " 다른 단추 " .. seen)
	end
end)

test("답이 늦어도 3초면 시작하고, 늦은 답은 뒤에 반영한다. 묻는 일은 물건마다 하나다", function(t)
	local store = Sim.newStore("ok")
	store.data["u_1001"] = serde.encode("json", { shop = { bow = "bow_wing", cape = "cape_wave" } })
	local sim = t.sim({ studio = false, patch = open })
	own(sim, 1001, { "bow_wing" })
	sim.engine.passSlow = 15
	sim:startServer({ store = store })
	local client = sim:addClient({ userId = 1001 })
	local from = sim.sched.now
	sim:runUntil(function()
		return client:state() ~= nil
	end, 60)
	t.ok(sim.sched.now - from < 3.6, string.format("%.1f초 만에 시작한다(전에는 15.2초)", sim.sched.now - from))
	local entry = Bot.entryOf(sim, client)
	t.eq(entry.profile.shop, { bow = "bow_wing", cape = "cape_wave" }, "모르는 동안은 입던 그대로")
	openShop(sim, client)
	t.eq(client:text(ITEM .. "stand.Button"), "확인하는 중", "단추")
	act(sim, client, "ShopOpen")
	sim:run(15)
	t.eq(entry.paidSkins, { bow_wing = true }, "늦은 답을 반영했다")
	t.eq(entry.unknownSkins, {}, "모르는 것이 없다")
	t.eq(entry.profile.shop, { bow = "bow_wing" }, "없는 망토는 이제 벗긴다")
	t.eq(client:state().paidSkins, { bow_wing = true }, "화면도 안다")
	t.eq(client:text(ITEM .. "stand.Button"), "값 보기", "이제 살 수 있다")
	local count = 0
	for _ in PASS do
		count += 1
	end
	t.eq(sim.engine.passChecks, count, "하나씩만 물었다")
end)

test(
	"답이 없는 동안의 신호는 주지 않고, 50번을 보내도 물음이 늘지 않는다. 산 사람은 답이 오는 대로 받는다",
	function(t)
		t.allowWarnings = true
		local sim, client, entry = visit(t, {})
		sim.engine.marketFails = true
		local before = sim.engine.passChecks
		for _ = 1, 50 do
			buy(sim, client, "cape_wave", false)
			sim.engine:fire(
				sim.server.dm:GetService("MarketplaceService"),
				"PromptGamePassPurchaseFinished",
				sim.engine:wrap(client.serverPlayer),
				PASS.cape_wave,
				true
			)
		end
		sim:run(8)
		t.ok(sim.engine.passChecks - before <= 3, "8초 동안 물은 수 " .. sim.engine.passChecks - before)
		t.eq({ entry.paidSkins.cape_wave, entry.profile.shop.cape }, {}, "주지 않는다")
		act(sim, client, "Wear", "cape_wave")
		t.eq(entry.profile.shop.cape, nil, "입지도 못한다")
		sim.engine.marketFails = false
		sim:run(30)
		t.eq(entry.paidSkins.cape_wave, nil, "답이 '안 가졌다'면 끝까지 주지 않는다")
		own(sim, 1001, { "cape_wave" }) -- 정말 산 것이 늦게 보였다
		sim:run(31)
		t.eq({ entry.paidSkins.cape_wave, entry.profile.shop.cape }, { true, "cape_wave" }, "30초 안에 받는다")
	end
)

test("묻는 사이에 사도, 사기 전의 답으로 거절하지 않는다", function(t)
	local sim, client, entry = visit(t, {})
	sim:run(21)
	sim.engine.passSlow = 2
	openShop(sim, client)
	buy(sim, client, "bow_wing", true)
	sim:run(5)
	t.eq(entry.profile.shop.bow, "bow_wing", "받고 입었다")
end)

test("웹에서 산 것이 몇 분 늦게 보여도, 상점을 연 뒤 다섯 분 안에는 저절로 들어온다", function(t)
	local sim, client, entry = visit(t, {})
	sim:run(21)
	openShop(sim, client)
	local before = sim.engine.passChecks
	sim:run(170)
	own(sim, 1001, { "bow_wing" })
	sim:run(130)
	t.eq({ entry.paidSkins.bow_wing, entry.profile.shop.bow }, { true }, "들어왔다. 저절로 입히지는 않는다")
	local asked = sim.engine.passChecks - before
	sim:run(300)
	t.eq(sim.engine.passChecks - before, asked, "그 뒤에는 묻지 않는다")
end)

test("로블록스가 답하지 않는 접속에서 저장 칸을 입어도 산 것이 벗겨지지 않는다", function(t)
	t.allowWarnings = true
	local store = Sim.newStore("ok")
	local sim, client = visit(t, { "bow_wing", "cape_wave", "slots" }, { store = store })
	act(sim, client, "Wear", "bow_wing")
	act(sim, client, "LookSave", 1)
	act(sim, client, "Wear", "cape_wave")
	act(sim, client, "LookSave", 3)
	sim:removeClient(client)
	sim:run(3)
	local later, visitor, entry = visit(t, { "bow_wing" }, {
		store = store,
		before = function(s)
			s.engine.marketFails = true
		end,
	})
	openShop(later, visitor)
	local looks = HUD .. "ShopPanel.List.Looks."
	t.eq({ visitor:find(looks .. "Look2").Visible, visitor:find(looks .. "Look3").Visible }, { false, true }, "담아 둔 칸은 보인다")
	act(later, visitor, "LookWear", 1)
	t.eq(entry.profile.shop, { bow = "bow_wing" }, "첫 칸")
	act(later, visitor, "LookWear", 3)
	t.eq(entry.profile.shop, { bow = "bow_wing", cape = "cape_wave" }, "셋째 칸도")
	later.engine.marketFails = false
	later:run(61)
	t.eq(entry.profile.shop, { bow = "bow_wing" }, "답이 오면 정말 없는 것만 벗긴다")
end)

test("입어 보는 중에 사면 '원래 모습으로'라고 하지 않고 조용히 끝난다", function(t)
	local sim, client, entry = visit(t, {})
	local Look = client:require("ReplicatedStorage.Client.Look")
	openShop(sim, client)
	client:click(ITEM .. "bow_wing.Try")
	sim:run(2)
	buy(sim, client, "bow_wing", true)
	sim:run(0.5)
	t.eq({ Look.trying(), entry.profile.shop.bow }, { nil, "bow_wing" }, "입어 보기가 끝나고 내 것이 되었다")
	t.eq(string.find(client:text(HUD .. "Hint"), "입어 보는", 1, true), nil, "안내 글도 돌아온다")
	for _ = 1, 24 do
		sim:run(0.5)
		t.ok(not client:sees("원래 모습으로 돌아왔습니다"), "그런 글은 없다")
	end
	Look.try("bow_wing") -- 입고 있는 것을 입어 봐도
	sim:run(10.3)
	t.eq({ Look.trying(), client:sees("원래 모습으로 돌아왔습니다") }, { nil, false }, "조용히 끝난다")
end)

test("스튜디오: 번호를 만들기 전에도 시험으로 켜고 끈다", function(t)
	local sim, client = Bot.start(t, {
		studio = true,
		patch = function(_, shared)
			shared("Shop").item("bow_wing").drawn = true
			shared("Shop").item("bow_moon").drawn = false
		end,
	})
	local entry = Bot.entryOf(sim, client)
	openShop(sim, client)
	t.eq(client:text(ITEM .. "bow_wing.Button"), "시험으로 켜기", "단추")
	t.eq(client:text(ITEM .. "bow_moon.Button"), "준비 중", "그림이 없는 것은 시험도 없다")
	client:click(ITEM .. "bow_wing.Button")
	sim:run(0.5)
	t.eq(entry.profile.shop.bow, "bow_wing", "켰다")
	act(sim, client, "ShopTest", "bow_wing")
	t.eq({ entry.paidSkins.bow_wing, entry.profile.shop.bow }, {}, "껐다")
	act(sim, client, "ShopTest", "bow_moon")
	act(sim, client, "ShopTest", {})
	t.eq(entry.paidSkins, {}, "없는 것")
end)
