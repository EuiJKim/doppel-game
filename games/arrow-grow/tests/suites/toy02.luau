-- 2번 성의 철판: 다 함께 멎는 숨, 판마다 빠지는 벽, 동전처럼 도는 마지막 판. 옆 성의 장치와 겹칠 때.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

if not table.find(Toys.slots(), 2) then
	return
end

Check.group("2번 성의 철판")

local function visit(t, slot, rebirths, touch)
	local sim, client = Bot.start(t, { studio = false, client = { touch = touch } })
	local entry = Bot.entryOf(sim, client)
	entry.profile.rebirths = rebirths or 1
	entry.profile.kills[1] = 5
	for n = 1, 5 do
		entry.profile.owned[n] = true
		entry.profile.gates[n] = true
	end
	entry.profile.equipped = 2
	Bot.serverModule(sim, "PlayerService").sync(entry)
	local L, Config = Bot.layoutOf(client)
	local m = { sim = sim, client = client, L = L, Config = Config }
	function m.go(to)
		entry.session.bossHp[to] = 1e15
		local x, z = L.startPoint(to)
		client:moveTo(x, z)
		client:aimAt(Vector3.new(L.targetCenter(to, true)))
	end
	m.go(slot)
	sim:run(17) -- 환생 연출이 지나간다
	m.go(slot)
	sim:run(1)
	for _, name in { "StageView", "CastleToy", "ToyLook", "Rubble" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Workspace = client.world.dm:GetService("Workspace")
	return m
end

-- 그 성의 장치가 터진다. along 은 맞힌 자리(0 왼쪽 끝 ~ 1 오른쪽 끝). 없으면 왼쪽 벽의 가운데 판을 맞힌 것으로 한다.
local function burst(m, slot, finale, along, right)
	local box = m.L.toyBoxes(slot)[if right then 2 else 1]
	m.StageView.onHit({
		kind = 2,
		stage = slot,
		toy = 1,
		flag = false,
		finale = finale == true,
		hp = 1,
		maxHp = 2,
		golden = false,
		cells = 0,
		crit = false,
	}, Vector3.new(box.minX + (box.maxX - box.minX) * (along or 0.5), (box.minY + box.maxY) / 2, box.maxZ))
end

-- seconds 동안 한 프레임에 옮긴 파트의 수: 가장 많은 것과, 하나라도 옮긴 프레임의 수.
local function moving(m, seconds)
	local most, frames = 0, 0
	for _ = 1, seconds * 60 do
		m.sim:run(1 / 60)
		most = math.max(most, m.CastleToy.moved)
		frames += if m.CastleToy.moved > 0 then 1 else 0
	end
	return most, frames
end

test("1번이 터지고 무너진 뒤에도 다음 성의 장치가 들썩인다", function(t)
	for _, next in { 2, 5 } do -- 5번으로 가면 1번 성은 멀어져 아예 거두어진다
		local m = visit(t, 1)
		burst(m, 1)
		m.sim:run(0.8)
		m.StageView.collapse(1)
		m.sim:run(0.5)
		m.go(next)
		m.sim:run(2.6) -- 조용한 때가 지나간다
		local most, frames = moving(m, 3)
		print("        " .. next .. "번에서 3초: 움직인 프레임 " .. frames .. ", 옮긴 파트 " .. most)
		t.ok(m.CastleToy.ready(next), next .. "번이 서 있다")
		t.ok(frames > 20, next .. "번이 들썩인다 " .. frames)
	end
end)

test("서 있기만 할 때도 한 프레임에 30파트까지: 가만히, 옆 성으로 걸어가며", function(t)
	local m = visit(t, 2)
	local most, frames = moving(m, 12)
	print("        가만히 12초: 옮긴 파트 " .. most)
	t.ok(frames > 60, "들썩인다 " .. frames)
	t.ok(most <= m.Config.Toy.moving, "가만히 " .. most)
	for _, slot in { 1, 2, 3, 2 } do
		m.go(slot)
		most = moving(m, 4.3)
		print("        " .. slot .. "번으로: 옮긴 파트 " .. most)
		t.ok(most <= m.Config.Toy.moving, slot .. "번으로 " .. most)
	end
	-- 터진 성이 다시 솟는 동안
	burst(m, 2)
	m.sim:run(4)
	m.go(1)
	most = moving(m, 22)
	print("        2번이 다시 솟을 때: 옮긴 파트 " .. most)
	t.ok(most <= m.Config.Toy.moving, "다시 솟을 때 " .. most)
	t.ok(m.CastleToy.ready(2), "다시 섰다")
end)

test("벽을 치기 바로 앞에 모두가 0.2초 넘게 꼼짝 않는다", function(t)
	local m = visit(t, 2)
	for round = 1, 3 do
		local before = m.Rubble.count(2)
		burst(m, 2)
		local still, longest = 0, 0
		for _ = 1, 90 do
			m.sim:run(1 / 60)
			if m.Rubble.count(2) < before then
				break
			end
			still = if m.CastleToy.moved == 0 then still + 1 else 0
			longest = math.max(longest, still)
		end
		print(string.format("        %d번째: 멎은 시간 %.2f초", round, longest / 60))
		t.ok(longest >= 12, round .. "번째 " .. longest)
		m.sim:run(m.Config.Toy.rest + 6)
	end
end)

test("환생이 많은 사람의 큰 한 방: 여섯 판이 모두 벽을 부순 뒤에 벽 줄이 날아간다", function(t)
	for _, rebirths in { 40, 80 } do
		local m = visit(t, 2, rebirths)
		for round = 1, 3 do
			local now, hits, rows, empty = 0, 0, nil, 0
			local take, strike, moment = m.Rubble.take, m.Rubble.strike, m.ToyLook.moment
			m.Rubble.take = function(...)
				local cells = take(...)
				empty += if #cells == 0 then 1 else 0
				return cells
			end
			m.Rubble.strike = function(...)
				rows = rows or now
				return strike(...)
			end
			local finish = nil
			m.ToyLook.moment = function(slot, kind, ...)
				hits += if kind == "slam" or kind == "last" then 1 else 0
				finish = if kind == "last" then now else finish
				return moment(slot, kind, ...)
			end
			burst(m, 2, true)
			for _ = 1, 200 do
				m.sim:run(1 / 60)
				now += 1 / 60
			end
			m.Rubble.take, m.Rubble.strike, m.ToyLook.moment = take, strike, moment
			local label = "환생 " .. rebirths .. "번 " .. round .. "번째"
			print(string.format("        %s: 마지막 판 %.2f초, 벽 줄 %.2f초", label, finish or -1, rows or -1))
			t.eq(hits, 6, label .. ": 들이받은 판")
			t.eq(empty, 0, label .. ": 빈 벽을 친 판")
			t.ok(finish and rows and rows > finish and rows - finish < 0.4, label .. ": 마지막 판 바로 뒤에")
			m.sim:run(60)
		end
	end
end)

test("마지막 판이 땅에 닿을 때 튀지 않는다", function(t)
	local m = visit(t, 2)
	burst(m, 2)
	local landed = nil
	local moment = m.ToyLook.moment
	m.ToyLook.moment = function(slot, kind, ...)
		landed = landed or (kind == "last" and 0 or nil)
		return moment(slot, kind, ...)
	end
	local was, turns, drops = nil, {}, {}
	for _ = 1, 240 do
		m.sim:run(1 / 60)
		local plate = nil
		for _, part in m.Workspace.ArrowToys:GetChildren() do
			if
				landed
				and part.Name == "Plate"
				and part.CFrame.Position.Y > -50
				and math.abs(part.CFrame.Position.X - m.L.stageX(2)) < 40
			then
				plate = part
			end
		end
		if plate and was then
			local dot = math.clamp(plate.CFrame.UpVector:Dot(was.UpVector), -1, 1)
			table.insert(turns, math.deg(math.acos(dot)))
			table.insert(drops, plate.CFrame.Position.Y - was.Position.Y)
			t.ok(plate.CFrame.Position.Y > 0.3, "땅속으로 들어가지 않는다")
		end
		was = plate and plate.CFrame
	end
	m.ToyLook.moment = moment
	local most, jump = 0, 0
	for index = 1, #turns do
		most = math.max(most, turns[index])
		jump = math.max(jump, drops[index])
	end
	print(string.format("        한 프레임에 가장 많이 돈 각 %.0f도, 가장 많이 솟은 높이 %.2f", most, jump))
	t.ok(#turns > 40, "끝까지 보았다 " .. #turns)
	t.ok(most < 26, "한 프레임에 돈 각 " .. most)
	t.ok(jump < 0.9, "한 프레임에 솟은 높이 " .. jump)
end)

test("어느 판을 맞혀도 맞힌 판의 사슬이 먼저 끊기고, 판이 성문 앞으로 나오지 않는다", function(t)
	local m = visit(t, 2)
	local half = m.Config.Stages[2].gateW / 2
	for round, along in { 0.15, 0.5, 0.85, 0.15, 0.5, 0.85 } do
		local right = round > 3
		local label = (if right then "오른쪽 " else "왼쪽 ") .. along
		local plates = {}
		for _, part in m.Workspace.ArrowToys:GetChildren() do
			if part.Name == "Plate" and math.abs(part.CFrame.Position.X - m.L.stageX(2)) < 40 then
				table.insert(plates, { part = part, home = part.CFrame.Position })
			end
		end
		local box = m.L.toyBoxes(2)[if right then 2 else 1]
		local x = box.minX + (box.maxX - box.minX) * along
		burst(m, 2, false, along, right)
		local first, close = {}, math.huge -- 가장 먼저 움직인 판들(둘째와 셋째 모습은 양쪽에서 하나씩)
		for _ = 1, 200 do
			m.sim:run(1 / 60)
			if #first == 0 then
				for _, one in plates do
					if (one.part.CFrame.Position - one.home).Magnitude > 0.5 then
						table.insert(first, one.home.X)
					end
				end
			end
			for _, part in m.Workspace.ArrowToys:GetChildren() do
				local at = part.CFrame.Position
				if at.Y > -50 and at.Z > m.L.WALL_Z and math.abs(at.X - m.L.stageX(2)) < 40 then
					close = math.min(close, math.abs(at.X - m.L.stageX(2)))
				end
			end
		end
		print(string.format("        %s: 성문 가운데에서 가장 가까이 %.1f", label, close))
		local mine = false
		for _, at in first do
			mine = mine or math.abs(at - x) < 2
		end
		t.ok(mine and #first <= 2, label .. ": 맞힌 판이 먼저")
		t.ok(close > half, label .. ": 성문 앞 " .. close)
		m.sim:run(m.Config.Toy.rest + 8)
	end
end)
