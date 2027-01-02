-- 3판에서 새로 생긴 것: 환생과 별, 끝없는 성, 새 강화, 계속 쏘기, 빛의 단계, 옛 저장의 이전.

local serde = require("@lune/serde")

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local HUD = Bot.HUD
local serverModule, entryOf, start, faceStage = Bot.serverModule, Bot.entryOf, Bot.start, Bot.faceStage
local Enum = Sim.R.Enum
local PANEL = HUD .. "RebirthPanel."

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function constant(value)
	return function()
		return value
	end
end

-- 1번부터 n번까지 가진 사람의 저장 자료.
local function holding(m, n)
	local profile = m.Profile.new()
	for i = 1, math.min(n, 10) do
		profile.owned[i] = true
		profile.gates[i] = true
	end
	if n > 10 then
		profile.tier = n
		profile.gates[10] = false
	end
	profile.equipped, profile.best = n, n
	return profile
end

local function resync(sim, entry)
	sim.sched:spawn(function()
		serverModule(sim, "PlayerService").changed(entry)
	end)
	sim:run(0.5)
end

-- 서버 자료를 n번 화살까지 가진 사람으로 바꾼다.
local function give(sim, client, n, ready)
	local entry = entryOf(sim, client)
	local m = {
		Profile = serverModule(sim, "PlayerService") and sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Profile"),
		Rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules"),
		Formulas = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Formulas"),
	}
	for key, value in holding(m, n) do
		entry.profile[key] = value
	end
	if ready then
		entry.profile.wear = m.Formulas.wearNeed(entry.profile.rebirths)
	end
	local session = m.Rules.newSession(entry.profile)
	for key, value in session do
		entry.session[key] = value
	end
	resync(sim, entry)
	return entry, m
end

Check.group("3판: 환생과 끝없는 성")

test("2판 저장 열 가지를 읽어도 아무것도 줄지 않고, 기차부터는 바로 환생할 수 있다", function(t)
	local m = modules(t)
	for best = 1, 10 do
		local raw = {
			v = 2,
			gold = 1e15 - best, -- 2판의 끝은 1e15였다
			mats = {},
			owned = {},
			enh = {},
			gates = {},
			kills = {},
			pity = {},
			equipped = math.max(1, best - 1),
			speedLv = best * 2,
			critLv = best,
			stormLv = best,
			skins = if best > 5 then { "default", "ember" } else { "default" },
			skin = if best > 5 then "ember" else "default",
			seconds = 1000 * best,
			calm = best % 2 == 0,
			goldenSeen = true,
		}
		for i = 1, 10 do
			raw.mats[i] = if i <= best then 7 * i else 0
			raw.owned[i] = i <= best
			raw.enh[i] = if i <= best then i else 0
			raw.gates[i] = i < best
			raw.kills[i] = if i < best then 10 + i else 0
			raw.pity[i] = if i == best then 3 else 0
		end
		raw = serde.decode("json", serde.encode("json", raw))
		local p = m.Profile.sanitize(raw)
		t.eq(p.tailPity, if best == 10 then 3 else 0, "10번 성의 횟수는 별똥별 꼬리의 것으로 옮긴다")
		raw.pity[10] = 0
		for key, value in raw do
			if key ~= "v" then
				t.eq(p[key], value, string.format("%d번까지 가진 사람의 %s", best, key))
			end
		end
		t.eq(p.v, 5, "새 판")
		t.eq({ p.best, p.rebirths, p.stars, p.record }, { best, 0, 0, 5 }, "환생 자료의 처음 값")
		t.near(p.peak, m.Formulas.dps(p), 1e-6, "지금 힘이 곧 가장 높은 힘")
		t.eq(m.Rules.canRebirth(p), best >= 6, "기차부터 바로 환생할 수 있다 " .. best)
		if best >= 6 then
			local _, _, stars = m.Rules.rebirth(p, m.Rules.newSession(p), 0)
			t.eq(stars, best + 10 * (best - 5), "받는 별 " .. best)
			t.eq({ p.skins, p.skin, p.seconds, p.speedLv }, { raw.skins, raw.skin, raw.seconds, raw.speedLv }, "환생해도 남는 것")
		end
	end
	local moon = holding(m, 10)
	t.eq(m.Formulas.rebirthStars(10, 10, moon.record, 0), 60, "달을 가진 2판 사람은 첫 환생에 별 60개")
	-- 저장은 글자로 적고 그대로 돌아온다
	local big = m.Profile.new()
	big.gold, big.peak = 123456789012345678901234, 3.3333333333333335e123
	local back = m.Profile.sanitize(serde.decode("json", serde.encode("json", m.Profile.pack(big))))
	t.eq({ back.gold, back.peak }, { big.gold, big.peak }, "아주 큰 수도 그대로 돌아온다")
	for _, bad in { "inf", "nan", "-5", "x", "1e999", 0 / 0, math.huge } do
		t.eq(m.Profile.sanitize({ v = 3, gold = bad }).gold, 0, "이상한 골드는 0 " .. tostring(bad))
	end
	t.eq(m.Profile.sanitize({ v = 3, gold = "1e300" }).gold, 1e200, "끝에서 멈춘다")
end)

test("환생: 지우는 것과 남는 것, 별, 시작 화살", function(t)
	local m = modules(t)
	local Rules, F = m.Rules, m.Formulas
	local p = holding(m, 7)
	local session = Rules.newSession(p)
	p.gold, p.speedLv, p.critLv, p.powerLv, p.magnetLv, p.stormLv = 5e9, 9, 4, 5, 6, 3
	p.mats[3], p.enh[7], p.pity[7], p.kills[7], p.tailPity, p.peak = 8, 4, 5, 22, 17, 1e12
	t.eq((Rules.rebirth(p, session, 0)), false, "활시위가 닳기 전에는 안 된다")
	t.eq({ p.gold, p.rebirths, p.stars }, { 5e9, 0, 0 }, "거절되면 아무것도 바뀌지 않는다")
	for _ = 1, 719 do
		Rules.wear(p, 1)
	end
	t.eq(Rules.canRebirth(p), false, "12분이 덜 찼다")
	Rules.wear(p, 1)
	t.eq(Rules.canRebirth(p), true, "첫 판은 쏘기 12분")
	local ok, _, stars = Rules.rebirth(p, session, 0)
	t.eq({ ok, stars, p.stars }, { true, 7 + 20, 27 }, "화살 번호 7 + 새 기록 둘")
	t.eq({ p.gold, p.critLv, p.powerLv, p.magnetLv, p.stormLv, p.wear }, { 0, 0, 0, 0, 0, 0 }, "지우는 강화")
	t.eq({ p.mats[3], p.enh[7], p.pity[7], p.owned[2], p.gates[1], p.equipped }, { 0, 0, 0, false, false, 1 }, "지우는 것")
	t.eq({ p.speedLv, p.kills[7], p.tailPity, p.peak, p.best, p.record, p.rebirths }, { 9, 22, 17, 1e12, 7, 7, 1 }, "남는 것")
	t.eq({ session.gateHp[1], session.stormEnd, session.charge }, { 300, 0, 0.5 }, "성문은 새로 선다")
	t.eq((Rules.rebirth(p, session, 0)), false, "곧바로 또 할 수는 없다")
	-- 같은 번호로 다시 환생하면 새 기록 몫이 없다
	t.eq(F.rebirthStars(7, 7, p.record, 0), 7, "기록을 넘지 않으면 번호만큼")

	-- 별 강화
	t.eq((Rules.upgradeStar(p, session, "nope")), false, "없는 것")
	t.eq((Rules.upgradeStar(p, session, 5)), false, "글자가 아닌 것")
	local before = F.shotDamage(p)
	t.eq((Rules.upgradeStar(p, session, "power")), true, "별의 힘")
	t.ok(F.shotDamage(p) > before, "세진다")
	p.stars = 1000
	p.best = 20
	while Rules.upgradeStar(p, session, "start") do
	end
	t.eq(F.startArrow(p), 5, "시작 화살은 최고 기록보다 15 아래까지")
	t.eq({ p.equipped, p.owned[3], p.owned[6] }, { 5, true, false }, "이번 판에도 바로 든다")
	local left = p.stars
	t.ok(Rules.spendStars(p, session) > 0 and p.stars < left and p.stars >= 0, "별 모두 쓰기")
	p.stars = 0
	t.eq((Rules.upgradeStar(p, session, "gold")), false, "별이 없으면 못 산다")
	-- 환생한 뒤에는 시작 화살부터
	local late = holding(m, 30)
	late.starLv.start = 14
	late.wear = F.wearNeed(0)
	local lateSession = Rules.newSession(late)
	t.eq((Rules.rebirth(late, lateSession, 0)), true, "30번에서 환생")
	t.eq({ late.equipped, late.tier, lateSession.deep }, { 15, 15, 15 }, "15번 화살로 시작하고 그 성이 선다")
	t.eq(F.forks(1, false, late.rebirths), 3, "환생 1번이면 세 갈래부터")
end)

test("끝없는 성: 새 화살을 얻으면 성이 바뀌고, 앞 성으로 돌아가도 체력이 거저 차지 않는다", function(t)
	local m = modules(t)
	local Rules, F = m.Rules, m.Formulas
	local p = holding(m, 10)
	local s = Rules.newSession(p)
	s.charge, s.goldenStreak = -1e9, -1e9
	t.eq(s.deep, 10, "10번 성")
	local function kill(roll)
		s.bossHp[10] = 1
		return Rules.resolveShot(p, s, 10, constant(roll), 0)
	end
	local _, loot = kill(0.021) -- 여러 단계 뛰기에는 걸리지 않는 값
	t.eq({ loot.arrow, loot.nextStage, s.deep, p.tier, p.equipped }, { 11, 11, 11, 11, 11 }, "11번 화살과 11번 성")
	t.eq({ p.gates[10], s.gateHp[10], F.arrowDef(11).damage }, { false, 1.2e12, 10485760 }, "새 성문, 체력은 열 배")
	t.eq({ p.tierEnh, p.tierMats, p.tierPity }, { 0, 0, 0 }, "새 번호의 강화는 0부터")
	-- 아직 못 가는 성, 이상한 번호
	for _, bad in { 12, 0, -1, 1.5, 121, "3", 0 / 0, math.huge } do
		t.eq((Rules.goStage(p, s, bad)), false, "갈 수 없다 " .. tostring(bad))
	end
	t.eq((Rules.goStage(p, s, nil)), false, "번호가 없다")
	-- 성문을 조금 깎고 같은 성을 다시 고르면 그대로
	s.gateHp[10] = 5
	Rules.goStage(p, s, 11)
	t.eq(s.gateHp[10], 5, "같은 성을 골라도 체력이 그대로")
	s.gateHp[10] = 1
	Rules.resolveShot(p, s, 10, constant(0.9), 0)
	t.eq({ p.gates[10], p.tierGate }, { true, 11 }, "성문을 부쉈다")
	t.eq((Rules.goStage(p, s, 10)), true, "앞 성으로")
	t.eq({ s.deep, p.gates[10], s.bossHp[10] }, { 10, true, 1.2e11 }, "10번 성의 문은 이미 부서져 있다")
	local gold = p.gold
	local result, again = kill(0)
	t.eq({ again.arrow, again.mats > 0, s.deep }, { 0, true, 10 }, "앞 성에서는 화살이 나오지 않고 성도 바뀌지 않는다")
	t.ok(result.flag and p.gold > gold, "골드는 준다")
	Rules.goStage(p, s, 11)
	t.eq({ s.deep, p.gates[10] }, { 11, true }, "돌아오면 부순 문은 부서진 채다")
	-- 강화는 지금 번호의 것만
	p.tierMats = 1000
	t.eq((Rules.enhance(p, 11)), true, "11번 강화")
	t.eq({ p.tierEnh, F.enhOf(p, 11), F.enhOf(p, 12) }, { 1, 1, 0 }, "강화 수")
	t.eq((Rules.enhance(p, 12)), false, "없는 화살")
	t.eq((Rules.equipArrow(p, 10)), true, "달로 바꿔 든다")
	t.eq(Rules.resolveShot(p, s, 10, constant(0.9), 0).kind, Rules.KIND_BLOCKED, "달로는 11번 성을 못 친다")
	-- 저장했다가 불러와도 그 성이다
	local back = m.Profile.sanitize(serde.decode("json", serde.encode("json", m.Profile.pack(p))))
	t.eq(Rules.newSession(back).deep, 11, "다시 접속해도 11번 성")
	-- 끝
	local top = holding(m, 120)
	local ts = Rules.newSession(top)
	t.eq({ ts.deep, Rules.specialDrop(top, 120), Rules.giveNext(top, ts) }, { 120, nil, false }, "120번이 끝이다")
end)

test("모두 사기: 든 화살 강화 먼저, 그다음 싼 것부터, 골드가 모자라지 않게", function(t)
	local m = modules(t)
	local Rules, F = m.Rules, m.Formulas
	local p = m.Profile.new()
	t.eq({ Rules.canBuyAny(p), Rules.buyAll(p) }, { false, 0 }, "살 것이 없다")
	p.mats[1], p.gold = 30, 200
	t.eq(Rules.canBuyAny(p), true, "살 것이 있다")
	local one = m.Profile.copy(p)
	local count = Rules.buyAll(p)
	t.ok(count >= 5 and p.gold >= 0, "여러 개를 샀다 " .. count)
	t.eq({ p.enh[1], p.mats[1], p.stormLv }, { 5, 0, 0 }, "화살 강화, 잠긴 폭풍은 사지 않는다")
	t.eq(Rules.canBuyAny(p), false, "더 살 것이 없다")
	-- 쓴 골드 = 산 것들의 값
	local spent = 0
	for level = 0, p.speedLv - 1 do
		spent += F.speedCost(level)
	end
	for level = 0, p.critLv - 1 do
		spent += F.critCost(level)
	end
	for level = 0, p.powerLv - 1 do
		spent += F.powerCost(level)
	end
	for level = 0, p.magnetLv - 1 do
		spent += F.magnetCost(level)
	end
	t.eq(one.gold - p.gold, spent, "값을 다 냈다")
	-- 아주 큰 골드로도 끝난다
	p.gold = 1e60
	t.ok(Rules.buyAll(p) < 3000, "한 번에 끝난다")
	t.ok(p.gold >= 0 and F.shotDamage(p) < math.huge, "골드도 힘도 멀쩡하다")
	-- 자석은 모든 골드에 곱해진다
	local q = m.Profile.new()
	q.magnetLv = 10
	t.near(F.goldScale(q), 1 + 10 * m.Config.Magnet.perLevel, 1e-9, "골드 자석")
end)

test("폭풍 중, 큰 한 방이 떨어지는 중, 보스가 쓰러지는 순간에 환생해도 재화가 새지 않는다", function(t)
	local sim, client = start(t)
	local action = client:require("ReplicatedStorage.Shared.Net").Action
	local shoot = client:require("ReplicatedStorage.Shared.Net").Shoot
	local Layout = Bot.layoutOf(client)
	local entry, m = give(sim, client, 6, true)
	sim:run(1)

	local function clean(label, stars, count)
		local p, s = entry.profile, entry.session
		t.eq({ p.stars, p.rebirths }, { stars, count }, label .. ": 별과 횟수")
		t.eq({ p.gold, p.equipped, p.mats[1], p.mats[6], p.gates[6] }, { 0, 1, 0, 0, false }, label .. ": 지운 것")
		t.eq({ s.stormEnd, s.finale, s.goldenEnd[6] }, { 0, nil, 0 }, label .. ": 넘어온 것이 없다")
	end
	local function aim(stage, boss)
		local x, y, z = Layout.targetCenter(stage, boss)
		return Sim.R.Vector3.new(x, y, z)
	end

	-- 1) 폭풍 중이고 큰 한 방이 떨어지는 중, 같은 순간에 두 번 누른다
	faceStage(client, 6)
	entry.session.stormEnd = 1
	entry.session.bossHp[6] = 1e12
	sim.sched:spawn(function()
		shoot:FireServer(900001, aim(6, true))
	end)
	sim:run(0.2)
	t.ok(entry.session.finale ~= nil, "큰 한 방이 떨어지고 있다")
	sim.sched:spawn(function()
		action:FireServer("Rebirth")
		action:FireServer("Rebirth")
	end)
	sim:run(2)
	clean("큰 한 방", 16, 1)

	-- 2) 보스를 쓰러뜨리는 화살과 환생이 같은 순간에 도착한다(환생이 먼저, 화살이 먼저)
	for index, first in { "Rebirth", "Shoot" } do
		entry = give(sim, client, 6, true)
		faceStage(client, 6)
		sim:run(1)
		local stars = entry.profile.stars
		entry.session.bossHp[6] = 1
		local killsBefore = entry.profile.kills[6]
		sim.sched:spawn(function()
			if first == "Rebirth" then
				action:FireServer("Rebirth")
				shoot:FireServer(900010 + index, aim(6, true))
			else
				shoot:FireServer(900010 + index, aim(6, true))
				action:FireServer("Rebirth")
			end
		end)
		sim:run(2)
		local reached = entry.profile.record -- 쓰러뜨린 보스가 7번 화살을 주었을 수도 있다
		t.eq(entry.profile.stars - stars, reached + 10 * (reached - 5), first .. " 먼저: 별은 한 번만")
		t.eq(entry.profile.gold, 0, first .. " 먼저: 골드가 새 판으로 넘어오지 않는다")
		t.eq(entry.profile.kills[6] - killsBefore, if first == "Shoot" then 1 else 0, first .. " 먼저: 잡은 수")
		t.eq({ entry.profile.equipped, entry.profile.wear < 1 }, { 1, true }, first .. " 먼저: 새 판")
	end

	-- 3) 폭풍 중
	entry = give(sim, client, 6, true)
	entry.session.stormEnd = 1e12
	resync(sim, entry)
	t.eq(client.serverPlayer:GetAttribute("ArrowStorm"), true, "폭풍 중")
	sim.sched:spawn(function()
		action:FireServer("Rebirth")
	end)
	sim:run(1)
	t.eq({ entry.session.stormEnd, client.serverPlayer:GetAttribute("ArrowStorm") }, { 0, false }, "폭풍이 넘어오지 않는다")
	t.eq(client.serverPlayer.leaderstats["환생"].Value, entry.profile.rebirths, "순위표의 환생")
	t.eq(m.Rules.canRebirth(entry.profile), false, "활시위는 새것")
	sim:run(15)
	Bot.sameProfile(t, client, entry, "화면 = 서버")
end, 4)

test("환생 창: 남는 것과 받는 별을 먼저 보이고, 두 번 눌러 환생하고, 연출 뒤에 별을 쓴다", function(t)
	local sim, client = start(t)
	local entry = give(sim, client, 3, false)
	client:keyPress(Enum.KeyCode.R)
	t.eq(client:find(HUD .. "RebirthPanel").Visible, true, "R 키로 열린다")
	t.eq(client:click(PANEL .. "Go"), false, "기차가 없으면 눌러지지 않는다")
	t.eq(client:text(PANEL .. "Go"), "6번 화살(기차)을 얻으면 열립니다", "까닭")
	entry = give(sim, client, 6, false)
	t.ok(string.find(client:text(PANEL .. "Go"), "활시위가 더 닳아야 합니다 (쏘기 12분 남음)", 1, true), "남은 시간")
	entry = give(sim, client, 6, true)
	entry.profile.gold = 777
	resync(sim, entry)
	t.ok(string.find(client:text(PANEL .. "Keep"), "^남는 것: 공격 속도"), "남는 것")
	t.eq(client:text(PANEL .. "Gain"), "받는 별 16개", "받는 별")
	local function top(name)
		return client:find(PANEL .. name).Position.Y.Offset
	end
	t.ok(top("Keep") < top("Gain") and top("Gain") < top("Lose"), "남는 것, 받는 별, 새로 시작하는 것의 차례")
	t.ok(client:find(PANEL .. "Gain").TextSize > client:find(PANEL .. "Lose").TextSize, "받는 별이 더 크다")

	t.eq(client:click(PANEL .. "Go"), true, "첫 번째")
	sim:run(0.3)
	t.eq(
		{ entry.profile.rebirths, client:text(PANEL .. "Go") },
		{ 0, "한 번 더 누르면 환생합니다" },
		"한 번으로는 환생하지 않는다"
	)
	sim:run(5)
	t.eq(client:text(PANEL .. "Go"), "환생하기", "기다리면 되돌아간다")
	client:click(PANEL .. "Go")
	t.eq(client:click(PANEL .. "Go"), true, "두 번째")
	sim:run(0.5)
	t.eq({ entry.profile.rebirths, entry.profile.stars, entry.profile.gold }, { 1, 16, 0 }, "환생했다")
	t.ok(client:sees("1번째 환생") and client:sees("별 16개"), "연출의 글자")
	t.eq(client:find("ArrowHud.Root").Visible, false, "연출 동안에는 다른 글자를 치운다")
	local sent = client.world.stats.sent.Shoot or 0
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	t.eq(client.world.stats.sent.Shoot or 0, sent, "연출 동안에는 쏘지 않는다")
	t.eq(client:click("ArrowHud.RebirthTitle.Root.Skip"), true, "건너뛰기")
	sim:run(1)
	t.eq(client:find("ArrowHud.Root").Visible, true, "화면이 돌아온다")
	t.eq(client:sees("1번째 환생"), false, "연출의 글자는 사라진다")
	t.eq(client:find(HUD .. "RebirthPanel").Visible, true, "별을 쓰는 창이 열린다")
	t.eq(client:find(HUD .. "SkinPanel").Visible, false, "꼬리 창은 저절로 열리지 않는다")
	t.near(client:position().X, Bot.layoutOf(client).stageX(1), 9, "1번 성 앞에서 다시")

	t.eq(client:click(PANEL .. "Stars_List.Star_power.Primary"), true, "별의 힘")
	sim:run(0.3)
	t.eq(entry.profile.starLv.power, 1, "올랐다")
	t.ok(client:text(PANEL .. "Stars") ~= "가진 별 16개", "별이 줄었다")
	t.eq(client:click(PANEL .. "Spend"), true, "골고루 쓰기")
	sim:run(0.3)
	t.eq(client:click(PANEL .. "Spend"), false, "쓸 별이 없으면 눌러지지 않는다")
	client:keyPress(Enum.KeyCode.E)
	t.eq(
		{ client:find(HUD .. "RebirthPanel").Visible, client:find(HUD .. "UpgradePanel").Visible },
		{ false, true },
		"다른 창을 열면 닫힌다"
	)
	client:keyPress(Enum.KeyCode.E)

	-- 이어서 쏘면 여러 갈래다
	faceStage(client, 1)
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	sim:run(1)
	t.ok(entry.session.gateHp[1] < 300, "새 판을 바로 쏜다")
	t.eq(client.serverPlayer:GetAttribute("ArrowForks"), 3, "나무 화살도 세 갈래")
end, 4)

test("활시위와 환생 단추: 닳는 만큼 늘 보이고, 켜질 때 한 번 빛난다", function(t)
	local sim, client = start(t)
	local entry, m = give(sim, client, 6, false)
	local fill = client:find(HUD .. "RebirthButton.Track.Fill")
	t.near(fill.Size.X.Scale, 0, 0.01, "새 활시위")
	entry.profile.wear = m.Formulas.wearNeed(0) / 2
	resync(sim, entry)
	t.near(fill.Size.X.Scale, 0.5, 0.01, "절반")
	entry.profile.wear = m.Formulas.wearNeed(0) - 1
	resync(sim, entry)
	faceStage(client, 6)
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	sim:run(0.3)
	t.eq(m.Rules.canRebirth(entry.profile), true, "다 닳았다")
	t.eq(m.Rules.canRebirth(client:state().profile), true, "닳은 순간 화면도 안다")
	t.near(fill.Size.X.Scale, 1, 0.001, "가득")
end)

test("계속 쏘기: 켜 두면 저절로 쏘고, 2분 동안 아무 조작이 없으면 멈추고, 저장된다", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	local FireControl = client:require("ReplicatedStorage.Client.FireControl")
	faceStage(client, 1)
	sim:run(0.5)
	client:keyPress(Enum.KeyCode.T)
	sim:run(3)
	t.eq({ FireControl.auto(), entry.profile.autoFire }, { true, true }, "켜졌고 서버도 안다")
	t.ok((client.world.stats.sent.Shoot or 0) >= 5, "누르지 않아도 쏜다")
	sim:run(110)
	t.eq(FireControl.auto(), true, "2분 전에는 이어진다")
	-- 조작하면 다시 센다
	client:mouseDown()
	sim:run(0.5)
	client:mouseUp()
	sim:run(100)
	t.eq(FireControl.auto(), true, "조작하면 다시 2분")
	sim:run(25)
	t.eq(FireControl.auto(), false, "2분 동안 조작이 없으면 멈춘다")
	local sent = client.world.stats.sent.Shoot
	sim:run(3)
	t.eq(client.world.stats.sent.Shoot, sent, "더 쏘지 않는다")
	-- 성 앞이 아니면 저절로 쏘지 않는다
	client:click(HUD .. "AutoButton")
	local Layout = Bot.layoutOf(client)
	client:moveTo(Layout.SPAWN_X, Layout.SPAWN_Z)
	sim:run(0.3)
	sent = client.world.stats.sent.Shoot
	sim:run(3)
	t.eq({ FireControl.auto(), client.world.stats.sent.Shoot }, { true, sent }, "길에서는 쏘지 않는다")
end, 3)

test("다음 성으로, 앞 성으로, 모두 사기 단추", function(t)
	local sim, client = start(t)
	local entry = give(sim, client, 12, false)
	local Layout = Bot.layoutOf(client)
	faceStage(client, 2)
	sim:run(0.5)
	client:keyPress(Enum.KeyCode.G)
	sim:run(1)
	t.near(client:position().X, Layout.stageX(10), 9, "가장 높은 성의 자리로")
	t.ok(
		string.find(client:text(HUD .. "Target.Title"), "^12%. 과자 성문"),
		"12번 성이 서 있다: " .. client:text(HUD .. "Target.Title")
	)
	client:click(HUD .. "BackButton")
	sim:run(1)
	t.eq(entry.session.deep, 11, "앞 성으로 바꿔 세운다")
	t.ok(string.find(client:text(HUD .. "Target.Title"), "^11%."), "화면도 11번")
	t.eq(client:find(HUD .. "NextButton").Visible, true, "다음 성으로 단추")
	-- 더 높은 번호는 서버가 거절한다
	local action = client:require("ReplicatedStorage.Shared.Net").Action
	action:FireServer("Go", 13)
	sim:run(1)
	t.eq(entry.session.deep, 11, "가지지 않은 번호로는 못 간다")
	entry.profile.gold, entry.profile.tierMats = 1e6, 50
	resync(sim, entry)
	t.eq(client:click(HUD .. "BuyAllButton"), true, "모두 사기")
	sim:run(0.5)
	t.ok(entry.profile.speedLv > 0 and entry.profile.powerLv > 0 and entry.profile.tierEnh > 0, "한 번에 샀다")
	Bot.sameProfile(t, client, entry, "화면 = 서버")
	-- 강화 창: 살 수 있는 것이 위로, 10번을 넘긴 화살의 줄
	entry.profile.gold, entry.profile.tierMats = 1e12, 0
	entry.profile.speedLv, entry.profile.critLv = 24, 15
	resync(sim, entry)
	client:keyPress(Enum.KeyCode.E)
	local list = client:find(HUD .. "UpgradePanel.List")
	t.eq(list.Arrow11.Visible, true, "지금 화살의 줄")
	t.ok(string.find(client:text(HUD .. "UpgradePanel.List.Arrow11.Title"), "^12%. 거대 케이크"), "번호와 이름")
	t.ok(list.Power.LayoutOrder < list.Arrow11.LayoutOrder, "살 수 있는 화살 힘이 재료가 없는 화살보다 위")
	t.ok(list.Power.LayoutOrder < list.Speed.LayoutOrder, "살 수 있는 화살 힘이 다 올린 공격 속도보다 위")
	t.ok(list.Speed.LayoutOrder < list.Arrow1.LayoutOrder, "들지 않은 화살은 맨 아래")
end, 3)

test("보스가 한 발에 쓰러져도 상태와 소식은 0.25초마다 모인다", function(t)
	local sim, client = start(t)
	local entry = give(sim, client, 12, false)
	entry.profile.speedLv, entry.profile.powerLv, entry.profile.tierEnh = 24, 100, 10
	local m = { Rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules") }
	m.Rules.goStage(entry.profile, entry.session, 10)
	entry.profile.gates[10] = true
	entry.session.bossHp[10] = 1e11
	table.insert(entry.profile.skins, "meteor")
	resync(sim, entry)
	local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
	faceStage(client, 10)
	sim:run(1)
	local stats = client.world.stats
	local loots, syncs, down = stats.received.Loot or 0, stats.received.Sync or 0, entry.profile.kills[10]
	local peak = 0
	client:mouseDown()
	for _ = 1, 40 do
		sim:run(0.25)
		peak = math.max(peak, Bot.countChildren(ArrowFx.folder(), "Loot"))
	end
	client:mouseUp()
	local kills = entry.profile.kills[10] - down
	t.ok(kills >= 60, "10초에 60마리 넘게 쓰러뜨린다 " .. kills)
	t.eq((stats.received.Loot or 0) - loots, kills, "전리품 소식은 하나도 빠지지 않는다")
	t.ok((stats.received.Sync or 0) - syncs <= 46, "상태 전체는 1초에 네 번까지 " .. ((stats.received.Sync or 0) - syncs))
	t.ok(peak <= 60, "날아오는 조각이 쌓이지 않는다 " .. peak)
	t.ok(Bot.countChildren(client:find(HUD .. "Toasts"), "Toast") <= 5, "알림이 쌓이지 않는다")
	sim:run(1)
	Bot.sameProfile(t, client, entry, "마지막 것까지 전해진다")
end, 4)

test("빛의 단계는 가장 높았던 힘으로 정하고, 환생해도 내려가지 않는다", function(t)
	local sim, client = start(t)
	local entry, m = give(sim, client, 8, true)
	local F = m.Formulas
	local level = F.lightLevel(entry.profile.peak)
	t.ok(level >= 4, "센 만큼 밝다 " .. level)
	t.eq(client.serverPlayer:GetAttribute("LightLevel"), level, "다른 사람에게도 보인다")
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Rebirth")
	sim:run(2)
	t.eq({ entry.profile.equipped, client.serverPlayer:GetAttribute("LightLevel") }, { 1, level }, "환생해도 그대로")
	t.eq(client:require("ReplicatedStorage.Client.Aura").level(), level, "화면의 빛도 그대로")
	t.eq(F.lightLevel(1e190), 12, "열두 단계까지")
	t.eq(F.lightLevel(0), 1, "처음은 1단계")
end)

test("움직임 줄이기: 번쩍임을 끄거나 기기에서 켠 사람", function(t)
	local sim, client = start(t)
	local ClientState = client:require("ReplicatedStorage.Client.ClientState")
	t.eq(ClientState.reduced(), false, "보통")
	local seen = {}
	ClientState.reducedChanged:Connect(function(on)
		table.insert(seen, on)
	end)
	ClientState.setCalm(true)
	t.eq({ ClientState.reduced(), seen }, { true, { true } }, "번쩍임을 끄면 움직임도 줄인다")
	ClientState.setCalm(false)
	t.eq({ ClientState.reduced(), seen }, { false, { true, false } }, "다시 켠다")
	client.world.reducedMotion = true
	ClientState.checkReduced()
	t.eq({ ClientState.reduced(), ClientState.calm(), #seen }, { true, false, 3 }, "기기의 움직임 줄이기도 따른다")
	sim:run(0.1)
end)
