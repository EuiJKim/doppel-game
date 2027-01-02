-- 새 화살·새 보스(beyond)와 성의 장치(toy)가 만날 때.
--   새 보스는 10번 자리에만 선다. 그래서 실제로 만나는 것은 둘이다:
--     (1) 11~20번 화살을 들고 장치가 있는 성에 들른 사람의 부서지는 조각 + 장치, (2) 10번 자리의 새 보스 + 큰 한 방의 벽 조각.
--   깊은 성에도 다른 장치를 세울 때를 위해, (3) 새 보스의 윤곽을 1~9번 성의 크기로 줄여 그 자리에 세워도 본다(어림).

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")
local View = require("../harness/View")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

Check.group("새 보스와 성의 장치가 만날 때")

local FIRST, LAST = 11, 20
local TOYS = Toys.slots()
local TEN = table.find(TOYS, 10)
if TEN then
	table.remove(TOYS, TEN) -- 10번 자리는 아래의 시험이 따로 본다
end
local COVERS = { "ArrowToys", "ArrowHeap", "ArrowDebris", "ArrowRubble" }

-- slot 번 자리에 tier 번 화살을 들고 선다. 10번 자리면 tier 번 성이 선다.
local function visit(t, slot, tier, touch)
	local sim, client = Bot.start(t, { studio = false, client = { touch = touch } })
	local entry = Bot.entryOf(sim, client)
	local p = entry.profile
	p.rebirths, p.kills[1] = 80, 5
	for n = 1, 10 do
		p.owned[n], p.gates[n] = true, true
	end
	p.tier, p.best, p.equipped = tier, tier, tier
	if slot == 10 then
		p.tierGate = tier
		local Rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules")
		assert(Rules.goStage(p, entry.session, tier))
	end
	entry.session.bossHp[slot] = 1e300
	Bot.serverModule(sim, "PlayerService").sync(entry)
	local L, Config = Bot.layoutOf(client)
	local x, z = L.startPoint(slot)
	client:moveTo(x, z)
	sim:run(17) -- 환생 연출이 지나간다
	client:moveTo(x, z)
	client:aimAt(Vector3.new(L.targetCenter(slot, true)))
	sim:run(1)
	local m = { sim = sim, client = client, slot = slot, tier = tier, x = L.stageX(slot), L = L, Config = Config }
	for _, name in { "StageView", "CastleToy", "ToyLook", "Rubble", "ArrowFx", "DebrisPool", "BossBuilder" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Formulas = client:require("ReplicatedStorage.Shared.Formulas")
	m.Workspace = client.world.dm:GetService("Workspace")
	m.stage = if slot == 10 then tier else slot
	m.view = View.new(L, Config, slot)
	return m
end

local function inside(m, names)
	local out = {}
	for _, name in names do
		local folder = m.Workspace:FindFirstChild(name)
		if folder then
			for _, part in folder:GetDescendants() do
				if part:IsA("BasePart") then
					table.insert(out, part)
				end
			end
		end
	end
	return out
end

-- n번 보스의 윤곽(키를 1로 본 왼쪽, 오른쪽, 위). 얇은 수염이나 바늘까지 모두 든다.
local function extents(m, n)
	local model, _, rig = m.BossBuilder.build(n, false)
	local h = m.Formulas.stageDef(n).bossH
	local left, right, top = 0, 0, 0
	for index, item in rig.parts do
		if index > 1 then
			for _, a in { -0.5, 0.5 } do
				for _, b in { -0.5, 0.5 } do
					for _, c in { -0.5, 0.5 } do
						local size = item.part.Size
						local p = item.cf * Vector3.new(size.X * a, size.Y * b, size.Z * c)
						left, right, top = math.min(left, p.X / h), math.max(right, p.X / h), math.max(top, p.Y / h)
					end
				end
			end
		end
	end
	model:Destroy()
	return left, right, top
end

-- 그 윤곽을 이 자리의 보스 키에 맞춰 세운 상자.
local function boxOf(m, left, right, top)
	local box = m.L.bossBox(m.slot)
	local h = box.maxY - box.minY
	return { minX = m.x + left * h, maxX = m.x + right * h, minY = 0, maxY = top * h, minZ = box.minZ, maxZ = box.maxZ }
end

local function strike(m, finale)
	m.StageView.onHit({
		kind = 2,
		stage = m.stage,
		toy = if m.CastleToy.has(m.slot) then 1 else nil,
		flag = false,
		finale = finale,
		hp = 1,
		maxHp = 2,
		golden = false,
		cells = 2,
		crit = false,
	}, Vector3.new(m.L.targetCenter(m.slot, true)))
end

-- 큰 한 방이 떨어지고(0.6초 뒤 닿는다) 그동안에도 화살이 쏟아진다. 프레임마다 see 를 부른다. 가장 많이 옮긴 파트 수를 돌려준다.
local function storm(m, see)
	local aim = Vector3.new(m.L.targetCenter(m.slot, true))
	local bow = m.client:position() + Vector3.new(1, 1.5, -1.5)
	local stats, most = m.client.world.stats, 0
	m.ArrowFx.finale(bow, aim, m.tier, "default", m.stage, 0.6)
	for frame = 1, 270 do
		if frame % 8 == 1 and frame < 150 then
			m.ArrowFx.volley(bow, aim, m.tier, "default", 6, true, m.stage)
		end
		if frame == 37 then
			strike(m, true)
		end
		local before = stats.bulkMoved or 0
		m.sim:run(1 / 60)
		most = math.max(most, (stats.bulkMoved or 0) - before)
		if see and frame >= 36 and frame % 2 == 0 then
			see() -- 닿은 뒤부터 두 프레임에 한 번(1/30초)
		end
	end
	return most
end

-- 상자마다 반쯤(4할 넘게) 가린 채로 가장 오래 이어진 시간을 잰다.
local function watcher(m, boxes)
	local now, longest = {}, {}
	for key in boxes do
		now[key], longest[key] = 0, 0
	end
	return function()
		local parts = inside(m, COVERS)
		for key, box in boxes do
			if View.covered(m.view, parts, box) > 0.4 then
				now[key] += 1 / 30
				longest[key] = math.max(longest[key], now[key])
			else
				now[key] = 0
			end
		end
	end,
		longest
end

for _, slot in TOYS do
	test(slot .. "번 성의 장치 + 11~20번 화살: 한 프레임 파트 200 아래, 보스를 가리는 때 0.5초 아래", function(t)
		local worst, cover = 0, 0
		local each = {}
		for tier = FIRST, LAST do
			-- 조각은 무작위로 흩어진다. 한도를 넘으면 두 번 더 재어 셋의 가운데 값으로 본다.
			local function once(): number
				local m = visit(t, slot, tier, true)
				local see, longest = watcher(m, { own = m.L.bossBox(slot) })
				local most = storm(m, see)
				worst = math.max(worst, most)
				t.ok(most > 20 and most < 200, tier .. "번 화살: 옮긴 파트 " .. most)
				t.ok(m.DebrisPool.active() <= 40, tier .. "번 화살: 파편 " .. m.DebrisPool.active())
				return longest.own
			end
			local own = once()
			if own >= 0.5 then
				local all = { own, once(), once() }
				table.sort(all)
				own = all[2]
			end
			cover = math.max(cover, own)
			table.insert(each, string.format("%d번 %.2f", tier, own))
			t.ok(own < 0.5, string.format("%d번 화살: 가린 시간 %.2f초", tier, own))
		end
		print("        " .. table.concat(each, ", "))
		print(string.format("        %d번 성: 옮긴 파트 가장 많을 때 %d, 보스를 가린 시간 %.2f초", slot, worst, cover))
	end)
end

test("10번 자리의 새 보스: 환생 80번의 큰 한 방에도 가리는 때 0.5초 아래", function(t)
	for n = FIRST, LAST do
		local m = visit(t, 10, n, true)
		t.eq(m.client:state().session.deep, n, "새 성이 섰다")
		local left, right, top = extents(m, n)
		local see, longest = watcher(m, { real = boxOf(m, left, right, top) })
		local most = 0
		for _ = 1, 2 do
			most = math.max(most, storm(m, see))
			m.sim:run(20)
		end
		print(
			string.format(
				"        %d번: 폭 %.2f~%.2f, 높이 %.2f, 가린 시간 %.2f초, 옮긴 파트 %d",
				n,
				left,
				right,
				top,
				longest.real,
				most
			)
		)
		t.ok(longest.real < 0.5, n .. "번 보스: 가린 시간 " .. longest.real)
		t.ok(most < 200, n .. "번: 옮긴 파트 " .. most)
	end
end)

for _, slot in TOYS do
	test("어림: 새 보스가 " .. slot .. "번 장치 앞에 선다면 가리는 때와 발 앞에 쌓이는 것", function(t)
		local m = visit(t, slot, slot, false)
		local boxes, sides = {}, {}
		for n = FIRST, LAST do
			local left, right, top = extents(m, n)
			boxes[n] = boxOf(m, left, right, top)
			sides[n] = 0
		end
		local see, longest = watcher(m, boxes)
		for _ = 1, 3 do
			storm(m, see)
			for _, part in inside(m, { "ArrowHeap" }) do
				local at, half = part.CFrame.Position, math.max(part.Size.X, part.Size.Z) / 2
				if part.Name ~= "Shade" and part.Transparency < 1 and at.Y > -10 and at.Z > m.L.WALL_Z then
					for n, box in boxes do
						if at.X + half > box.minX and at.X - half < box.maxX then
							sides[n] = math.max(sides[n], math.min(at.X + half - box.minX, box.maxX - at.X + half))
						end
					end
				end
			end
			m.sim:run(m.Config.Toy.rest + 2)
		end
		for n = FIRST, LAST do
			print(
				string.format(
					"        %d번 장치 앞 %d번 보스: 가린 시간 %.2f초, 쌓인 것이 발 앞으로 %.1f",
					slot,
					n,
					longest[n],
					sides[n]
				)
			)
			t.ok(longest[n] < 0.5, string.format("%d번 장치, %d번 보스: %.2f초", slot, n, longest[n]))
		end
	end)
end

test("깊은 성의 몸통·재질·장치의 짝은 120번까지 되풀이되지 않는다(문서의 말과 같다)", function(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local Formulas = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Formulas")
	local Config = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Config")
	local Beyond = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Beyond")
	local seen = {}
	for n = FIRST, Config.MAX_STAGE do
		local body, finish = Formulas.look(n)
		local toy = Beyond.toy(n)
		t.ok(toy >= 6 and toy <= 10 and toy ~= Beyond.toy(n + 1), n .. "번의 장치: 바로 앞 성과 다르다")
		local key = body .. "/" .. finish .. "/" .. toy
		t.ok(not seen[key], n .. "번의 짝")
		seen[key] = true
	end
	t.ok(string.find(Formulas.stageDef(34).bossName, "불"), "34번은 불의 성")
	t.ok(string.find(Formulas.stageDef(61).bossName, "은하"), "61번은 은하의 성")
end)
