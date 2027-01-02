-- 3-1 손질(docs/v3/audit.md "고칠 목록")의 시험.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local First = require("../harness/First")
local Journey = require("../harness/Journey")
local Sim = Check.Sim
local test = Check.test
local R = Sim.R
local Enum, Vector3, CFrame = R.Enum, R.Vector3, R.CFrame
local HUD = Bot.HUD

local function shared(sim)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Pace", "Rain", "Skills" } do
		m[name] = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function begin(t, options)
	local sim, client = Bot.start(t, options)
	local entry = Bot.entryOf(sim, client)
	local m = shared(sim)
	local c = {}
	for _, name in
		{
			"Banner",
			"Hud",
			"Sfx",
			"LootFx",
			"StageView",
			"ClientState",
			"Trophy",
			"RebirthSound",
			"BowPose",
			"Spree",
			"StormFx",
			"ArrowFx",
			"Rebirth",
			"Aura",
		}
	do
		c[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	local heard = {}
	sim.engine.onSound = function(name, pitch)
		table.insert(heard, { name = name, pitch = pitch, at = sim.sched.now })
	end
	local function push()
		sim.sched:spawn(function()
			Bot.serverModule(sim, "PlayerService").changed(entry)
		end)
		sim:run(0.5)
	end
	-- n번 화살까지 가진 사람으로. 성문은 그 앞까지만 부서져 있다.
	local function give(n, change)
		local fresh = m.Profile.new()
		for i = 1, math.min(n, 10) do
			fresh.owned[i], fresh.gates[i] = true, i < n
		end
		if n > 10 then
			fresh.tier, fresh.gates[10] = n, false
		end
		fresh.equipped, fresh.best = n, n
		for key, value in fresh do
			entry.profile[key] = value
		end
		if change then
			change(entry.profile)
		end
		for key, value in m.Rules.newSession(entry.profile) do
			entry.session[key] = value
		end
		push()
	end
	return { sim = sim, client = client, entry = entry, m = m, c = c, heard = heard, push = push, give = give }
end

local function count(heard, name, from, to)
	local n = 0
	for _, one in heard do
		if one.name == "Arrow_" .. name and one.at >= (from or 0) and one.at <= (to or math.huge) then
			n += 1
		end
	end
	return n
end

local function named(root, name)
	local list = {}
	for _, item in root:GetDescendants() do
		if item.Name == name then
			table.insert(list, item)
		end
	end
	return list
end

local function loot(m, extra)
	local out = {
		stage = 2,
		gold = 10,
		matTier = 2,
		mats = 1,
		arrow = 0,
		skin = "",
		nextStage = 0,
		pity = 0,
		pityMax = 0,
		kills = 1,
		golden = false,
		guaranteed = false,
		rain = false,
		leap = 1,
		chest = 0,
	}
	for key, value in extra do
		out[key] = value
	end
	return out
end

local function constant(value)
	return function()
		return value
	end
end

Check.group("3-1 손질")

test("새 화살 가락은 네 음이 다 난다(바로 앞에 전리품 소리가 나도)", function(t)
	local s = begin(t)
	s.c.Sfx.play("loot")
	s.c.Sfx.fanfare()
	s.sim:run(0.6)
	t.eq(count(s.heard, "note"), 4, "네 음")
	table.clear(s.heard)
	s.c.Sfx.play("loot")
	s.c.Sfx.fanfare(true)
	s.sim:run(0.7)
	t.eq(count(s.heard, "note"), 5, "새 화살은 다섯 음")
	t.eq(count(s.heard, "noteLow"), 1, "낮은 울림 하나")
end)

test("큰 글씨는 차례를 지킨다: 새 화살이 먼저, 빛은 1.5초 뒤, 같은 때에 둘까지", function(t)
	local s = begin(t)
	s.sim:run(4)
	local B, Hud = s.c.Banner, s.c.Hud
	local function title()
		return s.client:text(HUD .. "BannerTitle")
	end
	Hud.banner("문 돌파", "", nil, B.GATE)
	Hud.banner("금 화살!", "", nil, B.ARROW)
	Hud.banner("불씨", "", nil, B.LIGHT)
	Hud.banner("문 돌파 2", "", nil, B.GATE)
	t.eq(title(), "금 화살!", "새 화살이 바로 밀어낸다")
	s.sim:run(1.4)
	t.eq(title(), "금 화살!", "1.4초 넘게 남는다")
	s.sim:run(0.3)
	t.eq(title(), "불씨", "그다음이 빛")
	s.sim:run(4)
	t.eq(title(), "불씨", "성문 소식은 건너뛰었다")
	for i = 1, 10 do
		Hud.banner("소식 " .. i, "", nil, B.PRIZE)
		t.ok(B.waiting() <= 1, "떠 있는 것까지 둘")
	end
	s.sim:run(6)
	t.eq(B.waiting(), 0, "줄이 빈다")
	Hud.banner("황금", "", nil, B.PRIZE)
	B.show("화살 폭풍!", "", R.Color3.new(1, 1, 1), B.STORM)
	t.eq(title(), "황금", "폭풍 글씨는 다른 글씨를 덮지 않는다")
end)

test("새 화살과 빛이 함께 오르면 큰 글씨는 새 화살만, 빛은 화살 카드에 적는다", function(t)
	local s = begin(t)
	s.give(2, function(p)
		p.gates[2], p.pity[2] = true, s.m.Config.Stages[2].pity - 1
		p.peak, p.enh[2] = 400, 0
	end)
	Bot.faceStage(s.client, 2)
	s.entry.session.bossHp[2] = 1
	local seen = {}
	local label = s.client:find(HUD .. "BannerTitle")
	local last
	local card = false
	s.client:mouseDown()
	for _ = 1, 480 do
		s.sim:run(1 / 60)
		card = card or string.find(s.client:text(HUD .. "ArrowCard.NextLight"), "빛의 단계 2", 1, true) ~= nil
		if label.Text ~= last then
			last = label.Text
			table.insert(seen, { text = last, at = s.sim.sched.now })
		end
	end
	s.client:mouseUp()
	local arrow, light
	for i, item in seen do
		if item.text == "3. 금 화살!" then
			arrow = i
		elseif item.text == s.m.Config.Light[2].name then
			light = i
		end
	end
	t.ok(arrow ~= nil and light == nil, "새 화살만 크게")
	t.ok(card, "빛은 카드에")
end)

test("활시위가 다 닳았는데 화살이 모자라면 그렇다고 말한다", function(t)
	local s = begin(t)
	s.give(5, function(p)
		p.wear = 710
	end)
	local toasts = 0 -- 단추가 이미 말하므로 알림은 없다
	local old = s.c.Hud.toast
	s.c.Hud.toast = function(text, color)
		if string.find(text, "활시위", 1, true) then
			toasts += 1
		end
		return old(text, color)
	end
	s.entry.profile.wear = 720
	s.push()
	s.sim:run(1)
	t.eq(s.client:text(HUD .. "RebirthButton.Wear"), "기차를 얻으면 환생!", "단추의 글자")
	t.eq(toasts, 0, "알림은 없다")
	s.entry.profile.owned[6], s.entry.profile.best = true, 6
	s.push()
	t.ok(string.find(s.client:text(HUD .. "RebirthButton.Wear"), "환생 · 별", 1, true), "얻으면 환생할 수 있다")
	t.eq(toasts, 0, "그 뒤로도 없다")
end)

test("새 화살을 머리 위에 들어 보이고, 2초 안에 치운다(쏘기는 그대로)", function(t)
	local s = begin(t)
	local folder = s.c.ArrowFx.folder()
	local shots = 0
	local old = s.c.ArrowFx.volley
	s.c.ArrowFx.volley = function(...)
		shots += 1
		return old(...)
	end
	Bot.faceStage(s.client, 1)
	s.client:mouseDown()
	s.sim:run(1)
	local from = shots
	s.sim:run(2)
	local plain = shots - from
	s.c.Trophy.show(6, Vector3.new(0, 10, 0), R.Color3.new(1, 1, 1))
	from = shots
	s.sim:run(0.5)
	t.ok(#named(folder, "Trophy") > 0, "0.5초에 보인다")
	s.sim:run(1.5)
	t.eq(#named(folder, "Trophy"), 0, "2초 뒤에는 없다")
	t.near(shots - from, plain, 1, "쏘는 수가 줄지 않는다")
	s.client:mouseUp()
	for n = 1, 46 do
		s.c.Trophy.show(n, Vector3.new(0, 10, 0), R.Color3.new(1, 1, 1))
		s.sim:run(0.1)
		local parts = #named(folder, "Trophy")
		t.ok(parts >= 1 and parts <= 9, string.format("%d번: 파트 %d", n, parts))
	end
	s.c.Trophy.clear()
	t.eq(#named(folder, "Trophy"), 0, "치운다")
end)

test("환생 연출의 소리: 빈 곳이 없고, 건너뛰면 남은 소리가 끊긴다", function(t)
	local s = begin(t)
	local hooks = { snap = function() end, rebuild = function() end, done = function() end }
	table.clear(s.heard)
	local from = s.sim.sched.now
	s.c.Rebirth.play(8, hooks)
	s.sim:run(12.7)
	t.ok(#s.heard >= 15, "소리가 15번 넘게 난다: " .. #s.heard)
	local last = from
	for _, one in s.heard do
		t.ok(one.at - last <= 3, string.format("빈 곳 %.1f초(%.1f초에서)", one.at - last, last - from))
		last = one.at
	end
	t.ok(from + 12.6 - last <= 3, "끝까지")
	table.clear(s.heard)
	s.c.Rebirth.play(8, hooks)
	s.sim:run(2)
	s.c.Rebirth.skip()
	table.clear(s.heard)
	s.sim:run(12)
	t.eq(#s.heard, 0, "건너뛰면 그 뒤로는 조용하다")
	t.eq(s.client.world.dm:GetService("SoundService"):FindFirstChild("Arrow_wind"):IsA("Sound"), true, "본은 남는다")
	t.eq(#named(s.client.world.dm:GetService("SoundService"), "Arrow_wind"), 1, "바람 소리의 사본은 지운다")
end)

test("천장 막대와, 거의 다 왔을 때 오르는 음", function(t)
	local s = begin(t)
	local most = s.m.Config.Stages[5].pity
	s.give(5, function(p)
		p.gates[5], p.pity[5] = true, most - 7
	end)
	Bot.faceStage(s.client, 5)
	s.sim:run(0.3)
	local bar = s.client:find(HUD .. "Target.PityTrack")
	t.eq(bar.Visible, true, "막대가 보인다")
	t.near(bar.Pity.Size.X.Scale, (most - 7) / most, 0.01, "채움 = 천장까지 온 만큼")
	local sub = s.client:text(HUD .. "Target.Sub")
	t.ok(
		string.find(sub, string.format("확률 %g%%", s.m.Config.Stages[5].dropChance * 100), 1, true)
			and string.find(sub, "앞으로 7마리 안에는 반드시", 1, true),
		"확률과 남은 수: " .. sub
	)
	table.clear(s.heard)
	for left = 7, 1, -1 do
		s.c.LootFx.play(loot(s.m, { stage = 5, matTier = 5, pity = most - left, pityMax = most }))
	end
	local pitches = {}
	for _, one in s.heard do
		if one.name == "Arrow_note" then
			table.insert(pitches, one.pitch)
		end
	end
	t.eq(#pitches, 5, "남은 다섯 마리부터 음이 난다")
	for i = 2, #pitches do
		t.ok(pitches[i] > pitches[i - 1], "차례로 오른다")
	end
	s.entry.profile.owned[6], s.entry.profile.best, s.entry.profile.pity[5] = true, 6, 0
	s.push()
	t.ok(not bar.Visible or bar.Pity.Size.X.Scale < 0.01, "얻으면 막대가 빈다")
end)

test("활: 쏘면 시위가 당겨졌다 돌아오고, 지금 화살과 금띠가 달린다", function(t)
	local s = begin(t)
	s.sim:run(1)
	local function tool()
		return s.client.world.dm:GetService("Players").LocalPlayer.Character:FindFirstChildOfClass("Tool")
	end
	if not t.ok(tool() ~= nil, "활을 들고 있다") then
		return
	end
	local weld = tool().StringTop:FindFirstChildOfClass("Weld")
	local rest = weld.C0
	s.c.BowPose.shot(2)
	s.sim:run(0.05)
	t.ok((weld.C0.Position - rest.Position).Magnitude > 0.05, "당겨진다")
	s.sim:run(0.3)
	t.ok((weld.C0.Position - rest.Position).Magnitude < 1e-3, "돌아온다")
	for _ = 1, 30 do
		s.c.BowPose.shot(20)
		s.sim:run(1 / 20)
		t.ok((weld.C0.Position - rest.Position).Magnitude <= 0.16, "빠르면 작게 떨기만 한다")
	end
	t.eq(#named(tool(), "Nocked"), #s.client:require("ReplicatedStorage.Client.Bodies").small(1), "화살이 얹혀 있다")
	t.eq(#named(tool(), "Band"), 0, "환생 전에는 금띠가 없다")
	local before = named(tool(), "Nocked")[1]
	s.give(7, function(p)
		p.rebirths = 7
	end)
	s.sim:run(0.5)
	t.ok(named(tool(), "Nocked")[1] ~= before, "화살이 바뀌면 모형도 바뀐다")
	t.eq(#named(tool(), "Band"), 5, "금띠는 다섯까지")
	t.ok(#named(tool(), "Band") + #named(tool(), "Nocked") <= 7, "더한 파트는 일곱까지")
end)

test("강화를 사면 글자 하나와 산 수만큼의 음", function(t)
	local s = begin(t)
	s.give(3, function(p)
		p.gold, p.mats[3] = 0, 0
	end)
	local function notes()
		return count(s.heard, "note")
	end
	table.clear(s.heard)
	s.client:keyPress(Enum.KeyCode.F)
	s.sim:run(0.5)
	t.eq(notes(), 0, "살 것이 없으면 조용하다")
	local F = s.m.Formulas
	s.entry.profile.gold = F.speedCost(0) + F.speedCost(1) + F.critCost(0) + 5
	s.push()
	table.clear(s.heard)
	local before = s.client:state().profile
	local dps = F.dps(before)
	s.client:keyPress(Enum.KeyCode.F)
	s.sim:run(0.5)
	t.ok(F.dps(s.client:state().profile) > dps, "샀다")
	t.ok(notes() >= 2 and notes() <= 3, "산 수만큼, 셋까지: " .. notes())
	t.ok(string.find(s.client:text(HUD .. "BuyPop"), "^힘 %+%d+%%$"), "글자: " .. s.client:text(HUD .. "BuyPop"))
	local a, b = s.m.Profile.new(), s.m.Profile.new()
	b.magnetLv = 1
	t.eq({ s.c.Spree.text(a, b) }, { "골드 +10%", 1 }, "골드 자석")
	t.eq({ s.c.Spree.text(a, a) }, { nil, 0 }, "그대로면 없다")
end)

test("새 성의 첫 명중에서 폭풍이 터지고, 한 성에 한 번뿐이다", function(t)
	local s = begin(t)
	local m = s.m
	local p = m.Profile.new()
	p.owned[2], p.equipped, p.best, p.gates[1] = true, 2, 2, true
	local session = m.Rules.newSession(p)
	session.charge = 0.1
	local roll = constant(0.9)
	local first = m.Rules.resolveShot(p, session, 1, roll, 10)
	t.eq(first.stormEnd, 0, "앞 성에서는 터지지 않는다")
	local at = m.Rules.resolveShot(p, session, 2, roll, 11)
	t.ok(at.stormEnd > 11, "새 성의 첫 명중")
	session.stormEnd, session.charge = 0, 0.1
	m.Rules.resolveShot(p, session, 1, roll, 30)
	t.eq(m.Rules.resolveShot(p, session, 2, roll, 31).stormEnd, 0, "오가도 두 번은 없다")
	-- 첫 보스는 문에 깔려 나온다
	session.gateHp[2] = 1
	local gate = m.Rules.resolveShot(p, session, 2, roll, 32)
	t.eq(gate.flag, true, "성문이 부서졌다")
	t.ok(gate.crushed > 0, "갑옷이 벗겨진 채 나온다")
	t.near(session.bossHp[2], m.Config.Stages[2].bossHp * 0.6, 1e-6, "체력 60%")
end)

test("조각 비: 새 일 없이 45초가 지나면 쏟아지고, 받는 합은 그대로다", function(t)
	local s = begin(t)
	local m = s.m
	for _, stage in { 3, 5, 12 } do
		-- 같은 운으로 비가 있는 판과 없는 판을 견준다
		local function play(seconds)
			local old = m.Config.Rain.fromStage
			m.Config.Rain.fromStage = if seconds then 2 else 1e9
			local p = m.Profile.new()
			for i = 1, math.min(stage, 10) do
				p.owned[i], p.gates[i] = true, true
			end
			if stage > 10 then
				p.tier, p.tierGate = stage, stage
			end
			p.equipped, p.best = stage, stage
			local session = m.Rules.newSession(p)
			local rains, rained = 0, nil
			local slot = m.Layout.slot(stage)
			for i = 1, 18 do
				session.bossHp[slot] = 1e-9
				session.stormEnd, session.charge = 0, 0
				local _, got = m.Rules.resolveShot(p, session, slot, constant(0.9999), i * 10)
				if got and got.rain then
					rains += 1
					rained = session.charge
				end
			end
			local held = session.rain.gold
			m.Rain.pour(p, session.rain)
			m.Config.Rain.fromStage = old
			return p, rains, rained, held
		end
		local with, rains, charge = play(true)
		local without = play(nil)
		t.ok(rains >= (if stage <= 5 then 1 else 2), "비가 내린다 " .. stage .. ": " .. rains)
		t.eq(charge, 1, "비가 내리면 다음 명중에서 폭풍")
		t.eq(with.gold, without.gold, "골드의 합이 같다 " .. stage)
		t.eq({ with.mats, with.tierMats }, { without.mats, without.tierMats }, "재료의 합이 같다 " .. stage)
		t.eq({ with.pity, with.tierPity }, { without.pity, without.tierPity }, "천장도 같다 " .. stage)
	end
end)

test("나가면 조각 비 주머니를 돌려주고 저장한다", function(t)
	local store = Sim.newStore("ok")
	local s = begin(t, { store = store })
	s.entry.session.rain = { at = 1, stage = 2, gold = 777, mats = 3 }
	local gold, mats = s.entry.profile.gold, s.entry.profile.mats[2]
	s.sim:removeClient(s.client)
	s.sim:run(3)
	t.eq({ s.entry.profile.gold, s.entry.profile.mats[2] }, { gold + 777, mats + 3 }, "돌려주었다")
	t.ok(store.sets >= 1, "저장했다")
end)

test("폭풍: 시작에 글씨 한 번, 짙어진 색은 끝나면 돌아온다", function(t)
	local s = begin(t)
	s.sim:run(4)
	local effect = s.client.world.dm:GetService("Lighting"):FindFirstChild("ArrowStorm")
	s.entry.session.charge = 0.999
	s.push()
	Bot.faceStage(s.client, 1)
	s.client:mouseDown()
	s.sim:runUntil(function()
		return select(2, s.c.ClientState.storm()) > 0
	end, 5)
	s.sim:run(0.5)
	t.eq(s.client:text(HUD .. "BannerTitle"), "화살 폭풍!", "글씨")
	t.eq(count(s.heard, "stormStart"), 1, "시작 소리 한 번")
	t.near(effect.Saturation, 0.18, 0.01, "짙어진다")
	s.sim:runUntil(function()
		return select(2, s.c.ClientState.storm()) <= 0
	end, 12)
	s.client:mouseUp()
	s.sim:run(0.6)
	t.near(effect.Saturation, 0, 0.01, "돌아온다")
	table.clear(s.heard)
	s.c.ClientState.setCalm(true)
	s.c.StormFx.began()
	s.sim:run(0.4)
	t.near(effect.Saturation, 0, 0.01, "움직임을 줄이면 색은 그대로다")
end)

test("이긴 자리는 2.5초 비고, 그동안에도 골드는 들어온다", function(t)
	local s = begin(t)
	s.give(3, function(p)
		p.gates[3] = true
	end)
	Bot.faceStage(s.client, 3)
	s.sim:run(0.3)
	local folder = s.c.StageView.folder()
	t.ok(folder:FindFirstChild("Boss3") ~= nil, "보스가 있다")
	s.c.StageView.collapse(3)
	table.clear(s.heard)
	local gold = s.entry.profile.gold
	s.client:mouseDown()
	for _ = 1, 8 do
		s.entry.session.bossHp[3] = 1e-3
		s.sim:run(0.25)
		t.eq(folder:FindFirstChild("Boss3"), nil, "비어 있다")
	end
	t.ok(s.entry.profile.gold > gold, "골드는 들어온다")
	t.eq(count(s.heard, "bossDown"), 0, "쓰러지는 소리는 없다")
	s.sim:run(0.7)
	s.client:mouseUp()
	t.ok(folder:FindFirstChild("Boss3") ~= nil, "다시 선다")
end)

test("지난 판보다 얼마나 빠른가: 글자, 옮기기, 옛 저장", function(t)
	local s = begin(t)
	local m = s.m
	local p = m.Profile.new()
	t.eq(m.Pace.arrowText(p, 3), nil, "견줄 것이 없으면 없다")
	p.pace[3], p.paceNow[11] = 400, 97
	t.eq(m.Pace.arrowText(p, 3), "지난 판보다 5분 3초 빨라요", "지난 400초, 이번 97초")
	p.paceNow[11] = 500
	t.eq(m.Pace.arrowText(p, 3), nil, "느리면 적지 않는다")
	p.pace[1], p.paceNow[11] = 15, 4.3
	t.eq(m.Pace.gateText(p), "지난번 15초 → 이번 4초", "첫 성문")
	m.Pace.gate(p)
	t.eq(m.Pace.gateText(p), nil, "한 판에 한 번")
	p.owned[6], p.equipped, p.best, p.wear = true, 6, 6, 1e9
	p.paceNow[6] = 88
	t.eq((m.Rules.rebirth(p, m.Rules.newSession(p), 0)), true, "환생")
	t.eq({ p.pace[6], p.paceNow[6], p.paceNow[11] }, { 88, 0, 0 }, "이번 판이 지난 판이 된다")
	local back = m.Profile.sanitize(m.Profile.pack(p))
	t.eq(back.pace, p.pace, "저장 왕복")
	local raw = m.Profile.pack(p)
	raw.pace, raw.paceNow = nil, nil
	local old = m.Profile.sanitize(raw)
	t.eq({ #old.pace, #old.paceNow, old.pace[6] }, { 11, 11, 0 }, "옛 저장에는 빈 칸")
	raw.pace = { "x", 0 / 0, -5, 1e400 }
	t.eq({ table.unpack(m.Profile.sanitize(raw).pace, 1, 3) }, { 0, 0, 0 }, "망가진 값은 0")
end)

test("다음 빛까지의 막대", function(t)
	local s = begin(t)
	local L = s.m.Config.Light
	local function at(peak)
		s.entry.profile.peak, s.entry.profile.critLv = peak, 1
		s.push()
		s.sim:run(4.5) -- 단계가 올랐다는 글이 지나간 뒤
		return s.client:find(HUD .. "ArrowCard.LightTrack").Fill.Size.X.Scale
	end
	t.near(at(math.sqrt(L[2].need * L[3].need)), 0.5, 0.01, "기하 평균이면 절반")
	t.eq(s.client:text(HUD .. "ArrowCard.NextLight"), "다음 빛 불꽃 50%", "글자")
	t.near(at(L[3].need * 1.001), 0, 0.01, "단계가 오르면 0 가까이")
	at(L[s.m.Config.LIGHT_MAX].need * 2)
	t.eq(s.client:find(HUD .. "ArrowCard.NextLight").Visible, false, "마지막 단계면 숨긴다")
end)

test("골드는 세어 오르고 끝 값이 맞다", function(t)
	local s = begin(t)
	s.entry.profile.gold = 1000
	s.push()
	s.sim.sched:spawn(function()
		s.entry.profile.gold = 9000
		Bot.serverModule(s.sim, "PlayerService").changed(s.entry)
	end)
	local label = s.client:find(HUD .. "Resources.Gold")
	local between = false
	for _ = 1, 40 do
		s.sim:run(1 / 60)
		between = between or (label.Text ~= "1,000" and label.Text ~= "9,000" and label.Text ~= "1000" and label.Text ~= "9000")
	end
	t.eq(between, true, "사이의 수가 보인다: " .. label.Text)
	t.eq(label.Text, s.m.Formulas.formatNumber(9000), "끝 값")
	s.entry.profile.gold = 20
	s.push()
	t.eq(label.Text, "20", "쓰면 바로 준다")
end)

test("소리의 결: 높이가 세 가지, 이어서 부서지면 오르고, 물건은 늘지 않는다", function(t)
	local s = begin(t)
	local service = s.client.world.dm:GetService("SoundService")
	for _ = 1, 3 do
		s.c.Sfx.shoot(1)
		s.sim:run(0.3)
	end
	local had = #service:GetDescendants()
	table.clear(s.heard)
	for _ = 1, 20 do
		s.c.Sfx.shoot(1)
		s.sim:run(0.2)
	end
	local kinds, n = {}, 0
	for _, one in s.heard do
		if not kinds[one.pitch] then
			kinds[one.pitch] = true
			n += 1
		end
	end
	t.ok(n >= 3, "높이가 셋: " .. n)
	t.eq(#service:GetDescendants(), had, "소리 물건이 늘지 않는다")
	table.clear(s.heard)
	s.c.Sfx.shoot(6)
	t.ok(s.heard[1].pitch < 1.3, "5번부터는 무겁다")
	s.sim:run(0.5)
	s.c.Sfx.hit(7, false)
	t.eq(s.heard[2].name, "Arrow_splash", "고래는 물소리")
	s.sim:run(1.5)
	table.clear(s.heard)
	for _ = 1, 12 do
		s.c.Sfx.breaking()
		s.sim:run(0.2)
	end
	t.ok(s.heard[10].pitch > s.heard[1].pitch * 1.2, "이어서 부서지면 높아진다")
	local top = s.heard[#s.heard].pitch
	s.sim:run(1.2)
	s.c.Sfx.breaking()
	t.ok(s.heard[#s.heard].pitch < top, "쉬면 돌아온다")
end)

test("휴대전화: 성 옮기기 단추는 실제 44픽셀이 넘고, 사이가 넓고, 큰 글씨와 겹치지 않는다", function(t)
	for _, size in { R.Vector2.new(844, 390), R.Vector2.new(667, 375), R.Vector2.new(932, 430) } do
		local s = begin(t, { client = { touch = true, viewport = size } })
		s.sim:run(7)
		local scale = s.client:find("ArrowHud.Root"):FindFirstChildOfClass("UIScale").Scale
		local next, back = s.client:find(HUD .. "NextButton"), s.client:find(HUD .. "BackButton")
		t.ok(back.Size.Y.Offset * scale >= 44 and next.Size.Y.Offset * scale >= 44, "높이 " .. back.Size.Y.Offset * scale)
		local gap = (next.Position.X.Offset - next.Size.X.Offset / 2) - back.Position.X.Offset
		t.ok(gap * scale > 10, "사이 " .. gap * scale)
		local title, sub = s.client:find(HUD .. "BannerTitle"), s.client:find(HUD .. "BannerSub")
		local bottom = next.Position.Y.Offset + next.Size.Y.Offset
		t.ok(title.Position.Y.Offset - title.Size.Y.Offset / 2 >= bottom, "큰 글씨는 단추 아래")
		t.ok(
			title.Position.Y.Offset + title.Size.Y.Offset / 2 <= sub.Position.Y.Offset - sub.Size.Y.Offset / 2 + 6,
			"두 줄이 겹치지 않는다"
		)
		t.ok((sub.Position.Y.Offset + 16) * scale < size.Y - 140 * scale, "아래 것들과도")
	end
end)

test("강화 창: 긴 재료 이름이 피해 글과 겹치지 않고, 닫힌 창은 다시 그리지 않는다", function(t)
	local s = begin(t)
	s.client:keyPress(Enum.KeyCode.E)
	s.sim:run(0.2)
	local row = s.client:find(HUD .. "UpgradePanel.List.Arrow1")
	local cost, info, title = row.Cost, row.Info, row.Title
	t.ok(cost.Position.Y.Offset + cost.Size.Y.Offset <= info.Position.Y.Offset, "재료는 피해 글 위에")
	local width = 640 - 28 - 14
	t.ok(
		width + cost.Position.X.Offset - cost.Size.X.Offset >= title.Position.X.Offset + title.Size.X.Offset,
		"이름과도 겹치지 않는다"
	)
	s.client:keyPress(Enum.KeyCode.E)
	local before = cost.Text
	s.entry.profile.mats[1] = 4321
	s.push()
	t.eq(cost.Text, before, "닫혀 있으면 그대로")
	s.client:keyPress(Enum.KeyCode.E)
	t.ok(cost.Text ~= before, "열면 새로 그린다: " .. cost.Text)
end)

test("첫 환생까지: 새 성의 첫 보스는 40초 안, 새 일 사이의 빈틈은 열에 아홉이 90초 안", function(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	local lives = {}
	for seed = 1, 60 do
		lives[seed] = First.life(m, seed)
	end
	local function at(p, read)
		local list = {}
		for _, one in lives do
			table.insert(list, read(one))
		end
		return Journey.percentile(list, p)
	end
	t.between(
		at(0.5, function(one)
			return one.time / 60
		end),
		12,
		18,
		"첫 환생(분)"
	)
	for stage = 2, 5 do
		local middle = at(0.5, function(one)
			return one.first[stage]
		end)
		t.ok(middle < 40, string.format("%d번 성에 간 뒤 첫 보스: %.0f초", stage, middle))
	end
	-- 6판에서 2~5번 성을 풀어 기차를 일찍 얻는다. 그 대신 기차 뒤로 90초 넘게 새 일이 없는 사람이 드물게 생긴다(300명에서 가장 긴 것 158초).
	local function gap(one)
		return one.gap
	end
	t.ok(at(0.9, gap) < 90, string.format("열에 아홉의 가장 긴 빈틈: %.0f초", at(0.9, gap)))
	t.ok(at(1, gap) < 180, string.format("모두의 가장 긴 빈틈: %.0f초", at(1, gap)))
end)

-- 3-1 손질과 3-2(마차 길, 채석장)가 만나는 곳.

test(
	"3번 성문이 부서지면 마차 길이 크게 열린다: 짐이 가득, 첫 차는 황금 기차, 첫 명중에서 폭풍",
	function(t)
		local s = begin(t, { studio = false })
		s.give(3, function(profile)
			profile.speedLv, profile.powerLv, profile.load.wagon = 20, 12, 0
		end)
		local sim, client, entry = s.sim, s.client, s.entry
		local seen = {}
		local show = s.c.Banner.show
		s.c.Banner.show = function(text, under, color, rank)
			table.insert(seen, { text = text, under = under, rank = rank })
			return show(text, under, color, rank)
		end
		Bot.faceStage(client, 3)
		client:mouseDown()
		t.ok(
			sim:runUntil(function()
				return entry.profile.gates[3]
			end, 30),
			"성문이 부서진다"
		)
		t.ok(entry.profile.load.wagon >= 29, "짐이 가득 차 있다")
		sim:run(2)
		t.eq(client:find(HUD .. "WagonButton").Visible, false, "성문 돌파에 겹쳐 말하지 않는다")
		t.ok(
			sim:runUntil(function()
				return client:find(HUD .. "WagonButton").Visible
			end, 130),
			"다음 보스를 잡으면 열렸다고 알린다"
		)
		client:mouseUp()
		local open = nil
		for _, one in seen do
			if string.find(one.text, "마차 길이 열렸습니다") then
				open = one
			end
		end
		t.ok(open ~= nil and open.rank == s.c.Banner.LIGHT, "빛과 같은 차례의 큰 글씨")
		t.eq(client:text(HUD .. "WagonButton.Sub"), "다음은 황금 기차!", "단추가 미리 말한다")
		sim:run(12) -- 떠 있던 폭풍이 끝나기를 기다린다
		entry.session.charge, entry.session.stormEnd, entry.session.finale = 0.2, 0, nil
		t.eq(client:click(HUD .. "WagonButton"), true, "간다")
		sim:run(1.2)
		t.eq(entry.session.fields.wagon.train, true, "정말 황금 기차다")
		t.eq(entry.session.charge, 1, "첫 명중을 기다린다")
		local spot = s.m.Layout.Fields.wagon
		client:aimAt(Vector3.new(spot.x, 7, spot.targetZ))
		client:mouseDown()
		sim:run(1.5)
		client:mouseUp()
		t.ok(entry.session.stormEnd > 0, "폭풍이 터졌다")
		t.eq(client:find(HUD .. "Target.PityTrack").Visible, false, "천장 막대는 성의 것이다")
		t.eq(client:find(HUD .. "Target.Rain").Visible, false, "조각 비도")
		t.eq(sim:errors(), {}, "오류가 없다")
	end
)

test("마차 길에서 환생해도 쏘던 화살이 그곳으로 되돌리지 않고, 걸어 둔 글씨는 버린다", function(t)
	local s = begin(t, { studio = false })
	s.give(7, function(profile)
		profile.speedLv, profile.powerLv, profile.wear = 24, 10, 1e6
	end)
	local sim, client, entry = s.sim, s.client, s.entry
	client:keyPress(Enum.KeyCode.Z)
	sim:run(1.5)
	t.eq(entry.session.place, "wagon", "마차 길")
	local spot = s.m.Layout.Fields.wagon
	client:aimAt(Vector3.new(spot.x, 7, spot.targetZ))
	client:mouseDown()
	sim:run(2)
	local Net = client:require("ReplicatedStorage.Shared.Net")
	Net.Action:FireServer("Rebirth")
	for index = 1, 6 do
		Net.Shoot:FireServer(90000 + index, Vector3.new(spot.x, 7, spot.targetZ)) -- 서버로 가던 화살
	end
	sim:run(1.5)
	t.eq(entry.profile.rebirths, 1, "환생했다")
	t.eq(entry.session.place, "castle", "성이다")
	t.eq(s.m.Layout.placeOf(client:position().X, client:position().Z), "castle", "몸도 성 앞에 있다")
	t.eq(next(entry.session.fields), nil, "지난 판의 마차는 치웠다")
	sim:run(14)
	client:mouseUp()
	t.eq(sim:errors(), {}, "오류가 없다")
end)

test(
	"조각 비와 두 섬: 거저 받은 폭풍은 밀린 마차 뒤까지 남고, 보통 마차는 비의 때를 미루지 않는다",
	function(t)
		local sim = t.sim({})
		local world = sim.engine:createWorld("server", sim.placeBytes)
		local m = {}
		for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Rain", "Skills" } do
			m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
		end
		local p = m.Profile.new()
		for i = 1, 6 do
			p.owned[i], p.gates[i] = true, i < 6
		end
		p.equipped, p.best, p.loadAt, p.load.wagon = 6, 6, 1000, 30
		local session = m.Rules.newSession(p)
		session.away, session.charge = 7200, 1
		t.eq((m.Rules.enterPlace(p, session, "wagon", 1000)), true, "밀린 마차로 간다")
		t.eq(session.stormEnd, 1000 + m.Config.Field.wagon.rushSeconds, "30초 내내 폭풍")
		t.eq(session.charge, 1, "받아 둔 폭풍은 그대로 있다")
		m.Rain.restart(session.rain, 1000)
		local at = session.rain.at
		local function fell(now)
			local target = session.fields.wagon
			session.finale = { at = 0, slot = 0, damage = target.hp, shotId = 0, place = "wagon" }
			local result = m.Rules.landFinale(p, session, function()
				return 0.5
			end, now)
			return result.field.train
		end
		t.eq(fell(1010), false, "보통 마차")
		t.eq(session.rain.at, at, "비의 때는 그대로")
		local train = false
		for now = 1011, 1030 do
			train = train or fell(now)
		end
		t.eq(train, true, "황금 기차도 왔다")
		t.ok(session.rain.at > at, "기차는 새 일이다")
		-- 첫 수정은 금이 가 있고, 그다음부터 제 체력이다
		m.Rules.enterPlace(p, session, "castle", 1040)
		m.Rules.enterPlace(p, session, "rock", 1041)
		local first = session.fields.rock.maxHp
		session.finale = { at = 0, slot = 0, damage = first, shotId = 0, place = "rock" }
		m.Rules.landFinale(p, session, function()
			return 0.5
		end, 1042)
		t.near(first / session.fields.rock.maxHp, m.Config.Field.rock.firstHp, 1e-9, "첫 수정의 체력")
	end
)
