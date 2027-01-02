-- 10번 자리의 장치(별 다섯)만의 시험: 긴 프레임에 끊겨도 터지는가, 번쩍임, 환생이 쌓인 큰 한 방과의 차례, PC 이름판에 가리지 않는가.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")
local View = require("../harness/View")

local Vector3 = Sim.R.Vector3
local test = Check.test
local SLOT = 10

if not table.find(Toys.slots(), SLOT) then
	return
end

Check.group("10번 성의 별 다섯")

local function visit(t, rebirths)
	local sim, client = Bot.start(t, { studio = false })
	local entry = Bot.entryOf(sim, client)
	entry.profile.rebirths = rebirths or 1
	entry.profile.kills[1] = 5
	for n = 1, SLOT do
		entry.profile.owned[n], entry.profile.gates[n] = true, true
	end
	entry.profile.equipped = SLOT
	entry.session.bossHp[SLOT] = 1e15
	Bot.serverModule(sim, "PlayerService").sync(entry)
	local L, Config = Bot.layoutOf(client)
	local x, z = L.startPoint(SLOT)
	client:moveTo(x, z)
	client:aimAt(Vector3.new(L.targetCenter(SLOT, true)))
	sim:run(17) -- 환생 연출이 지나간다
	client:moveTo(x, z)
	sim:run(1)
	local m = { sim = sim, client = client, L = L, Config = Config, x = L.stageX(SLOT), view = View.new(L, Config, SLOT) }
	for _, name in { "StageView", "CastleToy", "ToyLook", "Rubble", "ArrowFx" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Workspace = client.world.dm:GetService("Workspace")
	return m
end

local function hit(m, fill, finale)
	m.StageView.onHit({
		kind = 2,
		stage = SLOT,
		toy = fill,
		flag = false,
		finale = finale == true,
		hp = 1,
		maxHp = 2,
		golden = false,
		cells = 0,
		crit = false,
	}, Vector3.new(m.L.targetCenter(SLOT, true)))
end

-- 한 프레임이 seconds 만큼 길다.
local function hitch(m, seconds)
	local was = m.sim.dt
	m.sim.dt = seconds
	m.sim:run(seconds)
	m.sim.dt = was
end

local function lying(m)
	local count = 0
	for _, part in m.Workspace.ArrowHeap:GetChildren() do
		local at = part.CFrame.Position
		if at.Y > -10 and part.Transparency < 1 and at.Z > m.L.WALL_Z and math.abs(at.X - m.x) < 90 then
			count += 1
		end
	end
	return count
end

test("어느 때에 0.6초나 2초가 끊겨도 벽이 부서지고 무더기가 남는다", function(t)
	local m = visit(t)
	local number = 0
	for _, long in { 0.6, 2 } do
		for _, at in { 0.02, 0.2, 0.4, 0.55, 0.9, 1.15, 1.5 } do
			-- 세 모습이 고루 걸리게 차례를 센다.
			local before, label = m.Rubble.count(SLOT), string.format("%d번째 모습, %.2f초에 %.1f초", number % 3, at, long)
			t.ok(m.CastleToy.ready(SLOT), label .. ": 서 있다")
			hit(m, 1)
			m.sim:run(at)
			hitch(m, long)
			m.sim:run(3.5)
			local gone, left = before - m.Rubble.count(SLOT), lying(m)
			t.ok(gone >= 16 and gone <= 24, label .. ": 떨어진 칸 " .. gone)
			t.ok(left >= 15, label .. ": 무더기 " .. left)
			t.eq(#m.sim:errors(), 0, label .. ": 오류 없이")
			number += 1
			m.sim:run(m.Config.Toy.rest + 4)
		end
	end
end)

test("흰 빛은 마지막 한 번만, 번쩍여도 될 때만 크게 빛난다", function(t)
	local m = visit(t)
	local lit = nil
	local old = m.ToyLook.moment
	m.ToyLook.moment = function(slot, kind, at, light, power)
		if kind == "nova" then
			lit = light
		end
		return old(slot, kind, at, light, power)
	end
	for round = 0, 5 do
		local label = round .. "번째"
		hit(m, 1)
		lit = nil
		local starts, was, most = {}, false, 0
		local busy = round >= 3 -- 쉬지 않고 쏘는 중이면 보스의 번쩍임이 먼저 자리를 차지한다
		for frame = 1, 150 do
			if busy and frame % 6 == 0 then
				hit(m, 0.1)
			end
			m.sim:run(1 / 60)
			local white = 0
			for _, part in m.Workspace.ArrowToys:GetChildren() do
				local color = part.Color
				if part.Name == "StarTip" and part.Transparency < 1 and part.CFrame.Position.Y > -20 and part.Material.Name == "Neon" then
					-- 금빛보다 희고 눈에 띄게 큰 것
					if color.B > 0.45 and part.Size.Z > 4 then
						white = math.max(white, part.Size.Z)
					end
				elseif part.Name == "StarTip" and part.Transparency >= 0.45 and part.Transparency < 1 and lit == false then
					most = math.max(most, part.Size.Z / 0.9511)
				end
			end
			if white > 0 and not was then
				table.insert(starts, frame / 60)
			end
			was = white > 0
		end
		t.ok(lit ~= nil, label .. ": 터졌다")
		t.ok(#starts <= (if lit then 1 else 0), label .. ": 흰 빛 " .. #starts)
		t.ok(most <= 18.1, label .. ": 번쩍이지 못할 때의 크기 " .. most)
		print("        " .. label .. ": 번쩍임 " .. tostring(lit) .. ", 흰 빛 " .. #starts .. "번")
		m.sim:run(m.Config.Toy.rest + 3)
	end
end)

test("환생 40번의 큰 한 방: 별이 터진 뒤에 벽 줄과 탑이 무너진다", function(t)
	local m = visit(t, 40)
	local nova, now = nil, 0
	local old = m.ToyLook.moment
	m.ToyLook.moment = function(slot, kind, ...)
		if kind == "nova" then
			nova = now
		end
		return old(slot, kind, ...)
	end
	for round = 1, 3 do
		nova, now = nil, 0
		local before = m.Rubble.count(SLOT)
		hit(m, 1, true)
		local tower = nil
		for _ = 1, 200 do
			m.sim:run(1 / 60)
			now += 1 / 60
			if not nova then
				-- 터지기 전에는 스스로 뽑은 칸과 쌍둥이의 첫 별이 민 줄만 비어 있다.
				t.ok(before - m.Rubble.count(SLOT) <= 16, round .. "번째: 아직 안 무너졌다 " .. before - m.Rubble.count(SLOT))
			end
			tower = tower or (m.Rubble.toppling(SLOT) and now)
		end
		print(string.format("        %d번째: 별 %.2f초, 탑 %.2f초", round, nova or -1, tower or -1))
		t.ok(nova and tower and tower > nova + 0.15, round .. "번째: 별 다음에 탑")
		m.sim:run(m.Config.Toy.rest + 12)
	end
end)

test("PC: 태어나고 삼키고 터지는 별이 보스의 이름판에 가리지 않는다", function(t)
	local m = visit(t)
	t.ok(View.plated(m.view, Vector3.new(m.x, 62, m.L.WALL_Z + 3)), "성문 위는 이름판 뒤다")
	for round = 1, 3 do
		hit(m, 1)
		local hidden, all, worst = 0, 0, 0
		for _ = 1, 100 do
			m.sim:run(1 / 60)
			local behind, seen = 0, 0
			for _, part in m.Workspace.ArrowToys:GetChildren() do
				local at = part.CFrame.Position
				if (part.Name == "StarTip" or part.Name == "Lifted") and part.Transparency < 0.5 and at.Y > -20 then
					seen += 1
					behind += if View.plated(m.view, at) then 1 else 0
				end
			end
			hidden += behind
			all += seen
			worst = math.max(worst, if seen > 0 then behind / seen else 0)
		end
		print(string.format("        %d번째: 이름판에 가린 몫 %.3f, 가장 많이 가린 때 %.2f", round, hidden / all, worst))
		t.ok(hidden / all < 0.05, round .. "번째: " .. hidden / all)
		t.ok(worst < 0.35, round .. "번째, 가장 많이 가린 때: " .. worst)
		m.sim:run(m.Config.Toy.rest + 3)
	end
end)
