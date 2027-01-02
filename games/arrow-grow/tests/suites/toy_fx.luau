-- 성의 장치의 그림: 조짐 → 터짐 → 쌓임의 차례, 볼 때마다 다른 모습, 남는 무더기, 옮기는 파트의 한도, 단계마다 다른 소리.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

Check.group("성의 장치: 그림과 소리")

local function visit(t, slot, options)
	options = options or {}
	local sim, client = Bot.start(t, { studio = false, client = { touch = options.touch } })
	local entry = Bot.entryOf(sim, client)
	entry.profile.rebirths = options.rebirths or 1
	entry.profile.kills[1] = 5
	for n = 1, slot do
		entry.profile.owned[n] = true
		entry.profile.gates[n] = true
	end
	entry.profile.equipped = slot
	entry.session.bossHp[slot] = 1e15
	Bot.serverModule(sim, "PlayerService").sync(entry)
	local L = Bot.layoutOf(client)
	local x, z = L.startPoint(slot)
	client:moveTo(x, z)
	client:aimAt(Vector3.new(L.targetCenter(slot, true)))
	sim:run(17) -- 환생 수가 오른 것을 보고 환생 연출이 한 번 지나간다
	client:moveTo(x, z)
	sim:run(1)
	local m = { sim = sim, client = client, slot = slot, x = L.stageX(slot), L = L }
	for _, name in { "StageView", "CastleToy", "ToyLook", "Rubble", "Sfx", "DebrisPool", "ArrowFx" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Config = client:require("ReplicatedStorage.Shared.Config")
	m.Workspace = client.world.dm:GetService("Workspace")
	return m
end

-- 보스를 맞혀 장치가 터진다. from 을 주면 장치를 직접 맞힌 것이다.
local function burst(m, options)
	options = options or {}
	local point = options.point or Vector3.new(m.L.targetCenter(m.slot, true))
	m.StageView.onHit({
		kind = 2,
		stage = m.slot,
		toy = 1,
		flag = false,
		finale = options.finale == true,
		hp = 1,
		maxHp = 2,
		golden = false,
		cells = 0,
		crit = false,
	}, point)
end

-- 불린 순간과 그때를 적는다.
local function listen(m)
	local seen = {}
	local old = m.ToyLook.moment
	m.ToyLook.moment = function(slot, kind, at, light, power)
		table.insert(seen, { kind = kind, at = m.sim.engine.sched.now, x = at.Position.X - m.x, light = light })
		return old(slot, kind, at, light, power)
	end
	return seen
end

local function kinds(seen)
	local out = {}
	for _, one in seen do
		if out[#out] ~= one.kind then
			table.insert(out, one.kind)
		end
	end
	return table.concat(out, " ")
end

test("조짐이 먼저 보이고, 벽은 그 뒤에 부서지고, 2.5초 안에 끝난다. 세 번 모두 모습이 다르다", function(t)
	for _, slot in Toys.slots() do
		local m = visit(t, slot)
		local seen, info = listen(m), Toys.info(m.client, slot)
		local looks = {}
		for round = 1, 3 do
			table.clear(seen)
			local before, began = m.Rubble.count(slot), m.sim.engine.sched.now
			burst(m)
			local broke, most = nil, 0
			for _ = 1, 180 do
				m.sim:run(1 / 60)
				most = math.max(most, m.CastleToy.moved)
				if not broke and m.Rubble.count(slot) < before then
					broke = m.sim.engine.sched.now
				end
			end
			local label = slot .. "번 " .. round .. "번째"
			t.eq(seen[1].kind, info.omen, label .. ": 조짐이 먼저")
			t.ok(broke and broke - began > 0.3, label .. ": 벽은 조짐 뒤에 " .. tostring(broke and broke - began))
			t.eq(seen[#seen].kind, info.finish, label .. ": 마지막이 가장 크다")
			t.ok(seen[#seen].at - began < 2.5, label .. ": 끝난 때 " .. seen[#seen].at - began)
			t.ok(most <= m.Config.Toy.moving, label .. ": 옮긴 파트 " .. most)
			local look = {}
			for _, one in seen do
				table.insert(look, string.format("%s%d@%d", one.kind, math.floor(one.x + 0.5), math.floor((one.at - began) * 20 + 0.5)))
			end
			looks[table.concat(look, " ")] = true
			print("        " .. label .. ": " .. kinds(seen) .. ", 옮긴 파트 " .. most)
			m.sim:run(m.Config.Toy.rest + 1)
			t.ok(m.CastleToy.ready(slot), label .. ": 다시 섰다")
		end
		local different = 0
		for _ in looks do
			different += 1
		end
		t.eq(different, 3, slot .. "번: 세 번이 모두 다르다")
	end
end)

test("부순 자리에 무더기가 남았다가, 벽이 다시 차기 전에 사라진다. 성문 앞은 비어 있다", function(t)
	for _, slot in Toys.slots() do
		local m = visit(t, slot, { rebirths = 80 })
		burst(m)
		m.sim:run(4)
		local heap = m.Workspace.ArrowHeap
		local half = m.Config.Stages[slot].gateW / 2
		local lying, blocked = 0, 0
		for _, part in heap:GetChildren() do
			local at = part.CFrame.Position
			if at.Y > -10 and part.Transparency < 1 then
				lying += 1
				t.ok(not part.CanCollide and not part.CanQuery, slot .. "번: 부딪히지도 겨눠지지도 않는다")
				if math.abs(at.X - m.x) < half and at.Z > m.L.WALL_Z then
					blocked += 1
				end
				t.ok(at.Y < 20 or at.Z < m.L.WALL_Z - 15, slot .. "번: 허공에 뜬 것이 없다 " .. at.Y)
			end
		end
		t.ok(lying >= 8, slot .. "번: 남은 덩이 " .. lying)
		t.eq(blocked, 0, slot .. "번: 성문 앞")
		t.eq(m.CastleToy.moved, 0, slot .. "번: 누운 것은 옮기지 않는다")
		m.sim:run(m.Config.Toy.rest - 4)
		t.eq(m.ToyLook.heap(slot), 0, slot .. "번: 다 사라졌다")
		-- 되풀이해도 파트가 늘기만 하지 않는다
		local made = #heap:GetChildren()
		for _ = 1, 3 do
			m.sim:run(5)
			burst(m)
			m.sim:run(22)
		end
		t.ok(#heap:GetChildren() <= made + 14, slot .. "번: 파트를 돌려 쓴다 " .. made .. " → " .. #heap:GetChildren())
		-- 성이 무너지면 무더기도 바로 가라앉는다
		m.sim:run(5)
		burst(m)
		m.sim:run(3)
		m.StageView.collapse(slot)
		m.sim:run(2)
		t.eq(m.ToyLook.heap(slot), 0, slot .. "번: 성과 함께 사라졌다")
	end
end)

test("휴대전화: 환생 80번의 큰 한 방과 겹쳐도 한 프레임에 옮기는 파트가 200을 넘지 않는다", function(t)
	for _, slot in Toys.slots() do
		local m = visit(t, slot, { rebirths = 80, touch = true })
		burst(m, { finale = true })
		local most, chips = 0, 0
		for _ = 1, 240 do
			m.client.world.stats.bulkMoved = 0
			m.sim:run(1 / 60)
			most = math.max(most, m.client.world.stats.bulkMoved or 0)
			chips = math.max(chips, m.DebrisPool.active())
		end
		print("        " .. slot .. "번: 옮긴 파트 " .. most .. ", 파편 " .. chips)
		t.ok(most > 20 and most < 200, slot .. "번: " .. most)
		t.ok(chips <= 40, slot .. "번 파편 " .. chips)
	end
end)

test("조짐, 터짐, 쌓임의 소리가 서로 다르다", function(t)
	for _, slot in Toys.slots() do
		local m = visit(t, slot)
		local info = Toys.info(m.client, slot)
		local heard, now = {}, {}
		local old = m.Sfx.play
		m.Sfx.play = function(name, pitch, volume)
			now[name .. tostring(pitch)] = true
			return old(name, pitch, volume)
		end
		local moment = m.ToyLook.moment
		m.ToyLook.moment = function(...)
			local _, kind = ...
			now = heard[kind] or {} -- 통 여섯의 심지는 첫 통만 소리를 낸다
			moment(...)
			heard[kind] = now
		end
		burst(m)
		m.sim:run(3)
		for _, kind in { info.omen, info.finish } do
			t.ok(heard[kind] and next(heard[kind]) ~= nil, slot .. "번 " .. kind .. ": 소리가 난다")
		end
		for name in heard[info.omen] do
			t.ok(not heard[info.finish][name], slot .. "번: 조짐과 끝의 소리가 다르다")
		end
	end
end)

test("찬 만큼 겉모습이 바뀐다", function(t)
	for _, slot in Toys.slots() do
		local m = visit(t, slot)
		local function look()
			local out = {}
			for _, part in m.Workspace.ArrowToys:GetChildren() do
				local size, color = part.Size, part.Color
				table.insert(
					out,
					string.format(
						"%s %.2f %s %.1f %.1f %.1f %.2f %.2f %.2f",
						part.Name,
						part.Transparency,
						part.Material.Name,
						size.X,
						size.Y,
						size.Z,
						color.R,
						color.G,
						color.B
					)
				)
			end
			return table.concat(out, " ")
		end
		local function fill(share)
			m.StageView.onHit({
				kind = 2,
				stage = slot,
				toy = share,
				flag = false,
				finale = false,
				hp = 1,
				maxHp = 2,
				golden = false,
				cells = 0,
				crit = false,
			}, Vector3.new(m.L.targetCenter(slot, true)))
			m.sim:run(0.1)
			return look()
		end
		local empty, most = look(), fill(0.95)
		t.ok(empty ~= "" and empty ~= most, slot .. "번: 겉모습이 바뀐다")
	end
end)

test("쌍둥이 한 방: 둘째가 먼저 벽을 비우지 않는다. 나무가 부순 뒤에 첫째, 그 뒤에 둘째", function(t)
	for _, rebirths in { 20, 80 } do
		local m = visit(t, 5, { rebirths = rebirths })
		local seen = {}
		local sweep, strike = m.Rubble.sweep, m.Rubble.strike
		m.Rubble.sweep = function(...)
			local broken = sweep(...)
			table.insert(seen, { "sweep", broken })
			return broken
		end
		m.Rubble.strike = function(...)
			local broken = strike(...)
			table.insert(seen, { "strike", broken })
			return broken
		end
		burst(m, { finale = true })
		m.sim:run(0.7)
		m.StageView.onHit({
			kind = 2,
			stage = 5,
			flag = false,
			finale = true,
			hp = 1,
			maxHp = 2,
			golden = false,
			cells = 0,
			crit = false,
		}, Vector3.new(m.L.targetCenter(5, true)))
		m.sim:run(3)
		local first, strikes, swept = nil, 0, 0
		for index, one in seen do
			if one[1] == "strike" then
				first = first or index
				strikes += 1
			elseif not first then
				swept += one[2]
			end
		end
		t.ok(swept > 0, rebirths .. "번: 나무가 먼저 부순다 " .. swept)
		t.eq(strikes, 2, rebirths .. "번: 큰 한 방도 둘 다")
		t.eq(m.sim:errors(), {}, "오류 없음")
	end
end)
