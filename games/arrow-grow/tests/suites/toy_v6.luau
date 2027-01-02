-- 일곱 성의 장치와 6판이 만나는 자리: 매달린 화살, 꽂아 둔 화살, 뛰기의 쉼, 쌍둥이 한 방, 옆 사람의 한 방.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")
local View = require("../harness/View")
local R = Sim.R
local Vector3, CFrame = R.Vector3, R.CFrame
local test = Check.test

Check.group("성의 장치와 6판")

-- stage 번 성 앞에 선다. 11번부터는 10번 자리다. 보스는 안 쓰러진다.
--   cut: 늘 그만큼 끊긴 채 매달린다. plant: 꽂아 둔 화살의 크기
local function visit(t, stage, options)
	options = options or {}
	local sim, client = Bot.start(t, {
		studio = false,
		patch = options.patch,
		client = { touch = options.touch, viewport = if options.touch then R.Vector2.new(568, 320) else nil },
	})
	local entry = Bot.entryOf(sim, client)
	local p, slot = entry.profile, math.min(stage, 10)
	p.rebirths, p.kills[1] = options.rebirths or 0, 5
	p.speedLv, p.stormLv = options.speedLv or 0, options.stormLv or 0
	for n = 1, slot do
		p.owned[n], p.gates[n] = true, true
	end
	p.best, p.equipped, p.plant = stage, stage, options.plant or 0
	if stage > 10 then
		p.tier, p.tierGate = stage, stage
	end
	local m = { sim = sim, client = client, entry = entry, slot = slot, stage = stage }
	m.Rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules")
	for key, value in m.Rules.newSession(p) do
		entry.session[key] = value
	end
	entry.session.bossHp[slot] = 1e300
	m.L, m.Config = Bot.layoutOf(client)
	for _, name in { "Prize", "Planted", "StageView", "CastleToy", "ToyLook", "Rubble", "ArrowFx", "LeapFx", "DebrisPool", "Sfx" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Workspace = client.world.dm:GetService("Workspace")
	m.Prize.cuts = function()
		return options.cut, options.cut == 3
	end
	function m.call(fn)
		sim.sched:spawn(fn)
		sim.sched:flushDeferred()
	end
	function m.sync()
		m.call(function()
			Bot.serverModule(sim, "PlayerService").changed(entry)
		end)
		sim:run(0.3)
	end
	m.sync()
	local x, z = m.L.startPoint(slot)
	client:moveTo(x, z)
	client:aimAt(Vector3.new(m.L.targetCenter(slot, true)))
	if p.rebirths > 0 then
		sim:run(17) -- 환생 연출이 지나간다
		client:moveTo(x, z)
	end
	sim:run(if stage > 10 then 11 else 8)
	return m
end

-- 보스를 맞힌다. toy 가 1이면 장치가 터진다. side 를 주면 그쪽 장치를 직접 맞힌다.
local function hit(m, options)
	options = options or {}
	local point = Vector3.new(m.L.targetCenter(m.slot, true))
	if options.side then
		local box = m.L.toyBoxes(m.slot)[if options.side < 0 then 1 else 2]
		point = Vector3.new((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2, box.maxZ)
	end
	m.call(function()
		m.StageView.onHit({
			kind = 2,
			stage = m.stage,
			toy = options.toy,
			flag = false,
			finale = options.finale == true,
			hp = 1,
			maxHp = 2,
			golden = false,
			cells = 0,
			crit = false,
		}, point)
	end)
end

local function inside(m, names)
	local out = {}
	for _, name in names do
		local folder = m.Workspace:FindFirstChild(name)
		for _, part in if folder then folder:GetDescendants() else {} do
			if part:IsA("BasePart") and part.Transparency < 1 and part.CFrame.Position.Y > -50 then
				table.insert(out, part)
			end
		end
	end
	return out
end

local function round(part)
	return part:FindFirstChildOfClass("SpecialMesh") ~= nil or part.Shape.Name == "Ball"
end

local STEPS = { -0.45, -0.15, 0.15, 0.45 }
-- 매단 몸통 속에 들어간 장치의 파트와 무더기(이름). 연기와 작은 파편은 뺀다.
local function buried(m)
	local parts, found, count = inside(m, { "ArrowToys", "ArrowHeap" }), {}, 0
	for _, body in inside(m, { "ArrowPrize" }) do
		if body.Name ~= "PrizeBody" then
			continue
		end
		for _, part in parts do
			local size = body.Size
			if
				part.Name == "HeapRound"
				or part.Name == "Shade"
				or (part.CFrame.Position - body.CFrame.Position).Magnitude > (part.Size.Magnitude + size.Magnitude) / 2
			then
				continue
			end
			local to, egg, own = part.CFrame:Inverse() * body.CFrame, round(part), round(body)
			for _, a in STEPS do
				for _, b in STEPS do
					for _, c in STEPS do
						if own and a * a + b * b + c * c > 0.25 then
							continue
						end
						local p = to * Vector3.new(a * size.X, b * size.Y, c * size.Z)
						local x, y, z = p.X / part.Size.X, p.Y / part.Size.Y, p.Z / part.Size.Z
						if if egg then x * x + y * y + z * z < 0.25 else math.max(math.abs(x), math.abs(y), math.abs(z)) < 0.5 then
							found[part.Name] = (found[part.Name] or 0) + 1
							count += 1
						end
					end
				end
			end
		end
	end
	return count, found
end

local function waitReady(m)
	return m.sim:runUntil(function()
		local now = m.Prize.now()
		return m.CastleToy.ready(m.slot) and now ~= nil and now.lift == 0
	end, 40)
end

-- 오른쪽을 맞혀도 왼쪽까지 터지는 모습(차례, 0부터).
local BOTH = {
	[2] = { true, true, true },
	[4] = { true, true, true },
	[6] = { false, false, false },
	[7] = { true, true, true },
	[8] = { true, true, true },
	[9] = { false, false, true },
	[10] = { true, true, true },
}

for _, group in { { 2, 4, 6, 7, 8 }, { 9, 10, 11, 12 }, { 13, 14, 15 } } do
	test(
		string.format(
			"%d~%d번 성: 어느 쪽을 맞혀도 매단 화살이 터지는 것에 파묻히지 않는다",
			group[1],
			group[#group]
		),
		function(t)
			for _, stage in group do
				local m = visit(t, stage, { cut = 3 })
				local Beyond = m.client:require("ReplicatedStorage.Shared.Beyond")
				local kind = if stage > 10 then Beyond.toy(stage) else stage
				for turn = 1, 3 do
					local label = string.format("%d번 %d차례", stage, turn)
					t.ok(waitReady(m), label .. ": 장치가 서고 화살이 내려와 있다")
					local home = m.Prize.now().at
					hit(m, { toy = 1, side = 1 })
					t.eq(m.CastleToy.busySide(m.slot), if BOTH[kind][turn] then -1 else 1, label .. ": 쪽")
					local worst, when, what, top = 0, 0, nil, 0
					for frame = 1, 480 do
						m.sim:run(1 / 60)
						if frame % 6 == 0 then
							local count, found = buried(m)
							if count > worst then
								worst, when, what = count, frame / 60, found
							end
						end
						top = math.max(top, m.Prize.now().at.Y - home.Y)
					end
					t.ok(
						worst <= 18, -- 몸통 하나가 64점이다. 덩이 하나가 스치는 것(13~14점)까지는 본다
						string.format("%s: %.1f초에 %d점이 파묻혔다(%s)", label, when, worst, next(what or {}) or "")
					)
					t.eq(m.Prize.now().lift, 0, label .. ": 다시 내려왔다")
				end
				t.ok(waitReady(m), stage .. "번: 다시 선다")
				m.sim:run(3)
				t.ok((m.CastleToy.busySide(m.slot)) == 0, stage .. "번: 조용하다")
			end
		end,
		40
	)
end

test("무더기 위에 뜬 화살은 무더기가 가라앉으면 제자리로 돌아온다. 화면 밖으로 안 나간다", function(t)
	for _, stage in { 5, 7, 8, 10 } do
		local m = visit(t, stage, { cut = 3 })
		t.ok(waitReady(m), stage .. "번")
		m.sim:run(1)
		local home = m.Prize.now().at
		hit(m, { toy = 1, side = if stage == 5 then nil else -1 })
		if stage == 5 then
			m.CastleToy.busySide(5)
		end
		m.sim:run(7)
		local now = m.Prize.now()
		t.eq(now.lift, 0, stage .. "번: 내려왔다")
		local high = 1 - m.L.startScreen(m.slot, now.at.Y, now.at.Z)
		t.ok(high > 0.12, string.format("%d번: 무더기 위에서도 한가운데가 화면 안 %.2f", stage, high))
		m.sim:run(19)
		t.ok(waitReady(m), stage .. "번: 장치가 다시 선다")
		m.sim:run(2)
		t.near(m.Prize.now().at.Y, home.Y, 1.2, stage .. "번: 제자리")
	end
end, 20)

-- 눈에서 point 를 보는 선이 그 파트들에 막히는가.
local function blocked(parts, eye, point)
	for _, part in parts do
		local back = part.CFrame:Inverse()
		local a, b = back * eye, back * point
		for step = 0, 40 do
			local p = a:Lerp(b, 0.3 + 0.7 * step / 40)
			local x, y, z = p.X / part.Size.X, p.Y / part.Size.Y, p.Z / part.Size.Z
			if if round(part) then x * x + y * y + z * z < 0.25 else math.max(math.abs(x), math.abs(y), math.abs(z)) < 0.5 then
				return true
			end
		end
	end
	return false
end

test(
	"서 있는 장치는 매단 화살과 꽂아 둔 화살에 절반 넘게 가리지 않고, 가린 자리를 두드려도 장치가 집힌다",
	function(t)
		for _, stage in { 1, 2, 4, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } do
			for _, case in { { cut = 0 }, { cut = 3 }, { plant = 4 } } do
				local m = visit(t, stage, case)
				local label =
					string.format("%d번, %s %d", stage, if case.cut then "끊긴 줄" else "꽂아 둔 크기", case.cut or case.plant)
				hit(m, { toy = 0.9 })
				m.sim:run(4)
				local view = View.new(m.L, m.Config, m.slot)
				local front = inside(m, { "ArrowPrize", "ArrowPlanted" })
				t.ok(#front >= 3, label .. ": 서 있다")
				t.eq(buried(m), 0, label .. ": 장치에 안 박힌다")
				local box = m.L.toyBoxes(m.slot)[1]
				local hidden, all, touched, through = 0, 0, 0, 0
				for i = 1, 10 do
					for j = 1, 10 do
						local spot = Vector3.new(
							box.minX + (box.maxX - box.minX) * (i - 0.5) / 10,
							box.minY + (box.maxY - box.minY) * (j - 0.5) / 10,
							box.maxZ
						)
						all += 1
						if blocked(front, view.eye, spot) then
							hidden += 1
							touched += if m.CastleToy.pick(m.slot, view.eye, spot - view.eye) then 1 else 0
							through += if m.Prize.pick(view.eye, spot - view.eye) == nil then 1 else 0
						end
					end
				end
				t.ok(hidden / all < 0.45, string.format("%s: 가린 몫 %.2f", label, hidden / all))
				t.eq({ touched, through }, { hidden, hidden }, label .. ": 가린 자리를 두드리거나 쏘아도 장치다")
			end
		end
	end,
	30
)

test("쌍둥이 한 방: 이어질 벽 줄이 없는 사람도 둘째가 장치보다 먼저 벽을 비우지 않는다", function(t)
	for _, slot in { 2, 4, 7, 9 } do
		local m = visit(t, slot, { rebirths = 1 })
		local info, at = Toys.info(m.client, slot), {}
		local moment, strike = m.ToyLook.moment, m.Rubble.strike
		m.ToyLook.moment = function(where, kind, ...)
			if kind == info.finish then
				at.finish = m.sim.sched.now
			end
			return moment(where, kind, ...)
		end
		m.Rubble.strike = function(...)
			at.strike = m.sim.sched.now
			return strike(...)
		end
		t.ok(m.CastleToy.ready(slot), slot .. "번: 서 있다")
		hit(m, { toy = 1, finale = true })
		m.sim:run(0.7)
		hit(m, { finale = true })
		m.sim:run(3.5)
		t.ok(at.finish ~= nil, slot .. "번: 장치가 다 터졌다")
		t.ok(at.strike ~= nil and at.finish ~= nil and at.strike > at.finish, slot .. "번: 둘째는 장치가 다 부순 뒤다")
	end
end, 8)

test(
	"장치가 터지는 도중에 여러 단계를 뛰면 그 장치는 바로 걷히고, 쉬는 동안 아무것도 터지지 않는다",
	function(t)
		for _, case in { { 4, 0.8 }, { 7, 0.9 }, { 9, 1.4 }, { 12, 1.2 }, { 15, 0.9 } } do
			local stage, wait = case[1], case[2]
			local m = visit(t, stage, { rebirths = 20 })
			local seen, began = {}, nil
			local moment, play = m.ToyLook.moment, m.LeapFx.play
			m.ToyLook.moment = function(where, kind, ...)
				if began then
					table.insert(seen, { kind = kind, at = m.sim.sched.now - began })
				end
				return moment(where, kind, ...)
			end
			m.LeapFx.play = function(...)
				began = began or m.sim.sched.now
				return play(...)
			end
			local strikes, strike, topple = {}, m.Rubble.strike, m.Rubble.topple
			for name, real in { strike = strike, topple = topple } do
				m.Rubble[name] = function(...)
					if began then
						table.insert(strikes, { name = name, at = m.sim.sched.now - began })
					end
					return real(...)
				end
			end
			hit(m, { toy = 1, finale = true })
			m.sim:run(wait)
			hit(m, { finale = true }) -- 쌍둥이 둘째도 기다리는 중이다
			t.ok(m.CastleToy.busySide(m.slot) ~= 0, stage .. "번: 터지는 중")
			m.entry.profile.leapWait[2] = 1e6
			m.entry.session.bossHp[m.slot] = 1
			m.Rules.nextIsSure(m.entry.profile)
			m.sync()
			m.client:mouseDown()
			t.ok(
				m.sim:runUntil(function()
					return began ~= nil
				end, 4),
				stage .. "번: 뛰었다"
			)
			local hush = m.Config.Leap.hush
			m.sim:run(0.1)
			t.eq(m.CastleToy.busySide(m.slot), 0, stage .. "번: 장치가 걷혔다")
			m.sim:run(hush - 0.2)
			local early = {}
			for _, one in seen do
				if one.kind ~= "calm" then
					table.insert(early, one.kind)
				end
			end
			t.eq(early, {}, stage .. "번: 쉬는 동안 장치의 순간")
			t.eq(#strikes, 0, stage .. "번: 쉬는 동안 벽 줄과 탑")
			m.sim:run(4)
			m.client:mouseUp()
			t.eq(m.sim:errors(), {}, stage .. "번: 오류 없음")
		end
	end,
	20
)

test(
	"휴대전화: 환생 80번, 장치와 내 큰 한 방과 옆 사람의 한 방과 매달린 화살이 겹쳐도 한 프레임 200파트 아래",
	function(t)
		for _, stage in { 2, 4, 6, 7, 8, 9, 10, 13 } do
			local m = visit(t, stage, { cut = 3, rebirths = 80, touch = true })
			local other = m.sim:addClient({ scripts = false })
			other.serverPlayer:SetAttribute("FinaleShow", 1001)
			local x, z = m.L.startPoint(m.slot)
			other:moveTo(x + 5, z)
			m.client.serverPlayer:SetAttribute("FinaleShow", 9001)
			m.sim:run(2)
			local drops, otherFinale = 0, m.ArrowFx.otherFinale
			m.ArrowFx.otherFinale = function(...)
				local whole = otherFinale(...)
				drops += if whole > 0 then 1 else 0
				return whole
			end
			t.ok(waitReady(m), stage .. "번: 서 있다")
			local aim = Vector3.new(m.L.targetCenter(m.slot, true))
			local bow = m.client:position() + Vector3.new(1, 1.5, -1.5)
			local stats, most, when, chips = m.client.world.stats, 0, 0, 0
			m.ArrowFx.finale(bow, aim, stage, "default", m.stage, 0.6)
			for frame = 1, 330 do
				if frame % 8 == 1 and frame < 220 then
					m.ArrowFx.volley(bow, aim, stage, "default", 6, true, m.stage)
				end
				if frame == 37 then
					hit(m, { toy = 1, finale = true })
				elseif frame >= 60 and frame % 30 == 0 then
					m.Prize.jolt(stage)
					if drops == 0 then
						other.serverPlayer:SetAttribute("FinaleShow", frame * 1000 + 13) -- 받아 줄 때까지 거듭 쏜다
					end
				end
				stats.bulkMoved = 0
				m.sim:run(1 / 60)
				if (stats.bulkMoved or 0) > most then
					most, when = stats.bulkMoved, frame / 60
				end
				chips = math.max(chips, m.DebrisPool.active())
			end
			print(
				string.format(
					"        %d번: 옮긴 파트 %d(%.1f초), 파편 %d, 옆 사람의 한 방 %d",
					stage,
					most,
					when,
					chips,
					drops
				)
			)
			t.ok(most > 20 and most < 200, stage .. "번: 옮긴 파트 " .. most)
			t.ok(chips <= 40, stage .. "번: 파편 " .. chips)
		end
	end,
	15
)

test("환생이 많은 사람도 장치가 있다고 벽이 덜 부서지지는 않는다", function(t)
	for _, case in { { 7, 40 }, { 10, 80 } } do
		local fell = {}
		for _, on in { true, false } do
			local m = visit(t, case[1], {
				rebirths = case[2],
				speedLv = 8,
				stormLv = 3,
				patch = function(Config)
					Config.Toy.on = on
				end,
			})
			local space = m.sim.engine:wrap(m.Workspace)
			local point = Vector3.new(m.L.targetCenter(m.slot, true))
			local up, sum = m.Rubble.count(m.slot), 0
			for turn = 1, 900 do -- 45초
				if turn % 2 == 0 then
					m.call(function()
						m.entry.session.bossHp[m.slot] = 1e300
						m.StageView.onHit(
							m.Rules.resolveShot(m.entry.profile, m.entry.session, m.slot, math.random, space:GetServerTimeNow(), "castle"),
							point
						)
					end)
				end
				m.sim:run(0.05)
				local now = m.Rubble.count(m.slot)
				sum += math.max(0, up - now)
				up = now
			end
			table.insert(fell, sum)
		end
		print(string.format("        %d번 성, 환생 %d: 떨어진 칸 %d, 장치가 없으면 %d", case[1], case[2], fell[1], fell[2]))
		t.ok(fell[1] >= fell[2] and fell[2] > 0, string.format("%d번 성, 환생 %d", case[1], case[2]))
	end
end, 15)

test(
	"마지막 자리와 깊은 성: 장치를 겨누면 넓은 보스 상자에 막히지 않고 장치를 맞힌 것이 된다",
	function(t)
		for _, stage in { 10, 11, 13, 15 } do
			for side = 1, 2 do
				local m = visit(t, stage, { touch = true })
				local aimed, missed = 0, 0
				local Rules = Bot.serverModule(m.sim, "PlayerService") and m.Rules
				local resolve = Rules.resolveShot
				Rules.resolveShot = function(profile, session, slot, roll, now, place, toy)
					if toy then
						aimed += 1
					else
						missed += 1
					end
					return resolve(profile, session, slot, roll, now, place, toy)
				end
				local box = m.L.toyBoxes(m.slot)[side]
				local point = Vector3.new((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2, (box.minZ + box.maxZ) / 2)
				t.ok(m.CastleToy.ready(m.slot), stage .. "번: 서 있다")
				m.client:aimAt(point)
				m.client:mouseDown()
				m.sim:run(1.2)
				m.client:mouseUp()
				t.ok(aimed >= 2 and missed == 0, string.format("%d번 %d: 장치 %d, 보스 %d", stage, side, aimed, missed))
			end
		end
	end,
	12
)

test("보통 화살로 장치가 터지는 중에 온 내 첫 큰 한 방은 기다리지 않고 바로 벽을 친다", function(t)
	for _, slot in { 2, 4, 9 } do
		local m = visit(t, slot, { rebirths = 1 })
		local at, strike = nil, m.Rubble.strike
		t.ok(m.CastleToy.ready(slot), slot .. "번: 서 있다")
		hit(m, { toy = 1 })
		m.sim:run(0.3)
		m.Rubble.strike = function(...)
			at = at or m.sim.sched.now
			return strike(...)
		end
		local before = m.sim.sched.now
		hit(m, { finale = true })
		m.sim:run(3.5)
		t.ok(at ~= nil and at - before < 0.05, slot .. "번: 바로 친다")
		t.eq(m.sim:errors(), {}, slot .. "번: 오류 없음")
	end
end, 9)

test("옆 사람의 한 방: 서 있는 장치는 스치면 움찔하고, 터지는 중에는 떨어지지 않는다", function(t)
	for _, slot in { 2, 7, 10 } do
		local m = visit(t, slot, { rebirths = 1 })
		local other = m.sim:addClient({ scripts = false })
		other.serverPlayer:SetAttribute("FinaleShow", 1001)
		m.client.serverPlayer:SetAttribute("FinaleShow", 9001)
		local x, z = m.L.startPoint(slot)
		other:moveTo(x + 5, z)
		m.sim:run(4)
		local drops, flinches = 0, 0
		local fall, flinch = m.ArrowFx.otherFinale, m.ToyLook.flinch
		m.ArrowFx.otherFinale = function(...)
			local whole = fall(...)
			drops += if whole > 0 then 1 else 0
			return whole
		end
		m.ToyLook.flinch = function(...)
			flinches += 1
			return flinch(...)
		end
		t.ok(m.CastleToy.ready(slot), slot .. "번: 서 있다")
		hit(m, { toy = 1 })
		m.sim:run(0.2)
		other.serverPlayer:SetAttribute("FinaleShow", 2007)
		m.sim:run(0.3)
		t.eq(drops, 0, slot .. "번: 터지는 중에는 안 떨어진다")
		t.ok(
			m.sim:runUntil(function()
				return m.CastleToy.ready(slot)
			end, 40),
			slot .. "번: 다시 선다"
		)
		m.sim:run(0.5)
		flinches = 0
		other.serverPlayer:SetAttribute("FinaleShow", 3007)
		m.sim:run(3)
		t.eq(drops, 1, slot .. "번: 서 있을 때는 떨어진다")
		t.ok(flinches >= 1, slot .. "번: 장치가 움찔한다")
		t.ok(m.CastleToy.ready(slot), slot .. "번: 그대로 서 있다")
		t.eq(m.sim:errors(), {}, slot .. "번: 오류 없음")
	end
end, 15)
