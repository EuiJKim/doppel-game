-- 6판 일 4: 뛰기의 쉼, 5분 구멍 메우기.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local test = Check.test

Check.group("6판: 뛰기의 쉼")

test("쌍둥이 둘째는 닿을 시각을 싣고, 쉼이 걸리면 쉼이 끝난 뒤에 떨어지기 시작한다", function(t)
	local sim, client = Bot.start(t)
	local entry = Bot.entryOf(sim, client)
	local Config = client:require("ReplicatedStorage.Shared.Config")
	local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
	local delay = Config.Storm.finaleDelay
	local drops, hits = {}, {}
	local finale = ArrowFx.finale
	ArrowFx.finale = function(...)
		table.insert(drops, sim.sched.now)
		return finale(...)
	end
	client:require("ReplicatedStorage.Shared.Net").Hit.OnClientEvent:Connect(function(result)
		if result.finale then
			table.insert(hits, { at = sim.sched.now, again = result.again, againAt = result.againAt })
		end
	end)
	for _, quiet in { 0, Config.Leap.hush } do
		local rest = if quiet > 0 then quiet + Config.Leap.echo else 0
		table.clear(drops)
		table.clear(hits)
		entry.session.charge = 0
		entry.session.stormEnd = 1
		Bot.faceStage(client, 1)
		client:mouseDown()
		sim:runUntil(function()
			return entry.session.finale ~= nil
		end, 3)
		client:mouseUp()
		local landing = entry.session.finale.at
		entry.session.finale.echo = 0.5
		if quiet > 0 then
			entry.session.quiet = landing + quiet
		end
		sim:run(5)
		t.eq({ #drops, #hits, hits[1].again, hits[2].again }, { 2, 2, true, false }, "두 번 떨어진다")
		t.near(hits[1].againAt, landing + rest + delay, 0.06, "둘째가 닿을 시각")
		t.near(hits[2].at - hits[1].at, rest + delay, 0.06, "둘째의 결과가 온 때")
		t.near(drops[2], hits[2].at - delay, 0.1, "그 앞에 떨어지기 시작한다")
	end
end, 5)

----------------------------------------------------------------------------------------------------
-- 화면: 뛴 프레임부터 일어난 일을 시각과 함께 적는다

local Sim = Check.Sim
local R = Sim.R
local Vector3 = R.Vector3

local function constant(value)
	return function()
		return value
	end
end

-- n번까지 가진 사람으로 만든다(환생 수는 그대로 두어 화면이 환생 연출을 하지 않게 한다).
local function own(m, profile, n)
	for i = 1, math.min(n, 10) do
		profile.owned[i], profile.gates[i] = true, true
	end
	if n > 10 then
		profile.tier, profile.tierGate = n, n
	end
	profile.best, profile.equipped = n, n
	return profile
end

local function visit(t, n, options)
	options = options or {}
	local sim, client, store = Bot.start(t, { studio = false, client = { touch = options.touch } })
	local entry = Bot.entryOf(sim, client)
	local m = { sim = sim, client = client, store = store, entry = entry, slot = math.min(n, 10), log = {} }
	for _, name in { "Config", "Profile", "Rules", "Formulas", "Layout" } do
		m[name] = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
	end
	for _, name in { "ArrowFx", "Banner", "LeapFx", "StageView", "Rubble", "Sfx", "ClientState" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	own(m, entry.profile, n)
	entry.profile.speedLv = options.speedLv or 0
	entry.profile.level, entry.profile.skills = 61, options.skills or {}
	for key, value in m.Rules.newSession(entry.profile) do
		entry.session[key] = value
	end
	entry.session.bossHp[m.slot] = 1e300
	local space = sim.engine:wrap(client.world.dm:GetService("Workspace"))
	function m.now()
		return space:GetServerTimeNow()
	end
	function m.push()
		sim.sched:spawn(function()
			Bot.serverModule(sim, "PlayerService").changed(entry)
		end)
		sim:run(0.5)
	end
	m.push()
	Bot.faceStage(client, m.slot)
	client:aimAt(Vector3.new(m.Layout.targetCenter(m.slot, true)))
	sim:run(1)

	local function note(kind, text)
		table.insert(m.log, { at = sim.sched.now, kind = kind, text = text })
	end
	local function spy(owner, name, kind, pick)
		local real = owner[name]
		owner[name] = function(...)
			note(kind, tostring(pick(...)))
			return real(...)
		end
	end
	spy(m.ArrowFx, "number", "글", function(_, text)
		return text
	end)
	spy(m.Banner, "show", "글", function(text)
		return text
	end)
	spy(m.Rubble, "collapse", "성", function(slot)
		return slot
	end)
	spy(m.Rubble, "topple", "탑", function(slot, side)
		return slot .. "," .. side
	end)
	spy(m.ArrowFx, "finale", "고래", function()
		return "떨어진다"
	end)
	spy(client:require("ReplicatedStorage.Client.Aura"), "levelUp", "빛", function(level)
		return level
	end)
	-- 솟은 조각: 화면의 가로 반각을 1 로 친 자리(16:9)
	local wide = math.tan(math.rad(m.Layout.CAMERA_FOV / 2)) * 16 / 9
	spy(client:require("ReplicatedStorage.Client.DebrisPool"), "spawn", "조각", function(cf)
		local p = client.world.dm:GetService("Workspace").CurrentCamera.CFrame:PointToObjectSpace(cf.Position)
		return if p.Z < 0 then p.X / -p.Z / wide else 99
	end)
	local play = m.LeapFx.play
	m.LeapFx.play = function(...)
		play(...)
		m.t0 = m.t0 or sim.sched.now
		table.clear(m.log) -- 성이 무너지는 소리와 낮은 음까지는 쉼의 앞이다
	end
	sim.engine.onSound = function(name)
		note("소리", name)
	end
	return m
end

-- 다음에 맞는 한 발이 꼭 steps 단계를 뛰게 하고, 뛸 때까지 쏜다. 뛴 뒤로 seconds 초를 더 돌린다.
local function jump(t, m, steps, seconds)
	local p = m.entry.profile
	p.leapWait[steps - 1] = 1e6
	m.entry.session.bossHp[m.slot] = 1
	m.Rules.nextIsSure(p)
	m.push()
	m.client:mouseDown()
	t.ok(
		m.sim:runUntil(function()
			return m.t0 ~= nil
		end, 6),
		"뛰었다"
	)
	m.sim:run(seconds)
	m.client:mouseUp()
end

-- 뛴 뒤 from~to 초에 일어난 kind 의 글들.
local function between(m, kind, from, to)
	local out = {}
	for _, item in m.log do
		local age = item.at - m.t0
		if item.kind == kind and age >= from and age <= to then
			table.insert(out, { at = age, text = item.text })
		end
	end
	return out
end

local function first(m, kind, text)
	for _, item in m.log do
		if item.kind == kind and string.find(item.text, text, 1, true) then
			return item.at - m.t0
		end
	end
	return nil
end

local EDGE = 0.04 -- 프레임 두 장

test(
	"3단계를 뛴 뒤 터질 때까지 한 방, 돌파, 폭풍, 큰 글씨가 하나도 없다(느린 연사, 빠른 연사, 폭풍 속)",
	function(t)
		for _, speedLv in { 0, 24 } do
			for _, storm in { false, true } do
				local label = string.format("연사 %d%s", speedLv, if storm then ", 폭풍" else "")
				local m = visit(t, 12, { speedLv = speedLv })
				if storm then
					m.entry.session.stormEnd = m.now() + 1e6
				end
				m.entry.session.charge = 0.99
				jump(t, m, 3, 4)
				local hush = m.Config.Leap.hush
				for _, item in between(m, "글", 0, hush - EDGE) do
					for _, word in { "한 방!", "돌파!", "폭풍!", "3단계", "뛰었다" } do
						t.ok(not string.find(item.text, word, 1, true), string.format("%s: %.2f초에 %s", label, item.at, item.text))
					end
				end
				t.near(first(m, "글", "3단계 뛰었다!"), hush, EDGE, label .. ": 큰 글씨")
				t.near(first(m, "글", "3단계!"), hush, EDGE, label .. ": 셋째")
				local hit = first(m, "글", "한 방!")
				t.ok(hit and hit >= hush - EDGE and hit < hush + 0.8, label .. ": 폭주가 바로 뒤에 온다 " .. tostring(hit))
			end
		end
	end,
	10
)

test(
	"뛴 프레임 뒤로 터질 때까지 가락과 단추 소리만 난다(장치가 터지는 중에도, 황금 보스가 서 있어도)",
	function(t)
		for _, case in { "장치", "황금", "폭풍" } do
			local m = visit(t, 3, { speedLv = 24 })
			if case == "장치" then
				m.StageView.onHit({
					kind = 2,
					stage = 3,
					toy = 1,
					flag = false,
					finale = false,
					hp = 1,
					maxHp = 2,
					golden = false,
					cells = 0,
					crit = false,
				}, Vector3.new(m.Layout.targetCenter(3, true)))
			elseif case == "황금" then
				m.entry.session.goldenEnd[3] = m.now() + 1e6
			else
				m.entry.session.stormEnd = m.now() + 1e6
			end
			jump(t, m, 3, 3)
			local hush = m.Config.Leap.hush
			local notes = 0
			for _, item in between(m, "소리", 0, hush - EDGE) do
				local free = item.text == "Arrow_note" or item.text == "Arrow_click"
				t.ok(free, string.format("%s: %.2f초에 %s", case, item.at, item.text))
				notes += 1
			end
			t.ok(notes >= 2, case .. ": 단계마다 음이 난다")
			t.eq(#between(m, "소리", m.Config.Leap.hush - 0.7, hush - EDGE), 0, case .. ": 2단계 뒤는 완전한 고요")
			t.near(first(m, "소리", "giantBurst"), hush, EDGE, case .. ": 그리고 터진다")
			t.near(first(m, "소리", "collapse"), hush, EDGE, case .. ": 성이 무너지는 소리")
		end
	end,
	10
)

test("2단계와 3단계는 터질 때까지 똑같고, 같은 때 터지고, 그때 눈앞에서 하나가 무너진다", function(t)
	for _, n in { 3, 9, 12 } do
		local seen = {}
		for _, steps in { 2, 3 } do
			local m = visit(t, n)
			local label = string.format("%d번에서 %d단계", n, steps)
			jump(t, m, steps, 0.1)
			local looks = {}
			local hush = m.Config.Leap.hush
			for _ = 1, 400 do
				local age = m.sim.sched.now - m.t0
				if age > hush - EDGE then
					break
				end
				local parts, biggest = 0, 0
				for _, part in m.ArrowFx.folder():GetDescendants() do
					if part.Name == "LeapRay" then
						parts += 1
					elseif part.Name == "LeapBody" then
						biggest = math.max(biggest, math.round(part.Size.Magnitude * 10 - 0.5) // 1)
					end
				end
				local state = m.ClientState.get()
				table.insert(looks, { parts, state.profile.equipped, state.profile.rampage })
				m.sim:run(1 / 60)
			end
			m.sim:run(3)
			seen[steps] = {
				looks = looks,
				burst = first(m, "글", "단계 뛰었다!"),
				beats = { first(m, "글", "1단계!"), first(m, "글", "2단계!") },
			}
			t.near(seen[steps].burst, hush, EDGE, label .. ": 터지는 때")
			if n == 9 then
				t.eq(#between(m, "탑", 0, 9), 0, label .. ": 화면 밖의 10번 탑은 안 넘긴다")
				for wave = 0, 1 do
					local seen9 = 0
					for _, item in between(m, "조각", hush - 0.1 + wave * 0.45, hush + 0.1 + wave * 0.45) do
						seen9 += if math.abs(tonumber(item.text)) < 0.9 then 1 else 0
					end
					t.ok(seen9 >= 20, string.format("%s: %d번째로 솟은 조각 %d개가 화면 안", label, wave + 1, seen9))
				end
				t.near(first(m, "소리", "collapse"), hush, 0.1, label .. ": 무너지는 소리")
			elseif n == 12 then
				t.near(first(m, "탑", "10,-1"), hush, 0.1, label .. ": 왼쪽 탑")
				t.near(first(m, "탑", "10,1"), hush, 0.1, label .. ": 오른쪽 탑")
			else
				t.near(first(m, "성", "4"), hush, 0.1, label .. ": 지나친 4번 성")
				if steps == 3 then
					t.ok(first(m, "성", "5") > hush + 0.2, label .. ": 5번 성은 그다음")
				end
			end
			t.eq(m.ClientState.get().profile.equipped, n + steps, label .. ": 든 화살이 돌아온다")
			t.eq(m.sim:errors(), {}, label .. ": 오류 없음")
		end
		t.near(seen[2].burst, seen[3].burst, 1 / 60 + 1e-6, n .. "번: 터지는 때가 같다")
		t.near(seen[2].beats[1], seen[3].beats[1], 1 / 60 + 1e-6, n .. "번: 첫 박자")
		t.near(seen[2].beats[2], seen[3].beats[2], 1 / 60 + 1e-6, n .. "번: 둘째 박자")
		local same = math.min(#seen[2].looks, #seen[3].looks)
		local off = 0
		for index = 1, same do
			local a, b = seen[2].looks[index], seen[3].looks[index]
			if a[1] ~= b[1] or a[2] ~= b[2] or a[3] ~= b[3] then
				off += 1
			end
		end
		t.ok(
			same > 80 and off <= 4,
			string.format("%d번: 햇살, 든 화살, 폭주 수가 같다(%d장 가운데 %d장 다름)", n, same, off)
		)
	end
end, 15)

test(
	"뛰어서 지나친 마차 길과 채석장은 터지고 큰 글씨가 진 뒤에 알린다. 쉼에는 낮은 음과 단계 음뿐이다",
	function(t)
		for _, case in { { 2, 2 }, { 3, 2 }, { 3, 3 } } do
			local n, steps = case[1], case[2]
			local m = visit(t, n)
			local label = string.format("%d번에서 %d단계", n, steps)
			jump(t, m, steps, 1.2)
			local title = m.client:find(Bot.HUD .. "BannerTitle")
			t.ok(title.TextTransparency > 0.9, label .. ": 쉬는 동안 큰 글씨가 없다")
			t.eq(m.client:find(Bot.HUD .. "RockButton").Visible, false, label .. ": 단추도 아직")
			-- 그사이 다른 축하가 와도 쉼을 깨지 않는다
			m.Sfx.fanfare(true)
			m.Banner.show("도감 한 줄 완성!", "", R.Color3.new(1, 1, 1), m.Banner.LIGHT)
			m.sim:run(0.4)
			t.ok(title.TextTransparency > 0.9, label .. ": 끼어든 글씨도 기다린다")
			m.sim:run(6)
			local hush = m.Config.Leap.hush
			local notes = between(m, "소리", 0, hush - EDGE)
			t.eq(#notes, 2, label .. ": 단계 음 둘")
			t.ok(first(m, "글", "도감") < hush, label .. ": 쉬는 동안 부른 글이 있다")
			for index, beat in { 0.55, 1.05 } do
				t.near(notes[index] and notes[index].at or 0, beat, EDGE, label .. ": 음의 때")
			end
			local opened = 0
			for _, place in { "마차 길이 열렸습니다!", "채석장이 열렸습니다!" } do
				local at = first(m, "글", place)
				if at then
					opened += 1
					t.ok(at > hush + 3, string.format("%s: %s %.2f초", label, place, at))
				end
			end
			t.ok(opened > 0, label .. ": 그래도 알린다")
			t.eq(m.sim:errors(), {}, label .. ": 오류 없음")
		end
	end,
	8
)

test("뛰면서 함께 나온 별난 화살은 뛰기의 큰 글씨가 진 뒤에 머리 위로 온다", function(t)
	local m = visit(t, 12)
	local rules = m.Rules.resolveShot
	m.Rules.resolveShot = function(...)
		local result, loot, more = rules(...)
		if loot and loot.leap > 1 then
			loot.rare, loot.rareBody = 2, 7
		end
		return result, loot, more
	end
	jump(t, m, 3, 8)
	local name = m.client:require("ReplicatedStorage.Client.RareFx").name(2, 7)
	local at = first(m, "글", name)
	t.ok(at ~= nil and at > m.Config.Leap.hush + 3, "별난 화살의 글 " .. tostring(at))
	t.eq(m.sim:errors(), {}, "오류 없음")
end, 3)

test("쉬는 동안 다음 성으로 가라고 하지 않고, 창을 여닫아도 안내 글이 돌아온다", function(t)
	for _, steps in { 2, 3 } do
		local m = visit(t, 3)
		jump(t, m, steps, 0.3)
		local label = steps .. "단계"
		local button, hint = m.client:find(Bot.HUD .. "NextButton"), m.client:find(Bot.HUD .. "Hint")
		t.eq(button.Visible, false, label .. ": 쉬는 동안 단추가 없다")
		local x = m.client:position().X
		m.client:keyPress(R.Enum.KeyCode.G)
		m.sim:run(0.5)
		t.near(m.client:position().X, x, 3, label .. ": G 를 눌러도 제자리")
		t.ok(not string.find(m.client:text(Bot.HUD .. "Target.Sub"), "이상이 있어야", 1, true), label .. ": 빨간 글이 없다")
		m.client:keyPress(R.Enum.KeyCode.E)
		m.sim:run(2.2)
		m.client:keyPress(R.Enum.KeyCode.E)
		m.sim:run(0.3)
		t.eq(button.Visible, true, label .. ": 터진 뒤에는 단추가 있다")
		t.ok(hint.Text ~= "" and hint.Visible, label .. ": 안내 글이 돌아온다")
		m.client:keyPress(R.Enum.KeyCode.G)
		m.sim:run(0.5)
		t.near(m.client:position().X, m.Layout.stageX(3 + steps), 12, label .. ": 이제 G 로 간다")
		t.ok(
			not string.find(m.client:text(Bot.HUD .. "Target.Sub"), "이상이 있어야", 1, true),
			label .. ": 새 성을 부술 수 있다"
		)
	end
end, 6)

test("뛰면서 오른 빛은 터진 뒤에 켜진다", function(t)
	for _, case in { { 3, 3 }, { 9, 2 }, { 9, 3 } } do
		local m = visit(t, case[1])
		jump(t, m, case[2], 6)
		local at = first(m, "빛", "")
		local label = string.format("%d번에서 %d단계", case[1], case[2])
		t.ok(at ~= nil and at > m.LeapFx.SECONDS + 0.5, label .. ": " .. tostring(at))
	end
end, 5)

test("단계 글은 서로 겹치지 않고, 폭주의 첫 글은 큰 글씨 아래에 뜬다", function(t)
	for _, touch in { false, true } do
		local label = if touch then "휴대전화" else "PC"
		-- 작은 화면(세로 320, 창 720)에서 52픽셀 글자 셋의 폭. 글자 폭은 어림이다(실기에서 못 봤다)
		local m = visit(t, 12, { touch = touch })
		local camera = m.client.world.dm:GetService("Workspace").CurrentCamera
		local x, z = m.Layout.startPoint(10)
		m.client:moveTo(x, z)
		camera.CFrame = m.Layout.startView(m.client:position())
		local spots = {}
		local number = m.ArrowFx.number
		m.ArrowFx.number = function(position, text, ...)
			local p = camera.CFrame:PointToObjectSpace(position)
			table.insert(spots, { text = text, x = p.X, y = p.Y, z = -p.Z })
			return number(position, text, ...)
		end
		jump(t, m, 3, 3)
		local steps, hit = {}, nil
		for _, spot in spots do
			local step = string.match(spot.text, "^(%d)단계!$")
			if step then
				steps[tonumber(step)] = spot
			elseif string.find(spot.text, "한 방!", 1, true) then
				hit = hit or spot
			end
		end
		t.ok(steps[3] ~= nil and hit ~= nil, label .. ": 글이 다 나온다")
		local tall = if touch then 320 else 720
		local perPixel = 2 * steps[1].z * math.tan(math.rad(m.Layout.CAMERA_FOV / 2)) / tall
		local wide = 52 * 2.6 * perPixel
		local drift = 4.5 -- ArrowFx.number 가 좌우로 흩는 폭
		for index = 1, 2 do
			local gap = math.abs(steps[index].x - steps[index + 1].x) - 2 * drift
			t.ok(gap >= wide, string.format("%s: %d단계와 %d단계의 사이 %.1f, 글의 폭 %.1f", label, index, index + 1, gap, wide))
			t.ok(math.abs(steps[index].x) + drift + wide / 2 <= tall / 2 * perPixel * 16 / 9, label .. ": 화면 안")
		end
		if not touch then
			-- 큰 글씨와 그 밑의 줄은 화면 위에서 30~40%. 글은 5스터드 떠오른다
			t.ok(hit.y + 5 <= 0, string.format("첫 한 방의 높이 %.1f", hit.y + 5))
		end
	end
end, 5)

test("쌍둥이 첫째가 3단계를 뛰면 둘째의 고래는 터진 뒤에 떨어지고, 닿는 때와 결과가 맞는다", function(t)
	local m = visit(t, 12, { speedLv = 24 })
	local p, s = m.entry.profile, m.entry.session
	local hits = {}
	m.client:require("ReplicatedStorage.Shared.Net").Hit.OnClientEvent:Connect(function(result)
		if result.finale then
			table.insert(hits, { at = m.sim.sched.now, againAt = result.againAt })
		end
	end)
	s.stormEnd = 1 -- 폭풍이 막 끝났다: 다음 명중에서 큰 한 방이 떨어진다
	m.client:mouseDown()
	t.ok(
		m.sim:runUntil(function()
			return s.finale ~= nil
		end, 3),
		"큰 한 방"
	)
	m.client:mouseUp()
	s.finale.echo = 0.5
	p.leapWait[2] = 1e6
	s.bossHp[10] = 1
	m.Rules.nextIsSure(p)
	m.sim:runUntil(function()
		return m.t0 ~= nil
	end, 3)
	m.sim:run(4)
	t.eq(#hits, 2, "두 번 닿는다")
	local hush = m.Config.Leap.hush
	local rest = hush + m.Config.Leap.echo
	local falls = between(m, "고래", 0, 4)
	t.eq(#falls, 1, "둘째는 한 번 떨어진다")
	t.ok(falls[1].at >= hush - EDGE, "터지기 전에는 떨어지지 않는다 " .. falls[1].at)
	t.near(hits[2].at - m.t0, rest + m.Config.Storm.finaleDelay, 0.4, "결과가 온 때")
	t.near(falls[1].at + m.Config.Storm.finaleDelay, hits[2].at - m.t0, 0.1, "몸이 닿는 때와 결과가 온 때")
end, 5)

test("쉬는 동안 환생하거나 나가면 막은 소리도 쉼도 남지 않는다", function(t)
	local m = visit(t, 12)
	jump(t, m, 3, 0.8)
	t.ok(m.entry.session.quiet > m.now(), "쉬는 중")
	local heard = #between(m, "소리", 0, 9)
	m.Sfx.play("collapse")
	t.eq(#between(m, "소리", 0, 9), heard, "막혀 있다")
	m.LeapFx.clear() -- 환생 연출이 맨 먼저 부른다
	m.Sfx.play("collapse")
	t.eq(#between(m, "소리", 0, 9), heard + 1, "바로 풀린다")
	local p = m.entry.profile
	t.eq(
		{ m.ClientState.get().profile.equipped, m.ClientState.get().profile.rampage },
		{ p.equipped, p.rampage },
		"가린 것도 돌려놓는다"
	)
	p.wear = m.Formulas.wearNeed(p.rebirths)
	t.ok(m.Rules.rebirth(p, m.entry.session, m.now()), "환생")
	t.eq(m.entry.session.quiet, 0, "환생하면 쉼이 없다")

	local away = visit(t, 12)
	jump(t, away, 3, 0.5)
	away.sim:removeClient(away.client)
	away.sim:run(1)
	local again = away.sim:addClient({ userId = away.client.userId, name = away.client.name })
	away.sim:runUntil(function()
		return again:state() ~= nil
	end, 20)
	t.eq(Bot.entryOf(away.sim, again).session.quiet, 0, "나갔다 오면 쉼이 없다")
	t.eq(m.sim:errors(), {}, "오류 없음")
end, 8)

test("쉬는 동안 환생해도 지난 판의 폭주 글이 새 판에 남지 않는다", function(t)
	for _, steps in { 2, 3 } do
		local m = visit(t, 12)
		jump(t, m, steps, 0.6)
		local p = m.entry.profile
		t.ok(p.rampage > 0 and m.ClientState.rampage() == 0, "가려 두었다")
		p.wear = m.Formulas.wearNeed(p.rebirths)
		t.ok(m.Rules.rebirth(p, m.entry.session, m.now()), "환생")
		m.push()
		m.sim:run(0.5)
		t.eq({ p.rampage, m.ClientState.rampage() }, { 0, 0 }, steps .. "단계: 새 판에는 폭주가 없다")
		m.sim:run(16)
		t.eq(m.ClientState.rampage(), 0, "연출이 끝난 뒤에도")
		t.eq(m.client:sees("앞으로"), false, "글도 없다")
		t.eq(m.sim:errors(), {}, "오류 없음")
	end
end, 8)

test("환생 단추는 터질 때까지 그대로다. 몇 단계인지 먼저 말하지 않는다", function(t)
	for _, n in { 3, 13 } do
		local looks = {}
		for _, steps in { 2, 3 } do
			local m = visit(t, n)
			m.entry.profile.wear = m.Formulas.wearNeed(m.entry.profile.rebirths)
			m.push()
			local button = m.client:find(Bot.HUD .. "RebirthButton")
			local label = button.Wear
			local function look()
				return { button.Visible, if button.Visible then label.Text else "" }
			end
			local before = look()
			jump(t, m, steps, 0)
			while m.sim.sched.now - m.t0 < m.Config.Leap.hush - EDGE do
				t.eq(look(), before, string.format("%d번에서 %d단계, %.2f초", n, steps, m.sim.sched.now - m.t0))
				m.sim:run(0.1)
			end
			m.sim:run(0.3)
			t.eq(button.Visible, n + steps >= 5, "터지면 바뀐다")
			looks[steps] = label.Text
			t.ok(look()[2] ~= before[2], "글도 " .. label.Text)
		end
		t.ok(looks[2] ~= looks[3], n .. "번: 터진 뒤에는 단계가 갈린다")
	end
end, 8)

test("뛴 그 한 방이 오늘의 일이나 도감 줄을 채워도 뛰기의 큰 글씨를 밀어내지 않는다", function(t)
	for _, case in { "불꽃", "일", "도감" } do
		for _, clear in { false, true } do
			local label = case .. (if clear then ", 치움: " else ": ")
			local m = visit(t, 12)
			local Codex = m.client:require("ReplicatedStorage.Client.CodexPanel")
			local Daily = m.client:require("ReplicatedStorage.Client.DailyPanel")
			local Profile = m.client:require("ReplicatedStorage.Shared.Profile")
			local flames = 0
			local RareFx = m.client:require("ReplicatedStorage.Client.RareFx")
			local flame = RareFx.smallFlame
			RareFx.smallFlame = function(...)
				flames += 1
				return flame(...)
			end
			jump(t, m, 3, 0.1)
			local function made(after)
				local profile = Profile.copy(m.ClientState.get().profile)
				profile.rebirths, profile.codex.rare[1] = 1, 1
				profile.giant.stones = if case == "도감" and not after then 39 else 40
				local have = if after then 10 else 9
				profile.daily.cards = {
					{
						day = 20000,
						jobs = {
							{ kind = 1, need = 10, have = have },
							{ kind = 2, need = 10, have = if case == "불꽃" then have else 1 },
							{ kind = 3, need = 10, have = 10 },
						},
					},
				}
				return { profile = profile }
			end
			m.sim.sched:spawn(function()
				if case == "도감" then
					Codex.onSync(made(false), made(true))
				else
					Daily.onSync(made(false), made(true))
				end
			end)
			local word = if case == "불꽃" then "오늘의 불꽃!" else "한 줄 완성!"
			local hush = m.Config.Leap.hush
			m.sim:run(hush + 1)
			if clear then
				Codex.clear()
				Daily.clear()
			end
			m.sim:run(2.1 - 0.1)
			t.ok(first(m, "글", "3단계 뛰었다!"), label .. "뛰기의 글씨")
			t.eq({ first(m, "글", word), flames }, { nil, 0 }, label .. "그동안은 조용하다")
			m.sim:run(3)
			if clear then
				t.eq({ first(m, "글", word), flames }, { nil, 0 }, label .. "버렸다")
			elseif case == "일" then
				t.eq(flames, 1, label .. "그 뒤에 불꽃")
			else
				t.ok((first(m, "글", word) or 0) > hush + 3.1, label .. "그 뒤에 나온다")
			end
			t.eq(m.sim:errors(), {}, "오류 없음")
		end
	end
end, 8)

----------------------------------------------------------------------------------------------------
-- 셈만

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

test("쉼이 있어도 폭주가 무너뜨리는 수, 골드, 게이지는 그대로다", function(t)
	local m = modules(t)
	local hush = m.Config.Leap.hush
	t.eq(hush, 1.85, "쉼의 길이")
	for _, n in { 3, 9, 12 } do
		for _, steps in { 2, 3 } do
			local out = {}
			for index, quiet in { 0, hush } do
				m.Config.Leap.hush = quiet
				local p = own(m, m.Profile.new(), n)
				p.rebirths, p.leapWait[steps - 1] = 1, 1e6
				local s = m.Rules.newSession(p)
				local slot = math.min(n, 10)
				s.bossHp[slot] = 1
				m.Rules.nextIsSure(p)
				local now = 1000
				m.Rules.resolveShot(p, s, slot, constant(0.9), now, "castle")
				local front = math.min(m.Profile.bestOwned(p), 10)
				if quiet > 0 then
					-- 쉬는 동안의 명중은 아무것도 무너뜨리지 않는다
					local rampage, gate, charge = p.rampage, s.gateHp[front], s.charge
					for shot = 1, 6 do
						local result = m.Rules.resolveShot(p, s, front, constant(0.9), now + shot * 0.3, "castle")
						t.eq({ result.flag, result.rampage, result.incoming or false }, { false, nil, false }, "쉬는 동안의 명중")
					end
					t.eq({ p.rampage, s.charge, s.stormEnd }, { rampage, charge, 0 }, "폭주도 게이지도 그대로")
					t.ok(s.gateHp[front] >= gate * 0.01 - 1 and s.gateHp[front] > 0, "문은 선 채다")
				end
				now += quiet
				local falls = 0
				for shot = 0, 100 do
					local result = m.Rules.resolveShot(p, s, front, constant(0.9), now + shot * 0.3, "castle")
					falls += if result.rampage then 1 else 0
				end
				out[index] = { falls, p.gold, math.round(s.charge * 1e6), p.rampage, p.mats[front] }
			end
			m.Config.Leap.hush = hush
			t.ok(out[1][1] > 3 and out[1][4] == 0, "폭주를 다 썼다")
			t.eq(out[2], out[1], string.format("%d번에서 %d단계", n, steps))
		end
	end
end)

test(
	"쉼 뒤로 미뤄 둔 쌍둥이 둘째를 새 큰 한 방이 덮어쓰지 않는다. 느리게 쏘아도 둘 다 떨어진다",
	function(t)
		local m = modules(t)
		for _, gap in { 0.13, 0.25, 0.4, 0.5 } do
			for _, rampage in { 0, 1, 3, 6 } do
				for phase = 0, 4 do
					local label = string.format("간격 %.2f, 폭주 %d, 박자 %d", gap, rampage, phase)
					local p = own(m, m.Profile.new(), 12)
					p.rebirths = 1
					local s = m.Rules.newSession(p)
					local quiet = 1000 + m.Config.Leap.hush
					s.quiet, s.stormEnd, p.rampage = quiet, 1001, rampage
					local second = { at = quiet + 0.7, slot = 10, damage = 1, shotId = 7, place = "castle" }
					s.finale = second
					local now, landed, later = 1000 + phase * gap / 5, 0, 0
					while now < quiet + 12 do -- 폭주가 무너뜨릴 때마다 폭풍이 길어진다
						local result = m.Rules.landFinale(p, s, constant(0.9), now)
						landed += if result and result.shotId == 7 then 1 else 0
						local shot = m.Rules.resolveShot(p, s, 10, constant(0.9), now, "castle")
						later += if shot.incoming then 1 else 0
						now += gap
					end
					t.eq(landed, 1, label .. ": 둘째가 닿는다")
					t.ok(later >= 1, label .. ": 그 뒤에 새 큰 한 방도 온다")
				end
			end
		end
	end
)

local function percentile(list, share)
	table.sort(list)
	return list[math.max(1, math.ceil(#list * share))] or 0
end

-- 처음 온 사람의 첫 몇십 초. 첫 고래가 첫 보스를 때렸는지, 2번 화살까지 걸린 때, 그때까지 번 골드.
local function newcomer(m, seed, accuracy, keep)
	math.randomseed(seed)
	local p = m.Profile.new()
	local s = m.Rules.newSession(p)
	if not keep then
		s.first = 0
	end
	local now, kills, goldWon = 0, 0, 0
	local opened, landed, good, arrow = nil, false, false, nil
	while now < 60 and not (landed and arrow) do
		local gap = 1 / m.Formulas.rate(p)
		now += gap
		m.Rules.wear(p, gap)
		if m.Rules.canBuyAny(p) then
			m.Rules.buyAll(p)
		end
		local result, loot = m.Rules.landFinale(p, s, math.random, 1e9 + now)
		if result and not landed then
			landed = true
			good = opened ~= nil and kills == 0 and loot ~= nil and now - opened > 1
		end
		for index = 1, 2 do
			if loot then
				kills += 1
				goldWon += loot.gold
				arrow = arrow or (if loot.arrow > 0 then now else nil)
			end
			loot = nil
			if index == 1 and math.random() < accuracy then
				result, loot = m.Rules.resolveShot(p, s, 1, math.random, 1e9 + now, "castle")
				if result.flag and result.kind == m.Rules.KIND_GATE then
					opened = now
				end
			end
		end
	end
	return good, arrow or 99, if kills > 0 then goldWon / kills else 0
end

test("첫 고래는 걸어 나온 첫 보스를 때린다: 천 명 가운데 95% 이상, 2번 화살은 90%가 10초 안", function(t)
	local m = modules(t)
	for _, accuracy in { 0.6, 0.85, 1 } do
		local good, arrows, gold, plain = 0, {}, 0, 0
		for seed = 1, 1000 do
			local hit, arrow, won = newcomer(m, seed, accuracy, true)
			good += if hit then 1 else 0
			gold += won
			table.insert(arrows, arrow)
			local _, _, usual = newcomer(m, seed, accuracy, false)
			plain += usual
		end
		local late = percentile(arrows, 0.9)
		print(
			string.format(
				"        맞히는 몫 %d%%: 첫 고래가 첫 보스를 %.1f%%, 2번 화살 90%% %.1f초",
				accuracy * 100,
				good / 10,
				late
			)
		)
		t.ok(good >= 950, string.format("맞히는 몫 %d%%: %d명", accuracy * 100, good))
		t.ok(late <= 10, string.format("맞히는 몫 %d%%: 2번 화살 %.1f초", accuracy * 100, late))
		t.near(gold / plain, 1, 0.02, "한 마리의 골드는 규칙이 없을 때와 같다")
	end
end, 5)
