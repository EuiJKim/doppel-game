-- 6판 일 2: 성벽에 매달린 다음 화살, 물러나는 화면.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local View = require("../harness/View")
local test = Check.test
local R = Sim.R
local Vector3 = R.Vector3

Check.group("6판: 매달린 화살")

test("보장 시간은 뛴 판에서 짧고, 무너진 성은 서 있는 성이 아니다", function(t)
	local sim, client = Bot.start(t)
	local Rules = client:require("ReplicatedStorage.Shared.Rules")
	local Config = client:require("ReplicatedStorage.Shared.Config")
	local profile = client:require("ReplicatedStorage.Shared.Profile").new()
	t.eq(Rules.patience(profile), Config.Deep.patience, "보통 판")
	profile.leapt = 1
	t.eq(Rules.patience(profile), Config.Leap.patience, "뛴 판")

	Bot.faceStage(client, 1)
	sim:run(1)
	local StageView = client:require("ReplicatedStorage.Client.StageView")
	t.eq({ StageView.ready(1), StageView.ready(10), StageView.ready(11) }, { true, true, false }, "서 있는 번호만")
	StageView.collapse(1)
	t.eq(StageView.ready(1), false, "무너졌다")
	sim:run(4)
	t.eq(StageView.ready(1), false, "떠날 때까지 폐허다")
end, 3)

-- 환생 한 번 한 사람이 stage 번 성 앞에 서 있다. 보스는 안 쓰러진다. 11번부터는 10번 자리다.
local function visit(t, stage, options)
	options = options or {}
	local sim, client = Bot.start(t, {
		studio = false,
		client = { touch = options.touch, viewport = if options.touch then R.Vector2.new(568, 320) else nil },
	})
	local entry = Bot.entryOf(sim, client)
	local profile = entry.profile
	local slot = math.min(stage, 10)
	profile.kills[1] = 5
	for n = 1, slot do
		profile.owned[n], profile.gates[n] = true, true
	end
	profile.best, profile.equipped = stage, stage
	if stage > 10 then
		profile.tier, profile.tierGate = stage, stage
	end
	local rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules")
	if options.sure then
		rules.nextIsSure(profile)
	end
	for key, value in rules.newSession(profile) do
		entry.session[key] = value
	end
	entry.session.bossHp[slot] = 1e15
	local m = { sim = sim, client = client, entry = entry, profile = profile, slot = slot, stage = stage, rules = rules }
	m.L, m.Config = Bot.layoutOf(client)
	for _, name in { "Prize", "Lens", "LootFx", "Trophy", "StageView", "CastleToy", "Rubble", "FieldView", "ClientState", "ArrowFx" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Workspace = client.world.dm:GetService("Workspace")
	m.camera = m.Workspace.CurrentCamera
	function m.sync()
		sim.sched:spawn(function()
			Bot.serverModule(sim, "PlayerService").changed(entry)
		end)
		sim:run(0.1)
	end
	-- 화면 쪽 함수는 일을 하나 띄워 부른다(기다리는 일이 들어 있다)
	function m.call(fn)
		sim.sched:spawn(fn)
		sim.sched:flushDeferred()
	end
	function m.parts()
		local folder = m.Workspace:FindFirstChild("ArrowPrize")
		return if folder then folder:GetChildren() else {}
	end
	m.sync()
	local x, z = m.L.startPoint(slot)
	client:moveTo(x, z)
	client:aimAt(Vector3.new(m.L.targetCenter(slot, true)))
	return m
end

local function lootOf(stage, arrow)
	return {
		stage = stage,
		gold = 10,
		mats = 1,
		matTier = math.min(stage, 10),
		arrow = arrow,
		skin = "",
		nextStage = 0,
		pity = 0,
		pityMax = 20,
		kills = 3,
		golden = false,
		guaranteed = false,
		rain = false,
		rare = 0,
		rareBody = 0,
		leap = if arrow > 0 then 1 else 0,
		chest = 0,
	}
end

test("끊긴 사슬의 수: 못 얻은 횟수와 쏜 시간에 맞고, 한 줄이 남으면 다음 보스가 꼭 준다", function(t)
	local _, client = Bot.start(t)
	local Prize = client:require("ReplicatedStorage.Client.Prize")
	local Rules = client:require("ReplicatedStorage.Shared.Rules")
	local Config = client:require("ReplicatedStorage.Shared.Config")
	local Profile = client:require("ReplicatedStorage.Shared.Profile")
	local function owner(stage)
		local profile = Profile.new()
		for n = 1, math.min(stage, 10) do
			profile.owned[n], profile.gates[n] = true, true
		end
		profile.kills[1], profile.best = 3, stage
		if stage > 10 then
			profile.tier = stage
		end
		return profile
	end

	local deep = owner(11)
	t.eq(Config.Deep.pity, 25, "11번 성은 25마리")
	local seen = {}
	for _, pity in { 0, 7, 8, 16, 23, 24 } do
		deep.tierPity = pity
		table.insert(seen, (Prize.cuts(deep, 11)))
	end
	t.eq(seen, { 0, 0, 1, 2, 2, 3 }, "25마리 성")

	for _, case in { { leapt = 0, times = { 0, 180, 360, 540 } }, { leapt = 1, times = { 0, 50, 100, 150 } } } do
		local profile = owner(11)
		profile.leapt, profile.tierAt = case.leapt, 1000
		local cuts = {}
		for _, seconds in case.times do
			profile.paceNow[11] = 1000 + seconds
			table.insert(cuts, (Prize.cuts(profile, 11)))
		end
		t.eq(cuts, { 0, 1, 2, 3 }, "쏜 시간, 뛴 수 " .. case.leapt)
	end

	local function never()
		return 0.999999
	end
	for stage = 1, 14 do
		local profile = owner(stage)
		local special = Rules.specialDrop(profile, stage)
		local last, rolls = -1, 0
		for kill = 1, special.pity do
			local before = table.clone(profile)
			local cut = Prize.cuts(profile, stage)
			t.eq(profile, before, "세기만 하고 아무것도 안 바꾼다")
			t.ok(cut >= last, stage .. "번: 늘었다 줄지 않는다")
			t.eq(cut == 3, Rules.sureNext(profile, stage), stage .. "번: 한 줄이 남는 것은 꼭 줄 때뿐")
			last = cut
			local loot = Rules.rollLoot(profile, stage, function()
				rolls += 1
				return never()
			end)
			t.eq(loot.arrow > 0, kill == special.pity, stage .. "번: 운이 없으면 꼭 그때 나온다")
		end
		t.eq(last, 3, stage .. "번: 끝은 한 줄")
	end

	local first = Profile.new()
	t.eq((Prize.cuts(first, 1)), 3, "처음 온 사람의 첫 성은 처음부터 한 줄")
	t.eq((Prize.cuts(owner(3), 1)), nil, "가진 화살의 성에는 없다")
end)

test("처음 온 사람: 0.8초 뒤에 한 줄로 매달려 있고, 얻는 순간 물러나지 않는다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	local Prize = client:require("ReplicatedStorage.Client.Prize")
	local Lens = client:require("ReplicatedStorage.Client.Lens")
	Bot.faceStage(client, 1)
	sim:run(1.3)
	local now = Prize.now()
	t.eq(now and now.cut, 3, "한 줄")
	sim.sched:spawn(function()
		client:require("ReplicatedStorage.Client.LootFx").add(lootOf(1, 2))
	end)
	sim:run(0.3)
	t.eq(Prize.now(), nil, "치웠다")
	t.eq(Lens.pulls, 0, "첫 성에서는 물러나지 않는다")
end)

test("6초를 선 성에만 달고, 폭주나 꽂아 둔 화살이 있으면 안 달고, 떠나면 파트가 없다", function(t)
	local m = visit(t, 5)
	m.sim:run(5)
	t.eq(m.Prize.now(), nil, "5초에는 없다")
	m.sim:run(2)
	local now = m.Prize.now()
	t.eq(now and now.stage, 5, "7초에는 있다")
	t.eq(#m.parts(), now.parts, "파트 수")
	t.ok(now.parts <= 13, "파트 13개 안")
	for _, part in m.parts() do
		t.eq({ part.CanQuery, part.CanCollide, part.Anchored }, { false, false, true }, part.Name)
	end

	for _, key in { "rampage", "plant" } do
		m.profile[key] = 2
		m.sync()
		m.sim:run(1)
		t.eq(m.Prize.now(), nil, key .. ": 걷는다")
		m.profile[key] = 0
		m.sync()
		m.sim:run(1)
		t.ok(m.Prize.now(), key .. ": 끝나면 다시 단다")
	end

	m.client:moveTo(m.L.startPoint(3))
	m.sim:run(0.3)
	t.eq(#m.parts(), 0, "떠나면 0")
	m.client:moveTo(m.L.startPoint(5))
	m.sim:run(0.5)
	t.eq(m.Prize.now(), nil, "돌아와도 다시 6초")
end, 4)

test(
	"보스가 쓰러지면 흔들리고, 못 얻은 횟수가 차면 끊긴다. 움직임 줄이기에서는 안 흔들린다",
	function(t)
		local m = visit(t, 5)
		m.sim:run(12)
		local rest = m.Prize.now().at
		m.call(function()
			m.LootFx.add(lootOf(5, 0))
		end)
		local most = 0
		for _ = 1, 30 do
			m.sim:run(1 / 60)
			most = math.max(most, (m.Prize.now().at - rest).Magnitude)
		end
		t.ok(most > 0.5, "덜컹 흔들린다 " .. most)
		local special = m.rules.specialDrop(m.profile, 5)
		m.profile.pity[5] = special.pity - 1
		m.sync()
		m.sim:run(3)
		t.eq(m.Prize.now().cut, 3, "한 줄 남았다")
		t.near(math.deg(m.Prize.now().lean), 52, 8, "대롱대롱 매달렸다")

		m.ClientState.setCalm(true)
		m.sim:run(0.3)
		rest = m.Prize.now().at
		m.call(function()
			m.LootFx.add(lootOf(5, 0))
		end)
		m.sim:run(0.5)
		t.near((m.Prize.now().at - rest).Magnitude, 0, 1e-3, "움직임 줄이기")
	end,
	4
)

test(
	"얻는 순간: 성은 바로 무너지고, 화살은 매달린 자리에서 나오고, 10번 자리에도 새 성이 먼저 서지 않는다",
	function(t)
		for _, stage in { 5, 10, 12 } do
			local m = visit(t, stage, { sure = true })
			m.sim:run(9)
			t.eq(m.Prize.now() and m.Prize.now().cut, 3, stage .. "번: 한 줄")
			local hungAt, from, big, ruined, number
			local take, show = m.Prize.take, m.Trophy.show
			m.Prize.take = function(...)
				hungAt = m.Prize.now() and m.Prize.now().at
				return take(...)
			end
			m.Trophy.show = function(n, where, color, special, size)
				from, big, ruined, number =
					where, size, m.Rubble.isRuined(m.slot), (m.StageView.ready(stage) or (stage >= 10 and m.StageView.ready(stage + 1)))
				return show(n, where, color, special, size)
			end
			m.entry.session.bossHp[m.slot] = 1
			m.sync()
			m.client:mouseDown()
			m.sim:runUntil(function()
				return from ~= nil
			end, 8)
			m.client:mouseUp()
			t.ok(from, stage .. "번: 얻었다")
			if from then
				t.ok(hungAt and (from - hungAt).Magnitude < 1e-3, "매달린 자리에서 출발한다")
				t.near(big, m.Prize.scale(stage), 1e-6, "매달린 크기에서 시작한다")
				t.eq({ ruined, number }, { true, false }, "그 프레임에 무너져 있고, 새 성은 아직이다")
				t.eq(m.Lens.pulls, 1, "화면이 물러난다")
				m.sim:run(3)
				t.near(m.camera.FieldOfView, 70, 1e-3, "시야각이 돌아왔다")
				t.eq(#m.parts(), 0, "남은 파트가 없다")
			end
		end
	end,
	9
)

test("시야각: 섬을 옮기며, 환생하며, 잇달아 벌려도 끝나면 처음과 같다. 30초에 한 번", function(t)
	local m = visit(t, 5)
	local camera, Lens = m.camera, m.Lens
	t.near(camera.FieldOfView, 70, 1e-6, "처음")
	m.FieldView.travel("castle")
	m.sim:run(0.1)
	t.ok(camera.FieldOfView > 78, "옮기면 벌어진다")
	Lens.pull()
	m.sim:run(0.4)
	t.near(camera.FieldOfView, 84, 0.1, "겹쳐도 84도까지")
	m.FieldView.travel("castle")
	m.sim:run(0.2)
	t.near(camera.FieldOfView, 84, 0.1, "더해지지 않는다")
	m.sim:run(4)
	t.near(camera.FieldOfView, 70, 1e-6, "끝나면 처음과 같다")

	Lens.pull()
	m.sim:run(0.5)
	t.near(camera.FieldOfView, 70, 1e-6, "30초 안에는 안 한다")
	Lens.pull(true)
	m.sim:run(0.3)
	t.near(camera.FieldOfView, 84, 0.1, "뛰기는 따지지 않는다")
	Lens.clear()
	t.near(camera.FieldOfView, 70, 1e-6, "환생하면 바로 돌아온다")
	m.sim:run(2)
	t.near(camera.FieldOfView, 70, 1e-6, "그대로")

	for _ = 1, 5 do
		Lens.pull(true)
		m.sim:run(0.6)
		t.ok(camera.FieldOfView > 83, "이어진다")
	end
	m.sim:run(3)
	t.near(camera.FieldOfView, 70, 1e-6, "다섯 번 뒤")

	m.sim:run(31)
	local before = Lens.pulls
	for _ = 1, 11 do
		Lens.pull()
		m.sim:run(8)
	end
	t.ok(Lens.pulls - before <= 3, "88초에 열한 번 불러도 " .. (Lens.pulls - before))
	m.ClientState.setCalm(true)
	Lens.pull(true)
	m.FieldView.travel("castle")
	m.sim:run(0.3)
	t.near(camera.FieldOfView, 70, 1e-6, "움직임 줄이기에서는 안 한다")
end, 4)

local function burst(m, side)
	local point = Vector3.new(m.L.targetCenter(m.slot, true))
	if side then
		local box = m.L.toyBoxes(m.slot)[1]
		point = Vector3.new((box.minX + box.maxX) / 2 - side * 3, (box.minY + box.maxY) / 2, box.maxZ)
	end
	m.StageView.onHit({
		kind = 2,
		stage = m.slot,
		toy = 1,
		flag = false,
		finale = false,
		hp = 1,
		maxHp = 2,
		golden = false,
		cells = 0,
		crit = false,
	}, point)
end

test(
	"장치가 왼쪽으로 터지는 동안 벽 위로 올라가 있고, 끝나면 내려온다. 도중에 얻으면 그때의 자리에서 나온다",
	function(t)
		for _, case in
			{
				{ slot = 1, rounds = { { nil, -1 }, { nil, -1 }, { nil, -1 } } },
				{ slot = 5, rounds = { { 1, 1 }, { -1, -1 } } },
				{ slot = 3, rounds = { { 1, -1 }, { 1, 1 }, { -1, -1 } } }, -- 지붕은 첫째와 셋째 길에서 마당을 가로지른다
			}
		do
			local m = visit(t, case.slot)
			m.sim:run(9)
			for round, item in case.rounds do
				local label = case.slot .. "번 성 " .. round .. "차례"
				t.eq({ m.CastleToy.busySide(case.slot), m.Prize.now() and m.Prize.now().lift }, { 0, 0 }, label .. ": 조용할 때")
				m.call(function()
					burst(m, item[1])
				end)
				t.eq(m.CastleToy.busySide(case.slot), item[2], label .. ": 쪽")
				m.sim:run(0.4)
				t.eq(m.Prize.now().lift, if item[2] < 0 then 1 else 0, label .. ": 올라갔는가")
				m.sim:run(36)
			end
			if case.slot == 1 then
				local rest = m.Prize.now().at
				m.call(function()
					burst(m)
				end)
				m.sim:run(0.15)
				local now = m.Prize.now()
				t.ok(now.lift > 0.2 and now.lift < 0.8 and now.at.Y > rest.Y + 2, "끌어 올리는 도중")
				t.ok((m.Prize.take(1) - now.at).Magnitude < 1e-3, "그때의 자리")
				t.eq(#m.parts(), 0, "치웠다")
			end
		end
	end,
	12
)

test("매단 것을 쏘면 화살은 보스에게 가고, 매단 것은 흔들린다", function(t)
	local m = visit(t, 5)
	m.sim:run(12)
	local rest = m.Prize.now().at
	m.client:aimAt(rest)
	local hp = m.entry.session.bossHp[5]
	local most = 0
	m.client:mouseDown()
	for _ = 1, 90 do
		m.sim:run(1 / 60)
		most = math.max(most, (m.Prize.now().at - rest).Magnitude)
	end
	m.client:mouseUp()
	t.ok(m.entry.session.bossHp[5] < hp, "보스가 맞는다")
	t.ok(most > 0.3, "흔들린다 " .. most)
	local Prize = m.Prize
	local eye = m.camera.CFrame.Position
	t.eq(Prize.pick(eye, Vector3.new(m.L.targetCenter(5, true)) - eye), nil, "보스를 겨누면 그대로")
	t.ok(m.CastleToy.ready(5), "장치가 서 있다")
	-- 잎을 지나 매단 것에 닿는 선: 장치가 먼저다
	local box = m.L.toyBoxes(5)[3]
	local leaf = Vector3.new((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2, (box.minZ + box.maxZ) / 2)
	local now = Prize.now()
	t.ok(now, "매달려 있다")
	t.eq(Prize.pick(leaf + (now.at - leaf) * 2, leaf - now.at), nil, "장치가 먼저")
	t.eq(Prize.pick(now.at + Vector3.new(0, 0, 40), Vector3.new(0, 0, -1)), 5, "그냥 누르면 보스의 성")
end, 2)

test("시작 화면: 어느 번호에서도 화면 안에 크게 보이고, 이름 띠와 보스를 안 가린다", function(t)
	local m = visit(t, 1)
	local L = m.L
	for stage = 1, 24 do
		local view = View.new(L, m.Config, math.min(stage, 10))
		local spot = m.Prize.spot(stage)
		local upright = m.client:require("ReplicatedStorage.Client.Bodies").shape(stage + 1).upright
		local wide, deep = if upright then spot.size.X else spot.size.Z, if upright then spot.size.Z else spot.size.X
		local low, high, top, bottom = math.huge, -math.huge, math.huge, -math.huge
		for _, sx in { -0.5, 0.5 } do
			for _, sy in { -0.5, 0.5 } do
				local d = spot.at + Vector3.new(wide * sx, spot.size.Y * sy, 0) - view.eye
				local ahead = -d.Z * view.cos + d.Y * view.sin
				local x = 0.5 + d.X / (ahead * 2 * view.half * 16 / 9)
				local y = 0.5 - (d.Y * view.cos + d.Z * view.sin) / (ahead * 2 * view.half)
				low, high, top, bottom = math.min(low, x), math.max(high, x), math.min(top, y), math.max(bottom, y)
			end
		end
		t.ok(low > 0.1 and high < 0.38, string.format("%d번: 가로 %.2f~%.2f", stage, low, high))
		t.ok(top > 0.08 and bottom < 0.62, string.format("%d번: 세로 %.2f~%.2f", stage, top, bottom))
		t.ok(math.max(high - low, (bottom - top) * 9 / 16) > 0.16, string.format("%d번: 화면 가로의 16%%보다 크다", stage))
		t.ok(spot.at.Z - deep / 2 >= L.WALL_Z + 5, stage .. "번: 벽과 탑에 안 박힌다")
	end
end)

-- 조각의 모양(알, 공, 원기둥, 상자) 그대로 가장 낮은 높이를 잰다.
local function lowest(cf, size, kind)
	local x = math.abs(cf.RightVector.Y) * size.X / 2
	local y = math.abs(cf.UpVector.Y) * size.Y / 2
	local z = math.abs(cf.LookVector.Y) * size.Z / 2
	local reach = if kind == "egg"
		then math.sqrt(x * x + y * y + z * z)
		elseif kind == "tube" then x + math.sqrt(y * y + z * z)
		else x + y + z
	return cf.Position.Y - reach
end

local function kindOf(shape, round)
	return if round or shape == R.Enum.PartType.Ball then "egg" elseif shape == R.Enum.PartType.Cylinder then "tube" else "box"
end

test("한 줄만 남아도 1~24번 모두 땅에 안 닿는다. 가만히 있을 때도, 잇달아 흔들릴 때도", function(t)
	local m = visit(t, 1)
	m.Prize.WAIT = 0.2
	m.Prize.cuts = function()
		return 3, true
	end
	local function low()
		local most = math.huge
		for _, part in m.parts() do
			if part.Name == "PrizeBody" then
				local round = part:FindFirstChildOfClass("SpecialMesh") ~= nil
				most = math.min(most, lowest(part.CFrame, part.Size, kindOf(part.Shape, round)))
			end
		end
		return most
	end
	for stage = 1, 24 do
		local slot = math.min(stage, 10)
		m.profile.best = stage
		m.profile.owned[slot], m.profile.gates[slot] = true, true
		if stage > 10 then
			m.profile.tier, m.profile.tierGate = stage, stage
		end
		for key, value in m.rules.newSession(m.profile) do
			m.entry.session[key] = value
		end
		m.sync()
		m.client:moveTo(m.L.startPoint(slot))
		local ready = m.sim:runUntil(function()
			local now = m.Prize.now()
			return now ~= nil and now.stage == stage and now.lift == 0
		end, 8)
		t.ok(ready, stage .. "번: 매달렸다")
		local worst = math.huge
		for frame = 1, 75 do
			if frame % 25 == 1 then
				m.Prize.jolt(stage)
			end
			m.sim:run(1 / 60)
			worst = math.min(worst, low())
		end
		t.ok(worst > 0.9, string.format("%d번: 흔들릴 때 가장 낮은 끝 %.1f", stage, worst))
		m.ClientState.setCalm(true)
		m.sim:run(0.1)
		t.ok(low() >= 3.9, string.format("%d번: 가만히 있을 때 %.1f", stage, low()))
		m.ClientState.setCalm(false)
	end
end, 8)

test("매단 몸통은 벽과 마당의 볼거리에 안 박히고, 한 줄 남은 모습도 화면 안에 있다", function(t)
	local m = visit(t, 1)
	local Bodies = m.client:require("ReplicatedStorage.Client.Bodies")
	local solid = {}
	for _, part in m.Workspace.ArrowWorld:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local at = part.CFrame.Position
			local round = part:FindFirstChildOfClass("SpecialMesh") ~= nil
			table.insert(
				solid,
				{ at = at, back = part.CFrame:Inverse(), size = part.Size, kind = kindOf(part.Shape, round), name = part.Name }
			)
		end
	end
	local function inside(kind, x, y, z) -- 크기 1로 줄인 자리가 그 모양 안인가
		if kind == "egg" then
			return x * x + y * y + z * z < 0.25
		elseif kind == "tube" then
			return math.abs(x) < 0.5 and y * y + z * z < 0.25
		end
		return math.abs(x) < 0.5 and math.abs(y) < 0.5 and math.abs(z) < 0.5
	end
	local STEPS = { -0.49, -0.25, 0, 0.25, 0.49 }
	for stage = 1, 24 do
		local shape, spot = Bodies.shape(stage + 1), m.Prize.spot(stage)
		local near = {}
		for _, one in solid do
			if math.abs(one.at.X - spot.at.X) < 50 then
				table.insert(near, one)
			end
		end
		for _, cut in { 0, 1, 2, 3 } do
			local _, _, places, low = m.Prize.rest(stage, cut)
			local turn = if cut < 3 then 0 else m.Prize.TURN
			local hit, top, left, right = {}, -math.huge, math.huge, -math.huge
			for index, piece in shape.pieces do
				local size, kind = piece.size * spot.scale, kindOf(piece.shape, piece.round)
				top = math.max(top, places[index].Position.Y * 2 - lowest(places[index], size, kind))
				for _, angle in if turn > 0 then { -turn, 0, turn } else { 0 } do
					local cf = R.CFrame.new(spot.at) * R.CFrame.Angles(0, angle, 0) * R.CFrame.new(-spot.at) * places[index]
					left, right = math.min(left, cf.Position.X), math.max(right, cf.Position.X)
					local reach = size.Magnitude / 2
					for _, one in near do
						local far = cf.Position - one.at
						if far.Magnitude > reach + one.size.Magnitude / 2 then
							continue
						end
						local to = one.back * cf
						for _, a in STEPS do
							for _, b in STEPS do
								for _, c in STEPS do
									if inside(kind, a, b, c) then
										local point = to * Vector3.new(a * size.X, b * size.Y, c * size.Z)
										if inside(one.kind, point.X / one.size.X, point.Y / one.size.Y, point.Z / one.size.Z) then
											hit[one.name] = true
										end
									end
								end
							end
						end
					end
				end
			end
			local label = string.format("%d번 %d줄 끊김", stage, cut)
			local names = {}
			for name in hit do
				table.insert(names, name)
			end
			t.eq(names, {}, label .. ": 박힌 것")
			t.ok(low >= 3.9, label .. ": 땅에서 뜬다")
			local high = 1 - m.L.startScreen(math.min(stage, 10), top, spot.at.Z)
			t.ok(high > 0.05, string.format("%s: 화면 위 %.2f", label, high))
			t.ok(
				right - m.L.stageX(math.min(stage, 10)) < -m.Config.Stages[math.min(stage, 10)].gateW / 2,
				label .. ": 문 앞을 안 가린다"
			)
		end
	end
end, 6)
