-- 8번 성의 묶인 구름: 떨어지는 조각이 공중에서 사라지지 않는가, 맞힌 구름부터 터지는가, 큰 한 방의 차례가 맞는가.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

if not table.find(Toys.slots(), 8) then
	return
end

Check.group("8번 성의 묶인 구름")

local function visit(t, rebirths, touch)
	local sim, client = Bot.start(t, { studio = false, client = { touch = touch } })
	local entry = Bot.entryOf(sim, client)
	entry.profile.rebirths = rebirths
	entry.profile.kills[1] = 5
	for n = 1, 8 do
		entry.profile.owned[n] = true
		entry.profile.gates[n] = true
	end
	entry.profile.equipped = 8
	entry.session.bossHp[8] = 1e15
	Bot.serverModule(sim, "PlayerService").sync(entry)
	local L, Config = Bot.layoutOf(client)
	local x, z = L.startPoint(8)
	client:moveTo(x, z)
	sim:run(17) -- 환생 연출이 지나간다
	client:moveTo(x, z)
	client:aimAt(Vector3.new(L.targetCenter(8, true)))
	sim:run(1)
	local m = { sim = sim, client = client, L = L, Config = Config, x = L.stageX(8) }
	for _, name in { "StageView", "CastleToy", "ToyLook", "Rubble", "DebrisPool" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Workspace = client.world.dm:GetService("Workspace")
	return m
end

-- 성 가운데에서 x, 땅에서 y 만큼 떨어진 구름을 맞힌다.
local function hit(m, x, y, finale)
	m.StageView.onHit({
		kind = 2,
		stage = 8,
		toy = 1,
		flag = false,
		finale = finale == true,
		hp = 1,
		maxHp = 2,
		golden = false,
		cells = 0,
		crit = false,
	}, Vector3.new(m.x + x, y, m.L.WALL_Z + 3))
end

-- 순간이 불릴 때마다 each(kind, at) 를 부른다.
local function listen(m, each)
	local old = m.ToyLook.moment
	m.ToyLook.moment = function(slot, kind, at, ...)
		each(kind, at)
		return old(slot, kind, at, ...)
	end
end

test("떨어지는 조각이 공중에서 사라지지 않는다: 휴대전화와 PC, 세 모습", function(t)
	for _, touch in { true, false } do
		local m = visit(t, 1, touch)
		for round = 1, 3 do
			hit(m, 35, 24.5)
			local was, lost, most = {}, 0, 0
			for _ = 1, 200 do
				m.sim:run(1 / 60)
				local folder = m.Workspace:FindFirstChild("ArrowDebris")
				for _, part in if folder then folder:GetChildren() else {} do
					local at = part.CFrame.Position
					local before = was[part]
					if before and before.Y > 4 and (at - before).Magnitude > 7 then
						lost += 1
					end
					was[part] = at
				end
				most = math.max(most, m.DebrisPool.active())
			end
			local label = (if touch then "휴대전화 " else "PC ") .. round .. "번째"
			print("        " .. label .. ": 사라진 조각 " .. lost .. ", 파편 " .. most)
			t.eq(lost, 0, label .. ": 공중에서 사라진 조각")
			m.sim:run(m.Config.Toy.rest + 12)
		end
	end
end)

test("노려 맞힌 구름이 세 모습 모두에서 가장 먼저 터진다", function(t)
	local m = visit(t, 1)
	local first = nil
	listen(m, function(kind)
		if kind == "pop" and not first then
			-- 터지는 순간에는 아직 떠 있다. 별로 바뀌는 구름을 다음 프레임에 찾는다.
			first = true
		end
	end)
	local colors = { [34.2] = 2, [35] = 4, [-24] = 1, [-25] = 3 }
	for round, spot in { { 35, 24.5 }, { 35, 24.5 }, { -24, 14 }, { 34.2, 12.5 }, { -25, 26 }, { 34.2, 12.5 } } do
		first = nil
		-- 세운 차례대로 구름마다 파트 셋이다.
		local clouds = {}
		for _, part in m.Workspace.ArrowToys:GetChildren() do
			if part.Name == "Cloud" and part.CFrame.Position.Y > -50 then
				table.insert(clouds, part)
			end
		end
		t.eq(#clouds, 16, "구름 여덟")
		local want, gap = nil, math.huge
		for _, part in clouds do
			local far = (part.CFrame.Position - Vector3.new(m.x + spot[1], spot[2], m.L.WALL_Z + 2.2)).Magnitude
			if far < gap then
				want, gap = part, far
			end
		end
		hit(m, spot[1], spot[2])
		local popped = nil
		for _ = 1, 150 do
			m.sim:run(1 / 60)
			if first then
				for _, part in clouds do
					if part.Name == "Star" then
						popped = popped or {}
						popped[part] = true
					end
				end
				break
			end
		end
		t.ok(popped and popped[want], round .. "번째: 맞힌 구름(" .. colors[spot[1]] .. ")이 먼저")
		m.sim:run(m.Config.Toy.rest + 15)
	end
end)

test("환생한 사람의 큰 한 방: 구름이 먼저 다 터지고, 그 마지막에 벽 줄과 탑이 이어진다", function(t)
	for _, rebirths in { 20, 80 } do
		local m = visit(t, rebirths)
		for round = 1, 3 do
			local now, pop, boom, row = 0, nil, nil, nil
			local strike = m.Rubble.strike
			m.Rubble.strike = function(...)
				row = row or now
				return strike(...)
			end
			listen(m, function(kind)
				if kind == "pop" then
					pop = pop or now
				elseif kind == "boom" then
					boom = boom or now
				end
			end)
			hit(m, 35, 24.5, true)
			local most = 0
			for frame = 1, 180 do
				now = frame / 60
				m.sim:run(1 / 60)
				most = math.max(most, m.CastleToy.moved)
			end
			m.Rubble.strike = strike
			local label = "환생 " .. rebirths .. "번 " .. round .. "번째"
			print(
				string.format(
					"        %s: 첫 퐁 %.2f초, 마지막 %.2f초, 벽 줄 %.2f초, 옮긴 파트 %d",
					label,
					pop or -1,
					boom or -1,
					row or -1,
					most
				)
			)
			t.ok(most <= m.Config.Toy.moving, label .. ": 옮긴 파트 " .. most)
			t.ok(pop and boom and row, label .. ": 셋 다 있다")
			t.ok(pop < boom and boom <= row + 1 / 60, label .. ": 구름이 먼저")
			t.ok(row - boom < 0.15, label .. ": 바로 이어진다")
			m.sim:run(60)
		end
	end
end)
