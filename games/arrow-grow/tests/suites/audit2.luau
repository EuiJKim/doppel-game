-- 두 번째 점검(docs/v3/audit-2.md)에서 고친 것: 첫 30초의 선물, 얇은 이름판, 거인 단추의 때, 환생 뒤의 조용한 30초,
-- 함께 쏘기, 꼭 주는 보스의 글, 안내 글, 첫 손 그림.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Journey = require("../harness/Journey")
local Sim = require("../harness/Sim")

local R = Sim.R
local test = Check.test
local HUD = Bot.HUD

Check.group("점검 2에서 고친 것")

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Giant", "Skills" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

-- 시험에서 서버 자료를 직접 고친 뒤 화면에 다시 보낸다.
local function resync(sim, entry)
	sim.sched:spawn(function()
		Bot.serverModule(sim, "PlayerService").sync(entry)
	end)
	sim:run(0.5)
end

-- tier 번까지 가진, 끝까지 강화한 사람으로 바꾼다.
local function makeStrong(sim, client, tier)
	local entry = Bot.entryOf(sim, client)
	local p = entry.profile
	for i = 1, tier do
		p.owned[i] = true
		p.gates[i] = true
	end
	p.equipped = tier
	p.enh[tier] = 10
	p.speedLv, p.critLv, p.stormLv = 24, 15, 10
	resync(sim, entry)
	return entry
end

local function unlucky()
	return 0.9999
end

test("처음 온 사람: 첫 명중에 폭풍, 첫 보스는 문에 깔려 나오고, 첫 보스는 꼭 2번 화살", function(t)
	local m = modules(t)
	local Rules, F, Profile = m.Rules, m.Formulas, m.Profile
	local p = Profile.new()
	local s = Rules.newSession(p)
	local special = Rules.specialDrop(p, 1)
	t.eq({ special.chance, special.pity }, { 1, 1 }, "확률 표시가 참말이다")
	t.eq(Rules.sureNext(p, 1), true, "꼭 준다")
	local now, gold = 1e9, 0
	local first = Rules.resolveShot(p, s, 1, unlucky, now)
	t.ok(first.stormEnd > now, "첫 명중에서 폭풍이 터진다")
	gold += first.gold
	local result, loot = first, nil
	local shots, crushed = 1, 0
	repeat
		now += 0.5
		local a, b = Rules.landFinale(p, s, unlucky, now)
		if a then
			gold += a.gold
			if a.crushed > 0 then
				crushed = a.crushed
				t.near(s.bossHp[1], F.stageDef(1).bossHp * (1 - m.Config.FIRST_CRUSH), 1e-6, "첫 보스는 문에 깔려 나오고")
			end
			loot = loot or b
		end
		if not loot then
			result, loot = Rules.resolveShot(p, s, 1, unlucky, now)
			gold += result.gold
			if result.crushed > 0 then
				crushed = result.crushed
				t.near(s.bossHp[1], F.stageDef(1).bossHp * (1 - m.Config.FIRST_CRUSH), 1e-6, "첫 보스는 문에 깔려 나오고")
			end
		end
		shots += 1
	until loot or shots > 100
	t.ok(crushed > 0, "문에 깔려 나온다")
	t.ok(shots * 0.5 < 12, string.format("빗나가지 않으면 12초 안: %.1f초", shots * 0.5))
	t.eq({ loot.arrow, loot.guaranteed }, { 2, true }, "꼭 강철 화살")
	t.eq(gold + loot.gold, F.gateGold(1, 1) + F.bossGold(1, false, 1), "골드의 합은 그대로다")
	t.eq(Rules.isFirst(p), false, "한 번뿐이다")
end)

test("첫 선물은 처음 온 사람의 1번 성에만 있다", function(t)
	local m = modules(t)
	local Rules, Profile = m.Rules, m.Profile
	local again = Profile.new()
	again.rebirths = 1
	local tried = Profile.new()
	tried.kills[1] = 1
	for name, p in { ["환생한 사람"] = again, ["이미 잡아 본 사람"] = tried } do
		local special = Rules.specialDrop(p, 1)
		t.eq({ special.chance, special.pity }, { m.Config.Stages[1].dropChance, m.Config.Stages[1].pity }, name .. ": 보통 확률")
		t.eq(Rules.newSession(p).greeted, 1, name .. ": 폭풍 선물 없음")
		t.eq(Rules.sureNext(p, 1), false, name .. ": 꼭 주지 않는다")
	end
	t.eq(Rules.gateCrack(tried, 1), 1, "보통 문")
end)

test(
	"처음 온 사람의 로봇: 첫 부서짐 3초, 첫 보스 12초, 첫 성 무너짐 20초 안. 느리고 서툰 사람도 30초 안",
	function(t)
		-- 로봇은 접속한 때부터 센다. 느린 사람은 4초 뒤에 시작해 절반만 맞히고 3.5초마다 0.9초 쉰다.
		for _, who in
			{
				{ name = "보통", begin = 2, aim = 0.85, broke = 3, boss = 12, fall = 20, rest = false },
				{ name = "느린 사람", begin = 4, aim = 0.55, broke = 7, boss = 30, fall = 30, rest = true },
			}
		do
			local worst = { 0, 0, 0 }
			for _, seed in { 1, 2, 16, 20 } do -- 스물을 재어 가장 느렸던 넷
				math.randomseed(seed * 77)
				-- 빗맞히고 쉬는 때는 따로 굴린다. 화면의 파편이 쓰는 난수와 섞이면 그림만 바꾸어도 사람이 달라진다.
				local state = seed * 7919
				local function chance()
					state = (state * 1664525 + 1013904223) % 4294967296
					return state / 4294967296
				end
				local sim, client = Bot.start(t, { studio = false })
				local from = sim.sched.now
				local seen = {}
				local StageView = client:require("ReplicatedStorage.Client.StageView")
				StageView.broke:Connect(function(kind)
					seen.broke = seen.broke or sim.sched.now - from
					if kind == "boss" then
						seen.boss = seen.boss or sim.sched.now - from
					elseif kind == "collapse" then
						seen.fall = seen.fall or sim.sched.now - from
					end
				end)
				sim:run(who.begin)
				client:mouseDown()
				while not seen.fall and sim.sched.now - from < 60 do
					Bot.faceStage(client, 1)
					if chance() > who.aim then
						local x, y, z = client:require("ReplicatedStorage.Shared.Layout").targetCenter(1, false)
						client:aimAt(R.Vector3.new(x + 17, y + 4, z))
					end
					sim:run(0.4)
					if who.rest and chance() < 0.1 then
						client:mouseUp()
						sim:run(0.9)
						client:mouseDown()
					end
				end
				for index, key in { "broke", "boss", "fall" } do
					worst[index] = math.max(worst[index], seen[key] or 99)
				end
			end
			print(
				string.format(
					"        %s: 첫 부서짐 %.1f초, 첫 보스 %.1f초, 성 무너짐 %.1f초 (넷 가운데 가장 늦은)",
					who.name,
					worst[1],
					worst[2],
					worst[3]
				)
			)
			t.ok(worst[1] <= who.broke, who.name .. " 첫 부서짐 " .. worst[1])
			t.ok(worst[2] <= who.boss, who.name .. " 첫 보스 " .. worst[2])
			t.ok(worst[3] <= who.fall, who.name .. " 성 무너짐 " .. worst[3])
		end
	end
)

test("휴대전화: 이름판은 얇은 띠이고 보스를 10%보다 적게 가린다. 확률 글은 보스가 나온 3초만", function(t)
	for _, size in { { 812, 375 }, { 667, 375 }, { 844, 390 } } do
		local sim, client = Bot.start(t, { studio = false, client = { touch = true, viewport = R.Vector2.new(size[1], size[2]) } })
		sim:run(7)
		local entry = makeStrong(sim, client, 10)
		entry.profile.gates[10], entry.profile.rebirths, entry.profile.best = true, 5, 10
		entry.profile.critLv = 1
		resync(sim, entry)
		Bot.faceStage(client, 10)
		sim:run(0.3)
		local label = size[1] .. "x" .. size[2]
		t.eq(client:find(HUD .. "Target.Sub").Visible, true, label .. " 처음에는 확률을 적는다")
		sim:run(3.5)
		t.eq(client:find(HUD .. "Target.Sub").Visible, false, label .. " 곧 거둔다")
		local factor = client:find("ArrowHud.Root"):FindFirstChildOfClass("UIScale").Scale
		local L = client:require("ReplicatedStorage.Shared.Layout")
		local cam, tan = L.startView(client:position()), math.tan(math.rad(35))
		local function project(p)
			local q = cam:PointToObjectSpace(p)
			return size[1] / 2 + q.X / -q.Z / tan * size[2] / 2, size[2] / 2 - q.Y / -q.Z / tan * size[2] / 2
		end
		local def = client:require("ReplicatedStorage.Shared.Formulas").stageDef(10)
		local fx, fy, fz = L.bossFeet(10)
		local x1, y1 = project(R.Vector3.new(fx - def.bossH * 0.35, fy + def.bossH, fz))
		local x2, y2 = project(R.Vector3.new(fx + def.bossH * 0.35, fy, fz))
		x1, y1 = math.max(0, x1), math.max(0, y1)
		local cover = 0
		for _, name in { "Target", "Resources", "BackButton", "NextButton", "Gain" } do
			local item = client:find(HUD .. name)
			if item.Visible then
				local wide, at = sim.engine:absolute(item)
				local ax, ay = at.X * factor, at.Y * factor + Sim.Engine.TOPBAR_INSET
				local w = math.min(x2, ax + wide.X * factor) - math.max(x1, ax)
				local h = math.min(y2, ay + wide.Y * factor) - math.max(y1, ay)
				cover += math.max(0, w) * math.max(0, h)
			end
		end
		local share = cover / ((x2 - x1) * (y2 - y1))
		t.ok(share < 0.1, string.format("%s 보스를 가리는 몫 %.1f%%", label, share * 100))
	end
end)

test("거인의 단추는 25초 앞에 뜨고, 멀리 보이는 것은 60초 앞 그대로다", function(t)
	local m = modules(t)
	t.eq({ m.Giant.CALL, m.Giant.WARN }, { 25, 60 }, "때")
	t.ok(m.Giant.CALL - m.Giant.LEAD >= 10, "단추를 누르고 떠날 때까지 마음을 바꿀 틈이 있다")
end)

test("환생한 뒤 30초: 새 화살과 황금 보스만 글로 알리고, 끝낸 일은 모아서 한 줄", function(t)
	local sim, client = Bot.start(t, { studio = false })
	sim:run(1)
	local Hud, Banner = client:require("ReplicatedStorage.Client.Hud"), client:require("ReplicatedStorage.Client.Banner")
	local root = client:find("ArrowHud.Root")
	Hud.hush()
	t.near(Hud.hushLeft(), 30, 0.1, "30초")
	Hud.banner("나무 성문 돌파!", "", nil, Banner.GATE)
	Hud.banner("조각 비!", "", nil, Banner.PRIZE)
	sim:run(0.1)
	t.ok(root.BannerTitle.Text ~= "조각 비!" and root.BannerTitle.Text ~= "나무 성문 돌파!", "작은 소식은 안 뜬다")
	Hud.banner("황금 보스 격파!", "", nil, Banner.GOLDEN)
	t.eq(root.BannerTitle.Text, "황금 보스 격파!", "황금 보스")
	Hud.banner("7. 새 화살!", "", nil, Banner.ARROW)
	t.eq(root.BannerTitle.Text, "7. 새 화살!", "새 화살")

	local entry = Bot.entryOf(sim, client)
	entry.profile.rebirths = 2
	resync(sim, entry)
	sim:run(20) -- 환생 연출이 끝나기를 기다린다
	for _ = 1, 3 do
		if Hud.panelOpen() then
			client:keyPress(R.Enum.KeyCode.R) -- 별을 쓰는 창을 닫는다
			sim:run(0.3)
		end
	end
	sim:run(0.2)
	Hud.hush()
	local function toasts(word)
		local count = 0
		for _, child in root.Toasts:GetChildren() do
			if child.Name == "Toast" and string.find(child.Text, word, 1, true) then
				count += 1
			end
		end
		return count
	end
	local jobs = entry.profile.daily.cards[1].jobs
	jobs[1].have, jobs[2].have = jobs[1].need, jobs[2].need
	resync(sim, entry)
	sim:run(2)
	t.eq(toasts("오늘의 일"), 0, "조용한 동안에는 미룬다")
	sim:run(28.5)
	t.eq(toasts("오늘의 일 2개를 끝냈습니다"), 1, "끝나면 한 줄로 모아 알린다")
	t.eq(Hud.hushLeft(), 0, "조용한 때가 끝났다")
end)

test(
	"함께 쏘기: 같은 성 앞의 둘은 폭풍이 1.2배로 차고, 한 사람이 무너뜨리면 옆 사람 폭풍이 찬다. 골드와 피해는 그대로",
	function(t)
		local m = modules(t)
		local Rules, Profile, F = m.Rules, m.Profile, m.Formulas
		local function shoot(together)
			local p = Profile.new()
			p.kills[1] = 1
			local s = Rules.newSession(p)
			s.charge, s.together = 0, together
			local result = Rules.resolveShot(p, s, 1, unlucky, 1e9)
			return s.charge, result.damage, result.gold
		end
		local a, damageA, goldA = shoot(false)
		local b, damageB, goldB = shoot(true)
		t.near(a, F.stormCharge(m.Profile.new()), 1e-9, "혼자는 그대로")
		t.near(b / a, 1.2, 1e-9, "함께면 1.2배")
		t.eq({ damageA, goldA }, { damageB, goldB }, "피해와 골드는 같다")
		local s = Rules.newSession(Profile.new())
		s.charge = 0.5
		t.eq(Rules.cheer(s, 100), true, "응원")
		t.near(s.charge, 0.75, 1e-9, "폭풍이 찬다")
		t.eq(Rules.cheer(s, 105), false, "10초에 한 번")
		t.near(s.charge, 0.75, 1e-9, "그대로")
		s.stormEnd, s.charge = 120, 0
		t.eq(Rules.cheer(s, 111), true, "폭풍 중에도 조각은 쏟아진다")
		t.eq(s.charge, 0, "폭풍 중에는 차지 않는다")

		-- 서버에서: 둘이 같은 성 앞에서 쏘면 켜지고, 한 사람이 떠나면 꺼진다
		local sim = t.sim({})
		sim:startServer({ store = Sim.newStore("ok") })
		local one, two = sim:addClient({ userId = 1 }), sim:addClient({ userId = 2 })
		t.ok(
			sim:runUntil(function()
				return one:state() ~= nil and two:state() ~= nil
			end, 20),
			"둘 다 들어왔다"
		)
		local first, second = Bot.entryOf(sim, one), Bot.entryOf(sim, two)
		one:mouseDown()
		Bot.faceStage(one, 1)
		sim:run(1.5)
		t.eq(first.session.together, false, "혼자 쏘면 꺼져 있다")
		local rained = 0
		local Together = two:require("ReplicatedStorage.Client.Together")
		local was = Together.rain
		Together.rain = function(stage)
			rained += 1
			was(stage)
		end
		second.profile.kills[1] = 1 -- 옆 사람은 아직 오래 걸린다
		two:mouseDown()
		Bot.faceStage(two, 1)
		sim:run(1.5)
		t.eq({ first.session.together, second.session.together }, { true, true }, "둘이 쏘면 둘 다 켜진다")
		t.ok(string.find(two:text(HUD .. "Storm.Label"), "함께", 1, true) or second.session.stormEnd > 0, "게이지에 적힌다")
		t.ok(
			sim:runUntil(function()
				Bot.faceStage(one, 1)
				Bot.faceStage(two, 1)
				return first.profile.owned[2]
			end, 30),
			"첫 사람이 성을 무너뜨린다"
		)
		sim:run(0.5)
		t.eq(rained, 1, "옆 사람에게 조각이 쏟아진다")
		one:mouseUp()
		sim:run(2)
		t.eq(second.session.together, false, "한 사람이 멈추면 꺼진다")
	end
)

test("꼭 주는 때가 찼으면 그렇게 적는다: 못 얻은 횟수, 깊은 성의 9분", function(t)
	local sim, client = Bot.start(t, { studio = false })
	sim:run(1)
	local entry = makeStrong(sim, client, 2)
	local Config = client:require("ReplicatedStorage.Shared.Config")
	entry.profile.gates[2] = true
	entry.profile.pity[2] = Config.Stages[2].pity - 1
	resync(sim, entry)
	Bot.faceStage(client, 2)
	sim:run(0.5)
	t.eq(client:text(HUD .. "Target.Sub"), "다음 보스가 꼭 금 화살을 줍니다!", "횟수")
	t.eq(client:find(HUD .. "Target.PityTrack.Pity").Size.X.Scale, 1, "막대가 가득 찬다")

	local m = modules(t)
	local p = m.Profile.new()
	for i = 1, 10 do
		p.owned[i] = true
	end
	p.tier, p.equipped, p.best = 20, 20, 20
	p.paceNow[#p.paceNow] = m.Config.Deep.patience - 1
	t.eq(m.Rules.sureNext(p, 20), false, "아직")
	p.paceNow[#p.paceNow] += 1
	t.eq(m.Rules.sureNext(p, 20), true, "9분이 찼다")
	t.eq(m.Rules.sureNext(p, 19), false, "지나온 성은 아니다")
end)

test("환생한 사람에게는 평소에 안내 글이 없고, 막혀서 환생이 이득일 때만 알려 준다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	sim:run(1)
	local entry = makeStrong(sim, client, 3)
	entry.profile.rebirths = 2
	resync(sim, entry)
	Bot.faceStage(client, 3)
	sim:run(0.3)
	t.eq(client:find(HUD .. "Hint").Visible, false, "평소에는 없다")
	local p = entry.profile
	for i = 1, 10 do
		p.owned[i] = true
	end
	p.tier, p.equipped, p.best, p.wear, p.powerLv, p.starLv.power = 30, 30, 30, 1e6, 0, 0
	local m = modules(t)
	t.eq(m.Rules.rebirthPays(p), true, "막혔다")
	p.starLv.power = 200
	t.eq(m.Rules.rebirthPays(p), false, "힘이 넘치면 아니다")
	p.starLv.power, p.wear = 0, 0
	t.eq(m.Rules.rebirthPays(p), false, "아직 환생할 수 없으면 말하지 않는다")
end)

test(
	"첫 손 그림: 첫 명중 전까지만 과녁과 손이 보이고, 20초 누르고 있으면 계속 쏘기가 금빛이 된다",
	function(t)
		for _, touch in { false, true } do
			local sim, client =
				Bot.start(t, { studio = false, client = if touch then { touch = true, viewport = R.Vector2.new(812, 375) } else {} })
			sim:run(0.5)
			t.ok(client:find("ArrowHud.Hand") ~= nil, "손이 보인다")
			local Theme = client:require("ReplicatedStorage.Shared.Theme")
			local auto = client:find(HUD .. "AutoButton")
			t.ok(auto.BackgroundColor3 ~= Theme.Gold, "처음에는 보통 단추")
			Bot.faceStage(client, 1)
			if touch then
				client:touchDown(client:find("ArrowHud.FireButton"))
			else
				client:mouseDown()
			end
			sim:run(2)
			t.eq(client:find("ArrowHud.Hand"), nil, "맞히면 사라진다")
			sim:run(19)
			t.eq(auto.BackgroundColor3, Theme.Gold, "금빛")
			client:require("ReplicatedStorage.Client.Hud").toggleAuto()
			client:require("ReplicatedStorage.Client.Hud").toggleAuto()
			sim:run(0.3)
			t.ok(auto.BackgroundColor3 ~= Theme.Gold, "써 보면 그만둔다")
		end
	end
)

test("하루 120분, 환생 130번 뒤에도 환생 뒤 3분에 새 화살이 6개 넘게 쏟아진다", function(t)
	local m = modules(t)
	local least, count = math.huge, 0
	for seed = 1, 4 do
		local me = Journey.new(m, seed, {})
		Journey.days(me, 120, 30)
		for index = 130, me.profile.rebirths do
			local _, climbed = Journey.burst(me, index, 180)
			if climbed then
				least, count = math.min(least, climbed), count + 1
			end
		end
	end
	print(string.format("        환생 %d번 가운데 가장 적은 때 %d개", count, least))
	t.ok(count > 50, "130번을 넘겼다")
	t.ok(least >= 6, "3분에 " .. least .. "개")
end, 60)
