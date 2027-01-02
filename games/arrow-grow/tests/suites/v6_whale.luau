-- 6판 일 1: 첫 한 방부터 고래, 올려다보는 보스.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Tweens = require("../harness/Tweens")
local Vector3 = Sim.R.Vector3
local test = Check.test
local entryOf, start, faceStage = Bot.entryOf, Bot.start, Bot.faceStage

Check.group("6판: 고래와 보스")

local CYCLE = { 7, 10, 6, 8, 9 }

-- 서버가 다음 명중에서 큰 한 방을 시작하게 한다.
local function due(entry)
	entry.session.charge = 0
	entry.session.stormEnd = 1
end

local function sync(sim, entry)
	sim.sched:spawn(function()
		Bot.serverModule(sim, "PlayerService").changed(entry)
	end)
	sim:run(0.3)
end

-- 한 번 쏘아 큰 한 방이 떨어지기 시작한 때까지 간다.
local function fall(sim, client, entry, stage)
	due(entry)
	faceStage(client, stage)
	client:mouseDown()
	sim:runUntil(function()
		return entry.session.finale ~= nil
	end, 3)
	client:mouseUp()
end

-- 떨어진 몸통의 번호와 맛보기의 글을 적는다.
local function listen(client)
	local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
	local bodies, texts = {}, {}
	local finale, number = ArrowFx.finale, ArrowFx.number
	ArrowFx.finale = function(from, to, tier, ...)
		table.insert(bodies, tier)
		return finale(from, to, tier, ...)
	end
	ArrowFx.number = function(at, text, ...)
		if text:find("·", 1, true) then
			table.insert(texts, text)
		end
		return number(at, text, ...)
	end
	return bodies, texts
end

local function own(entry, tier, equipped)
	for n = 1, math.min(tier, 10) do
		entry.profile.owned[n], entry.profile.gates[n] = true, true
		entry.session.gateHp[n] = 0
	end
	entry.profile.tier = if tier > 10 then tier else 0
	entry.profile.best = math.max(entry.profile.best, tier)
	entry.profile.equipped = equipped or tier
end

test(
	"맛보기의 차례: 다섯 가지를 한 바퀴, 그 뒤로는 셋에 하나. 통나무부터는 늘 내 것이고, 환생한 사람은 가장 높던 것이 떨어진다",
	function(t)
		local sim, client = start(t)
		local Foretaste = client:require("ReplicatedStorage.Shared.Foretaste")
		local Profile = client:require("ReplicatedStorage.Shared.Profile")
		local function looks(profile, count)
			local out, tastes = {}, 0
			for turn = 1, count do
				local look = Foretaste.next(profile, turn)
				table.insert(out, look)
				tastes += if Foretaste.isTaste(profile, look) then 1 else 0
			end
			return out, tastes
		end
		local entry = entryOf(sim, client)
		own(entry, 2)
		local out, tastes = looks(entry.profile, 11)
		t.eq(out, { 7, 10, 6, 8, 9, 2, 2, 7, 2, 2, 10 }, "강철을 든 새 사람")
		t.eq(tastes, 7, "맛보기의 수")
		out = looks(entry.profile, 23)
		t.eq({ out[14], out[17], out[20], out[23] }, { 6, 8, 9, 7 }, "두 바퀴째")

		local before = Profile.pack(entry.profile)
		looks(entry.profile, 30)
		t.eq(Profile.pack(entry.profile), before, "자료를 건드리지 않는다")

		own(entry, 5)
		out, tastes = looks(entry.profile, 8)
		t.eq({ out, tastes }, { { 5, 5, 5, 5, 5, 5, 5, 5 }, 0 }, "통나무")
		own(entry, 7, 1)
		out, tastes = looks(entry.profile, 3)
		t.eq({ out, tastes }, { { 1, 1, 1 }, 0 }, "고래를 가진 사람이 1번을 도로 들었다")

		for best = 1, 4 do
			local fresh = entryOf(sim, client).profile
			fresh.rebirths, fresh.best, fresh.tier = 1, 13, 0
			for n = 1, 10 do
				fresh.owned[n] = n <= best
			end
			fresh.equipped = best
			out, tastes = looks(fresh, 9)
			t.eq({ out, tastes }, { table.create(9, 13), 0 }, "환생 뒤 " .. best .. "번")
		end
	end
)

test("맛보기를 켜도 꺼도 체력, 골드, 진행이 같다", function(t)
	local function play(off)
		local sim, client = start(t)
		local entry = entryOf(sim, client)
		if off then
			local Foretaste = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Foretaste")
			Foretaste.next = function(profile)
				return profile.equipped
			end
			Foretaste.isTaste = function()
				return false
			end
		end
		local bodies = listen(client)
		faceStage(client, 1)
		client:mouseDown()
		sim:run(8)
		client:mouseUp()
		sim:run(2)
		local profile, session = entry.profile, entry.session
		return bodies,
			{
				profile.gold,
				profile.kills[1],
				profile.equipped,
				profile.xp,
				session.bossHp[1],
				session.charge,
				profile.pity,
			}
	end
	local on, kept = play(false)
	local off, plain = play(true)
	t.ok(on[1] == 7, "고래가 떨어졌다 " .. #on)
	t.ok(off[1] and off[1] <= 2, "껐을 때는 든 화살")
	t.eq(#on, #off, "큰 한 방의 수")
	t.eq(kept, plain, "결과")
end, 10)

test("쌍둥이 둘째도 같은 것이 떨어지고, 맛보기의 이름은 첫째에만 뜬다", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	local bodies, texts = listen(client)
	local looks = {}
	client:require("ReplicatedStorage.Shared.Net").Hit.OnClientEvent:Connect(function(result)
		if result.incoming then
			table.insert(looks, { result.look, result.taste })
		end
	end)
	for turn = 1, 8 do
		fall(sim, client, entry, 1)
		entry.session.finale.echo = if turn == 1 then 0.5 else 0
		sim:run(2)
	end
	t.eq(#looks, 8, "큰 한 방 여덟 번")
	t.eq(bodies[1], 7, "첫째는 고래")
	t.eq(bodies[2], 7, "둘째도 고래")
	for turn = 2, 5 do
		t.eq(bodies[turn + 1], CYCLE[turn], turn .. "번째")
	end
	t.eq(texts, {
		"고래 · 나중에 내 거!",
		"달 · 나중에 내 거!",
		"기차 · 나중에 내 거!",
		"성 · 나중에 내 거!",
		"화산 · 나중에 내 거!",
		"고래 · 아직",
	}, "이름")
end, 8)

test("이미 내 것이거나 막 얻은 것에는 맛보기의 글이 없다", function(t)
	-- 15번을 들고 시작한 큰 한 방이 떨어지는 사이 16번을 얻는다
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	own(entry, 15)
	entry.session.deep = 15
	entry.session.bossHp[10] = 1e30
	sync(sim, entry)
	local bodies, texts = listen(client)
	fall(sim, client, entry, 10)
	own(entry, 16)
	sync(sim, entry)
	sim:run(2)
	t.eq({ bodies, texts }, { { 15 }, {} }, "15번의 큰 한 방")

	-- 고래를 갖고 1번을 들었다
	sim, client = start(t)
	entry = entryOf(sim, client)
	own(entry, 7, 1)
	entry.session.bossHp[1] = 1e15
	sync(sim, entry)
	bodies, texts = listen(client)
	fall(sim, client, entry, 1)
	sim:run(2)
	t.eq({ bodies, texts }, { { 1 }, {} }, "1번을 도로 들었다")

	-- 쌍둥이 첫째가 통나무를 준다: 둘째는 같은 그림이고, 글은 첫째가 떨어질 때의 하나뿐이다
	sim, client = start(t)
	entry = entryOf(sim, client)
	own(entry, 4)
	entry.session.bossHp[4] = 1e15
	sync(sim, entry)
	bodies, texts = listen(client)
	fall(sim, client, entry, 4)
	entry.session.finale.echo = 0.5
	local rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules")
	rules.nextIsSure(entry.profile)
	entry.session.bossHp[4] = 1
	sim:run(3)
	t.ok(Bot.serverModule(sim, "PlayerService") and entry.profile.owned[5], "통나무를 얻었다")
	t.eq(bodies, { 7, 7 }, "둘 다 고래")
	t.eq(texts, { "고래 · 나중에 내 거!" }, "글은 한 번")
end, 8)

----------------------------------------------------------------------------------------------------
-- 보스의 놀람

-- 성 하나 앞에 서서 안 쓰러지는 보스를 본다.
local function visit(t, stage, options)
	options = options or {}
	local sim, client = start(t, { client = { touch = options.touch } })
	local entry = entryOf(sim, client)
	own(entry, stage)
	entry.session.bossHp[stage] = 1e15
	sync(sim, entry)
	local m = { sim = sim, client = client, entry = entry, stage = stage }
	m.L = Bot.layoutOf(client)
	m.StageView = client:require("ReplicatedStorage.Client.StageView")
	m.tall = client:require("ReplicatedStorage.Shared.Config").Stages[stage].bossH
	client:moveTo(m.L.startPoint(stage))
	client.world.dm:GetService("Workspace").CurrentCamera.CFrame = m.L.startView(client:position())
	sim:run(2)
	m.folder = Bot.targetsFolder(client)
	m.stand = client:position() -- 쏠 때는 faceStage 가 다른 데로 옮긴다
	return m
end

local function boss(m, name)
	return m.folder:FindFirstChild(name or "Boss" .. m.stage)
end

-- 얼굴: 조각마다 크기와, 발 가운데에서 본 높이
local function faceOf(m, model)
	local out = {}
	for _, item in model:GetChildren() do
		if item:IsA("BasePart") then
			out[item.Name] = { size = item.Size, y = item.CFrame.Position.Y }
		end
	end
	return out
end

local function hit(m, extra)
	local result = {
		kind = 2,
		stage = m.stage,
		hp = 1e15,
		maxHp = 1e15,
		flag = false,
		finale = false,
		golden = false,
		cells = 0,
		crit = false,
	}
	for key, value in extra or {} do
		result[key] = value
	end
	m.StageView.onHit(result, Vector3.new(m.L.targetCenter(m.stage, true)))
end

local function stars(m)
	local count = 0
	for _, item in m.folder:GetChildren() do
		count += if item.Name == "DizzyStar" and item.CFrame.Position.Y > -10 then 1 else 0
	end
	return count
end

local function sizes(face)
	local out = {}
	for name, item in face do
		out[name] = { item.size.X, item.size.Y, item.size.Z }
	end
	return out
end

-- 성 앞의 시작 자리에서 본 자리: 가운데가 0, 위끝이 1
local function seen(m, point)
	local at = m.L.startView(m.stand):PointToObjectSpace(point)
	local unit = -at.Z * math.tan(math.rad(35))
	return at.X / unit, at.Y / unit
end

test(
	"진짜로 쏜 큰 한 방: 닿기 0.3초 앞에 눈썹이 올라가고 눈이 커졌다가, 닿은 뒤 0.1초면 처음 얼굴이다",
	function(t)
		for _, touch in { false, true } do
			local m = visit(t, 1, { touch = touch })
			local calm = faceOf(m, boss(m))
			m.entry.session.bossHp[1] = 1e15
			local ArrowFx = m.client:require("ReplicatedStorage.Client.ArrowFx")
			local began, lasts = nil, 0
			local finale = ArrowFx.finale
			ArrowFx.finale = function(...)
				began = m.sim.engine.sched.now
				lasts = finale(...)
				return lasts
			end
			fall(m.sim, m.client, m.entry, 1)
			m.sim:runUntil(function()
				return began ~= nil
			end, 2)
			local function at(time)
				m.sim:run(began + time - m.sim.engine.sched.now)
			end
			at(lasts - 0.3)
			local scared = faceOf(m, boss(m))
			t.ok(scared.BrowL.y - calm.BrowL.y > m.tall * 0.03, "눈썹이 올랐다 " .. scared.BrowL.y - calm.BrowL.y)
			t.ok(scared.BallL.size.Y > calm.BallL.size.Y * 1.3, "흰자가 커졌다")
			t.ok(scared.JawMouth.size.Y > calm.JawMouth.size.Y * 2, "입이 벌어졌다")
			at(lasts + 0.1 + 2 / 60)
			t.eq(sizes(faceOf(m, boss(m))), sizes(calm), "처음 크기로 돌아왔다")
			t.eq(stars(m), 3, "살아남아 별이 돈다")
			at(lasts + 1.5)
			t.eq(stars(m), 0, "별이 사라졌다")
			t.eq(#m.sim:errors(), 0, "오류")
		end
	end,
	6
)

test("첫 고래: 성문이 부서지고 1초 뒤의 첫 명중에서 떨어져도 막 나온 첫 보스가 놀란다", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	local bodies = listen(client)
	faceStage(client, 1)
	client:mouseDown()
	entry.session.gateHp[1] = 1
	sim:runUntil(function()
		return entry.profile.gates[1]
	end, 5)
	entry.session.bossHp[1] = 1e15
	sim:run(1) -- 서버의 first = now + 1
	due(entry)
	sim:runUntil(function()
		return bodies[1] ~= nil
	end, 2)
	client:mouseUp()
	sim:run(0.35)
	local m = { stage = 1, folder = Bot.targetsFolder(client) }
	local face = faceOf(m, boss(m))
	t.eq(bodies, { 7 }, "고래")
	t.ok(face.JawMouth.size.Y > 12 * 0.09 * 2, "벌어진 입 " .. face.JawMouth.size.Y)
	t.eq(#sim:errors(), 0, "오류")
end, 2)

test("1~10번 보스가 모두 놀라고, 끝나면 크기와 조각 수가 처음과 같다", function(t)
	local m = visit(t, 10)
	for stage = 1, 10 do
		m.stage, m.tall = stage, m.client:require("ReplicatedStorage.Shared.Config").Stages[stage].bossH
		m.client:moveTo(m.L.startPoint(stage))
		m.client.world.dm:GetService("Workspace").CurrentCamera.CFrame = m.L.startView(m.client:position())
		m.sim:run(0.5)
		local model = boss(m)
		local calm, count = faceOf(m, model), #model:GetChildren()
		m.StageView.dread(stage, 0.7)
		m.sim:run(0.4)
		local scared = faceOf(m, model)
		t.ok(scared.EyeL.size ~= calm.EyeL.size, stage .. "번: 눈 크기가 바뀐다")
		t.ok(scared.BrowL.y > calm.BrowL.y, stage .. "번: 눈썹이 오른다")
		m.sim:run(0.3)
		hit(m, { finale = true })
		m.sim:run(0.15)
		t.eq({ sizes(faceOf(m, model)), #model:GetChildren() }, { sizes(calm), count }, stage .. "번: 처음대로")
	end
	t.eq(Bot.countChildren(m.folder, "DizzyStar"), 3, "별은 셋을 돌려 쓴다")
end, 4)

test("떨어지는 사이에 보스가 쓰러지면 새 보스는 안 놀라고, 쓰러지는 몸은 놀란 채다", function(t)
	local m = visit(t, 1)
	m.sim:run(3) -- 오래 버틴 보스는 굳었다가 쓰러진다
	local calm = faceOf(m, boss(m))
	m.StageView.dread(1, 0.7)
	m.sim:run(0.3)
	hit(m, { flag = true, hp = 0 })
	m.sim:run(0.2)
	local fallen = boss(m, "Fallen")
	t.ok(fallen ~= nil, "쓰러지는 몸")
	t.ok(faceOf(m, fallen).BallL.size.Y > calm.BallL.size.Y * 1.3, "눈이 커진 채 쓰러진다")
	t.eq(sizes(faceOf(m, boss(m))), sizes(calm), "새 보스의 얼굴")
	hit(m, { finale = true })
	m.sim:run(0.1)
	t.eq(stars(m), 0, "놀라지 않은 보스에게는 별이 없다")
	m.sim:run(1)
	t.eq(boss(m, "Fallen"), nil, "다 쓰러졌다")

	-- 잇달아 쓰러져 같은 모형을 다시 세울 때도 처음 얼굴이다
	m.sim:run(0.2)
	local count = #boss(m):GetChildren()
	m.StageView.dread(1, 0.7)
	m.sim:run(0.2)
	hit(m, { flag = true, hp = 0 })
	m.sim:run(0.2)
	t.eq({ sizes(faceOf(m, boss(m))), #boss(m):GetChildren() }, { sizes(calm), count }, "다시 선 보스")
	t.eq(#m.sim:errors(), 0, "오류")
end, 3)

test(
	"놀라지 않는 때: 성문이 서 있다, 막 나왔다, 성이 무너졌다. 쌍둥이의 둘째는 놀람을 이어 간다",
	function(t)
		local m = visit(t, 2)
		local calm = sizes(faceOf(m, boss(m)))
		m.StageView.dread(5, 0.7) -- 성문이 선 성
		m.StageView.dread(12, 0.7) -- 서 있지 않은 번호
		hit(m, { flag = true, hp = 0 })
		m.sim:run(0.3)
		m.StageView.dread(2, 0.7) -- 막 나온 보스
		m.sim:run(0.3)
		t.eq(sizes(faceOf(m, boss(m))), calm, "막 나온 보스")

		m.sim:run(2)
		m.StageView.dread(2, 0.7)
		m.sim:run(0.7)
		m.StageView.dread(2, 0.72) -- 첫째가 닿는 때에 둘째가 떨어지기 시작한다
		hit(m, { finale = true })
		m.sim:run(0.3)
		t.ok(faceOf(m, boss(m)).EyeL.size.Y > calm.EyeL[2], "둘째를 기다리며 놀란 채다")
		t.eq(stars(m), 0, "별은 둘째가 닿은 뒤에")
		m.sim:run(0.42)
		hit(m, { finale = true })
		m.sim:run(0.15)
		t.eq(sizes(faceOf(m, boss(m))), calm, "끝나면 처음대로")
		t.eq(stars(m), 3, "별")

		m.StageView.collapse(2)
		m.sim:run(0.1)
		t.eq(stars(m), 0, "무너지면 별도 없다")
		m.StageView.dread(2, 0.7)
		m.sim:run(3.5)
		t.eq(sizes(faceOf(m, boss(m))), calm, "무너진 뒤에 선 보스")
		t.eq(#m.sim:errors(), 0, "오류")
	end,
	3
)

test("움직임을 줄이면 얼굴만 바뀌고, 몸은 떨지 않고 별도 없다", function(t)
	local m = visit(t, 1)
	-- 좌우로 떠는 방향이 몇 번 바뀌나
	local function shakes()
		local turns, last, way = 0, boss(m).Log.CFrame.XVector.X, 0
		for _ = 1, 15 do
			m.sim:run(1 / 60)
			local x = boss(m).Log.CFrame.XVector.X
			local now = if math.abs(x - last) < 1e-3 then 0 else math.sign(x - last)
			if now ~= 0 then
				turns += if way ~= 0 and now ~= way then 1 else 0
				way = now
			end
			last = x
		end
		return turns
	end
	m.StageView.dread(1, 0.7)
	m.sim:run(0.2)
	t.ok(shakes() >= 4, "보통은 떤다")
	m.sim:run(2)
	m.client.world.reducedMotion = true
	m.sim:run(0.2)
	local calm = faceOf(m, boss(m))
	m.StageView.dread(1, 0.7)
	m.sim:run(0.2)
	t.eq(shakes(), 0, "떨지 않는다")
	t.ok(faceOf(m, boss(m)).BallL.size.Y > calm.BallL.size.Y * 1.3, "눈은 커진다")
	m.sim:run(0.2)
	hit(m, { finale = true })
	m.sim:run(0.1)
	t.eq(stars(m), 0, "별은 없다")
end, 3)

test("지친 보스도 놀란다: 찌푸린 눈썹과 흐려진 눈 대신 놀란 얼굴이다", function(t)
	local function brow(share)
		local m = visit(t, 1)
		hit(m, { hp = 1e15 * share })
		m.sim:run(1)
		local tired = boss(m).BrowR.CFrame.XVector.Y
		m.StageView.dread(1, 0.7)
		m.sim:run(0.25)
		local face = boss(m)
		return tired, face.Log.CFrame:ToObjectSpace(face.BrowR.CFrame)
	end
	local healthy, scared = brow(1)
	local weary, both = brow(0.01)
	t.ok(weary > healthy + 0.1, "지치면 찌푸린다")
	t.near(both.Position.Y, scared.Position.Y, 0.02, "놀란 눈썹의 높이")
	t.near(both.XVector.Y, scared.XVector.Y, 0.02, "놀란 눈썹의 기울기")
end, 3)

----------------------------------------------------------------------------------------------------
-- 떨어지는 고래와 그 이름

-- 큰 한 방 하나가 떨어지는 동안 프레임마다 see(떨어지기 시작한 뒤의 초)를 부른다. 닿기까지의 초를 돌려준다.
local function watchFall(m, see)
	local ArrowFx = m.client:require("ReplicatedStorage.Client.ArrowFx")
	local began, lasts = nil, 0
	local finale = ArrowFx.finale
	ArrowFx.finale = function(...)
		began = m.sim.sched.now
		lasts = finale(...)
		return lasts
	end
	fall(m.sim, m.client, m.entry, m.stage)
	m.sim:runUntil(function()
		return began ~= nil
	end, 2)
	while m.sim.sched.now - began < lasts + 0.5 do
		see(m.sim.sched.now - began, lasts)
		m.sim:run(1 / 60)
	end
	return lasts
end

test("떨어지는 고래: 0.3초 안에 얼굴이 화면에 들고, 끝은 내리꽂는다", function(t)
	for _, touch in { false, true } do
		local m = visit(t, 1, { touch = touch })
		local Bodies = m.client:require("ReplicatedStorage.Client.Bodies")
		local folder = m.client:require("ReplicatedStorage.Client.ArrowFx").folder()
		local whole = Bodies.shape(7).pieces[1]
		local track, shown = {}, nil
		watchFall(m, function(age, lasts)
			for _, item in folder:GetDescendants() do
				if item.Name == "Body" and item.Color == whole.color and item.CFrame.Position.Y > -10 then
					-- 첫 조각(몸)만 본다: 가장 긴 것
					if item.Size.Z > 12 * 0.8 * 0.7 * 2 and age < lasts then
						table.insert(track, { age = age, at = item.CFrame.Position })
						-- 눈이 있는 데서 코끝까지
						local nose = item.CFrame * Vector3.new(0, 0, -item.Size.Z * 0.27)
						local x, y = seen(m, nose)
						if not shown and math.abs(x) < 1.7 and y < 0.97 then
							shown = age
						end
					end
				end
			end
		end)
		t.ok(shown and shown <= 0.3, "얼굴이 보인 때 " .. tostring(shown))
		local function speed(index)
			local a, b = track[index - 1], track[index]
			return (b.at - a.at).Magnitude / (b.age - a.age)
		end
		local last = speed(#track)
		t.ok(last > 45, "닿는 빠르기(스터드/초) " .. last)
		t.ok(last > speed(#track // 2) * 4, "처음에는 천천히 " .. speed(#track // 2))
		t.eq(#m.sim:errors(), 0, "오류")
	end
end, 4)

test(
	"어느 성에서나 큰 한 방의 앞머리가 0.3초에 시작 화면 안에 있고, 전보다 느리게 부딪히지 않는다",
	function(t)
		local m = visit(t, 10)
		local ArrowFx = m.client:require("ReplicatedStorage.Client.ArrowFx")
		local Bodies = m.client:require("ReplicatedStorage.Client.Bodies")
		local folder = ArrowFx.folder()
		-- 떨어지는 몸통의 조각 가운데 겨눈 곳에 가장 가까운 것
		local function front(target)
			local best, near = nil, math.huge
			for _, item in folder:GetDescendants() do
				local away = (item:IsA("BasePart") and item.Name == "Body" and item.CFrame.Position.Y > -10)
					and (item.CFrame.Position - target).Magnitude
				if away and away < near then
					best, near = item, away
				end
			end
			return best
		end
		for stage = 1, 10 do
			m.client:moveTo(m.L.startPoint(stage))
			m.sim:run(0.2)
			m.stand = m.client:position()
			local target = Vector3.new(m.L.targetCenter(stage, true))
			local tall = m.client:require("ReplicatedStorage.Shared.Config").Stages[stage].bossH
			local tier = math.max(7, stage)
			ArrowFx.finale(m.stand, target, tier, "default", stage, 0.7)
			m.sim:run(0.3)
			local item = front(target)
			local size = Bodies.finaleDiameter(tier, tall)
			local x, y = seen(m, item.CFrame.Position - Vector3.new(0, size * 0.3, 0)) -- 화산과 달은 아래쪽이 먼저 보인다
			t.ok(math.abs(x) < 1.6 and math.abs(y) < 0.95, string.format("%d번 성: %.2f, %.2f", stage, x, y))
			m.sim:run(0.35)
			local before = item.CFrame.Position
			m.sim:run(1 / 60)
			local speed = (item.CFrame.Position - before).Magnitude * 60
			-- 5판까지는 이만큼 떨어진 하늘에서 0.5초에 고르게 왔다
			local far = Vector3.new(tall * 2.1, tall * 1.5 + 12, tall * 0.55).Magnitude - size * Bodies.shape(tier).length * 0.35
			t.ok(speed > far / 0.5, string.format("%d번 성: 닿는 빠르기 %.0f, 전에는 %.0f", stage, speed, far / 0.5))
			m.sim:run(0.5)
		end
		t.eq(#m.sim:errors(), 0, "오류")
	end,
	4
)

test("맛보기의 이름은 닿을 때까지 또렷하다가 지워지고, 피해 숫자는 전처럼 바로 옅어진다", function(t)
	local m = visit(t, 1)
	local now = Tweens.watch(m.sim)
	local folder = m.client:require("ReplicatedStorage.Client.ArrowFx").folder()
	local function clear(word)
		for _, item in folder:GetDescendants() do
			if item.ClassName == "TextLabel" and item.Text:find(word, 1, true) then
				return now(item, "TextTransparency"), now(item, "TextStrokeTransparency")
			end
		end
		return nil
	end
	local worst, gone = 0, nil
	local lasts = watchFall(m, function(age, lasts)
		local fade, edge = clear("나중에")
		if fade and age > 0.05 and age <= lasts - 1 / 30 then
			worst = math.max(worst, fade, edge - 0.3)
		elseif fade and fade > 0.99 and not gone then
			gone = age
		end
	end)
	t.ok(worst < 0.01, "떨어지는 동안의 투명도 " .. worst)
	t.ok(gone and gone < lasts + 0.4, "닿은 뒤에는 곧 지워진다 " .. tostring(gone))

	local ArrowFx = m.client:require("ReplicatedStorage.Client.ArrowFx")
	ArrowFx.number(Vector3.new(0, 5, 0), "777", Sim.R.Color3.new(1, 1, 1), false)
	m.sim:run(0.3)
	t.near(clear("777"), 0.64, 0.05, "피해 숫자")
end, 3)

test("1번 보스의 벌어진 입은 시작 화면에서 내 머리의 양옆과 위로 드러난다", function(t)
	local m = visit(t, 1)
	m.StageView.dread(1, 0.7)
	m.sim:run(0.3)
	local mouth = boss(m).JawMouth
	local left, high = seen(m, mouth.CFrame * Vector3.new(-mouth.Size.X / 2, 0, 0))
	local right = seen(m, mouth.CFrame * Vector3.new(mouth.Size.X / 2, 0, 0))
	local _, top = seen(m, mouth.CFrame * Vector3.new(0, mouth.Size.Y / 2, 0))
	local head = m.stand + Vector3.new(0, 1.6, 0) -- 머리의 폭과 높이는 1.2스터드로 본다
	local side = seen(m, head + Vector3.new(0.6, 0, 0))
	local _, crown = seen(m, head + Vector3.new(0, 0.6, 0))
	t.ok(right > side * 1.5 and left < -side * 1.5, string.format("입 %.3f~%.3f, 머리 ±%.3f", left, right, side))
	t.ok(top > crown + 0.03, string.format("입의 위끝 %.3f, 머리의 위끝 %.3f", top, crown))
	t.ok(high > -0.05, "입이 바닥 쪽으로 처지지 않는다 " .. high)
end, 2)

test("수정 거인의 놀란 얼굴: 흰 두 눈과 검은 입이 떨어져 있다", function(t)
	local m = visit(t, 4)
	m.StageView.dread(4, 0.7)
	m.sim:run(0.4)
	local model = boss(m)
	local eye, crack, gape = model.EyeL, model.JawCrack, model.JawGape
	local low = eye.CFrame.Position.Y - eye.Size.Y * 0.6
	t.ok(low > gape.CFrame.Position.Y + gape.Size.Y / 2, "눈의 아래끝이 입의 위끝보다 높다")
	local away = crack.CFrame.Position - gape.CFrame.Position
	t.ok(away.Magnitude < m.tall * 0.03, "흰 금은 입 속에 숨는다 " .. away.Magnitude / m.tall)
	t.ok(crack.Size.X < gape.Size.X * 0.6, "금이 입보다 좁다")
	t.ok(model.EyeR.CFrame.Position.X - eye.CFrame.Position.X > eye.Size.X * 1.2, "두 눈 사이")
end, 2)
