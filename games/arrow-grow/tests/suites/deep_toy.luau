-- 10번 자리의 깊은 성(11번부터)에서는 번호마다 6~10번의 장치가 돌아가며 선다(Beyond.toy).
--   빌려 온 장치가 10번 자리의 성문과 넓은 새 보스 앞에서도 같은 약속을 지키는가,
--   열 성을 차례로 지나가고, 무너지고, 번호가 바뀌고, 환생할 때 남는 파트가 없는가.

local process = require("@lune/process")

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")
local View = require("../harness/View")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

Check.group("성을 지나가며 바뀌는 장치")

local TEN = 10

-- 모든 성이 열린 사람. stage 번 성 앞에 선다.
local function visit(t, stage, options)
	options = options or {}
	local sim, client = Bot.start(t, { studio = false, client = { touch = options.touch } })
	local entry = Bot.entryOf(sim, client)
	local p = entry.profile
	p.rebirths, p.kills[1] = options.rebirths or 1, 5
	for n = 1, TEN do
		p.owned[n], p.gates[n] = true, true
	end
	p.tier, p.best, p.equipped = math.max(TEN, stage), math.max(TEN, stage), math.max(TEN, stage)
	p.tierGate = p.tier
	local m = { sim = sim, client = client, entry = entry }
	if stage > TEN then
		local Rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules")
		assert(Rules.goStage(p, entry.session, stage))
	end
	Bot.serverModule(sim, "PlayerService").sync(entry)
	m.L, m.Config = Bot.layoutOf(client)
	for _, name in { "StageView", "CastleToy", "ToyLook", "Rubble", "DebrisPool", "BossBuilder", "SlotSkin" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Beyond = client:require("ReplicatedStorage.Shared.Beyond")
	m.Formulas = client:require("ReplicatedStorage.Shared.Formulas")
	m.Workspace = client.world.dm:GetService("Workspace")
	return m
end

local function stand(m, slot, seconds)
	local x, z = m.L.startPoint(slot)
	m.slot, m.x = slot, m.L.stageX(slot)
	m.view = View.new(m.L, m.Config, slot)
	m.client:moveTo(x, z)
	m.client:aimAt(Vector3.new(m.L.targetCenter(slot, true)))
	m.sim:run(seconds)
end

local function burst(m, stage, side, finale)
	local boxes = m.L.toyBoxes(m.slot)
	local box = boxes[if side < 0 then 1 else #boxes]
	m.StageView.onHit(
		{
			kind = 2,
			stage = stage,
			toy = 1,
			flag = false,
			finale = finale == true,
			hp = 1,
			maxHp = 2,
			golden = false,
			cells = 0,
			crit = false,
		},
		if side ~= 0
			then Vector3.new((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2, box.maxZ)
			else Vector3.new(m.L.targetCenter(m.slot, true))
	)
end

-- 폴더에 보이게 남은 파트. near 를 주면 그 성 둘레만 센다.
local function left(m, name, near)
	local out = {}
	local folder = m.Workspace:FindFirstChild(name)
	for _, part in if folder then folder:GetDescendants() else {} do
		if
			part:IsA("BasePart")
			and part.Transparency < 1
			and part.CFrame.Position.Y > -50
			and (not near or math.abs(part.CFrame.Position.X - m.L.stageX(near)) < m.Config.Stages[near].castleW / 2 + 15)
		then
			table.insert(out, part)
		end
	end
	return out
end

-- n번 보스의 윤곽을 그 자리에 세운 상자.
local function bossOf(m, n)
	local model, _, rig = m.BossBuilder.build(n, false)
	local a, b, top = 0, 0, 0
	for index, item in rig.parts do
		if index > 1 then
			for _, i in { -0.5, 0.5 } do
				for _, j in { -0.5, 0.5 } do
					for _, k in { -0.5, 0.5 } do
						local size = item.part.Size
						local p = item.cf * Vector3.new(size.X * i, size.Y * j, size.Z * k)
						a, b, top = math.min(a, p.X), math.max(b, p.X), math.max(top, p.Y)
					end
				end
			end
		end
	end
	model:Destroy()
	local box = m.L.bossBox(m.slot)
	return { minX = m.x + a, maxX = m.x + b, minY = 0, maxY = top, minZ = box.minZ, maxZ = box.maxZ }
end

local only = tonumber(process.env.DEEP or "") -- DEEP=12 처럼 하나만 볼 때. 1~10번 성도 볼 수 있다

for _, kind in { "PC", "휴대전화" } do
	test(kind .. ": 빌려 온 장치도 10번 자리에서 같은 약속을 지킨다(11~15번, 세 모습)", function(t)
		for _, stage in if only then { only } else { 11, 12, 13, 14, 15 } do
			local slot = math.min(stage, TEN)
			local m = visit(t, stage, { touch = kind ~= "PC" })
			stand(m, slot, 18)
			local number = if stage > TEN then m.Beyond.toy(stage) else stage
			if not Toys.filled(number) or (process.env.TOY and not table.find(Toys.slots(), number)) then
				continue
			end
			local info = Toys.info(m.client, number)
			local boss = bossOf(m, stage)
			local half, gateH = m.Config.Stages[slot].gateW / 2, m.Config.Stages[slot].gateH
			local screens = if kind == "PC" then { View.SCREENS[1] } else { View.SCREENS[2], View.SCREENS[3] }
			for round = 1, 3 do
				local label = string.format("%s %d번 성의 %d번 장치 %d번째", kind, stage, number, round)
				t.ok(m.CastleToy.ready(slot), label .. ": 서 있다")
				local before, began = m.Rubble.count(slot), m.sim.engine.sched.now
				local seen, last = {}, nil
				local old = m.ToyLook.moment
				m.ToyLook.moment = function(at, name, ...)
					if at == slot then
						table.insert(seen, name)
						last = m.sim.engine.sched.now - began
					end
					return old(at, name, ...)
				end
				t.ok(#left(m, "ArrowToys", slot) <= 24, label .. ": 서 있는 파트 " .. #left(m, "ArrowToys", slot))
				burst(m, stage, if round % 2 == 0 then 1 else -1)
				local most, chips, gate, cover, longest, broke = 0, 0, 0, 0, 0, nil
				local shares = {}
				for frame = 1, 240 do
					m.sim:run(1 / 60)
					most, chips = math.max(most, m.CastleToy.moved), math.max(chips, m.DebrisPool.active())
					if not broke and m.Rubble.count(slot) < before then
						broke = m.sim.engine.sched.now - began
					end
					local covers = false
					for _, part in left(m, "ArrowToys", slot) do
						local at = part.CFrame.Position
						covers = covers or (at.Y < gateH and at.Z > m.L.WALL_Z and math.abs(at.X - m.x) < half)
					end
					gate += if covers then 1 else 0
					if frame % 2 == 0 then
						continue -- 느린 셈은 두 프레임에 한 번
					end
					local all = {}
					for _, name in { "ArrowToys", "ArrowHeap", "ArrowDebris", "ArrowRubble" } do
						table.move(left(m, name, slot), 1, 1e4, #all + 1, all)
					end
					cover = if View.covered(m.view, all, boss) > 0.4 then cover + 1 / 30 else 0
					longest = math.max(longest, cover)
					if frame % 6 == 1 and seen[#seen] ~= info.finish then
						for index, screen in screens do
							local share, any = View.share(m.view, left(m, "ArrowToys", slot), screen[2])
							if any then
								shares[index] = shares[index] or {}
								table.insert(shares[index], share)
							end
						end
					end
				end
				m.ToyLook.moment = old
				local fell = before - m.Rubble.count(slot)
				local heap, blocked = left(m, "ArrowHeap", slot), 0
				for _, part in heap do
					local at = part.CFrame.Position
					blocked += if math.abs(at.X - m.x) < half and at.Z > m.L.WALL_Z then 1 else 0
				end
				local low = 1
				for index, list in shares do
					local sum = 0
					for _, share in list do
						sum += share
					end
					low = math.min(low, sum / #list, (View.share(m.view, heap, screens[index][2])))
				end
				print(
					string.format(
						"        %s: 벽 %d칸, 옮긴 파트 %d, 파편 %d, 끝난 때 %.2f, 화면 안 %.2f, 보스를 가린 시간 %.2f, 성문 앞 %d프레임, 무더기 %d",
						label,
						fell,
						most,
						chips,
						last or -1,
						low,
						longest,
						gate,
						#heap
					)
				)
				t.eq(seen[1], info.omen, label .. ": 그 번호의 조짐")
				t.eq(seen[#seen], info.finish, label .. ": 그 번호의 마지막")
				t.ok(broke and broke > 0.3, label .. ": 벽은 조짐 뒤에 " .. tostring(broke))
				t.ok(last and last < 2.5, label .. ": 끝난 때 " .. tostring(last))
				t.ok(most <= m.Config.Toy.moving, label .. ": 옮긴 파트 " .. most)
				t.ok(chips <= m.Config.Draw[if kind == "PC" then "desktop" else "touch"].debris, label .. ": 파편 " .. chips)
				t.ok(fell >= info.cells and fell <= 24, label .. ": 벽 " .. fell)
				t.eq(gate, 0, label .. ": 성문 앞을 지난 프레임")
				t.ok(low > 0.7, label .. ": 화면 안 " .. low)
				t.ok(longest < 0.26, label .. ": 보스를 가린 시간 " .. longest)
				t.ok(#heap >= 8, label .. ": 무더기 " .. #heap)
				t.eq(blocked, 0, label .. ": 성문 앞에 누운 것")
				t.eq(#left(m, "ArrowToys", slot), 0, label .. ": 허공에 남은 것이 없다")
				m.sim:run(m.Config.Toy.rest + 3)
			end
		end
	end)
end

-- 그 성에서 장치를 감추려고 꺼 둔 서버 파트와 빛의 수. 서버의 같은 파트와 견준다.
local VEILED = { "TorchHolder", "TorchFlame", "Kelp", "SignalPost", "SignalLamp", "SignalArm", "WallLava" }
local function dark(m, slot)
	local count = 0
	for _, item in m.Workspace.ArrowWorld["Castle" .. slot]:GetDescendants() do
		if item:IsA("BasePart") and table.find(VEILED, item.Name) and item.Transparency >= 1 then
			count += 1
		elseif item:IsA("Light") and item.Parent.Name == "TorchFlame" and not item.Enabled then
			count += 1
		end
	end
	return count
end

-- 가며 본 것 가운데 가장 많은 값을 적는다.
local function watch(m, seconds, most)
	for _ = 1, math.floor(seconds * 60) do
		m.sim:run(1 / 60)
		most.moved = math.max(most.moved, m.CastleToy.moved)
		most.chips = math.max(most.chips, m.DebrisPool.active())
		most.heap = math.max(most.heap, #left(m, "ArrowHeap"))
		most.toys = math.max(most.toys, #left(m, "ArrowToys"))
	end
end

-- 그 자리에서 터뜨려 어느 번호의 장치가 터지는지 본다. 조짐과 마지막 순간의 이름.
local function kindAt(m, slot, stage, most)
	local seen, old = {}, m.ToyLook.moment
	m.ToyLook.moment = function(at, name, ...)
		if at == slot then
			table.insert(seen, name)
		end
		return old(at, name, ...)
	end
	burst(m, stage, 1)
	watch(m, 4, most)
	m.ToyLook.moment = old
	return seen[1], seen[#seen]
end

for _, kind in { "PC", "휴대전화" } do
	test(
		kind
			.. ": 열 성을 차례로 지나가며 모두 터뜨려도 파트가 쌓이지 않고, 떠난 성은 제 모습으로 돌아온다",
		function(t)
			local m = visit(t, 1, { touch = kind ~= "PC" })
			local most = { moved = 0, chips = 0, heap = 0, toys = 0 }
			for slot = 1, TEN do
				local has = m.CastleToy.has(slot)
				stand(m, slot, 0)
				watch(m, if slot == 1 then 18 else 5, most) -- 처음에는 환생 연출이 지나갈 때까지
				local label = kind .. " " .. slot .. "번 성"
				if has then
					t.ok(m.CastleToy.ready(slot), label .. ": 다가가면 서 있다")
					local before = m.Rubble.count(slot)
					local first, last = kindAt(m, slot, slot, most)
					local info = Toys.info(m.client, slot)
					t.eq(first, info.omen, label .. ": 제 조짐")
					t.eq(last, info.finish, label .. ": 제 마지막")
					t.ok(before - m.Rubble.count(slot) >= info.cells, label .. ": 벽이 부서졌다")
					t.eq(#left(m, "ArrowToys", slot), 0, label .. ": 터진 뒤 허공에 남은 것")
				end
				for far = 1, slot - 2 do
					t.eq(#left(m, "ArrowToys", far), 0, label .. ": 떠난 " .. far .. "번 성에 남은 장치")
				end
			end
			print(
				string.format(
					"        %s: 지나가는 동안 옮긴 파트 %d, 파편 %d, 무더기 %d, 서 있던 장치 파트 %d",
					kind,
					most.moved,
					most.chips,
					most.heap,
					most.toys
				)
			)
			t.ok(most.moved <= m.Config.Toy.moving, kind .. ": 옮긴 파트 " .. most.moved)
			t.ok(most.chips <= m.Config.Draw[if kind == "PC" then "desktop" else "touch"].debris, kind .. ": 파편 " .. most.chips)
			t.ok(most.heap <= 130, kind .. ": 잇따라 터뜨린 성들의 무더기 " .. most.heap)
			t.ok(most.toys <= 80, kind .. ": 옆 성까지 함께 선 장치 " .. most.toys)
			-- 처음으로 돌아간다. 쉬는 시간이 지나면 먼 성에는 아무것도 없고 감춘 것도 없다.
			stand(m, 1, m.Config.Toy.rest + 6)
			for slot = 4, TEN do
				t.eq(#left(m, "ArrowToys", slot) + #left(m, "ArrowHeap", slot), 0, kind .. " " .. slot .. "번 성: 떠난 뒤 남은 것")
				t.eq(dark(m, slot), 0, kind .. " " .. slot .. "번 성: 꺼진 채 남은 횃불과 장식")
			end
			t.ok(not m.CastleToy.has(1) or m.CastleToy.ready(1), kind .. ": 1번 성에 다시 섰다")
		end
	)
end

test("깊은 성의 번호가 바뀌면 앞 장치가 남지 않고, 그 번호의 장치가 선다", function(t)
	local m = visit(t, 20)
	local Rules = m.sim.engine:requirePath(m.sim.server, "ReplicatedStorage.Shared.Rules")
	local function go(stage)
		assert(Rules.goStage(m.entry.profile, m.entry.session, stage))
		Bot.serverModule(m.sim, "PlayerService").sync(m.entry)
	end
	stand(m, TEN, 18)
	local most = { moved = 0, chips = 0, heap = 0, toys = 0 }
	local function check(stage, label)
		local number = if stage > TEN then m.Beyond.toy(stage) else stage
		watch(m, m.Config.Toy.rest + 8, most)
		t.eq(m.SlotSkin.stage(TEN), stage, label .. ": 그 번호의 성")
		t.ok(m.CastleToy.ready(TEN), label .. ": 장치가 섰다")
		t.eq(m.Rubble.standing(TEN), 1, label .. ": 벽도 모두")
		local first, last = kindAt(m, TEN, stage, most)
		t.eq(first, Toys.info(m.client, number).omen, label .. ": " .. number .. "번 장치의 조짐")
		t.eq(last, Toys.info(m.client, number).finish, label .. ": " .. number .. "번 장치의 마지막")
		t.eq(#left(m, "ArrowToys", TEN), 0, label .. ": 터진 뒤 허공에 남은 것")
		watch(m, m.Config.Toy.rest + 4, most)
		t.ok(m.CastleToy.ready(TEN), label .. ": 쉬고 다시 섰다")
	end
	-- 서 있을 때, 터지는 중에, 성이 무너지는 중에 번호가 바뀐다.
	for index, stage in { 11, 12, 13, 14, 15, 16, 10 } do
		for _, when in
			if index % 3 == 1 then { "서 있을 때" } elseif index % 3 == 2 then { "터지는 중" } else { "무너지는 중" }
		do
			local label = when .. " " .. stage .. "번으로"
			local was = left(m, "ArrowToys", TEN)
			t.ok(#was > 0, label .. ": 앞 장치가 서 있었다")
			if when == "터지는 중" then
				burst(m, m.SlotSkin.stage(TEN), -1)
				watch(m, 0.7, most)
			elseif when == "무너지는 중" then
				m.StageView.collapse(TEN)
				watch(m, 0.3, most)
			end
			go(stage)
			watch(m, 2, most)
			local stale = 0
			for _, part in was do
				stale += if part.Parent and part.CFrame.Position.Y > -50 and part.Transparency < 1 then 1 else 0
			end
			t.eq(stale, 0, label .. ": 앞 장치의 파트가 남지 않는다")
			check(stage, label)
		end
	end
	t.ok(most.moved <= m.Config.Toy.moving, "옮긴 파트 " .. most.moved)
	t.ok(most.chips <= m.Config.Draw.desktop.debris, "파편 " .. most.chips)
end)

test("깊은 성에서 장치가 터지는 중에 환생해도 남는 파트가 없고, 첫 성의 장치부터 다시 선다", function(t)
	for stage = 11, 15 do
		local m = visit(t, stage)
		stand(m, TEN, 18)
		local label = stage .. "번 성에서 환생"
		t.ok(m.CastleToy.ready(TEN), label .. ": 장치가 서 있다")
		burst(m, stage, 1)
		m.sim:run(0.8)
		local p = m.entry.profile
		p.wear = m.Formulas.wearNeed(p.rebirths)
		Bot.serverModule(m.sim, "PlayerService").sync(m.entry)
		m.client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Rebirth")
		m.sim:run(m.Config.Toy.rest + 4)
		t.eq(p.rebirths, 2, label .. ": 환생했다")
		t.eq(m.entry.session.deep, TEN, label .. ": 10번 자리는 10번 성으로")
		t.eq(#left(m, "ArrowToys", TEN) + #left(m, "ArrowHeap", TEN), 0, label .. ": 남은 것")
		t.eq(dark(m, TEN), 0, label .. ": 꺼진 채 남은 것")
		t.ok(not m.CastleToy.has(1) or m.CastleToy.ready(1), label .. ": 1번 성의 장치가 섰다")
		-- 10번 성에 다시 오면 10번의 장치가 선다.
		for n = 1, TEN do
			p.owned[n], p.gates[n] = true, true
		end
		Bot.serverModule(m.sim, "PlayerService").sync(m.entry)
		stand(m, TEN, 8)
		if m.CastleToy.has(TEN) then
			t.eq(
				(kindAt(m, TEN, TEN, { moved = 0, chips = 0, heap = 0, toys = 0 })),
				Toys.info(m.client, TEN).omen,
				label .. ": 10번의 별자리"
			)
		end
	end
end)

test("움직임 줄이기: 깊은 성의 빌려 온 장치도 제자리에서 내려앉는다", function(t)
	for stage = 11, 15 do
		local m = visit(t, stage)
		stand(m, TEN, 18)
		m.client:require("ReplicatedStorage.Client.ClientState").setCalm(true)
		m.sim:run(1) -- 들썩이던 것이 제자리로 돌아올 때까지
		local home, before, aside = {}, m.Rubble.count(TEN), 0
		for _, part in left(m, "ArrowToys", TEN) do
			home[part] = part.CFrame.Position
		end
		burst(m, stage, 1)
		for _ = 1, 60 do
			m.sim:run(1 / 60)
			for part, was in home do
				local at = part.CFrame.Position
				if part.Parent and at.Y > -50 then
					aside = math.max(aside, math.abs(at.X - was.X), math.abs(at.Z - was.Z))
				end
			end
		end
		t.near(aside, 0, 0.01, stage .. "번: 옆으로 움직이지 않는다")
		t.ok(before - m.Rubble.count(TEN) >= 8, stage .. "번: 벽은 부서진다 " .. before - m.Rubble.count(TEN))
	end
end)
