-- 성마다 크게 부서지는 장치(Config.Toy). 어느 자리를 볼지는 harness/Toys 가 정한다.
-- 노려도 손해가 없고 더 얻지도 않는가, 언제 터지는가, 벽이 얼마나 떨어지는가, 다른 무너짐과 겹칠 때, 휴대전화의 두드리기.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local View = require("../harness/View")
local Toys = require("../harness/Toys")

local R = Sim.R
local Vector3, CFrame = R.Vector3, R.CFrame
local test = Check.test

Check.group("성마다 다른 재미")

-- 규칙만 본다.
local function rules(t, patch)
	local sim = t.sim({ patch = patch })
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function never()
	return 0.99
end

-- 성문이나 보스가 안 쓰러지게 체력을 크게 둔 사람.
local function tough(m, slot)
	local p = m.Profile.new()
	p.rebirths = 1
	for n = 1, slot do
		p.owned[n] = true
	end
	p.equipped = slot
	p.gates[slot] = true
	local s = m.Rules.newSession(p)
	s.bossHp[slot] = m.Config.Stages[slot].bossHp
	return p, s
end

test("장치를 맞힌 화살은 성문·보스를 맞힌 것과 똑같이 셈한다", function(t)
	local m = rules(t)
	local a, sa = tough(m, 3)
	local b, sb = tough(m, 3)
	for n = 1, 200 do
		local now = 1000 + n * 0.3
		local one = m.Rules.resolveShot(a, sa, 3, never, now, "castle", false)
		local two = m.Rules.resolveShot(b, sb, 3, never, now, "castle", true)
		one.toy, two.toy = nil, nil
		t.eq(one, two, n .. "번째 결과")
	end
	t.eq(a, b, "자료도 같다")
	t.eq(sa.bossHp, sb.bossHp, "체력도 같다")
end)

test("가만히 맞히면 12초에, 노리면 세 발에 터지고, 그 뒤 한동안 쉰다", function(t)
	local m = rules(t)
	local function run(aimed, gap, rebirths)
		local p, s = tough(m, 5)
		p.rebirths = rebirths or 0
		local bursts = {}
		for n = 0, math.floor(90 / gap) do
			s.bossHp[5] = 1e15 -- 안 쓰러진다
			local now = 1000 + n * gap
			local result = m.Rules.resolveShot(p, s, 5, never, now, "castle", aimed)
			if result.finale then
				continue
			end
			if result.toy and result.toy >= 1 then
				table.insert(bursts, now - 1000)
			end
			local since = if #bursts > 0 then now - 1000 - bursts[#bursts] else 0
			t.ok(result.toy ~= nil or (since > 0 and since < m.Config.Toy.rest + 1e-6), "쉬는 중에만 아무 말이 없다")
		end
		return bursts
	end
	local idle = run(false, 0.2)
	t.near(idle[1], 12, 0.3, "저절로")
	t.near(idle[2], 12 + m.Config.Toy.rest + 12, 1.5, "두 번째")
	t.near(run(false, 1)[1], 12, 1.1, "1초에 한 발도 같은 때")
	t.ok(run(false, 3)[1] >= 33, "드문드문 쏘면 늦다")
	t.near(run(true, 0.2)[1], 0.4, 0.05, "노리면 세 발")
	for rebirths, want in { [0] = 12, [10] = 10, [20] = 8, [40] = 4, [80] = 4 } do
		t.near(m.Rules.toyIdle(rebirths), want, 1e-9, "환생 " .. rebirths .. "번")
		t.near(run(false, 0.2, rebirths)[1], want, 0.3, "저절로, 환생 " .. rebirths .. "번")
	end
end)

test("성문이 부서지면 함께 터지고, 성이 무너진 자리에서는 차지 않는다", function(t)
	local m = rules(t)
	local p = m.Profile.new()
	local s = m.Rules.newSession(p)
	s.gateHp[1] = 1
	local result = m.Rules.resolveShot(p, s, 1, never, 1000, "castle")
	t.ok(result.flag and result.kind == m.Rules.KIND_GATE, "성문이 부서졌다")
	t.eq(result.toy, 1, "장치가 함께")
	-- 무너진 자리
	local q, sq = tough(m, 3)
	sq.bossHp[3] = 1
	local _, loot = m.Rules.resolveShot(q, sq, 3, function()
		return 0
	end, 1000, "castle")
	t.ok(loot and loot.arrow >= 4, "새 화살(늘 0이 나오는 주사위라 여러 단계를 뛴다)")
	for n = 1, 100 do
		sq.bossHp[3] = 1e15
		local after = m.Rules.resolveShot(q, sq, 3, never, 1000 + n * 0.3, "castle")
		t.ok(after.finale or after.toy == nil, "폐허에서는 차지 않는다")
	end
	t.ok(m.Rules.toyCounts(q, sq, 3, 1030), "그래도 그 자리로 간 화살은 손해가 아니다")
	sq.bossHp[3] = 1e15
	t.ok(m.Rules.resolveShot(q, sq, 3, never, 1040, "castle").toy ~= nil, "쉬었다 오면 다시 찬다")
	m.Rules.copySession(sq)
	t.eq(next(m.Rules.copySession(sq).toys), nil, "화면에는 보내지 않는다")
end)

test("장치의 상자: 벽을 겨눈 것은 장치가 아니고, 성문·보스와 겹치지 않는다", function(t)
	local m = rules(t)
	local L = m.Layout
	for _, slot in m.Config.Toy.slots do
		local def = m.Config.Stages[slot]
		local x = L.stageX(slot)
		local sx, sz = L.startPoint(slot)
		for _, box in L.toyBoxes(slot) do
			t.ok(box.minX >= x - def.castleW / 2 and box.maxX <= x + def.castleW / 2, slot .. ": 그 성의 폭 안")
			local cx, cy, cz = (box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2, (box.minZ + box.maxZ) / 2
			t.ok(L.hitsToy(sx, 4.5, sz, cx, cy, cz, slot, 260), slot .. ": 시작 자리에서 맞는다")
			for _, broken in { false, true } do
				-- 마지막 자리는 깊은 성의 보스 때문에 맞는 상자가 넓다. 그래도 장치를 겨눈 것은 장치다.
				local eye, aim = Vector3.new(sx, 4.5, sz), Vector3.new(cx, cy, cz)
				t.ok(L.atToy(eye, aim, slot, broken, 260, 1.5), slot .. ": 성문이나 보스에 안 걸린다")
				local gates = {}
				gates[slot] = broken
				if slot < #m.Config.Stages then
					t.eq((L.pickStage(sx, 4.5, sz, cx, cy, cz, gates, 260, 1.5)), nil, slot .. ": 맞는 상자에도 안 걸린다")
				end
			end
		end
		local y = def.wallH * (if Toys.builtIn(slot) then 0.6 else 0.85) -- 새 장치의 상자는 벽의 0.6까지다
		for _, away in { 0.2, 0.3, -0.25 } do
			t.eq(L.hitsToy(sx, 4.5, sz, x + def.castleW * away, y, L.WALL_Z, slot, 260), nil, slot .. ": 벽은 장치가 아니다")
		end
		for _, broken in { false, true } do
			local tx, ty, tz = L.targetCenter(slot, broken)
			t.eq(L.hitsToy(sx, 4.5, sz, tx, ty, tz, slot, 260), nil, slot .. ": 성문·보스는 장치가 아니다")
		end
	end
	t.eq(#L.toyBoxes(11), 0, "없는 성")
end)

-- 서버까지 세우고 장치를 겨눈다.
local function toyPoint(client, slot, index)
	local L = Bot.layoutOf(client)
	local box = L.toyBoxes(slot)[index or 1]
	return Vector3.new((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2, (box.minZ + box.maxZ) / 2)
end

local function visit(t, slot, options)
	options = options or {}
	local sim, client = Bot.start(t, { studio = false, client = options.client, patch = options.patch })
	local entry = Bot.entryOf(sim, client)
	entry.profile.rebirths = 1
	entry.profile.kills[1] = 5
	for n = 1, slot do
		entry.profile.owned[n] = true
	end
	entry.profile.equipped = slot
	for n = 1, slot do
		entry.profile.gates[n] = true
	end
	entry.session.bossHp[slot] = 1e15
	Bot.serverModule(sim, "PlayerService").sync(entry)
	local L = Bot.layoutOf(client)
	local x, z = L.startPoint(slot)
	client:moveTo(x, z)
	client:aimAt(Vector3.new(L.targetCenter(slot, true)))
	sim:run(17) -- 환생 수가 오르면 환생 연출이 나온다. 그것이 끝난 뒤에 시작한다
	client:moveTo(x, z)
	sim:run(2)
	return sim, client, entry
end

local function keep(sim, entry, slot, seconds, each)
	for _ = 1, math.floor(seconds / 0.05) do
		entry.session.bossHp[slot] = 1e15
		sim:run(0.05)
		if each then
			each()
		end
	end
end

test("서버: 장치를 쏘면 보스가 맞고, 장치가 꺼져 있으면 예전처럼 빗나간다", function(t)
	local HUGE = 1e15 -- 뒤쪽 성의 화살에 한 번에 쓰러져 새 보스가 서지 않을 만큼
	for _, slot in Toys.slots() do
		local sim, client, entry = visit(t, slot)
		client:aimAt(toyPoint(client, slot))
		entry.session.bossHp[slot] = HUGE
		client:mouseDown()
		sim:run(0.9)
		t.ok(entry.session.bossHp[slot] < HUGE, slot .. "번: 장치를 맞혀도 보스의 체력이 준다")
		client:mouseUp()
		-- 터진 지 한참 지나 아직 안 섰을 때
		entry.session.toys[slot] = { fill = 0, hitAt = 0, goneAt = -100, backAt = math.huge, down = false }
		sim:run(1)
		entry.session.bossHp[slot] = HUGE
		client:mouseDown()
		sim:run(0.9)
		if slot < 10 then -- 마지막 자리는 보스의 맞는 상자가 넓어, 장치가 없어도 보스를 맞힌 것이 된다
			t.eq(entry.session.bossHp[slot], HUGE, slot .. "번: 서 있지 않은 장치는 안 쳐 준다")
		end
		client:mouseUp()
	end
	local sim, client, entry = visit(t, 3, {
		patch = function(Config)
			Config.Toy.on = false
		end,
	})
	client:aimAt(toyPoint(client, 3))
	entry.session.bossHp[3] = 1e6
	client:mouseDown()
	sim:run(1)
	t.eq(entry.session.bossHp[3], 1e6, "끄면 예전과 같다")
	local folder = client.world.dm:GetService("Workspace"):FindFirstChild("ArrowToys")
	t.ok(folder == nil or #folder:GetChildren() == 0, "끄면 만들지도 않는다")
end)

local function around(client, slot)
	local folder = client.world.dm:GetService("Workspace"):FindFirstChild("ArrowToys")
	local count = 0
	if folder then
		local L, Config = Bot.layoutOf(client)
		local x, wide = L.stageX(slot), Config.Stages[slot].castleW / 2 + 15 -- 옆 성의 장치는 세지 않는다
		for _, part in folder:GetChildren() do
			if part.CFrame.Position.Y > -50 and math.abs(part.CFrame.Position.X - x) < wide and part.Transparency < 1 then
				count += 1
			end
		end
	end
	return count
end

for _, kind in { "PC", "휴대전화" } do
	test(kind .. ": 노려 쏘면 터지고, 벽이 떨어지고, 처음과 같이 다시 선다", function(t)
		for _, slot in Toys.slots() do
			local sim, client, entry = visit(t, slot, { client = { touch = kind ~= "PC" } })
			local Rubble = client:require("ReplicatedStorage.Client.Rubble")
			local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
			local Debris = client:require("ReplicatedStorage.Client.DebrisPool")
			local L, Config = Bot.layoutOf(client)
			local flashes = 0
			t.ok(CastleToy.ready(slot), slot .. "번: 장치가 서 있다")
			local before, parts = Rubble.count(slot), around(client, slot)
			t.ok(parts > 0 and parts <= 24, slot .. "번: 장치의 파트 " .. parts)
			local result, loot = nil, nil
			local Rules = client:require("ReplicatedStorage.Shared.Rules")
			result = {
				kind = Rules.KIND_BOSS,
				stage = slot,
				toy = 1,
				flag = false,
				finale = false,
				hp = 1,
				maxHp = 2,
				golden = false,
				cells = 0,
				crit = false,
			}
			local StageView = client:require("ReplicatedStorage.Client.StageView")
			StageView.onHit(result, toyPoint(client, slot))
			local most, chips, half = 0, 0, Config.Stages[slot].gateW / 2
			local inGate = 0 -- 성문 앞에 장치가 있던 프레임 수
			for _ = 1, 200 do
				sim:run(1 / 60)
				most = math.max(most, CastleToy.moved)
				chips = math.max(chips, Debris.active())
				local folder = client.world.dm:GetService("Workspace").ArrowToys
				local covers = false
				for _, part in folder:GetChildren() do
					local at = part.CFrame.Position
					covers = covers
						or (at.Y > -50 and at.Y < Config.Stages[slot].gateH and at.Z > L.WALL_Z and math.abs(at.X - L.stageX(slot)) < half)
				end
				inGate += if covers then 1 else 0
			end
			local after = Rubble.count(slot)
			print(
				string.format(
					"        %s %d번: 벽 %d칸 가운데 %d칸, 옮긴 파트 %d, 파편 %d",
					kind,
					slot,
					before,
					before - after,
					most,
					chips
				)
			)
			t.ok(before - after >= Toys.info(client, slot).cells, slot .. "번: 떨어진 칸 " .. (before - after))
			t.ok(before - after <= 24, slot .. "번: 벽이 남는다")
			t.ok(most <= Config.Toy.moving, slot .. "번: 옮긴 파트 " .. most)
			t.ok(chips <= Config.Draw[if kind == "PC" then "desktop" else "touch"].debris, slot .. "번: 파편 " .. chips)
			-- 3번 지붕만 성문 앞을 한 번 빠르게 굴러 지나간다. 보스를 가리는 시간은 toy_view 가 본다.
			t.ok(inGate <= (if slot == 3 then 20 else 0), slot .. "번: 성문 앞을 오래 가리지 않는다 " .. inGate)
			t.ok(not CastleToy.ready(slot), slot .. "번: 터졌다")
			t.eq(around(client, slot), 0, slot .. "번: 남은 것이 없다")
			sim:run(32)
			t.ok(CastleToy.ready(slot), slot .. "번: 다시 섰다")
			t.eq(Rubble.count(slot), before, slot .. "번: 벽도 모두")
			t.eq(around(client, slot), parts, slot .. "번: 장치도 모두")
			local _ = loot, flashes, entry
		end
	end)
end

test("실제로 쏘아서: 저절로 한 번, 노려서 한 번 터진다. 화면과 서버의 때가 맞는다", function(t)
	local sim, client, entry = visit(t, 3)
	local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
	client:mouseDown()
	local wait = 0
	while CastleToy.ready(3) and wait < 20 do
		keep(sim, entry, 3, 0.1)
		wait += 0.1
	end
	t.near(wait, 12, 1.5, "가만히 눌러 터진 때 " .. wait)
	local back = 0
	while not CastleToy.ready(3) and back < 30 do
		keep(sim, entry, 3, 0.1)
		back += 0.1
	end
	t.near(back, 22, 2, "쉬지 않고 쏘아도 다시 선 때 " .. back)
	client:mouseUp()
	sim:run(0.5)
	client:aimAt(toyPoint(client, 3))
	client:mouseDown()
	wait = 0
	while CastleToy.ready(3) and wait < 20 do
		keep(sim, entry, 3, 0.1)
		wait += 0.1
	end
	t.ok(wait < 2.5, "노려서 터진 때 " .. wait)
	-- 터진 뒤에도 같은 곳을 누르고 있으면 몇 초는 그대로 맞는다
	entry.session.bossHp[3] = 1e15
	sim:run(1.5)
	t.ok(entry.session.bossHp[3] < 1e15 or entry.session.toys[3].goneAt > 0, "방금 사라진 자리")
	client:mouseUp()
end)

test("쉬지 않고 쏘아도 장치가 되풀이된다: 환생 1번과 40번, 1분 20초에 두 번 넘게", function(t)
	for _, rebirths in { 1, 40 } do
		local sim, client, entry = visit(t, 5)
		entry.profile.rebirths, entry.profile.speedLv, entry.profile.stormLv = rebirths, 8, 3
		Bot.serverModule(sim, "PlayerService").sync(entry)
		sim:run(17)
		local L = Bot.layoutOf(client)
		local x, z = L.startPoint(5)
		client:moveTo(x, z)
		client:aimAt(Vector3.new(L.targetCenter(5, true)))
		sim:run(1)
		local Rubble = client:require("ReplicatedStorage.Client.Rubble")
		local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
		local bursts, was, low, fell = 0, CastleToy.ready(5), 1, 0
		Rubble.broke:Connect(function(kind, stage, _, pieces)
			fell += if kind == "wall" and stage == 5 then pieces else 0
		end)
		client:mouseDown()
		keep(sim, entry, 5, 80, function()
			local is = CastleToy.ready(5)
			if was and not is then
				bursts += 1
				low = math.min(low, Rubble.standing(5))
			end
			was = is
		end)
		client:mouseUp()
		print(
			string.format(
				"        환생 %d번: 1분 20초에 %d번 터짐, 터질 때 남은 벽 %.2f, 날아간 칸 %d",
				rebirths,
				bursts,
				low,
				fell
			)
		)
		t.ok(bursts >= 2, rebirths .. ": " .. bursts)
		t.ok(low >= 0.35, rebirths .. ": 벽이 남아 있을 때 터진다 " .. low)
		-- 장치를 끄고 2분을 재면 1분에 43~51칸이다. 장치가 부수는 맛을 줄이면 안 된다.
		t.ok(fell >= 80 / 60 * 51, rebirths .. ": 날아간 칸 " .. fell)
	end
end)

test("파일이 비어 있거나 없거나 잘못된 자리는 장치가 없는 성과 같다", function(t)
	for _, how in { "빈 파일", "없는 파일", "잘못된 파일" } do
		local sim = t.sim({})
		sim.server = sim.engine:createWorld("server", sim.placeBytes)
		local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0) })
		local files = client.world.dm:GetService("ReplicatedStorage").Client
		if how == "없는 파일" then
			files.Toy02:Destroy()
		else
			files.Toy02.Source = if how == "빈 파일"
				then 'return require(script.Parent:WaitForChild("ToyKit")).blank'
				else 'error("시험")'
		end
		local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
		local done = false
		sim.engine.sched:spawn(function()
			CastleToy.start(function()
				return false
			end)
			done = true
		end)
		sim:run(4) -- 없는 파일은 3초까지 기다린다
		t.ok(done and not CastleToy.has(2) and CastleToy.has(1), how .. ": 그 자리만 비었다")
		t.ok(not CastleToy.ready(2), how .. ": 겨눌 것이 없다")
		t.eq(
			CastleToy.onHit(2, { toy = 1, finale = true }, Vector3.new(0, 5, -50)),
			false,
			how .. ": 큰 한 방은 예전처럼 벽으로 간다"
		)
		CastleToy.step(1 / 60)
		t.eq(#sim.engine.warnings, if how == "잘못된 파일" then 1 else 0, how .. ": 잘못됐을 때만 알린다")
		table.clear(sim.engine.warnings)
	end
end)

test("성이 무너지거나 환생하거나 떠나도 장치가 허공에 남지 않는다", function(t)
	for _, when in { "서 있을 때", "터지는 중", "쉬는 중" } do
		for _, slot in Toys.slots() do
			local sim, client = visit(t, slot)
			local label = slot .. "번 " .. when
			local StageView = client:require("ReplicatedStorage.Client.StageView")
			local Rubble = client:require("ReplicatedStorage.Client.Rubble")
			local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
			local L = Bot.layoutOf(client)
			if when ~= "서 있을 때" then
				StageView.onHit({
					kind = 2,
					stage = slot,
					toy = 1,
					flag = false,
					finale = false,
					hp = 1,
					maxHp = 2,
					golden = false,
					cells = 0,
					crit = false,
				}, toyPoint(client, slot))
				sim:run(if when == "터지는 중" then 0.5 else 4)
			end
			StageView.collapse(slot)
			sim:run(2)
			t.ok(Rubble.isRuined(slot), label .. ": 폐허")
			t.eq(around(client, slot), 0, label .. ": 장치가 없다")
			local castle = client.world.dm:GetService("Workspace").ArrowWorld["Castle" .. slot]
			local high = 0
			for _, part in castle:GetDescendants() do
				if part:IsA("BasePart") and part.Transparency < 1 and part.CFrame.Position.Y > 15 then
					high += 1
				end
			end
			t.eq(high, 0, label .. ": 허공에 뜬 것이 없다")
			-- 다른 성에 다녀온다
			local other = if slot == 8 then 1 else 8
			client:moveTo(L.stageX(other), if other == 8 then 8 else -20)
			client:aimAt(Vector3.new(L.targetCenter(other, false)))
			sim:run(32)
			local x, z = L.startPoint(slot)
			client:moveTo(x, z)
			client:aimAt(Vector3.new(L.targetCenter(slot, true)))
			sim:run(5)
			t.ok(CastleToy.ready(slot), label .. ": 다시 섰다")
			t.eq(Rubble.standing(slot), 1, label .. ": 벽도 모두")
		end
	end
end)

test("겹칠 때의 차례: 벽이 없으면 조용히, 큰 한 방이면 장치 다음에 벽 줄과 탑", function(t)
	local sim, client, entry = visit(t, 3)
	local StageView = client:require("ReplicatedStorage.Client.StageView")
	local Rubble = client:require("ReplicatedStorage.Client.Rubble")
	local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
	entry.profile.rebirths = 20
	Bot.serverModule(sim, "PlayerService").sync(entry)
	sim:run(17)
	client:moveTo(client:position().X, client:position().Z)
	sim:run(1)
	local function hit(finale)
		StageView.onHit({
			kind = 2,
			stage = 3,
			toy = 1,
			flag = false,
			finale = finale,
			hp = 1,
			maxHp = 2,
			golden = false,
			cells = 0,
			crit = false,
		}, toyPoint(client, 3))
	end
	hit(true)
	sim:run(1)
	t.ok(not Rubble.toppling(3), "탑은 아직 서 있다")
	sim:run(0.5)
	t.ok(Rubble.toppling(3), "장치 다음에 탑이 넘어간다")
	sim:run(60)
	t.ok(CastleToy.ready(3), "다시 섰다")
	-- 벽을 다 날린 뒤
	local L = Bot.layoutOf(client)
	Rubble.chip(3, Vector3.new(L.stageX(3), 10, L.WALL_Z), Vector3.new(0, 0, -1), 30)
	local left = Rubble.count(3)
	hit(false)
	sim:run(3)
	t.eq(Rubble.count(3), left, "남은 벽은 건드리지 않는다")
	t.ok(not CastleToy.ready(3), "장치는 내려갔다")
end)

test(
	"큰 한 방과 겹쳐도 장치의 마지막 순간이 벽 줄과 탑보다 먼저다: 환생 20번과 80번, 세 모습 모두",
	function(t)
		for _, slot in Toys.slots() do
			if not Toys.builtIn(slot) then
				for _, rebirths in { 20, 80 } do
					local sim, client, entry = visit(t, slot)
					local StageView = client:require("ReplicatedStorage.Client.StageView")
					local Rubble = client:require("ReplicatedStorage.Client.Rubble")
					local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
					local ToyLook = client:require("ReplicatedStorage.Client.ToyLook")
					entry.profile.rebirths = rebirths
					Bot.serverModule(sim, "PlayerService").sync(entry)
					sim:run(18)
					local finish, seen, left = Toys.info(client, slot).finish, nil, 0
					local old = ToyLook.moment
					ToyLook.moment = function(at, kind, ...)
						if at == slot and kind == finish then
							seen, left = sim.engine.sched.now, Rubble.count(slot)
						end
						return old(at, kind, ...)
					end
					local struck = nil
					local strike = Rubble.strike
					Rubble.strike = function(...)
						struck = struck or sim.engine.sched.now
						return strike(...)
					end
					for round = 1, 3 do
						local label = string.format("%d번 환생 %d번 %d번째", slot, rebirths, round)
						t.ok(CastleToy.ready(slot), label .. ": 서 있다")
						seen, struck = nil, nil
						local all = Rubble.count(slot)
						StageView.onHit({
							kind = 2,
							stage = slot,
							toy = 1,
							flag = false,
							finale = true,
							hp = 1,
							maxHp = 2,
							golden = false,
							cells = 0,
							crit = false,
						}, toyPoint(client, slot))
						sim:run(3)
						t.ok(
							seen and struck and seen < struck,
							label .. ": 마지막 순간 " .. tostring(seen) .. ", 벽 줄 " .. tostring(struck)
						)
						-- 장치가 스스로 떨구는 것은 24칸까지다. 그보다 더 비었으면 큰 한 방이 먼저 가져간 것이다.
						t.ok(left >= all - 24, label .. ": 그때까지 벽이 남아 있다 " .. left .. "/" .. all)
						sim:run(60)
					end
				end
			end
		end
	end
)

test("감춘 횃불은 빛도 꺼지고, 돌려놓으면 다시 켜진다", function(t)
	for _, slot in Toys.slots() do
		local _, client = visit(t, slot)
		local Rubble = client:require("ReplicatedStorage.Client.Rubble")
		local castle = client.world.dm:GetService("Workspace").ArrowWorld["Castle" .. slot]
		local lamps = 0
		for _, item in castle:GetDescendants() do
			if item:IsA("Light") and item.Parent.Name == "TorchFlame" then
				lamps += 1
				t.eq(item.Enabled, item.Parent.Transparency < 1, slot .. "번: 보이는 횃불만 비춘다")
				Rubble.veil(item.Parent, true)
				t.eq(item.Enabled, false, slot .. "번: 감추면 꺼진다")
				Rubble.veil(item.Parent, false)
				t.eq(item.Enabled, true, slot .. "번: 돌려놓으면 켜진다")
			end
		end
		t.ok(lamps > 0 or slot == 1, slot .. "번: 횃불 " .. lamps)
	end
end)

test("움직임 줄이기: 지붕과 나무가 구르거나 쓰러지지 않는다", function(t)
	for _, slot in Toys.slots() do
		local sim, client = visit(t, slot)
		client:require("ReplicatedStorage.Client.ClientState").setCalm(true)
		local StageView = client:require("ReplicatedStorage.Client.StageView")
		local Rubble = client:require("ReplicatedStorage.Client.Rubble")
		local folder = client.world.dm:GetService("Workspace").ArrowToys
		local home, before = {}, Rubble.count(slot)
		for _, part in folder:GetChildren() do
			home[part] = part.CFrame
		end
		StageView.onHit({
			kind = 2,
			stage = slot,
			toy = 1,
			flag = false,
			finale = false,
			hp = 1,
			maxHp = 2,
			golden = false,
			cells = 0,
			crit = false,
		}, toyPoint(client, slot))
		local aside = 0
		for _ = 1, 60 do
			sim:run(1 / 60)
			for part, was in home do
				if part.Parent and part.CFrame.Position.Y > -50 then
					aside = math.max(
						aside,
						math.abs(part.CFrame.Position.X - was.Position.X),
						math.abs(part.CFrame.Position.Z - was.Position.Z)
					)
				end
			end
		end
		t.near(aside, 0, 0.01, slot .. "번: 옆으로 움직이지 않는다")
		t.ok(before - Rubble.count(slot) >= 8, slot .. "번: 벽은 같은 만큼 " .. before - Rubble.count(slot))
	end
end)

test("처음 온 사람: 붉은 통만 누르고 있어도 첫 성이 무너질 때까지 화살이 끊기지 않고 맞는다", function(t)
	for index, away in { -14, 14 } do
		local sim, client = Bot.start(t, { studio = false })
		local entry = Bot.entryOf(sim, client)
		local L = Bot.layoutOf(client)
		sim:run(2)
		local near = L.BARRELS[1]
		for _, spot in L.BARRELS do
			near = if math.abs(spot - away) < math.abs(near - away) then spot else near
		end
		client:aimAt(Vector3.new(L.stageX(1) + near, 2, L.BARREL_Z))
		client:mouseDown()
		local function left()
			return entry.session.gateHp[1] * 1e6 + entry.session.bossHp[1]
		end
		local was, quiet, longest, fell = left(), 0, 0, nil
		for n = 1, 540 do
			sim:run(0.05)
			if entry.profile.best > 1 then
				fell = n * 0.05
				break
			end
			local now = left()
			quiet = if now ~= was then 0 else quiet + 0.05
			longest, was = math.max(longest, quiet), now
		end
		print(
			string.format(
				"        %d번째 통: 성 무너짐 %.1f초, 맞지 않은 가장 긴 사이 %.2f초",
				index,
				fell or -1,
				longest
			)
		)
		t.ok(fell and fell < 20, "통만 눌러도 20초 안에 성이 무너진다")
		t.ok(longest < 2, "끊기지 않는다 " .. longest)
	end
end)

test("처음 온 사람: 통이 사라진 뒤에도 쳐 주는 것은 1번 성의 첫 보스까지다", function(t)
	local m = rules(t)
	local p = m.Profile.new()
	local s = m.Rules.newSession(p)
	s.toys[1] = { fill = 0, hitAt = 1000, goneAt = 1000, backAt = 1020, down = false }
	t.eq(m.Rules.toyCounts(p, s, 1, 1010), true, "성문")
	p.gates[1] = true
	t.eq(m.Rules.toyCounts(p, s, 1, 1010), true, "첫 보스")
	t.eq(m.Rules.toyCounts(p, s, 11, 1010), false, "장치 없는 자리")
	p.kills[1] = 1
	t.eq(m.Rules.toyCounts(p, s, 1, 1010), false, "첫 보스를 잡은 뒤")
end)

test("심지 소리는 한 번만 나고, 3·5번은 1/3과 2/3에서 벽 앞으로 부스러기를 흘린다", function(t)
	for _, slot in { 1, 3, 5 } do
		local sim, client = visit(t, slot)
		local ToyLook = client:require("ReplicatedStorage.Client.ToyLook")
		local Pool = client:require("ReplicatedStorage.Client.DebrisPool")
		local L, Config = Bot.layoutOf(client)
		local fuses, crumbs, hidden = 0, 0, 0
		sim.engine.onSound = function(name)
			fuses += if name == "Arrow_toyFuse" then 1 else 0
		end
		local view = View.new(L, Config, slot)
		local moment, shower = ToyLook.moment, Pool.shower
		ToyLook.moment = function(at, kind, ...)
			if kind ~= "crumb" then
				return moment(at, kind, ...)
			end
			crumbs += 1
			Pool.shower = function(point, ...)
				-- 벽 꼭대기에서 땅까지 흘러내리는 길의 아래쪽 절반은 시작 자리에서 보여야 한다.
				for _, screen in View.SCREENS do
					hidden += if View.sees(view, Vector3.new(point.X, point.Y / 2, point.Z), screen[2]) then 0 else 1
				end
				return shower(point, ...)
			end
			moment(at, kind, ...)
			Pool.shower = shower
			return nil
		end
		local StageView = client:require("ReplicatedStorage.Client.StageView")
		for step = 1, 10 do
			StageView.onHit({
				kind = 2,
				stage = slot,
				toy = step / 10,
				flag = false,
				finale = false,
				hp = 1,
				maxHp = 2,
				golden = false,
				cells = 0,
				crit = false,
			}, Vector3.new(L.targetCenter(slot, true)))
			sim:run(0.2)
		end
		sim:run(2)
		t.eq(fuses, if slot == 1 then 1 else 0, slot .. "번: 심지 소리")
		t.eq(crumbs, if slot == 1 then 0 else 2, slot .. "번: 부스러기")
		t.eq(hidden, 0, slot .. "번: 흘러내리는 길이 화면 안에 있다")
	end
end)

test("처음 온 사람: 들썩이지 않고, 성문이 부서질 때 저절로 터진다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
	sim:run(2)
	t.ok(CastleToy.ready(1), "통이 서 있다")
	local folder = client.world.dm:GetService("Workspace").ArrowToys
	local first = folder:GetChildren()[1]
	local was, moved = first.CFrame, 0
	for _ = 1, 200 do
		sim:run(1 / 60)
		moved = math.max(moved, (first.CFrame.Position - was.Position).Magnitude)
	end
	t.near(moved, 0, 0.001, "들썩이지 않는다")
	Bot.faceStage(client, 1)
	client:mouseDown()
	local gate, burst, fall = nil, nil, nil
	local Rubble = client:require("ReplicatedStorage.Client.Rubble")
	local started = sim.engine.sched.now
	for _ = 1, 400 do
		sim:run(0.05)
		local now = sim.engine.sched.now - started
		gate = gate or (client:state().profile.gates[1] and now)
		burst = burst or (not CastleToy.ready(1) and now)
		fall = fall or (Rubble.isRuined(1) and now)
		Bot.faceStage(client, 1, client:position().Z)
		if fall then
			break
		end
	end
	print(string.format("        성문 %.1f초, 화약통 %.1f초, 성 무너짐 %.1f초", gate or -1, burst or -1, fall or -1))
	t.ok(burst and gate and math.abs(burst - gate) < 0.5, "성문과 함께 터진다")
	t.ok(fall and fall < 20, "20초 안에 성이 무너진다")
end)

test("휴대전화: 쏘는 중에 장치를 톡 두드리면 그리로 쏘고, 1.5초 뒤 돌아온다", function(t)
	local sim, client, entry = visit(t, 3, { client = { touch = true } })
	local L = Bot.layoutOf(client)
	local CastleToy = client:require("ReplicatedStorage.Client.CastleToy")
	local seen = nil
	local function aimNow()
		local value = client.serverPlayer:GetAttribute("ArrowAim")
		seen = value
		return value ~= nil and value.Y > 35
	end
	local function tap(target, options)
		options = options or {}
		for _ = 1, 600 do
			if CastleToy.ready(3) then
				break
			end
			keep(sim, entry, 3, 0.1) -- 큰 한 방으로 터졌으면 다시 설 때까지 기다린다
		end
		local finger = client:fingerDown(target, options.processed)
		sim:run(options.hold or 0.08)
		if options.move then
			client:fingerMove(finger, options.move)
		end
		local second = if options.two then client:fingerDown(target) else nil
		client:fingerUp(finger)
		if second then
			client:fingerUp(second)
		end
		-- 0.9초 동안 한 번이라도 장치를 겨눴는가
		local found = false
		for _ = 1, 12 do
			entry.session.toys[3] = nil -- 터지지 않게
			keep(sim, entry, 3, 0.05)
			found = found or aimNow()
		end
		keep(sim, entry, 3, 2)
		t.ok(not aimNow(), "1.5초 뒤에는 보스를 겨눈다 " .. tostring(seen))
		entry.session.toys[3] = nil
		return found
	end
	local dome = toyPoint(client, 3)
	t.ok(not tap(dome), "쏘지 않을 때는 아무 일도 없다")
	local button = client:find("ArrowHud.FireButton")
	t.ok(button ~= nil, "발사 단추")
	client:touchDown(button)
	keep(sim, entry, 3, 0.5)
	t.ok(tap(dome), "두드리면 장치를 겨눈다")
	t.ok(not tap(dome, { move = 30 }), "움직인 손가락은 화면을 돌리는 것이다")
	t.ok(not tap(dome, { hold = 0.5 }), "길게 누른 것도 아니다")
	t.ok(not tap(dome, { two = true }), "두 손가락도 아니다")
	t.ok(not tap(dome, { processed = true }), "단추를 누른 것도 아니다")
	t.ok(not tap(Vector3.new(L.stageX(3) + 30, 20, L.WALL_Z)), "벽을 두드리면 아무 일도 없다")
	t.ok(not tap(Vector3.new(L.targetCenter(3, true))), "보스를 두드려도 그대로다")
	t.ok(tap(dome), "다시 두드리면 또 듣는다")
	client:touchUp()
end)

test("번쩍임: 통 여섯이 이어 터져도 1초에 두 번까지", function(t)
	local sim, client = visit(t, 1)
	local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
	local StageView = client:require("ReplicatedStorage.Client.StageView")
	local times = {}
	local old = ArrowFx.burst
	ArrowFx.burst = function(...)
		table.insert(times, sim.engine.sched.now)
		return old(...)
	end
	StageView.onHit({
		kind = 2,
		stage = 1,
		toy = 1,
		flag = false,
		finale = false,
		hp = 1,
		maxHp = 2,
		golden = false,
		cells = 0,
		crit = false,
	}, toyPoint(client, 1))
	sim:run(3)
	t.ok(#times >= 1, "빛이 있다")
	for index = 3, #times do
		t.ok(times[index] - times[index - 2] >= 1 - 0.02, "1초에 두 번까지")
	end
	t.ok(#times <= 2, "처음과 끝에만 " .. #times)
	local _ = CFrame
end)
