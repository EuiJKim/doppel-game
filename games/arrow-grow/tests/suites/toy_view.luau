-- 성의 장치가 시작 자리의 화면 안에서 보이는가: 조짐, 터지는 순간, 쌓인 뒤. 보스를 오래 가리지 않는가.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")
local View = require("../harness/View")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

Check.group("성의 장치: 시작 화면")

local function visit(t, slot, rebirths, touch)
	local sim, client = Bot.start(t, { studio = false, client = { touch = touch } })
	local entry = Bot.entryOf(sim, client)
	entry.profile.rebirths = rebirths or 1
	entry.profile.kills[1] = 5
	for n = 1, slot do
		entry.profile.owned[n] = true
		entry.profile.gates[n] = true
	end
	entry.profile.equipped = slot
	entry.session.bossHp[slot] = 1e15
	Bot.serverModule(sim, "PlayerService").sync(entry)
	local L, Config = Bot.layoutOf(client)
	local x, z = L.startPoint(slot)
	client:moveTo(x, z)
	sim:run(17) -- 환생 연출이 지나간다
	client:moveTo(x, z)
	client:aimAt(Vector3.new(L.targetCenter(slot, true)))
	sim:run(1)
	local m = { sim = sim, client = client, slot = slot, L = L, Config = Config, view = View.new(L, Config, slot) }
	for _, name in { "StageView", "CastleToy", "ToyLook", "Rubble" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Workspace = client.world.dm:GetService("Workspace")
	return m
end

local function inside(m, ...)
	local out = {}
	for _, name in { ... } do
		local folder = m.Workspace:FindFirstChild(name)
		if folder then
			for _, part in folder:GetDescendants() do
				-- 옆 성의 장치도 같은 폴더에 선다. 이 성의 것만 본다.
				if part:IsA("BasePart") and math.abs(part.CFrame.Position.X - m.view.x) < m.Config.Stages[m.slot].castleW / 2 + 15 then
					table.insert(out, part)
				end
			end
		end
	end
	return out
end

local function hit(m, fill, finale)
	m.StageView.onHit({
		kind = 2,
		stage = m.slot,
		toy = fill,
		flag = false,
		finale = finale == true,
		hp = 1,
		maxHp = 2,
		golden = false,
		cells = 0,
		crit = false,
	}, Vector3.new(m.L.targetCenter(m.slot, true)))
end

-- 여느 때처럼 조금씩 차다가 터진다.
local function charge(m)
	for step = 1, 9 do
		hit(m, step / 10)
		m.sim:run(0.3)
	end
end

-- 한 번 터뜨리면서 화면마다 그 안에 든 몫을 잰다.
local function watch(m, screens)
	local logs = {}
	for index in screens do
		logs[index] = { omen = {}, body = {}, burst = {} }
	end
	local phase, cover, longest = "omen", 0, 0
	local last = Toys.info(m.client, m.slot).finish
	-- 벽이 처음 부서질 때까지가 조짐이다.
	local old = m.ToyLook.moment
	m.ToyLook.moment = function(slot, kind, ...)
		if kind == last then
			phase = "done"
		end
		return old(slot, kind, ...)
	end
	local wall = m.Rubble.count(m.slot)
	hit(m, 1)
	for _ = 1, 260 do
		m.sim:run(1 / 60)
		local cells = m.Rubble.count(m.slot)
		if phase == "omen" and cells < wall then
			phase = "burst"
		end
		wall = math.max(wall, cells) -- 조짐 동안에도 앞서 부서진 칸이 마저 선다
		local toys = if phase ~= "done" then inside(m, "ArrowToys") else {}
		if phase == "burst" and not Toys.builtIn(m.slot) then
			-- 파일로 만든 장치는 덩이를 던진 조각으로 바꿔 터지기도 한다. 그것도 터지는 모습이다.
			for _, part in inside(m, "ArrowHeap") do
				if part.Name ~= "Shade" and part.CFrame.Position.Z > m.L.WALL_Z then
					table.insert(toys, part)
				end
			end
		end
		local heap = m.Workspace:FindFirstChild("ArrowHeap")
		local shade = heap and heap:FindFirstChild("Shade")
		for index, screen in screens do
			local share, any = View.share(m.view, toys, screen[2])
			if any and phase == "omen" then
				table.insert(logs[index].body, share)
				if shade then
					local all = table.clone(toys)
					table.insert(all, shade) -- 땅에 커지는 그림자도 조짐이다
					share = View.share(m.view, all, screen[2])
				end
			end
			if any then
				table.insert(logs[index][phase], share)
			end
		end
		if View.covered(m.view, inside(m, "ArrowToys", "ArrowHeap", "ArrowDebris", "ArrowRubble")) > 0.4 then
			cover += 1 / 60
			longest = math.max(longest, cover)
		else
			cover = 0
		end
	end
	m.ToyLook.moment = old
	-- 마당에 쌓인 것만 본다. 벽 뒤에 남는 그루터기는 떨어진 것이 아니다.
	local heap = {}
	for _, part in inside(m, "ArrowHeap") do
		if part.CFrame.Position.Z > m.L.WALL_Z then
			table.insert(heap, part)
		end
	end
	for index, screen in screens do
		logs[index].heap = View.share(m.view, heap, screen[2])
	end
	return logs, longest
end

local function mean(list, from)
	local sum, count = 0, 0
	for index = math.max(1, from or 1), #list do
		sum += list[index]
		count += 1
	end
	return if count > 0 then sum / count else 0
end

for kind, screens in { PC = { View.SCREENS[1] }, ["휴대전화"] = { View.SCREENS[2], View.SCREENS[3] } } do
	test(kind .. ": 조짐은 절반 넘게, 터지는 순간과 쌓인 뒤는 거의 다 화면 안에 든다", function(t)
		for _, slot in Toys.slots() do
			local m = visit(t, slot, 1, kind ~= "PC")
			for round = 1, 3 do
				charge(m)
				local logs, longest = watch(m, screens)
				for index, screen in screens do
					local log = logs[index]
					local omen, burst = mean(log.omen), mean(log.burst)
					local final = mean(log.burst, #log.burst - 9) -- 마지막 0.17초
					local label = string.format("%s, %d번 %d번째", screen[1], slot, round)
					print(
						string.format(
							"        %s: 조짐 %.2f(그림자 빼면 %.2f), 터지는 동안 %.2f, 마지막 순간 %.2f, 쌓인 뒤 %.2f, 보스를 가린 시간 %.2f초",
							label,
							omen,
							mean(log.body),
							burst,
							final,
							log.heap,
							longest
						)
					)
					t.ok(omen > 0.5, label .. ": 조짐 " .. omen)
					t.ok(mean(log.body) > 0.5, label .. ": 그림자를 뺀 조짐 " .. mean(log.body))
					t.ok(burst > 0.7, label .. ": 터지는 동안 " .. burst)
					t.ok(final > 0.8, label .. ": 터지는 순간 " .. final)
					t.ok(log.heap > 0.85, label .. ": 쌓인 뒤 " .. log.heap)
				end
				t.ok(longest < 0.26, slot .. "번: 보스를 가린 시간 " .. longest)
				m.sim:run(m.Config.Toy.rest)
			end
		end
	end)
end

test("환생 80번의 큰 한 방에도 보스가 가리는 때는 0.5초 아래", function(t)
	for _, slot in Toys.castles() do
		local m = visit(t, slot, 80)
		local now, longest = 0, 0
		-- 조각이 튀는 길은 그때마다 다르다. 벽이 다시 선 뒤 거듭해서 본다.
		for frame = 0, 2 * 1500 - 1 do
			if frame % 1500 == 0 then
				hit(m, if m.CastleToy.has(slot) then 1 else nil, true)
				now = 0
			elseif frame % 1500 > 300 then
				if frame % 1500 == 301 then
					m.sim:run(1199 / 60)
				end
				continue
			end
			m.sim:run(1 / 60)
			if View.covered(m.view, inside(m, "ArrowToys", "ArrowHeap", "ArrowDebris", "ArrowRubble")) > 0.4 then
				now += 1 / 60
				longest = math.max(longest, now)
			else
				now = 0
			end
		end
		print(string.format("        %d번 성: 보스가 반쯤 가린 시간 %.2f초", slot, longest))
		t.ok(longest < 0.5, slot .. "번 " .. longest)
	end
end)
