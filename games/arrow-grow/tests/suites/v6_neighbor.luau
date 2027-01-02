-- 6판 일 3: 옆 사람의 큰 한 방. 내 벽, 피해, 골드, 게이지, 내 한 방은 그대로이고, 수는 정한 만큼뿐이다.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local View = require("../harness/View")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

local DT = 1 / 60
local MODULES = { "ArrowFx", "ClientState", "DebrisPool", "LeapFx", "Rubble", "Sfx", "StageView" }

Check.group("6판: 옆 사람의 한 방")

test("성에서 시작한 큰 한 방마다 모두에게 그림 번호가 보인다", function(t)
	local sim, client = Bot.start(t)
	local entry = Bot.entryOf(sim, client)
	local Foretaste = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Foretaste")
	t.eq(client.player:GetAttribute("FinaleShow"), nil, "처음에는 없다")
	for turn = 1, 2 do
		entry.session.charge = 0
		entry.session.stormEnd = 1
		Bot.faceStage(client, 1)
		client:mouseDown()
		sim:runUntil(function()
			return entry.session.finale ~= nil
		end, 3)
		client:mouseUp()
		sim:run(1.5)
		t.eq(client.player:GetAttribute("FinaleShow"), turn * 1000 + Foretaste.next(entry.profile, turn), "차례와 번호")
	end
end, 3)

-- slot 번 성의 시작 자리에 나를 세운다. 떨어진 것을 drops 에, 낸 소리의 수를 sounds 에 적는다.
local function visit(t, slot, options)
	options = options or {}
	local size = if options.touch then R.Vector2.new(568, 320) else R.Vector2.new(1280, 720)
	local sim, client = Bot.start(t, { studio = false, client = { touch = options.touch, viewport = size } })
	local entry = Bot.entryOf(sim, client)
	for n = 1, slot do
		entry.profile.owned[n] = true
		entry.profile.gates[n] = true
	end
	entry.profile.best, entry.profile.tier, entry.profile.equipped = slot, slot, slot
	entry.profile.rebirths = options.rebirths or 0
	entry.session.bossHp[slot] = 1e15
	local m = { sim = sim, client = client, entry = entry, slot = slot, drops = {}, others = {}, turn = 0, sounds = 0 }
	for _, name in MODULES do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Layout", "Config", "Formulas" } do
		m[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	if options.calm then
		m.ClientState.reduced = function()
			return true
		end
	end
	local drop = m.ArrowFx.otherFinale
	m.ArrowFx.otherFinale = function(tier, point, at, seconds, name)
		local whole = drop(tier, point, at, seconds, name)
		if whole > 0 then
			table.insert(m.drops, { at = sim.sched.now, tier = tier, point = point, slot = at, name = name, whole = whole })
		end
		return whole
	end
	local play = m.Sfx.play
	m.Sfx.play = function(name, pitch, volume)
		if name == "finale" and volume then
			m.sounds += 1
			m.loud = volume
		end
		return play(name, pitch, volume)
	end
	m.sync = function()
		sim.sched:spawn(function()
			Bot.serverModule(sim, "PlayerService").changed(entry)
		end)
		sim:run(0.3)
	end
	m.sync()
	if not options.first then
		client.serverPlayer:SetAttribute("FinaleShow", 9001) -- 내 첫 한 방은 이미 본 사람이다
	end
	local x, z = m.Layout.startPoint(slot)
	x += options.off or 0 -- 서버는 가운데에서 5~8 비켜 세운다
	client:moveTo(x, z)
	client:aimAt(Vector3.new(m.Layout.targetCenter(slot, true)))
	m.camera = client.world.dm:GetService("Workspace").CurrentCamera
	m.look = function()
		m.camera.CFrame = m.Layout.startView(client:position())
	end
	m.look()
	sim:run(if options.rebirths then 17 else 1.4) -- 환생 연출이나 내 한 방 뒤의 쉼이 끝날 때까지
	client:moveTo(x, z)
	m.look()
	return m
end

-- 옆 사람 한 명을 세운다. 화면은 없고 서버가 붙이는 표시만 흉내 낸다.
local function friend(m, slot, value)
	local other = m.sim:addClient({ scripts = false })
	if value then
		other.serverPlayer:SetAttribute("FinaleShow", value)
	end
	local x, z = m.Layout.startPoint(slot)
	other:moveTo(x + 5 + #m.others, z)
	table.insert(m.others, other)
	m.sim:run(0.2)
	return other
end

local function fire(m, other, tier, leap)
	m.turn += 1
	other.serverPlayer:SetAttribute(if leap then "LeapShow" else "FinaleShow", m.turn * 1000 + (leap or 0) * 200 + tier)
end

-- 비켜선 자리의 눈.
local function eyeOf(m, off)
	local view = View.new(m.Layout, m.Config, m.slot)
	view.eye += Vector3.new(off, 0, 0)
	return view
end

-- 폭풍이 left 초 뒤에 끝나게 한다. 음수면 이미 끝나 다음 명중에 내 것이 떨어진다.
local function storm(m, left)
	m.entry.session.stormEnd = m.sim.engine:wrap(m.client.world.dm:GetService("Workspace")):GetServerTimeNow() + left
	m.sync()
end

-- 지금 보이는 큰 몸통의 파트.
local function shown(m)
	local out = {}
	for _, part in m.ArrowFx.folder():GetDescendants() do
		if part.Name == "Body" and part.CFrame.Position.Y > -30 then
			table.insert(out, part)
		end
	end
	return out
end

test("옆 사람의 한 방이 20초 이어져도 내 벽, 체력, 골드, 게이지가 그대로다", function(t)
	for _, rebirths in { 0, 30 } do
		local m = visit(t, 4, { rebirths = if rebirths > 0 then rebirths else nil })
		local other = friend(m, 4)
		local p, s = m.entry.profile, m.entry.session
		local walls, gold, hp, charge = m.Rubble.standing(4), p.gold, s.bossHp[4], s.charge
		local toppled, bodies, chips = false, 0, 0
		for frame = 1, 1200 do
			if frame % 42 == 1 then
				fire(m, other, 6 + frame % 5)
			end
			m.sim:run(DT)
			toppled = toppled or m.Rubble.toppling(4)
			bodies = math.max(bodies, m.ArrowFx.stats().bodies)
			chips = math.max(chips, m.DebrisPool.active())
			if m.Rubble.standing(4) ~= walls then
				t.eq(m.Rubble.standing(4), walls, "벽 칸 " .. frame)
				break
			end
		end
		t.eq(#m.drops, 2, "20초에 두 번") -- 15초에 하나
		t.ok(chips > 0 and chips <= 12, "튄 조각 " .. chips)
		t.eq(bodies, 1, "한 번에 하나")
		t.eq(toppled, false, "탑이 안 넘어간다")
		t.eq({ p.gold, s.bossHp[4], s.charge }, { gold, hp, charge }, "받는 것은 그대로")
		t.eq(m.sounds, 2, "소리")
		t.near(m.loud, 0.85 / 3, 1e-6, "내 것의 3분의 1")
		t.eq(#shown(m), 0, "남는 몸통이 없다")
		t.eq(m.sim:errors(), {}, "오류 없음")
	end
end, 6)

test("스무 명이 한꺼번에 쏘아도 어느 자리든 합쳐 15초에 하나이고 모형은 6개 안이다", function(t)
	local m = visit(t, 7, { touch = true })
	for index = 1, 20 do
		friend(m, if index <= 10 then 7 elseif index <= 15 then 6 else 8)
	end
	local most, folders = 0, 0
	local stats = m.client.world.stats
	for frame = 1, 580 do
		for index, other in m.others do
			if (frame + index * 2) % 45 == 0 then
				fire(m, other, (index + frame) % 20 + 1)
			end
		end
		for _ = 1, 2 do -- 한 번에 한 프레임씩 센다
			stats.bulkMoved = 0
			m.sim:run(DT)
			most = math.max(most, stats.bulkMoved or 0)
		end
		folders = math.max(folders, m.ArrowFx.stats().bodies)
	end
	local last
	for _, one in m.drops do
		t.ok(not last or one.at - last >= 15 - 0.01, string.format("%d번 성 %.1f초", one.slot, one.at))
		last = one.at
	end
	t.eq(#m.drops, 2, "19초에 모두")
	-- 먼저 떨어진 것이 어느 자리의 것이든 다른 자리의 것도 15초를 기다린다
	for _, slots in { { 7, 8 }, { 8, 7 } } do
		m.sim:run(16)
		local count = #m.drops
		for index, slot in slots do
			for _, other in m.others do
				if m.Layout.zoneOf(other:position().X, other:position().Z) == slot then
					fire(m, other, 5)
					break
				end
			end
			m.sim:run(if index == 1 then 9 else 0.3)
		end
		t.eq(#m.drops - count, 1, string.format("%d번 다음의 %d번", slots[1], slots[2]))
	end
	t.eq(folders, 1, "떠 있는 몸통은 하나")
	t.ok(m.ArrowFx.models() <= 6, "모형 " .. m.ArrowFx.models())
	t.ok(most <= 200, "한 프레임에 옮긴 파트 " .. most)
	t.ok(m.DebrisPool.active() <= 6 * 3, "조각")
	t.eq(m.sim:errors(), {}, "오류 없음")
end, 8)

test("휴대전화: 내 폭풍이 쏟아지는 동안 떨어져도 한 프레임에 옮기는 파트가 200 아래다", function(t)
	for _, case in { { 5, 6 }, { 9, 13 } } do
		local m = visit(t, case[1], { touch = true })
		local other = friend(m, case[1])
		m.entry.session.stormEnd = m.sim.engine:wrap(m.client.world.dm:GetService("Workspace")):GetServerTimeNow() + 20
		m.sync()
		m.client:touchDown(m.client:find("ArrowHud.FireButton"))
		m.sim:run(2)
		fire(m, other, case[2])
		local stats, most = m.client.world.stats, 0
		for _ = 1, 150 do
			stats.bulkMoved = 0
			m.sim:run(DT)
			most = math.max(most, stats.bulkMoved or 0)
		end
		m.client:touchUp()
		t.eq(#m.drops, 1, "떨어졌다")
		t.ok(most <= 200, string.format("%d번 성: 옮긴 파트 %d", case[1], most))
		print("        옮긴 파트", most)
	end
end, 3)

test("늦게 본 것은 터지지 않고, 내 한 방은 남의 것 때문에 빠지거나 가려지지 않는다", function(t)
	local m = visit(t, 5)
	local other = friend(m, 5, 7010) -- 내가 그 사람을 처음 봤을 때 이미 있던 값
	m.sim:run(2)
	t.eq(#m.drops, 0, "앞의 일은 흘려보낸다")
	-- 내 것이 떨어지는 동안에는 남의 것이 안 나온다
	local aim = Vector3.new(m.Layout.targetCenter(5, true))
	m.ArrowFx.finale(m.client:position(), aim, 5, "default", 5, 0.7)
	t.eq(m.ArrowFx.landing(), true, "떨어지는 중")
	fire(m, other, 6)
	m.sim:run(1)
	t.eq(#m.drops, 0, "내 것이 먼저다")
	t.eq(m.ArrowFx.landing(), false, "닿았다")
	-- 모형 여섯이 다 바빠도 내 것은 꼭 나온다
	m.ArrowFx.ready(10)
	t.eq(m.ArrowFx.models() >= 2, true, "미리 만든다")
	fire(m, other, 6)
	m.sim:run(0.3)
	t.eq(#m.drops, 1, "남의 것")
	local bow = m.client:position()
	for n = 11, 18 do
		m.ArrowFx.step(1) -- 큰 몸통의 한도를 채운다
		m.ArrowFx.volley(bow, aim, n, "default", 1, false, 5, 9)
	end
	m.ArrowFx.finale(bow, aim, 10, "default", 5, 0.7)
	t.eq(m.ArrowFx.landing(), true, "내 한 방은 나온다")
	t.ok(m.ArrowFx.models() <= 6, "모형은 여섯까지")
	m.sim:run(0.5)
	t.eq(#m.sim:errors(), 0, "오류 없음")
end, 3)

test("떨어지는 곳은 그 사람이 선 성이다. 남이 보낸 겨눈 곳은 쓰지 않는다", function(t)
	local m = visit(t, 7)
	local L = m.Layout
	local other = friend(m, 8)
	other.serverPlayer:SetAttribute("ArrowAim", m.client:position() + Vector3.new(0, 3, 0))
	m.sim:run(0.2)
	fire(m, other, 10)
	m.sim:run(0.2)
	t.eq(#m.drops, 1, "옆 성")
	t.eq(m.drops[1].slot, 8, "그 사람의 성")
	t.eq(L.zoneOf(m.drops[1].point.X, m.drops[1].point.Z), 8, "그 성의 자리")
	-- 날아가는 동안 내 몸 가까이 오지 않고, 시작 카메라에서 보인다
	local view, seen, near = View.new(L, m.Config, 7), 0, math.huge
	for _ = 1, 90 do
		m.sim:run(DT)
		local parts = shown(m)
		if #parts > 0 then
			seen = math.max(seen, (View.share(view, parts, 16 / 9)))
		end
		for _, part in parts do
			near = math.min(near, (part.CFrame.Position - m.client:position()).Magnitude - part.Size.Magnitude / 2)
		end
	end
	t.ok(seen > 0.8, string.format("보이는 몫 %.2f", seen))
	t.ok(near > 15, string.format("가장 가까울 때 %.0f", near))
	-- 두 성 너머, 마차 길, 240 밖은 그리지 않는다
	m.sim:run(16)
	for _, at in { { L.startPoint(5) }, { L.startPoint(1) }, { L.fieldStart("wagon") } } do
		other:moveTo(at[1], at[2])
		m.sim:run(0.2)
		fire(m, other, 9)
		m.sim:run(0.5)
	end
	t.eq(#m.drops, 1, "멀면 없다")
	-- 내가 성 앞이 아니면 없다
	other:moveTo(L.startPoint(7))
	m.client:moveTo(L.fieldStart("rock"))
	m.sim:run(1)
	fire(m, other, 9)
	m.sim:run(0.5)
	t.eq(#m.drops, 1, "내가 밖이면 없다")
end, 4)

test("같은 자리의 것은 오른쪽 날개벽을 스치고 내려와, 보스를 가리지 않고 화면에 보인다", function(t)
	for _, case in { { 1, 7 }, { 4, 6 }, { 5, 10 }, { 8, 13 }, { 10, 20 } } do
		local slot, tier = case[1], case[2]
		local m = visit(t, slot)
		local other = friend(m, slot)
		local view = View.new(m.Layout, m.Config, slot)
		fire(m, other, tier)
		local seen, covered, frames = 0, 0, 0
		for _ = 1, 150 do
			m.sim:run(DT)
			local parts = shown(m)
			if #parts > 0 then
				local share = View.share(view, parts, 16 / 9)
				seen = math.max(seen, share)
				frames += if share > 0.5 then 1 else 0
				covered = math.max(covered, View.covered(view, parts))
			end
		end
		local one = m.drops[1]
		t.ok(one and one.point.X > m.Layout.stageX(slot) + m.Config.Stages[slot].gateW / 2, slot .. "번: 오른쪽 날개")
		t.ok(seen > 0.8 and frames >= 25, string.format("%d번: 보이는 몫 %.2f, %d프레임", slot, seen, frames))
		t.ok(covered <= 0.1, string.format("%d번: 보스를 가린 몫 %.2f", slot, covered))
	end
end, 6)

test(
	"서버가 세우는 비켜선 자리에서도 두 길이 다 보이고, 1번 성에서는 화약통 바깥에 떨어진다",
	function(t)
		for _, case in { { 1, 7 }, { 2, 7 }, { 3, 6 }, { 4, 10 } } do
			local slot, tier = case[1], case[2]
			for _, off in { -6.5, 6.5 } do
				local m = visit(t, slot, { off = off })
				local view = eyeOf(m, off)
				for _, at in { slot, slot + 1 } do
					m.sim:run(if at > slot then 15 else 0) -- 앞의 것 뒤로 15초
					local other = friend(m, at)
					fire(m, other, tier)
					local seen, frames, covered, hits, low = 0, 0, 0, 0, math.huge
					for _ = 1, 140 do
						m.sim:run(DT)
						local parts = shown(m)
						if #parts > 0 then
							local share = View.share(view, parts, 16 / 9)
							seen = math.max(seen, share)
							frames += if share > 0.5 then 1 else 0
							covered = math.max(covered, View.covered(view, parts))
						end
					end
					local label = string.format(
						"%d번 성 %+.1f, %d번의 것: %.2f, %d프레임, 가린 몫 %.2f",
						slot,
						off,
						at,
						seen,
						frames,
						covered
					)
					print("        " .. label)
					t.ok(frames >= 20, label)
					t.ok(covered <= 0.1, label)
				end
				if slot == 1 then
					local away = m.drops[1].point.X - m.Layout.stageX(1)
					-- 왼쪽에 선 사람에게는 화면 안에 드는 만큼만 바깥이다
					t.ok(away >= m.Layout.BARRELS[6] + (if off > 0 then 3 else -0.5), "화약통 바깥 " .. away)
				end
				t.eq(#m.drops, 2, "둘 다 떨어졌다")
			end
		end
	end,
	8
)

test("3단계 뛰기는 어디서든 내 성에 떨어지고 이름이 2초 보인다. 2단계는 아니다", function(t)
	local m = visit(t, 9, { touch = true })
	local other = friend(m, 1) -- 아주 멀다
	fire(m, other, 12, 2)
	m.sim:run(3)
	t.eq(#m.drops, 0, "2단계")
	fire(m, other, 15, 3)
	local began = m.sim.sched.now
	local chips, named, from = 0, 0, nil
	local label
	for _ = 1, 360 do
		m.look()
		m.sim:run(DT)
		chips = math.max(chips, m.DebrisPool.active())
		local board = m.ArrowFx.folder():FindFirstChild("OtherName")
		board = board and board:FindFirstChildOfClass("BillboardGui")
		if board and board.Enabled then
			named += DT
			from = from or m.sim.sched.now
			label = board
		end
	end
	t.eq(#m.drops, 1, "하나")
	t.eq(m.drops[1].slot, 9, "내 성에")
	t.near(m.drops[1].at - began, 1.9, 0.15, "뛴 사람이 터지는 때")
	t.ok(chips > 0 and chips <= 12, "전화의 조각 " .. chips)
	t.near(named, 2, 0.1, "이름")
	t.eq(label and label.Label.Text, other.player.DisplayName .. "님의 " .. m.Formulas.arrowDef(15).short .. "!", "누구의 무엇")
	-- 30초에 하나
	local before = #m.drops
	fire(m, other, 15, 3)
	m.sim:run(4)
	t.eq(#m.drops, before, "바로 또 오지 않는다")
	-- 전화의 단추에 가리지 않는다. 이름이 길어도, 어느 성에서도
	local root = m.client:find("ArrowHud.Root")
	local scale = root:FindFirstChildOfClass("UIScale").Scale
	local buttons = { { m.client:find("ArrowHud.FireButton"), 1 } }
	for _, item in root:GetChildren() do
		if item:IsA("GuiButton") and item.Visible then
			table.insert(buttons, { item, scale })
		end
	end
	t.ok(#buttons >= 5, "단추 " .. #buttons)
	local names = { "가나다라마바사아자차", "WWWWWWWWWWWWWWWWWWWW", "arrowmaster20kid_xxx", "콩" }
	for turn = 0, 29 do
		local slot, off = turn % 10 + 1, ({ 0, -8, 8 })[turn // 10 + 1]
		local def, name = m.Config.Stages[slot], names[(turn + turn // 10) % 4 + 1]
		local x = m.Layout.stageX(slot) + (def.castleW / 2 - def.towerW + def.gateW / 2) / 2
		local sx, sz = m.Layout.startPoint(slot)
		m.camera.CFrame = m.Layout.startView(Vector3.new(sx + off, 3, sz))
		m.client:moveTo(sx + off, sz)
		m.ArrowFx.otherFinale(20, Vector3.new(x, def.wallH, m.Layout.WALL_Z + 2), slot, 0.1, name)
		local view = View.new(m.Layout, m.Config, slot)
		view.eye += Vector3.new(off, 0, 0)
		local d = label.Parent.CFrame.Position - view.eye
		local ahead, up = -d.Z * view.cos + d.Y * view.sin, d.Y * view.cos + d.Z * view.sin
		local middle, high = (d.X / (ahead * view.half * 568 / 320) + 1) * 284, (1 - up / (ahead * view.half)) * 160
		local wide, size = 0, label.Label.TextSize
		for _, code in utf8.codes(label.Label.Text) do
			wide += (if code > 0x1100 then 0.92 elseif code == 0x2026 then 0.9 else 0.6) * size
		end
		local left, right, top, low = middle - wide / 2, middle + wide / 2, high - size * 0.6, high + size * 0.6
		t.ok(
			left >= 4 and right <= 564 and top >= Sim.Engine.TOPBAR_INSET,
			string.format("%d번 %+d %s %.0f~%.0f, %.0f", slot, off, label.Label.Text, left, right, high)
		)
		for _, one in buttons do
			local wrapped, k = m.sim.engine:wrap(one[1]), one[2]
			local at, long = wrapped.AbsolutePosition * k, wrapped.AbsoluteSize * k
			local y = at.Y + Sim.Engine.TOPBAR_INSET
			local cross = math.min(at.X + long.X, right) - math.max(at.X, left) > 0.5 and math.min(y + long.Y, low) - math.max(y, top) > 0.5
			t.eq(cross, false, string.format("%d번 글 %.0f~%.0f 과 %s %.0f", slot, top, low, one[1].Name, y))
		end
		m.sim:run(1.7)
	end
	t.eq(m.sim:errors(), {}, "오류 없음")
end, 4)

test("내 큰 한 방이 곧 떨어질 때와, 처음 온 사람의 첫 고래 전에는 남의 것이 안 나온다", function(t)
	local m = visit(t, 5)
	local other = friend(m, 5)
	local function shot()
		fire(m, other, 6)
		m.sim:run(0.3)
		return #m.drops
	end
	storm(m, 1.3)
	t.eq(shot(), 0, "폭풍이 1초 남았다")
	m.sim:run(1)
	t.eq(m.ClientState.finaleReady(), true, "다음 명중에 내 것이다")
	t.eq(shot(), 0, "폭풍이 막 끝났다")
	m.sim:run(3)
	t.eq(shot(), 1, "안 쏘고 서 있으면 3초 뒤에는 나온다")
	m.sim:run(15)
	storm(m, 10)
	t.eq(shot(), 2, "폭풍이 넉넉히 남았으면 나온다")
	-- 쉬다가 다시 쏘기 시작하면 바로 내 것이 떨어진다
	storm(m, -1)
	m.sim:run(16)
	m.client:mouseDown()
	m.sim:run(0.15)
	t.eq(shot(), 2, "다시 쏘기 시작했다")
	m.client:mouseUp()
	t.eq(m.sim:errors(), {}, "오류 없음")
end, 4)

test(
	"처음 온 아이의 첫 고래는 내 것이다. 옆 사람이 쉬지 않고 쏘아도 그 앞에 아무것도 안 떨어진다",
	function(t)
		local sim, client = Bot.start(t, { studio = false })
		local entry = Bot.entryOf(sim, client)
		local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
		local L = client:require("ReplicatedStorage.Shared.Layout")
		local drops, both = {}, 0
		local drop = ArrowFx.otherFinale
		ArrowFx.otherFinale = function(...)
			local whole = drop(...)
			if whole > 0 then
				table.insert(drops, sim.sched.now)
			end
			return whole
		end
		local other = sim:addClient({ scripts = false })
		local x, z = L.startPoint(1)
		other:moveTo(x + 5, z)
		Bot.faceStage(client, 1, z)
		client:mouseDown()
		local mine
		for frame = 1, 60 * 12 do
			if frame % 60 == 0 then
				other.serverPlayer:SetAttribute("FinaleShow", frame // 60 * 1000 + 7)
			end
			sim:run(DT)
			if not mine and client.player:GetAttribute("FinaleShow") then
				mine = sim.sched.now
			end
			both += if ArrowFx.landing() and drops[1] and sim.sched.now - drops[#drops] < 2 then 1 else 0
		end
		client:mouseUp()
		t.ok(mine, "내 첫 한 방")
		t.ok(drops[1] and mine and drops[1] >= mine + 1.2, string.format("내 것 %.1f, 남의 것 %.1f", mine or -1, drops[1] or -1))
		t.eq(both, 0, "함께 떠 있지 않다")
		t.ok(entry.profile.best >= 1, "논다")
		t.eq(sim:errors(), {}, "오류 없음")
	end,
	4
)

test("휴대전화: 뒤쪽 성에서 쏘며 놀아도 옆 사람의 몸통이 돌을 쏟는다", function(t)
	local m = visit(t, 8, { touch = true })
	local other = friend(m, 8)
	local count, biggest = 0, 0
	local spawn = m.DebrisPool.spawn
	local wing = m.Layout.stageX(8) + m.Config.Stages[8].gateW / 2
	local high = m.Config.Stages[8].wallH
	storm(m, 30)
	m.client:touchDown(m.client:find("ArrowHud.FireButton"))
	-- 내 조각이 한도의 반을 넘을 때까지 쏜다
	local busy = m.sim:runUntil(function()
		return m.DebrisPool.active() > 24
	end, 12)
	t.ok(busy, "내 조각이 많다")
	local watching = false
	m.DebrisPool.spawn = function(cf, size, ...)
		if watching and cf.Position.X > wing and cf.Position.Y >= high then
			count += 1
			biggest = math.max(biggest, size.X)
		end
		return spawn(cf, size, ...)
	end
	local stats, most = m.client.world.stats, 0
	for _, leap in { 0, 3 } do
		count, watching = 0, true
		storm(m, 30)
		fire(m, other, 9, if leap > 0 then leap else nil)
		for _ = 1, 60 * (if leap > 0 then 3 else 1) do
			stats.bulkMoved = 0
			m.sim:run(DT)
			most = math.max(most, stats.bulkMoved or 0)
			if count == 0 then
				busy = m.DebrisPool.active() > 20
			end
		end
		print("        돌", count, biggest, busy, most)
		t.ok(busy, "떨어질 때 내 조각이 반을 넘었다")
		t.ok(count >= (if leap > 0 then 8 else 4), "쏟아진 돌 " .. count)
	end
	m.client:touchUp()
	t.ok(m.DebrisPool.active() <= 40, "한도는 그대로")
	t.ok(most <= 200, "옮긴 파트 " .. most)
	t.eq(m.sim:errors(), {}, "오류 없음")
end, 4)

test("내 큰 순간에는 거르고, 움직임 줄이기에서는 먼지만 난다", function(t)
	local m = visit(t, 4)
	local other = friend(m, 4)
	local function none(label)
		fire(m, other, 6)
		m.sim:run(0.3)
		t.eq(#m.drops, 0, label)
	end
	m.sim.sched:spawn(function()
		m.LeapFx.play({ arrow = 7, leap = 3, stage = 4 }, m.client:position())
	end)
	m.sim:run(0.5)
	none("내 뛰기")
	m.LeapFx.clear()
	m.entry.profile.gift, m.entry.profile.rampage = 1, 2
	m.sync()
	none("꽂은 화살의 폭주")
	m.entry.profile.gift, m.entry.profile.rampage = 0, 0
	m.sync()
	m.client.serverPlayer:SetAttribute("FinaleShow", 1004)
	m.sim:run(0.3)
	none("내 한 방이 시작됐다")
	m.sim:run(1.5)
	m.StageView.collapse(4)
	m.sim:run(0.2)
	none("내 성이 막 무너졌다")
	m.sim:run(3)
	fire(m, other, 6)
	m.sim:run(0.3)
	t.eq(#m.drops, 1, "그 뒤에는 나온다")
	t.ok(m.drops[1].point.Y < m.Config.Stages[4].wallH / 4, "무너진 성에서는 돌무더기에")

	local calm = visit(t, 4, { calm = true })
	local someone = friend(calm, 4)
	local before = calm.DebrisPool.active()
	fire(calm, someone, 6)
	local parts = 0
	for _ = 1, 60 do
		calm.sim:run(DT)
		parts = math.max(parts, #shown(calm), calm.DebrisPool.active() - before)
	end
	t.eq(#calm.drops, 1, "알리기는 한다")
	t.eq(parts, 0, "떨어지는 몸통도 조각도 없다")
	t.eq(calm.sim:errors(), {}, "오류 없음")
end, 4)
