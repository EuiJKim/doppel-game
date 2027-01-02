-- 독립 검토(3-2)에서 나온 것의 시험: 손가락 크기, 작은 화면의 겹침, 새 관절, 저장, 3번 성, 떠난 성의 황금 보스,
-- 큰 글씨의 수, 덜어 낸 것, 그림자와 Highlight.

local serde = require("@lune/serde")

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Journey = require("../harness/Journey")
local Sim = Check.Sim
local test = Check.test
local R = Sim.R
local Enum, Vector3, CFrame = R.Enum, R.Vector3, R.CFrame
local HUD = Bot.HUD
local NOW = 1_798_500_000

local function shared(sim)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Giant", "Skills" } do
		m[name] = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function push(sim, entry)
	sim.sched:spawn(function()
		Bot.serverModule(sim, "PlayerService").sync(entry)
	end)
	sim:run(0.5)
end

local function constant(value)
	return function()
		return value
	end
end

Check.group("3-2 검토에서 찾은 것")

-- 글의 너비를 어림한다(한글은 글자 크기만큼, 나머지는 그 6할).
local function textWidth(text, size)
	local wide = 0
	for _, code in utf8.codes(text) do
		wide += if code > 0x1100 then 0.92 elseif code == 32 then 0.28 else 0.6
	end
	return wide * size
end

local PHONES = { { 568, 320 }, { 667, 375 }, { 740, 360 }, { 844, 390 }, { 915, 412 }, { 1024, 768 } }

-- 단추가 가장 많은 때: 여섯째 성의 사람이 셋째 성에 서 있고, 두 섬과 도감과 오늘의 일과 거인까지 있다.
local function crowded(t, size)
	local sim, client = Bot.start(t, { studio = false, client = { touch = true, viewport = R.Vector2.new(size[1], size[2]) } })
	sim:run(6)
	local m = shared(sim)
	local entry = Bot.entryOf(sim, client)
	local p = entry.profile
	for i = 1, 6 do
		p.owned[i], p.gates[i] = true, true
	end
	p.equipped, p.best, p.gold, p.wear, p.crystals = 6, 6, 123456789, 1e9, 340 -- 환생한 사람의 안내 글은 막혔을 때만 나온다
	p.level = 9 -- 스킬 단추까지
	p.rebirths, p.codex.rare[1], p.load.wagon, p.load.rock = 1, 1, 30, 2
	push(sim, entry)
	t.ok(
		sim:runUntil(function()
			return client:find("ArrowHud.Root").Visible
		end, 40),
		"환생 연출이 끝난다"
	)
	sim:run(1)
	local panel = client:find(HUD .. "RebirthPanel")
	if panel.Visible then
		client:click(HUD .. "RebirthPanel.Close")
	end
	Bot.faceStage(client, 3)
	local now = NOW + sim.sched.now
	client:require("ReplicatedStorage.Client.ClientState").setGiant({
		id = 1,
		startsAt = now + 20,
		folks = 1,
		gone = 0,
		storm = false,
		result = "fight",
		resultAt = 0,
		hits = 0,
		cells = 0,
		gold = 0,
		totalGold = 0,
		prize = false,
		stone = false,
	})
	sim:run(0.6)
	return sim, client, entry, m
end

local function scaleOf(client)
	return client:find("ArrowHud.Root"):FindFirstChildOfClass("UIScale").Scale
end

test("휴대전화: 보이는 단추는 모두 실제 44픽셀 이상이고, 굴려서 나오는 것도 그렇다", function(t)
	for _, size in PHONES do
		local sim, client = crowded(t, size)
		local scale = scaleOf(client)
		local label = size[1] .. "x" .. size[2]
		local function check(root, where)
			local count = 0
			for _, item in root:GetDescendants() do
				if not item:IsA("TextButton") or not item.Visible then
					continue
				end
				local parent, shown = item.Parent, true
				while parent and parent ~= root do
					shown = shown and not (parent:IsA("GuiObject") and not parent.Visible)
					parent = parent.Parent
				end
				if shown then
					local real = sim.engine:wrap(item).AbsoluteSize * scale
					t.ok(real.X >= 44 and real.Y >= 44, string.format("%s %s %s: %dx%d", label, where, item.Name, real.X, real.Y))
					count += 1
				end
			end
			return count
		end
		t.ok(check(client:find("ArrowHud.Root"), "화면") >= 11, label .. " 단추가 다 나와 있다")
		t.eq(client:find(HUD .. "ArrowCard.SkinButton").Visible, false, "카드에는 강화 하나만")
		t.ok(client:find(HUD .. "ArrowCard.UpgradeButton").TextSize * scale >= 11, label .. " 강화 글자")
		t.eq(client:click(HUD .. "ArrowCard.UpgradeButton"), true, "강화 창")
		sim:run(0.3)
		t.ok(check(client:find(HUD .. "UpgradePanel"), "강화 창") >= 5, label .. " 강화 창의 단추")
		t.eq(client:click(HUD .. "UpgradePanel.ToSkins"), true, "스킨은 강화 창에서")
		sim:run(0.3)
		t.ok(check(client:find(HUD .. "SkinPanel"), "스킨 창") >= 5, label .. " 스킨 창의 단추")
		t.eq(client:click(HUD .. "SkinPanel.Close"), true, "닫기")
		sim:run(0.2)
		for button, panel in { RebirthButton = "RebirthPanel", CodexButton = "CodexPanel", DailyButton = "DailyPanel" } do
			t.eq(client:click(HUD .. button), true, button)
			sim:run(0.3)
			local window = client:find(HUD .. panel)
			check(window, panel)
			local wrapped = sim.engine:wrap(window)
			local at, far = wrapped.AbsolutePosition * scale, (wrapped.AbsolutePosition + wrapped.AbsoluteSize) * scale
			t.ok(
				at.X >= -1 and at.Y >= -1 and far.X <= size[1] + 1 and far.Y <= size[2] - Sim.Engine.TOPBAR_INSET + 1,
				label .. " " .. panel .. " 이 화면 안에 다 들어간다"
			)
			t.eq(client:click(HUD .. panel .. ".Close"), true, panel .. " 닫기")
			sim:run(0.2)
		end
		t.eq(sim:errors(), {}, "오류 없음")
	end
end)

test("휴대전화 568x320부터: 단추, 큰 글씨, 알림, 얻은 것, 안내 글이 서로 겹치지 않는다", function(t)
	for _, size in PHONES do
		local sim, client = crowded(t, size)
		local scale = scaleOf(client)
		local width, height = size[1], size[2] - Sim.Engine.TOPBAR_INSET
		local label = size[1] .. "x" .. size[2]
		local Hud = client:require("ReplicatedStorage.Client.Hud")
		local root = client:find("ArrowHud.Root")
		local function rect(item, unscaled)
			local wrapped = sim.engine:wrap(item)
			local k = if unscaled then 1 else scale
			local at, long = wrapped.AbsolutePosition * k, wrapped.AbsoluteSize * k
			return { at.X, at.Y, at.X + long.X, at.Y + long.Y }
		end
		local function look(names, withToasts)
			local rects = {}
			for _, name in names do
				local item = root:FindFirstChild(name)
				if item and item.Visible then
					rects[name] = rect(item)
				end
			end
			for _, name in { "BannerTitle", "BannerSub", "Hint", "Gain" } do
				local item, box = root:FindFirstChild(name), rects[name]
				if box and item.Text ~= "" and item.TextXAlignment == Enum.TextXAlignment.Center then
					local wide = textWidth(item.Text, item.TextSize) * scale
					local middle = (box[1] + box[3]) / 2
					t.ok(name ~= "Hint" or wide <= box[3] - box[1] + 1, label .. " 안내 글이 칸에 들어간다: " .. item.Text)
					box[1], box[3] = middle - wide / 2, middle + wide / 2
				end
			end
			if withToasts then
				local list = root.Toasts
				local y, count = list.Position.Y.Offset, 0
				for _, item in list:GetChildren() do
					if item.Name == "Toast" then
						count += 1
						local tall = item.Size.Y.Offset
						rects["Toast" .. count] = { 16 * scale, y * scale, (16 + list.Size.X.Offset) * scale, (y + tall) * scale }
						y += tall + 6
					end
				end
				t.ok(count >= 1, label .. " 알림이 적어도 하나")
			end
			rects.Fire = rect(client:find("ArrowHud.FireButton"), true)
			rects.Jump = { width - 95, height - 90, width - 25, height - 20 }
			local keys = {}
			for key in rects do
				table.insert(keys, key)
			end
			table.sort(keys)
			for i, a in keys do
				local one = rects[a]
				t.ok(
					one[1] >= -1 and one[2] >= -1 and one[3] <= width + 1 and one[4] <= height + 1,
					string.format("%s 화면 안 %s: %d,%d,%d,%d", label, a, one[1], one[2], one[3], one[4])
				)
				for j = i + 1, #keys do
					local two = rects[keys[j]]
					local x = math.min(one[3], two[3]) - math.max(one[1], two[1])
					local y = math.min(one[4], two[4]) - math.max(one[2], two[2])
					t.ok(x <= 1 or y <= 1, string.format("%s %s 와 %s 가 겹친다: %dx%d", label, a, keys[j], x, y))
				end
			end
			return rects
		end
		local fixed = {
			"Target",
			"Storm",
			"ArrowCard",
			"Resources",
			"Hint",
			"AutoButton",
			"BuyAllButton",
			"NextButton",
			"BackButton",
			"RebirthButton",
			"WagonButton",
			"RockButton",
			"CodexButton",
			"DailyButton",
			"GiantButton",
			"SkillButton",
			"Gain",
		}
		Hud.toast("황금 보스가 나왔습니다! 20초 안에 잡으세요")
		Hud.toast("오늘의 일이 생겼습니다. 하던 대로 하면 채워집니다")
		Hud.gain(123456, "쇳조각", 12, 30, 2)
		sim:run(0.3)
		local seen = look(fixed, true)
		for _, name in fixed do
			t.ok(seen[name] ~= nil, label .. " 보인다 " .. name)
		end
		-- 큰 글씨가 뜨면 알림은 숨어 기다렸다가 다시 나온다
		Hud.banner(
			"6. 거대 통나무 화살!",
			"지난 판보다 3분 12초 빨라요",
			nil,
			client:require("ReplicatedStorage.Client.Banner").ARROW
		)
		sim:run(0.3)
		t.eq(root.Toasts.Visible, false, label .. " 큰 글씨가 뜬 동안 알림은 숨는다")
		table.insert(fixed, "BannerTitle")
		table.insert(fixed, "BannerSub")
		look(fixed, false)
		sim:run(3.4)
		t.eq(root.Toasts.Visible, true, label .. " 글씨가 지나가면 알림이 돌아온다")
		t.ok(#root.Toasts:GetChildren() > 1, label .. " 알림은 시간을 잃지 않았다")
	end
end)

test("활 몸짓: 옛 관절(Motor6D)도 새 관절(AnimationConstraint)도 어깨가 움직인다", function(t)
	for _, kind in { "Motor6D", "AnimationConstraint" } do
		local sim, client = Bot.start(t, { studio = false })
		local joint = R.Instance.new(kind)
		joint.Name = "RightShoulder"
		joint.Parent = client.character:FindFirstChild("RightHand")
		sim:run(1)
		local moved = false
		local BowPose = client:require("ReplicatedStorage.Client.BowPose")
		BowPose.shot(2)
		for _ = 1, 20 do
			joint.Transform = CFrame.identity -- 걷는 동작이 매 프레임 새로 적는다
			sim:run(1 / 60)
			moved = moved or joint.Transform ~= CFrame.identity
		end
		t.ok(moved, kind .. " 어깨가 따라간다")
		joint.Transform = CFrame.identity
		sim:run(0.5)
		t.eq(joint.Transform, CFrame.identity, kind .. " 쏘지 않으면 그대로 둔다")
	end
end)

test("쓰기만 막힌 때 서버를 옮겨도 앞 서버의 마지막 저장을 덮지 않는다", function(t)
	t.allowWarnings = true -- 쓰기 실패를 알리는 글
	local sim = t.sim({})
	local store = Sim.newStore("ok")
	sim:startServer({ store = store })
	local client = sim:addClient({ userId = 7 })
	sim:runUntil(function()
		return client:state() ~= nil
	end, 20)
	local entry = Bot.entryOf(sim, client)
	local old = Bot.serverModule(sim, "PlayerService")
	entry.profile.gold, entry.dirty = 1000, true
	sim.sched:spawn(function()
		old.save(entry)
	end)
	sim:run(1)
	entry.profile.gold, entry.dirty = 99999, true
	entry.profile.seconds += 50
	store.failUpdates = true
	sim:startServer({ store = store })
	local again = sim:addClient({ userId = 7 })
	sim:run(2)
	sim:runUntil(function()
		return again:state() ~= nil
	end, 30)
	t.eq(again:state().profile.gold, 1000, "새 서버는 옛 저장을 읽었다")
	store.failUpdates = false
	sim:removeClient(client)
	sim:run(3)
	t.eq(tonumber(serde.decode("json", store.data["u_7"]).gold), 99999, "앞 서버의 마지막 저장")
	local later = Bot.entryOf(sim, again)
	later.profile.gold += 1
	later.dirty = true
	sim:run(70)
	t.ok(tonumber(serde.decode("json", store.data["u_7"]).gold) >= 99999, "덮지 않았다")
	t.ok(later.profile.gold >= 99999, "앞 서버의 것으로 이어서 한다")
	later.profile.gold += 5
	later.dirty = true
	local want = later.profile.gold
	sim:run(70)
	t.eq(tonumber(serde.decode("json", store.data["u_7"]).gold), want, "그 뒤로는 평소처럼 저장된다")
end)

test("3번 성: 처음 하는 1,000명의 90%가 200초 안에 지나가고, 첫 환생은 12~18분", function(t)
	local sim = t.sim({})
	sim:startServer({ store = Sim.newStore("ok") })
	local p = Journey.percentile
	for _, giant in { false, true } do
		local m = shared(sim)
		if not giant then
			m.Giant = nil
		end
		local stay, rebirth = {}, {}
		for seed = 1, 1000 do
			local me = Journey.new(m, seed, {})
			while #me.runs == 0 do
				Journey.play(me, me.time + 20)
			end
			-- 여러 단계를 뛰어 3번 성에 안 선 사람은 빼고, 3번에서 뛴 사람은 닿은 곳까지 센다
			if me.first[3] then
				table.insert(stay, (me.first[4] or me.first[5] or me.first[6]) - me.first[3])
			end
			table.insert(rebirth, me.runs[1].time / 60)
		end
		print(
			string.format(
				"        %s: 3번 성 중앙 %d초, 90%% %d초, 가장 오래 %d초 · 첫 환생 10%% %.1f분, 중앙 %.1f분, 90%% %.1f분",
				if giant then "거인에게도 감" else "거인에게 안 감",
				p(stay, 0.5),
				p(stay, 0.9),
				p(stay, 1),
				p(rebirth, 0.1),
				p(rebirth, 0.5),
				p(rebirth, 0.9)
			)
		)
		t.ok(p(stay, 0.9) <= 200, "90%가 200초 안")
		t.between(p(rebirth, 0.5), 12, 18, "첫 환생 중앙")
		if not giant then
			-- 거인을 도우러 간 시간(몇 분)은 그만큼 더해지므로, 가지 않은 사람으로 폭을 본다
			t.between(p(rebirth, 0.1), 12, 18, "첫 환생 10%")
			t.between(p(rebirth, 0.9), 12, 18, "첫 환생 90%")
		end
	end
end)

test("황금 보스를 두고 떠나면 달아나지 않고 기다린다. 다시 맞히면 남은 시간이 이어진다", function(t)
	local sim = t.sim({})
	sim:startServer({ store = Sim.newStore("ok") })
	local m = shared(sim)
	local Rules = m.Rules
	local p = m.Profile.new()
	for i = 1, 12 do
		if i <= 10 then
			p.owned[i], p.gates[i] = true, true
		end
	end
	p.equipped, p.best, p.tier, p.tierGate = 12, 12, 12, 12
	local s = Rules.newSession(p)
	local function shoot(slot, now)
		s.charge, s.stormEnd = 0, 0
		return (Rules.resolveShot(p, s, slot, constant(0.9999), now))
	end
	local function golden(slot, now, left)
		s.goldenEnd[slot], s.held[slot], s.at = now + left, 0, slot
		s.bossHp[slot] = m.Formulas.bossHp(Rules.stageAt(s, slot), true) * 1e6 -- 한 발에 안 쓰러지게
	end
	golden(4, NOW, 12)
	t.eq((Rules.goStage(p, s, 3, NOW)), true, "3번 성으로")
	t.ok(s.goldenEnd[4] > NOW + 1e6, "기다린다")
	t.eq(Rules.copySession(s).held[4], 12, "화면도 안다")
	Rules.goStage(p, s, 4, NOW + 500)
	local hit = shoot(4, NOW + 600)
	t.eq(hit.golden, true, "10분 뒤에도 황금 보스다")
	t.near(hit.goldenEnd, NOW + 612, 1e-6, "남은 12초가 이어진다")
	t.eq(shoot(4, NOW + 613).golden, false, "그 뒤에는 달아난다")
	-- 섬에 다녀올 때
	golden(4, NOW, 9)
	Rules.enterPlace(p, s, "wagon", NOW)
	Rules.enterPlace(p, s, "castle", NOW + 300)
	t.near(shoot(4, NOW + 301).goldenEnd, NOW + 310, 1e-6, "섬에 다녀와도")
	-- 10번 자리에서 다른 번호로
	golden(10, NOW, 7)
	Rules.goStage(p, s, 11, NOW)
	t.eq(s.goldenEnd[10], 0, "새로 선 성에는 없다")
	Rules.goStage(p, s, 12, NOW + 400)
	t.near(shoot(10, NOW + 401).goldenEnd, NOW + 408, 1e-6, "깊은 성도 기다린다")
	-- 떠난 뒤에 닿은 큰 한 방이 황금 보스를 불렀다
	s.goldenEnd[3], s.held[3], s.at = 0, 0, 5
	s.bossHp[3], s.goldenStreak = 1e-9, m.Config.Golden.pity
	s.finale = { at = NOW, slot = 3, damage = 1e9, shotId = 1, place = "castle" }
	local result = Rules.landFinale(p, s, constant(0.9999), NOW)
	t.eq(result.golden, true, "황금 보스가 나왔다")
	t.eq(s.held[3], m.Config.Golden.seconds, "그대로 기다린다")
end)

test("떠난 성의 황금 보스: 알림은 그 성의 번호를 말하고, 그 성으로 가는 단추가 금빛이 된다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	local m = shared(sim)
	local entry = Bot.entryOf(sim, client)
	for i = 1, 4 do
		entry.profile.owned[i], entry.profile.gates[i] = true, i < 4
	end
	entry.profile.equipped, entry.profile.best = 4, 4
	push(sim, entry)
	Bot.faceStage(client, 3)
	sim:run(1)
	local now = NOW + sim.sched.now
	local s = entry.session
	s.at, s.goldenEnd[3], s.bossHp[3] = 3, now + 15, 1e5
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Go", 4)
	sim:run(1.5)
	t.near(s.held[3], 15, 0.5, "서버에서 멈췄다")
	t.eq(client:text(HUD .. "BackButton"), "황금 보스!", "돌아가는 단추")
	t.eq(client:click(HUD .. "BackButton"), true, "돌아간다")
	sim:run(1.5)
	t.ok(string.find(client:text(HUD .. "Target.Sub"), "기다리고", 1, true), "기다리고 있다고 적는다")
	t.eq(m.Layout.zoneOf(client:position().X, client:position().Z), 3, "그 성 앞")
	t.eq(sim:errors(), {}, "오류 없음")
end)

test("큰 글씨는 30초에 둘까지. 나머지는 작은 글씨나 카드로 간다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	sim:run(1)
	local Banner = client:require("ReplicatedStorage.Client.Banner")
	local title = client:find(HUD .. "BannerTitle")
	local function size(rank)
		sim.sched:spawn(function()
			Banner.show("글 " .. rank, "", R.Color3.new(1, 1, 1), rank)
		end)
		sim:run(4)
		return title.Text, title.TextSize
	end
	local _, big = size(Banner.PRIZE)
	local text, second = size(Banner.LIGHT)
	t.ok(second < big, "작은 소식은 하나까지만 크다: " .. text)
	local arrow, third = size(Banner.ARROW)
	t.eq({ arrow, third }, { "글 5", big }, "새 화살은 둘째 자리를 쓴다")
	local _, fourth = size(Banner.ARROW)
	t.ok(fourth < big, "셋째부터는 새 화살도 작다")
	local gate = size(Banner.GATE)
	t.eq(gate, "글 5", "성문 돌파는 조용할 때만")
	t.eq({ size(Banner.LEAP) }, { "글 6", big }, "여러 단계 뛰기는 언제나 크다")
	sim:run(30)
	t.eq({ size(Banner.GATE) }, { "글 1", big }, "30초가 지나면 다시")
end)

test("처음 20분에서 덜어 낸 것: 환생 단추와 숫자 줄은 때가 되면 나온다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	sim:run(1)
	local entry = Bot.entryOf(sim, client)
	t.eq(client:find(HUD .. "RebirthButton").Visible, false, "처음에는 환생 단추가 없다")
	t.eq(client:find(HUD .. "EffectsButton"), nil, "번쩍임 단추는 설정 안으로")
	t.eq(client:find(HUD .. "ArrowCard.NextLight").Visible, false, "다음 빛도 아직")
	t.eq(client:find(HUD .. "ArrowCard.ArrowStats").Visible, false, "숫자 줄도 아직")
	entry.profile.critLv = 1
	push(sim, entry)
	t.eq(client:find(HUD .. "ArrowCard.NextLight").Visible, true, "한 번 사면 다음 빛")
	t.eq(client:find(HUD .. "ArrowCard.ArrowStats").Visible, true, "숫자 줄")
	for i = 1, 5 do
		entry.profile.owned[i] = true
	end
	entry.profile.best, entry.profile.equipped = 5, 5
	push(sim, entry)
	t.eq(client:find(HUD .. "RebirthButton").Visible, true, "다섯 번째 성부터 환생 단추")
	local toasts = 0
	local Hud = client:require("ReplicatedStorage.Client.Hud")
	local old = Hud.toast
	Hud.toast = function(...)
		toasts += 1
		return old(...)
	end
	entry.session.bossHp[5], entry.profile.gates[5] = 1e-9, true
	entry.profile.pity[5] = shared(sim).Config.Stages[5].pity - 1
	push(sim, entry)
	Bot.faceStage(client, 5)
	client:mouseDown()
	sim:runUntil(function()
		return entry.profile.owned[6]
	end, 20)
	client:mouseUp()
	sim:run(2)
	t.eq(entry.profile.owned[6], true, "새 화살")
	t.eq(toasts, 0, "새 화살은 알림으로 또 말하지 않는다")
	t.eq(Hud.keyHint(""), "", "빈 글쇠에는 빈 괄호를 적지 않는다")
end)

test("수정 강화도 산 것을 말한다: 폭발, 재료 눈썰미, 큰 한 방", function(t)
	local sim, client = Bot.start(t, { studio = false })
	sim:run(1)
	local entry = Bot.entryOf(sim, client)
	for i = 1, 6 do
		entry.profile.owned[i], entry.profile.gates[i] = true, true
	end
	entry.profile.equipped, entry.profile.best, entry.profile.crystals = 6, 6, 1e6
	push(sim, entry)
	local Net = client:require("ReplicatedStorage.Shared.Net")
	local function said()
		local text = ""
		for _, item in client:find("ArrowHud"):GetDescendants() do
			if item:IsA("TextLabel") and item.Name == "BuyPop" then
				text ..= item.Text
			end
		end
		return text
	end
	for name, word in { Blast = "", Eye = "재료", Finale = "큰 한 방" } do
		local field = if name == "Blast" then "blastLv" elseif name == "Eye" then "eyeLv" else "finaleLv"
		local before, heard = entry.profile[field], 0
		sim.engine.onSound = function()
			heard += 1
		end
		Net.Action:FireServer(name)
		sim:run(0.4)
		t.eq(entry.profile[field], before + 1, name .. " 샀다")
		t.ok(heard > 0, name .. " 소리가 난다")
		local text = said()
		t.ok(text ~= "" and string.find(text, word, 1, true) ~= nil, name .. " 글이 뜬다: " .. text)
		sim:run(3)
	end
end)

test("마차 사이의 빈 틈에는 쏘지 않는다: 버려지는 화살이 없다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	sim:run(1)
	local entry, m = Bot.entryOf(sim, client), shared(sim)
	for i = 1, 8 do
		entry.profile.owned[i], entry.profile.gates[i] = true, true
	end
	entry.profile.equipped, entry.profile.best, entry.profile.load.wagon = 8, 8, 30
	push(sim, entry)
	client:keyPress(Enum.KeyCode.Z)
	sim:run(1.5)
	t.eq(entry.session.place, "wagon", "마차 길")
	entry.session.wagons = 1 -- 황금 기차가 아닌 보통 마차만
	local spot = m.Layout.Fields.wagon
	client:aimAt(Vector3.new(spot.x, 7, spot.targetZ))
	local early, shots, last = 0, 0, client.world.stats.sent.Shoot or 0
	client:mouseDown()
	for _ = 1, 900 do
		sim:run(1 / 60)
		local sent = client.world.stats.sent.Shoot or 0
		if sent > last then
			shots += sent - last
			local target = client:state().session.fields.wagon
			early += if target.bornAt - NOW - sim.sched.now > 0.15 then 1 else 0
			last = sent
		end
	end
	client:mouseUp()
	t.ok(shots >= 20, "쏘았다: " .. shots)
	t.ok(early <= 2, "빈 틈에 쏜 것: " .. early)
end)

test("밀린 마차를 부수다 죽거나 떠나도 남은 시간은 기다린다", function(t)
	local sim = t.sim({})
	sim:startServer({ store = Sim.newStore("ok") })
	local m = shared(sim)
	local Rules, seconds = m.Rules, m.Config.Field.wagon.rushSeconds
	local p = m.Profile.new()
	for i = 1, 6 do
		p.owned[i], p.gates[i] = true, true
	end
	p.equipped, p.best, p.loadAt, p.load.wagon = 6, 6, NOW, 60
	local s = Rules.newSession(p)
	s.away = 7200
	Rules.enterPlace(p, s, "wagon", NOW)
	local hp, wagons = s.rushHp, s.wagons
	t.eq(s.rushEnd, NOW + seconds, "30초")
	Rules.enterPlace(p, s, "castle", NOW + 10)
	t.eq({ s.rushEnd, s.stormEnd }, { 0, 0 }, "성에서는 멈춘다")
	t.eq(s.rushLeft, seconds - 10, "남은 시간")
	t.ok(s.away > 0, "단추가 다시 부른다")
	Rules.enterPlace(p, s, "wagon", NOW + 500)
	t.eq(s.rushEnd, NOW + 500 + seconds - 10, "이어진다")
	t.eq(s.stormEnd, s.rushEnd, "폭풍도")
	t.eq({ s.rushHp, s.wagons, s.rushLeft }, { hp, wagons, 0 }, "마차의 체력과 차례는 그대로")
	Rules.enterPlace(p, s, "castle", s.rushEnd + 1)
	t.eq({ s.away, s.rushLeft }, { 0, 0 }, "다 쓰면 끝이다")
end)

test("불러오기가 5초를 넘으면 까닭을 적는다", function(t)
	local sim = t.sim({ studio = false })
	local store = Sim.newStore("ok")
	store.delay = 12
	sim:startServer({ store = store })
	local client = sim:addClient({})
	sim:run(6.5)
	t.eq(client:state(), nil, "아직 못 받았다")
	t.ok(string.find(client:text(HUD .. "Hint"), "앞 서버의 저장을 기다리는 중", 1, true), "까닭을 적는다")
	sim:runUntil(function()
		return client:state() ~= nil
	end, 60)
	sim:run(1)
	t.ok(string.find(client:text(HUD .. "Hint"), "1번 성문", 1, true), "받으면 평소 안내")
end)

test("그림자는 벽, 탑, 보스, 나무만. 안 보이는 Highlight 는 꺼져 있고, 섬은 내려가지 않는다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	sim:run(2)
	local workspace = sim.server.dm:GetService("Workspace")
	t.eq(workspace.StreamingEnabled, false, "섬이 내려가지 않게 스트리밍을 꺼 두었다")
	local parts, shadows, trees, walls = 0, 0, 0, 0
	for _, group in workspace.ArrowWorld:GetChildren() do
		for _, item in group:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
				if item.CastShadow then
					shadows += 1
					t.ok(
						not string.find(group.Name, "^Field_") and not string.find(group.Name, "Giant"),
						"먼 섬은 끈다 " .. group.Name
					)
					trees += if item.Name == "Leaves" then 1 else 0
					walls += if item.Name == "Wall" or item.Name == "Tower" then 1 else 0
				end
			end
		end
	end
	t.ok(shadows <= 330, string.format("세계의 그림자 %d / 파트 %d", shadows, parts))
	t.ok(trees > 50 and walls >= 40, "나무와 벽과 탑은 켠다")
	local lit = 0
	for _, item in client.world.dm:GetService("Workspace"):GetDescendants() do
		lit += if item:IsA("Highlight") and item.Enabled then 1 else 0
	end
	t.eq(lit, 0, "가만히 있을 때 켜진 Highlight")
	Bot.faceStage(client, 1)
	client:mouseDown()
	local flashed = false
	for _ = 1, 180 do
		sim:run(1 / 60)
		for _, item in Bot.targetsFolder(client):GetDescendants() do
			flashed = flashed or (item:IsA("Highlight") and item.Enabled)
		end
	end
	client:mouseUp()
	t.ok(flashed, "맞으면 번쩍인다")
	sim:run(1)
	local touch, desktop =
		client:require("ReplicatedStorage.Shared.Config").Draw.touch, client:require("ReplicatedStorage.Shared.Config").Draw.desktop
	t.ok(touch.storm <= 20 and touch.debris <= 40 and touch.storm < desktop.storm, "터치에서는 폭풍 화살과 조각이 적다")
end)
