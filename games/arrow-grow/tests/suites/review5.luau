-- 독립 검토(3-4)의 화면 몫: 폐허가 다시 서는가, 무너진 자리로 화살이 지나가는가, 움직임 줄이기, 해, 빛의 수,
-- 먼 보스의 그림자, 큰 글씨, 활 몸짓의 쌓임, 늦게 온 아바타, 휴대전화에서 거인이 무너질 때 옮기는 파트.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local R = Sim.R
local Vector3, CFrame = R.Vector3, R.CFrame
local test = Check.test

Check.group("3-4 검토: 화면")

local function setup(t, stage, options)
	options = options or {}
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	sim.engine:requirePath(server, "ServerScriptService.Server.BowTool").start()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0), touch = options.touch })
	local s = { sim = sim, client = client }
	for _, name in
		{
			"ArrowFx",
			"ArrowRay",
			"StageView",
			"ClientState",
			"Rubble",
			"Aura",
			"FieldView",
			"GiantView",
			"Banner",
			"BowPose",
			"Gear",
		}
	do
		s[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Theme" } do
		s[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	s.workspace = client.world.dm:GetService("Workspace")
	s.light = client.world.dm:GetService("Lighting")
	function s.at(x, z, away)
		client:moveTo(x, z)
		s.workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(x, 9, z + 16), Vector3.new(x, 12, z - (away or 60)))
	end
	s.at(s.Layout.stageX(stage), 8)
	local gates, gateHp, bossHp, golden = {}, {}, {}, {}
	for i, def in s.Config.Stages do
		gates[i], gateHp[i], bossHp[i], golden[i] = options.gates == true, def.gateHp, def.bossHp, 0
	end
	s.ClientState.set({
		profile = { equipped = stage, gates = gates, skin = "default", rebirths = 0, best = stage, shop = {}, codex = { rare = {} } },
		session = { gateHp = gateHp, bossHp = bossHp, goldenEnd = golden, charge = 0, stormEnd = 0, deep = 10 },
	})
	s.ClientState.setCalm(options.calm == true)
	s.StageView.start()
	s.ArrowFx.start()
	s.Aura.start()
	client.world.running = true
	sim:run(0.3)
	return s
end

local function now(s)
	return 1798500000 + s.sim.engine.sched.now
end

test(
	"옆 성에 다녀오면 폐허가 솟아올라 다시 서 있다. 무너진 동안에는 화살이 지나가고, 서면 다시 맞는다",
	function(t)
		local s = setup(t, 8)
		local L = s.Layout
		local x = L.stageX(8)
		local character = s.sim.engine:wrap(s.client.character)
		-- 성문 옆 벽을 겨눈다
		local from = Vector3.new(x + s.Config.Stages[8].castleW * 0.3, 5, 20)
		local function wall()
			local hit = s.ArrowRay.cast(character, from, Vector3.new(0, 0, -160))
			return hit ~= nil and math.abs(hit.Z - L.WALL_Z) < 12
		end
		t.ok(wall(), "서 있는 성은 맞는다")
		local cells = s.Rubble.count(8)
		s.StageView.collapse(8)
		s.sim:run(6)
		t.ok(s.Rubble.isRuined(8), "그 앞에 있는 동안은 폐허다")
		t.ok(not wall(), "무너진 자리에는 꽂히지 않는다")

		s.at(L.stageX(7), 8)
		s.sim:run(1.5)
		s.at(x, 8)
		s.sim:run(2)
		t.ok(s.Rubble.isRuined(8), "잠깐 비켜선 것으로는 서지 않는다")

		-- 떠난 지 3초가 지나 막 서기 시작할 때 돌아온다: 눈앞에서 솟는다
		s.at(L.stageX(7), 8)
		s.sim:run(3.1)
		s.at(x, 8)
		local folder = s.workspace:FindFirstChild("ArrowRubble", true)
		local before, leap, moved = {}, 0, 0
		for _ = 1, 100 do
			for _, item in folder:GetChildren() do
				if item:IsA("BasePart") then
					before[item] = if item.Transparency < 1 then item.CFrame.Position else nil
				end
			end
			s.sim:run(1 / 60)
			if s.Rubble.isRuined(8) then
				for item, was in before do
					local step = (item.CFrame.Position - was).Magnitude
					if
						item.Parent
						and item.CFrame.Position.Y > -50
						and was.Y > -50
						and math.abs(was.X - x) < 60
						and math.abs(item.CFrame.Position.X - x) < 60
					then
						leap = math.max(leap, step)
						moved += if step > 0.01 then 1 else 0
					end
				end
			end
		end
		t.ok(moved > 200, "조각들이 움직인다 " .. moved)
		t.ok(leap < 8, string.format("한 프레임에 가장 크게 옮긴 거리 %.1f", leap))
		s.sim:run(3)
		t.ok(not s.Rubble.isRuined(8), "다시 섰다")
		t.eq(s.Rubble.count(8), cells, "칸이 모두 있다")
		t.ok(wall(), "다시 맞는다")
		t.eq(s.sim:errors(), {}, "오류")
	end
)

test("움직임 줄이기: 벽의 칸은 튀지 않고, 거인은 비틀지 않고, 마차는 들썩이지 않는다", function(t)
	-- 맞은 성문 칸이 금 간 자리에서 얼마나 뒤로 튀는가
	local function gate(calm)
		local s = setup(t, 1, { calm = calm })
		local def = s.Config.Stages[1]
		local door = s.workspace:FindFirstChild("Door1", true)
		local first = {}
		for _, item in door:GetDescendants() do
			if item:IsA("BasePart") and item.Name ~= "Crack" and item.CFrame.Position.Y > -50 then
				first[item] = item.CFrame.Position.Z
			end
		end
		s.StageView.onHit({
			kind = s.client:require("ReplicatedStorage.Shared.Rules").KIND_GATE,
			stage = 1,
			cells = 0,
			crushed = 0,
			hp = def.gateHp,
			maxHp = def.gateHp,
			flag = false,
			finale = false,
			golden = false,
			damage = 1,
			crit = false,
		}, s.StageView.aimPoint(1, 0))
		local back, out = 0, 0
		for _ = 1, 30 do
			s.sim:run(1 / 60)
			for item, z in first do
				back = math.max(back, z - item.CFrame.Position.Z)
				out = math.max(out, item.CFrame.Position.Z - z)
			end
		end
		return back, out
	end
	local calmBack, calmOut = gate(true)
	t.ok(calmBack < 0.01 and calmOut > 0.2, string.format("줄였을 때 성문 칸 뒤로 %.2f, 금 간 자리 %.2f", calmBack, calmOut))
	t.ok(gate(false) > 0.3, "보통 때는 뒤로 튄다")

	local function wagon(calm)
		local s = setup(t, 1, { gates = true, calm = calm })
		local x, z = s.Layout.fieldStart("wagon")
		s.at(x, z)
		s.client.player:SetAttribute("Place", "wagon")
		local target = {
			id = 1,
			stage = 4,
			train = false,
			loaded = true,
			jam = true,
			hp = 8,
			maxHp = 8,
			cells = 8,
			gold = 1,
			mats = 0,
			crystals = 0,
			frag = 0,
			bornAt = now(s),
		}
		s.FieldView.start()
		s.FieldView.set("wagon", target)
		s.sim:run(3)
		local after = table.clone(target)
		after.hp = 7
		s.FieldView.onHit({
			kind = 0,
			stage = 4,
			hp = 7,
			maxHp = 8,
			flag = false,
			finale = false,
			field = { place = "wagon", id = 1, train = false, loaded = true, load = 50, target = after },
		}, s.FieldView.aimPoint("wagon", 1))
		-- 가만히 선 마차의 몸통이 앞뒤로 얼마나 흔들리는가
		local low, high = {}, {}
		for _ = 1, 12 do
			s.sim:run(1 / 60)
			for _, item in s.FieldView.folder():GetChildren() do
				if item.Position.Y > -50 and item.Transparency < 1 then
					low[item] = math.min(low[item] or math.huge, item.Position.Z)
					high[item] = math.max(high[item] or -math.huge, item.Position.Z)
				end
			end
		end
		local swings, count = {}, 0
		for item, at in low do
			table.insert(swings, high[item] - at)
			count += 1
		end
		table.sort(swings)
		return swings[math.ceil(count / 2)]
	end
	local still, lively = wagon(true), wagon(false)
	t.ok(still < 0.02, string.format("줄였을 때 마차 %.3f", still))
	t.ok(lively > 0.1, string.format("보통 때 마차 %.3f", lively))

	local function giant(calm)
		local s = setup(t, 1, { calm = calm })
		local x, z = s.Layout.giantStart(1)
		s.at(x, z, 100)
		s.GiantView.start()
		s.GiantView.set({ id = 1, startsAt = now(s) - 20, folks = 1, gone = 0, storm = false, result = "fight", resultAt = 0 })
		s.sim:run(4)
		local part
		for _, item in s.GiantView.folder():GetChildren() do
			if item.Name == "GiantCell" and item.Position.Y > -50 and (not part or item.Position.X > part.Position.X) then
				part = item
			end
		end
		local most, last = 0, part.Position
		for index = 1, 60 do
			if index % 4 == 0 then
				s.GiantView.hit(Vector3.new(x, 60, s.Layout.Giant.targetZ))
			end
			s.sim:run(1 / 60)
			if part.Position.Y > -50 then
				most = math.max(most, (part.Position - last).Magnitude)
				last = part.Position
			end
		end
		return most
	end
	local quiet, shaken = giant(true), giant(false)
	t.ok(quiet < 0.05, string.format("줄였을 때 거인 %.3f", quiet))
	t.ok(shaken > quiet, string.format("보통 때 거인 %.3f", shaken))
end)

test("채석장을 오갈 때 해는 하늘을 가로지르지 않고 바로 바뀐다", function(t)
	local s = setup(t, 2)
	s.sim:run(2)
	local day = s.light.ClockTime
	local x, z = s.Layout.fieldStart("rock")
	local tweens = s.client.world.dm:GetService("TweenService")
	t.ok(tweens ~= nil, "트윈")
	s.at(x, z)
	s.sim:run(0.7) -- 하늘은 0.5초마다 살핀다. 빛깔이 바뀌는 1.6초보다 먼저 해가 가 있어야 한다
	local want = s.Theme.FieldSky.rock.clock
	t.eq(s.light.ClockTime, want or day, "채석장의 해")
	s.at(s.Layout.stageX(2), 8)
	s.sim:run(0.7)
	t.eq(s.light.ClockTime, day, "성의 해")
end)

test("황금 기차의 밝은 빛: 보통은 세 번, 움직임을 줄이면 한 번", function(t)
	for _, calm in { false, true } do
		local s = setup(t, 1, { gates = true, calm = calm })
		local x, z = s.Layout.fieldStart("wagon")
		s.at(x, z)
		s.client.player:SetAttribute("Place", "wagon")
		local target = {
			id = 1,
			stage = 4,
			train = true,
			loaded = true,
			jam = false,
			hp = 20,
			maxHp = 20,
			cells = 20,
			gold = 1,
			mats = 0,
			crystals = 0,
			frag = 0,
			bornAt = now(s),
		}
		s.FieldView.start()
		s.FieldView.set("wagon", target)
		s.sim:run(3)
		local lights, real = 0, s.ArrowFx.burst
		s.ArrowFx.burst = function(at, color, amount)
			if amount >= 24 then
				lights += 1
			end
			return real(at, color, amount)
		end
		local after = table.clone(target)
		after.id, after.bornAt = 2, now(s) + 5
		s.FieldView.onHit({
			kind = 0,
			stage = 4,
			hp = 0,
			maxHp = 20,
			flag = true,
			finale = false,
			field = { place = "wagon", id = 1, train = true, loaded = true, load = 50, target = after },
		}, s.FieldView.aimPoint("wagon", 1))
		s.sim:run(1)
		s.ArrowFx.burst = real
		t.eq(lights, if calm then 1 else 3, if calm then "줄였을 때" else "보통 때")
	end
end)

test("다른 섬에 있으면 성의 보스는 그림자를 드리우지 않고, 돌아오면 다시 드리운다", function(t)
	local s = setup(t, 3, { gates = true })
	local function shaded()
		local count = 0
		for _, item in s.workspace:GetDescendants() do
			if item:IsA("BasePart") and item.Parent.Name:find("^Boss") and item.CastShadow and item.Transparency < 1 then
				count += 1
			end
		end
		return count
	end
	s.sim:run(0.3)
	local near = shaded()
	t.ok(near > 20 and near < 250, "성 앞: 가까운 보스만 " .. near)
	local x, z = s.Layout.fieldStart("rock")
	s.at(x, z)
	s.sim:run(0.3)
	t.eq(shaded(), 0, "채석장")
	s.at(s.Layout.stageX(3), 8)
	s.sim:run(0.3)
	t.eq(shaded(), near, "돌아왔다")
end)

test("큰 글씨를 치운 뒤 새로 띄우면 앞 글씨의 사라짐이 새 글씨를 지우지 않는다", function(t)
	local s = setup(t, 1)
	local function label()
		local item = R.Instance.new("TextLabel")
		return s.sim.engine:wrap(item)
	end
	local title, sub = label(), label()
	s.Banner.start(title, sub)
	s.Banner.show("하나", "", R.Color3.new(1, 1, 1), 3)
	s.sim:run(1.5)
	s.Banner.clear()
	t.eq(title.TextTransparency, 1, "치웠다")
	s.Banner.show("둘", "", R.Color3.new(1, 1, 1), 3)
	local worst = 0
	for _ = 1, 20 do
		s.sim:run(0.1)
		worst = math.max(worst, title.TextTransparency)
	end
	t.eq(title.Text, "둘", "새 글씨")
	t.ok(worst < 0.5, "2초 동안 보인다")
end)

test(
	"활 몸짓: 동작이 관절을 새로 적지 않는 프레임이 이어져도 회전이 쌓이지 않고, 끝나면 제자리다",
	function(t)
		local s = setup(t, 1)
		local joint = R.Instance.new("Motor6D")
		joint.Transform = CFrame.identity
		joint.Name = "RightShoulder"
		joint.Parent = s.client.character:FindFirstChild("RightHand")
		s.BowPose.start()
		s.sim:run(0.5)
		local rest = CFrame.Angles(0.2, 0, 0)
		joint.Transform = rest
		local most = 0
		for index = 1, 120 do
			if index % 10 == 1 then
				s.BowPose.shot(4)
			end
			s.sim:run(1 / 60)
			local _, angle = (rest:Inverse() * joint.Transform):ToAxisAngle()
			most = math.max(most, math.abs(angle))
		end
		t.ok(most > 0.02 and most < 1.2, string.format("가장 크게 %.2f", most))
		s.sim:run(3)
		local _, left = (rest:Inverse() * joint.Transform):ToAxisAngle()
		t.ok(math.abs(left) < 1e-3, "제자리로 온다")
	end
)

test("아바타의 몸이 늦게 커지면 차림도 그 크기로 다시 입는다", function(t)
	local s = setup(t, 8)
	local torso = R.Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(2, 1.9, 1)
	torso.Parent = s.client.character
	s.Aura.level = function()
		return 8
	end
	s.Gear.start()
	s.sim:run(1)
	local function wide()
		local most = 0
		for _, item in s.client.character:FindFirstChild("ArrowGear"):GetChildren() do
			most = math.max(most, item.Size.Magnitude)
		end
		return most, s.Gear.count(s.client.player)
	end
	local before, count = wide()
	torso.Size *= 1.5
	s.sim:run(1)
	local after, still = wide()
	t.ok(after > before * 1.2, string.format("%.1f 에서 %.1f", before, after))
	t.eq(still, count, "겹쳐 입지 않는다")
end)

test("휴대전화: 거인 여덟 명의 무너짐에서 한 프레임에 옮기는 파트는 200 아래", function(t)
	for _, touch in { true, false } do
		local s = setup(t, 1, { touch = touch })
		local x, z = s.Layout.giantStart(1)
		s.at(x, z, 100)
		s.GiantView.start()
		local giant = { id = 1, startsAt = now(s) - 60, folks = 8, gone = 210, storm = true, result = "fight", resultAt = 0 }
		s.GiantView.set(giant)
		s.sim:run(3)
		local stats = s.client.world.stats
		local peak, when, begun = 0, 0, now(s)
		local function watch(seconds)
			for index = 1, seconds * 60 do
				if index % 15 == 0 then
					s.GiantView.pulse(40)
				end
				local was = stats.bulkMoved
				s.sim:run(1 / 60) -- 꼭 한 프레임이다
				if stats.bulkMoved - was > peak then
					peak, when = stats.bulkMoved - was, now(s) - begun
				end
			end
		end
		watch(3)
		giant = table.clone(giant)
		giant.gone, giant.storm, giant.result, giant.resultAt = 240, false, "down", now(s)
		s.GiantView.set(giant)
		watch(20)
		print(string.format("        %s: 가장 많을 때 %d개 (%.1f초)", if touch then "휴대전화" else "컴퓨터", peak, when))
		t.ok(peak > 0 and peak < (if touch then 180 else 420), "옮긴 파트 " .. peak)
		t.eq(s.sim:errors(), {}, "오류")
	end
end)

-- 진짜 게임을 그대로 띄워, 첫 판과 가장 무거운 때(환생 80번, 탑이 무너지는 큰 한 방)를 잰다.
for _, case in { { rebirths = 0, arrow = 6 }, { rebirths = 80, arrow = 12 } } do
	test(
		string.format("휴대전화: 환생 %d번의 성 앞에서 한 프레임에 옮기는 파트는 200 아래", case.rebirths),
		function(t)
			local sim, client = Bot.start(t, { studio = true, client = { touch = true } })
			local entry = Bot.entryOf(sim, client)
			local function shared(name)
				return sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
			end
			local Rules, Layout = shared("Rules"), shared("Layout")
			local p = entry.profile
			for i = 1, math.min(case.arrow, 10) do
				p.owned[i], p.gates[i] = true, i < case.arrow
			end
			if case.arrow > 10 then
				p.tier = case.arrow
			end
			p.equipped, p.best, p.rebirths = case.arrow, case.arrow, case.rebirths
			p.speedLv, p.powerLv, p.stormLv = 24, 30, 10
			for key, value in Rules.newSession(p) do
				entry.session[key] = value
			end
			sim.sched:spawn(function()
				Bot.serverModule(sim, "PlayerService").changed(entry)
			end)
			sim:run(16) -- 환생 연출이 끝난다
			client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Go", Layout.slot(case.arrow))
			sim:run(2)
			Bot.faceStage(client, case.arrow)
			if not client:require("ReplicatedStorage.Client.FireControl").auto() then
				client:keyPress(R.Enum.KeyCode.T)
			end
			local stats, list = client.world.stats, {}
			local function watch(seconds)
				for _ = 1, seconds * 60 do
					local was = stats.bulkMoved
					sim:run(1 / 60)
					table.insert(list, stats.bulkMoved - was)
				end
			end
			local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
			local finales, real = 0, ArrowFx.finale
			ArrowFx.finale = function(...)
				finales += 1
				return real(...)
			end
			watch(6)
			entry.session.charge = 1
			watch(16)
			t.ok(finales > 0, "큰 한 방이 떨어졌다")
			client:require("ReplicatedStorage.Client.StageView").collapse(case.arrow)
			watch(4)
			table.sort(list)
			local most, usual = list[#list], list[math.ceil(#list * 0.95)]
			print(string.format("        가장 많을 때 %d개, 95%% %d개", most, usual))
			t.ok(list[#list // 2] > 60, "정말 싸우고 있다 " .. list[#list // 2])
			t.ok(most < 200, "가장 많을 때 " .. most)
			t.eq(sim:errors(), {}, "오류")
		end
	)
end
