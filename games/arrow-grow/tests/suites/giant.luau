-- 함께 잡는 거인: 시각표, 쏜 시간, 사람 수, 도중 참가와 나감, 상은 한 번, 다른 일과 겹칠 때, 부풀리기 막기.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Journey = require("../harness/Journey")
local Sim = Check.Sim
local test = Check.test
local HUD = Bot.HUD
local entryOf, start, serverModule = Bot.entryOf, Bot.start, Bot.serverModule
local Enum, Vector3 = Sim.R.Enum, Sim.R.Vector3

local EPOCH = 1798500000 -- 흉내 엔진의 서버 시각은 여기서 시작한다
local START = 600 -- 그래서 첫 거인은 시작하고 600초 뒤다

Check.group("함께 잡는 거인")

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Giant", "Rules", "Profile", "Layout", "Codex", "Daily", "Skills" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

-- 여러 사람이 쏜다. people: { from, to, aim(맞히는 비율), rate } 마다 한 사람. 끝난 때(시작부터의 초)를 돌려준다.
local function fight(m, people)
	local raid = m.Giant.new(1800)
	local nexts = {}
	for id, person in people do
		nexts[id] = person.from or 0
	end
	for tick = 0, 181 * 60 do
		local time = tick / 60
		for id, person in people do
			if time >= nexts[id] and time < (person.to or 999) then
				local every = 1 / (person.rate or 4)
				nexts[id] += every
				person.shot = (person.shot or 0) + 1
				local aim = person.aim or 1
				if math.floor(person.shot * aim) > math.floor((person.shot - 1) * aim) then
					m.Giant.hit(raid, id, person.interval or every, 1800 + time)
				end
			end
		end
		m.Giant.expire(raid, 1800 + time)
		if raid.result ~= "fight" then
			return raid, raid.resultAt - 1800
		end
	end
	return raid, nil
end

local function repeated(count, make)
	local list = {}
	for i = 1, count do
		list[i] = make(i)
	end
	return list
end

test("시각표: 정각과 30분, 1분 전부터, 늦게 켜진 서버", function(t)
	local G = modules(t).Giant
	local hour = 3600 * 500000
	for _, case in
		{
			{ -61, 0, false },
			{ -60, 0, true },
			{ 0, 0, true },
			{ 134, 0, true },
			{ 136, 1800, false }, -- 45초도 안 남았으면 이번은 거른다
			{ 1739, 1800, false },
			{ 1740, 1800, true },
			{ 1800, 1800, true },
			{ 3540, 3600, true },
		}
	do
		local at = G.startFor(hour + case[1])
		t.eq(at - hour, case[2], case[1] .. "초: 다음 거인")
		t.eq(G.isOpen(at, hour + case[1]), case[3], case[1] .. "초: 와 있는가")
	end
end)

test("함께 쏘는 사람이 늘수록 완만히 빨라지고, 강한 사람과 첫날 온 사람이 똑같이 보탠다", function(t)
	local m = modules(t)
	local last = math.huge
	for _, case in { { 1, 99 }, { 2, 90 }, { 4, 80 }, { 8, 71 }, { 12, 65 }, { 20, 62 }, { 40, 62 } } do
		local raid, at = fight(
			m,
			repeated(case[1], function()
				return { aim = 0.85 }
			end)
		)
		print(string.format("        %d명: %.0f초", case[1], at))
		t.eq(raid.result, "down", case[1] .. "명")
		t.near(at, case[2], 2.5, case[1] .. "명이 쓰러뜨리는 때")
		t.ok(at <= last + 0.5 and at >= 60, "사람이 늘면 빨라지되 60초 아래로는 안 간다")
		last = at
		t.eq(m.Giant.gone(raid), 240, "모두 떨어졌다")
	end
	local raid, at = fight(m, { { aim = 0.6 } })
	t.ok(
		raid.result == "down" and at > 95 and at < 115,
		string.format("60%%만 맞혀도 1초 안에 다시 맞히면 이어서 쏜 것이다: %.0f초", at)
	)

	-- 느린 활과 빠른 활이 함께 쏘면 부순 조각이 같다
	raid = fight(m, { { rate = 1.5 }, { rate = 8 } })
	t.near(raid.people[1].cells, raid.people[2].cells, 6, "빠르기가 달라도 같은 몫")
	t.near(raid.people[1].cells + raid.people[2].cells, 240, 0.01, "조각을 나눠 센다")
end)

test("도중에 온 사람, 나간 사람, 쉬는 사람이 남을 막지 않는다", function(t)
	local m = modules(t)
	for _, case in
		{
			{ "혼자 1분 늦게", { { from = 60, aim = 0.85 } } },
			{ "혼자 2분 늦게", { { from = 120, aim = 0.85 } } },
			{ "끝나기 1분 전에 열 명", repeated(11, function(i)
				return { from = if i == 1 then 0 else 90, aim = 0.7 }
			end) },
			{
				"열 명 가운데 아홉이 나감",
				repeated(10, function(i)
					return { to = if i == 1 then 999 else 40, aim = 0.7 }
				end),
			},
			{
				"한 번 쏘고 쉬는 사람 넷",
				repeated(5, function(i)
					return { to = if i == 1 then 999 else 1, aim = 0.7 }
				end),
			},
		}
	do
		local raid, at = fight(m, case[2])
		t.eq(raid.result, "down", string.format("%s: %.0f초", case[1], at or -1))
	end
	local raid, at = fight(m, { { from = 0, to = 30 } })
	t.eq({ raid.result, at }, { "leave", 180 }, "모두 떠나면 시간이 다 되어 걸어 나간다")
	t.ok(m.Giant.gone(raid) > 60 and m.Giant.gone(raid) < 75, "부순 만큼 남는다")
	t.eq(m.Giant.hit(raid, 9, 0.25, 1800 + 181), false, "끝난 뒤에는 안 맞는다")
	t.eq(m.Giant.hit(m.Giant.new(1800), 1, 0.25, 1799), false, "시작 전에는 안 맞는다")
end)

-- 느린 사람이 섞일 때. 빠른 사람은 1초에 4발, 느린 사람은 slow 초에 한 발.
local function mixed(m, fast, slow, every)
	return fight(
		m,
		repeated(fast + slow, function(i)
			return if i <= fast then {} else { rate = 1 / every, interval = 0.25 }
		end)
	)
end

test("누가 끼어도 혼자보다 늦어지지 않고, 느리게 누르는 사람도 상을 온전히 받는다", function(t)
	local m = modules(t)
	local G = m.Giant
	local _, alone = mixed(m, 1, 0, 1)
	for _, case in
		{
			{ 1, 0, 1 },
			{ 1, 1, 5 },
			{ 1, 2, 5 },
			{ 1, 1, 1 },
			{ 4, 4, 5 },
			{ 10, 5, 5 },
			{ 1, 19, 5 },
			{ 0, 1, 1 },
			{ 0, 1, 2 },
			{ 0, 1, 5 },
			{ 0, 5, 1 },
			{ 0, 5, 2 },
			{ 0, 5, 5 },
		}
	do
		local fast, slow, every = case[1], case[2], case[3]
		local raid, at = mixed(m, fast, slow, every)
		local label = string.format("빠른 %d + %g초에 한 발 %d", fast, every, slow)
		print(string.format("        %s: %s %.0f%% %.0f초", label, raid.result, raid.progress * 100, at))
		if fast > 0 then
			t.ok(raid.result == "down" and at <= alone + 0.3, label .. " 혼자보다 늦지 않다")
		end
		if slow > 1 or every <= 3 then
			t.eq(raid.result, "down", label)
		end
		local cells = 0
		for id, person in raid.people do
			cells += person.cells
			t.near(G.earned(raid, person), if raid.result == "down" then 1 else G.gone(raid) / 240, 1e-6, label .. " 상 " .. id)
		end
		t.near(cells, raid.progress * 240, 0.01, label .. " 조각을 나눠 센다")
	end
end)

test("아무렇게나 섞여도 그 가운데 한 사람이 혼자 쏠 때보다 덜 부서지지 않는다", function(t)
	local m = modules(t)
	local G = m.Giant
	math.randomseed(7)
	local function between(low, high)
		return low + math.random() * (high - low)
	end
	for round = 1, 60 do
		local team, count = G.new(1800), math.random(2, 6)
		local alone, nexts = {}, {}
		for id = 1, count do
			alone[id], nexts[id] = G.new(1800), 1800 + between(0, 60)
		end
		local now = 1800
		while now < 1979 and team.result == "fight" do
			now += 1 / 20
			for id = 1, count do
				if now >= nexts[id] then
					G.hit(team, id, 0.25, now)
					G.hit(alone[id], id, 0.25, now)
					nexts[id] = now + between(0.1, if id % 2 == 0 then 8 else 1.5)
				end
			end
			for id = 1, count do
				if alone[id].progress > team.progress + 0.012 then
					t.ok(
						false,
						string.format(
							"%d번째 묶음 %.0f초: 혼자 %.3f, 함께 %.3f",
							round,
							now - 1800,
							alone[id].progress,
							team.progress
						)
					)
					return
				end
			end
		end
	end
	t.ok(true, "60번")
end)

test("끝까지 쏜 사람은 아쉽게 놓치지 않고, 아무것도 안 하거나 그만둔 사람은 못 잡는다", function(t)
	local m = modules(t)
	local G = m.Giant
	for _, case in { { 1, 240 }, { 2, 240 }, { 3, 240 }, { 4, 200 }, { 5, 170 } } do
		local raid, at = mixed(m, 0, 1, case[1])
		print(string.format("        혼자 %d초에 한 발: %s %d/240 %.0f초", case[1], raid.result, G.gone(raid), at))
		t.ok(G.gone(raid) >= case[2], case[1] .. "초에 한 발")
	end
	local raid = fight(m, { { rate = 0.5, interval = 0.25, to = 140 } })
	t.eq(raid.result, "leave", "그만둔 사람")
	t.eq(G.rushing(raid, 1800 + 170), false, "돕지 않는다")
	raid = fight(m, { { rate = 0.5, interval = 0.25, from = 152 } })
	t.eq(raid.people[1].seconds < 60, true, "방금 온 사람에게는 도움이 켜지지 않는다")
	raid = fight(m, { { to = 1 } })
	t.ok(G.gone(raid) < 5, "한두 발 쏘고 서 있으면 그대로다")
	raid = fight(m, {})
	t.eq({ raid.result, raid.progress }, { "leave", 0 }, "아무도 안 쏘면 그대로다")
end)

test("친구가 많아 빨리 쓰러져도, 언제 온 사람이든 받는 것이 줄지 않는다", function(t)
	local m = modules(t)
	local G = m.Giant
	for _, from in { 0, 10, 25, 40, 55 } do
		local raid, at = fight(
			m,
			repeated(21, function(i)
				return { from = if i == 1 then from else 0 }
			end)
		)
		t.ok(at < 65, "빨리 쓰러진다")
		t.ok(G.earned(raid, raid.people[1]) >= math.min(1, (98 - from) / 60) - 0.01, from .. "초 늦게 온 사람의 몫")
		t.eq(G.helped(raid, raid.people[1]), true, "돌도 받는다")
	end
	local raid = fight(
		m,
		repeated(21, function(i)
			return { to = if i == 1 then 20 else 999 }
		end)
	)
	t.near(G.earned(raid, raid.people[1]), 20 / 60, 0.02, "일찍 나간 사람은 쏜 만큼")
end)

test("쏜 시간은 진짜 시간을 넘지 못한다", function(t)
	local m = modules(t)
	local raid = m.Giant.new(1800)
	m.Giant.hit(raid, 1, 0.5, 1800)
	for i = 1, 6000 do
		m.Giant.hit(raid, 1, 0.5, 1800 + i / 200) -- 30초 동안 1초에 200발
	end
	local seconds = raid.people[1].seconds
	t.ok(seconds <= 31.1 and seconds > 29, string.format("30초 동안 %.1f초", seconds))
	t.ok(raid.progress < 0.36, "그만큼만 부서진다")
	m.Giant.hit(raid, 1, 0.5, 1800 + 100)
	m.Giant.hit(raid, 1, 0.5, 1800 + 100)
	m.Giant.hit(raid, 1, 0.5, 1800 + 100)
	t.ok(raid.people[1].seconds <= seconds + 1.01, "쉬었다 몰아 쏴도 1초어치까지")
end)

test("상: 다 쓰러뜨리면 마차 길 3분, 아니면 부순 만큼. 한 거인에게서 한 번", function(t)
	local m = modules(t)
	local G = m.Giant
	local function collect(people, splits)
		local raid = fight(m, people)
		local p = m.Profile.new()
		local total = 0
		for _ = 1, splits do
			total += (G.pay(raid, raid.people[1], p))
		end
		return p, total, raid
	end
	local p, gold = collect({ { aim = 0.85 } }, 5)
	t.eq(gold, G.wage(m.Profile.new()), "혼자 다 쓰러뜨리면 모두")
	t.eq({ p.gold, p.giant.stones, p.giant.done }, { gold, 1, true }, "골드와 돌 하나")
	local q, less, raid = collect({ { to = 30 } }, 1)
	t.near(less / G.wage(m.Profile.new()), 30 / 60 * G.gone(raid) / 240, 0.02, "못 쓰러뜨려도 부순 만큼")
	t.eq(q.giant.stones, 1, "돌은 받는다")
	local r = collect({ { to = 3 } }, 1)
	t.eq(r.giant.stones, 0, "잠깐 쏜 것은 도운 것이 아니다")

	-- 싸우는 동안 나눠 받은 뒤 저장하고, 다른 서버의 같은 거인을 또 도와도 한 사람 몫이다
	local one, two = G.new(1800), G.new(1800)
	local s = m.Profile.new()
	local sum = 0
	for i = 0, 240 do
		G.hit(one, 7, 0.25, 1800 + i / 4)
		sum += (G.pay(one, one.people[7], s))
	end
	t.near(sum / G.wage(m.Profile.new()), 0.4, 0.05, "싸우는 동안 열에 넷")
	s = m.Profile.sanitize(m.Profile.pack(s))
	for i = 0, 400 do
		G.hit(two, 7, 0.25, 1860 + i / 4)
		sum += (G.pay(two, two.people[7], s))
	end
	sum += (G.pay(two, two.people[7], s))
	t.eq(two.result, "down", "둘째 서버에서 쓰러뜨렸다")
	t.near(
		sum / G.wage(m.Profile.new()),
		math.min(1, two.people[7].seconds / G.FULL),
		0.01,
		"합쳐서 둘째 서버에서 쏜 만큼: 한 사람 몫"
	)
	s = m.Profile.sanitize(m.Profile.pack(s))
	one.result, one.resultAt = "down", 1900
	t.eq({ G.pay(one, one.people[7], s) }, { 0, false, false }, "첫 서버로 돌아가도 또 받지 않는다")
	t.eq(s.giant.stones, 1, "돌도 하나")

	-- 옛 저장과 망가진 값
	t.eq(m.Profile.sanitize({ v = 3 }).giant, { stones = 0, id = 0, paid = 0, done = false }, "거인이 없던 때의 저장")
	t.eq(
		m.Profile.sanitize({ giant = { stones = -4, id = "x", paid = 9, done = 1 } }).giant,
		{ stones = 0, id = 0, paid = 1, done = false },
		"이상한 값은 고친다"
	)
end)

test("오늘의 일과 도감: 거인 한 번이면 일이 차고, 보스로도 찬다. 돌 1·5·15·40", function(t)
	local m = modules(t)
	local kind = #m.Daily.Jobs
	t.eq(m.Daily.Jobs[kind].id, "giant", "맨 뒤에 더했다")
	local p = m.Profile.new()
	local function card(day)
		return {
			day = day,
			jobs = {
				{ kind = 2, need = 1, have = 1 },
				{ kind = 3, need = 1, have = 1 },
				{ kind = kind, need = 50, have = 0 },
			},
		}
	end
	p.daily.cards = { card(1), card(2) }
	local done = m.Rules.noteGiant(p)
	t.eq({ #done, done[1].all, p.daily.cards[2].jobs[3].have }, { 1, true, 0 }, "오래된 카드 하나가 찬다")
	t.ok(p.gold > 0, "골드")
	m.Rules.noteDaily(p, { flag = true, totalGold = 0 }, { golden = false, arrow = 0 })
	t.eq(p.daily.cards[2].jobs[3].have, 1, "보스로도 찬다")
	for _, case in { { 0, 0 }, { 1, 1 }, { 4, 1 }, { 5, 2 }, { 15, 3 }, { 39, 3 }, { 40, 4 } } do
		p.giant.stones = case[1]
		t.eq(m.Codex.statue(p), case[2], "돌 " .. case[1])
	end
	t.eq(m.Codex.lines(p)[15].have, 4, "한 줄이 찼다")
	t.eq(m.Codex.full(p), 1, "힘과 골드 한 줄")
end)

test("혼자서 30일: 거인에게 가는 사람이 안 가는 사람보다 크게 앞서지도, 손해 보지도 않는다", function(t)
	local m = modules(t)
	local P = Journey.percentile
	for _, minutes in { 30, 60, 120 } do
		local with, without, share, stones = {}, {}, {}, {}
		for seed = 1, 8 do
			for _, go in { true, false } do
				local me = Journey.new(m, seed, { giant = go })
				Journey.days(me, minutes, 30)
				table.insert(if go then with else without, me.profile.best)
				if go then
					table.insert(share, me.spent.giant / me.time)
					table.insert(stones, me.profile.giant.stones)
					for _, item in me.giants do
						t.ok(item.result == "down", "혼자서 늘 쓰러뜨린다")
					end
				end
			end
		end
		print(
			string.format(
				"        하루 %d분: 최고 화살 %d(안 가면 %d), 거인에 쓴 시간 %.0f%%, 돌 %d개",
				minutes,
				P(with, 0.5),
				P(without, 0.5),
				P(share, 0.5) * 100,
				P(stones, 0.5)
			)
		)
		local ratio = P(with, 0.5) / P(without, 0.5)
		t.between(ratio, 0.85, 1.2, "진행의 비")
		t.ok(P(share, 0.5) < 0.12, "거인만 기다리지 않는다")
		t.ok(P(stones, 0.5) >= 25, "하루 한 번은 만난다")
	end
end, 90)

----------------------------------------------------------------------------------------------------
-- 서버와 화면까지

-- 시작 seconds 초 전의 서버에서 시작한다.
local function near(t, before, options)
	options = options or {}
	options.before = function(sim)
		sim.sched.now = START - before
	end
	local sim, client, store = start(t, options)
	return sim, client, store
end

local function raidOf(sim)
	return serverModule(sim, "GiantService").raid()
end

local function netOf(client)
	return client:require("ReplicatedStorage.Shared.Net")
end

local function place(sim, client)
	return entryOf(sim, client).session.place
end

-- 거인의 섬으로 가서 계속 쏘기를 켠다.
local function go(t, sim, client)
	sim:runUntil(function()
		return client:find(HUD .. "GiantButton").Visible
	end, 10)
	t.eq(client:click(HUD .. "GiantButton"), true, "단추를 누른다")
	t.ok(
		sim:runUntil(function()
			return place(sim, client) == "giant" and client:position().X < -900
		end, 70),
		"섬에 섰다"
	)
	sim:run(0.5)
	if not client:require("ReplicatedStorage.Client.FireControl").auto() then
		client:keyPress(Enum.KeyCode.T)
	end
end

local function untilResult(sim, seconds)
	return sim:runUntil(function()
		local raid = raidOf(sim)
		return raid ~= nil and raid.result ~= "fight"
	end, seconds)
end

test(
	"혼자: 25초 전에 단추가 뜨고, 가기로 해도 하던 일이 이어지고, 쓰러뜨려 상을 받고 성으로 돌아온다",
	function(t)
		local sim, client = near(t, 75, { studio = false })
		sim:run(5)
		t.eq(client:find(HUD .. "GiantButton").Visible, false, "아직 없다")
		t.ok(
			sim:runUntil(function()
				return client:find(HUD .. "GiantButton").Visible
			end, 60),
			"단추가 떴다"
		)
		t.near(START - sim.sched.now, 25, 1.5, "25초 전(그 전에는 1분 전부터 화면을 차지했다)")
		t.ok(string.find(client:text(HUD .. "GiantButton.Title"), "거인이 온다"), "글")
		client:click(HUD .. "GiantButton")
		sim:run(2)
		t.eq(place(sim, client), "castle", "아직 성에서 하던 일을 한다")
		client:click(HUD .. "GiantButton")
		sim:run(START - sim.sched.now - 8)
		t.eq(place(sim, client), "castle", "다시 누르면 안 간다")
		go(t, sim, client)
		t.ok(sim.sched.now < START, "시작 전에 섰다")
		t.eq(client:find(HUD .. "GiantButton").Visible, false, "섬에서는 단추가 없다")
		t.eq(client:find(HUD .. "WagonButton").Visible, false, "다른 곳으로 가는 단추도 없다")
		sim:run(4)
		t.eq(raidOf(sim).progress, 0, "일어서기 전에는 안 부서진다")
		local p = entryOf(sim, client).profile
		local stageHp = table.clone(entryOf(sim, client).session.gateHp)
		sim:run(START + 50 - sim.sched.now)
		local raid = raidOf(sim)
		t.ok(raid.progress > 0.3, string.format("50초에 %.2f", raid.progress))
		t.ok(string.find(client:text(HUD .. "Target.Sub"), "내 화살이 부순 조각 %d+개"), client:text(HUD .. "Target.Sub"))
		t.ok(string.find(client:text(HUD .. "Target.Sub"), "남은 시간 2:"), "남은 시간")
		t.ok(p.gold > 0, "싸우는 동안에도 골드가 오른다")
		t.eq(client:state().profile.gold, p.gold, "화면의 골드도 같다")
		t.eq(client.serverPlayer:GetAttribute("ArrowFiring"), false, "남의 화면에 두 번 그리지 않는다")
		t.eq(entryOf(sim, client).session.gateHp, stageHp, "성문은 그대로")
		t.ok(untilResult(sim, 130), "끝났다")
		t.eq(raid.result, "down", string.format("%.0f초에 쓰러뜨렸다", raid.resultAt - raid.startsAt))
		sim:run(3)
		t.eq(p.giant.stones, 1, "거인의 돌")
		t.eq(client:text(HUD .. "BannerTitle"), "거인 격파!", "큰 글씨")
		t.ok(string.find(client:text(HUD .. "BannerSub"), "거인의 돌 %+1"), client:text(HUD .. "BannerSub"))
		t.eq(client:state().profile.giant.stones, 1, "화면의 도감도 안다")
		sim:run(8)
		t.eq(place(sim, client), "giant", "금화 비를 다 본다")
		sim:run(4)
		t.eq(place(sim, client), "castle", "성으로 돌아왔다")
		t.ok(client:position().X > -400, "몸도 성 앞에 있다")
		local gold = p.gold
		sim:run(20)
		t.eq({ p.giant.stones, raidOf(sim) == raid }, { 1, true }, "또 받지 않고, 지난 거인을 기억한다")
		t.ok(p.gold >= gold, "성에서 이어서 번다")
		t.eq(client:find(HUD .. "GiantButton").Visible, false, "단추도 없다")
	end,
	20
)

test("안 간 사람에게는 아무 일이 없고, 아무도 안 온 거인은 걸어 나간다", function(t)
	local sim, client = near(t, 62)
	sim:run(START + 200 - sim.sched.now)
	t.eq(raidOf(sim).result, "leave", "걸어 나갔다")
	local entry = entryOf(sim, client)
	t.eq({ entry.session.place, entry.profile.giant.stones, entry.profile.gold }, { "castle", 0, 0 }, "그대로")
	t.eq(client:find(HUD .. "GiantButton").Visible, false, "단추가 사라졌다")
end, 20)

test("서버가 막 켜졌을 때: 싸우는 중이면 바로 오고, 거의 끝났으면 거른다", function(t)
	local sim, client = near(t, -60)
	sim:run(2)
	t.ok(string.find(client:text(HUD .. "GiantButton.Title"), "싸우는 중"), "바로 갈 수 있다")
	go(t, sim, client)
	t.ok(untilResult(sim, 125), "끝났다")
	t.eq(raidOf(sim).result, "down", "두 분이 남아도 혼자 쓰러뜨린다")

	local late, visitor = near(t, -150)
	late:run(3)
	t.eq(raidOf(late), nil, "30초 남은 거인은 세우지 않는다")
	netOf(visitor).Action:FireServer("Place", "giant")
	late:run(1)
	t.eq(place(late, visitor), "castle", "없으면 못 간다")
end, 20)

test("나갔다 들어와도 이어지고, 쓰러진 뒤에 들어와도 한 번만 받는다", function(t)
	local sim, client, _store = near(t, 20)
	go(t, sim, client)
	local other = sim:addClient({ userId = 1002, name = "Friend", displayName = "친구" })
	sim:runUntil(function()
		return other:state() ~= nil
	end, 20)
	go(t, sim, other)
	t.ok((client:position() - other:position()).Magnitude > 5, "자리가 겹치지 않는다")
	sim:run(START + 40 - sim.sched.now)
	local raid = raidOf(sim)
	local id = other.userId
	t.ok(raid.people[id].seconds > 15, "친구도 쏘았다")
	t.ok(string.find(client:text(HUD .. "Target.Sub"), "함께 2명, 더 빨리"), "둘이라고 적힌다")
	local had = raid.people[id].seconds
	sim:removeClient(other)
	sim:run(3)
	other = sim:addClient({ userId = id, name = "Friend", displayName = "친구" })
	sim:runUntil(function()
		return other:state() ~= nil
	end, 20)
	t.eq(raid.people[id].seconds, had, "쏜 시간이 남아 있다")
	t.eq(place(sim, other), "castle", "성에서 시작한다")
	sim:removeClient(other)
	t.ok(untilResult(sim, 150), "혼자 남아도 끝난다")
	t.eq(raid.result, "down", "쓰러졌다")
	sim:run(5)
	for round = 1, 2 do
		other = sim:addClient({ userId = id, name = "Friend", displayName = "친구" })
		sim:runUntil(function()
			return other:state() ~= nil
		end, 20)
		sim:run(1)
		t.eq(entryOf(sim, other).profile.giant.stones, 1, round .. "번째로 들어와도 돌 하나")
		sim:removeClient(other)
		sim:run(1)
	end
	t.eq(entryOf(sim, client).profile.giant.stones, 1, "남은 사람도 하나")
end, 30)

test("요청을 아무리 많이 보내도 쏜 시간과 부순 조각이 늘지 않는다", function(t)
	local sim, client = near(t, 15)
	go(t, sim, client)
	client:keyPress(Enum.KeyCode.T)
	sim:run(START + 1 - sim.sched.now)
	local Layout = client:require("ReplicatedStorage.Shared.Layout")
	local aim = Vector3.new(Layout.Giant.x, 80, Layout.Giant.targetZ)
	local Remotes = netOf(client)
	local began = sim.sched.now
	for frame = 1, 600 do
		for i = 1, 10 do
			Remotes.Shoot:FireServer(frame * 100 + i, aim)
		end
		Remotes.Action:FireServer("Place", "giant")
		Remotes.Ready:FireServer()
		sim:run(1 / 60)
	end
	local person = raidOf(sim).people[client.userId]
	t.ok(person.seconds <= sim.sched.now - began + 1.1, string.format("10초 동안 %.1f초", person.seconds))
	t.ok(person.seconds > 8, "정직하게 쏜 만큼은 센다")
	local before = person.seconds
	for i = 1, 200 do
		Remotes.Shoot:FireServer(i, Vector3.new(Layout.Giant.x, 80, 500))
		sim:run(1 / 60)
	end
	t.ok(person.seconds <= before + 0.5, "등 뒤로 쏘면 세지 않는다")
	Remotes.Action:FireServer("DebugGiant")
end, 20)

test("환생, 밀린 마차, 마차 길, 쓰러짐과 겹칠 때", function(t)
	local sim, client = near(t, 25, { studio = true })
	local entry = entryOf(sim, client)
	local PlayerService, Rules = serverModule(sim, "PlayerService"), client:require("ReplicatedStorage.Shared.Rules")
	local p = entry.profile
	for i = 1, 10 do
		p.owned[i], p.gates[i] = true, true
	end
	p.best, p.equipped, p.wear = 10, 10, 1e9
	entry.session = serverModule(sim, "PlayerService") and Rules.newSession(p)
	entry.session.away = 30000
	PlayerService.changed(entry)
	sim:run(0.5)

	-- 밀린 마차 30초는 마저 부수고 간다
	netOf(client).Action:FireServer("Place", "wagon")
	sim:run(2)
	t.eq(place(sim, client), "wagon", "밀린 마차")
	t.eq(client:find(HUD .. "GiantButton").Visible, false, "30초 동안은 거인 단추가 없다")
	netOf(client).Action:FireServer("Place", "giant")
	sim:run(1)
	t.eq(place(sim, client), "wagon", "서버도 막는다")
	t.ok(
		sim:runUntil(function()
			return client:find(HUD .. "GiantButton").Visible
		end, 35),
		"끝나면 뜬다"
	)
	go(t, sim, client) -- 마차 길에서 바로
	sim:run(10)
	t.ok(raidOf(sim).people[client.userId].seconds > 3, "쏘고 있다")

	-- 섬에서 환생하면 성으로 돌아오고, 몫은 남는다
	netOf(client).Action:FireServer("Rebirth")
	sim:run(2)
	t.eq({ p.rebirths, place(sim, client) }, { 1, "castle" }, "환생했다")
	t.eq(client:find("ArrowHud.Root").Visible, false, "연출 동안 글자가 없다")
	t.eq(place(sim, client), "castle", "연출 동안 끌려가지 않는다")
	t.ok(
		sim:runUntil(function()
			return client:find("ArrowHud.Root").Visible
		end, 40),
		"연출이 끝났다"
	)
	if client:find(HUD .. "RebirthPanel").Visible then
		client:keyPress(Enum.KeyCode.R)
	end
	sim:run(1)
	go(t, sim, client) -- 다시 간다
	sim:run(3)

	-- 섬에서 쓰러지면 성에서 다시 태어난다
	client:spawnCharacter(Vector3.new(0, 3, 30))
	sim:run(2)
	t.eq(place(sim, client), "castle", "다시 태어나면 성")
	t.ok(untilResult(sim, 180), "끝났다")
	sim:run(4)
	t.eq(p.giant.stones, 1, "성에 있어도 도운 만큼 받는다")
	t.ok(#sim:errors() == 0, "오류 없음")
end, 30)

test("시험용 부르기는 스튜디오에서만, 곧바로 온다", function(t)
	local sim, client = start(t, { studio = true })
	sim:run(1)
	t.eq(raidOf(sim), nil, "아직 없다")
	t.eq(client:click(HUD .. "StudioTools.DebugGiant"), true, "부른다")
	sim:run(1)
	t.eq(client:find(HUD .. "GiantButton").Visible, true, "바로 온다")
	go(t, sim, client)
	sim:run(25)
	t.ok(raidOf(sim).progress > 0.1, "부서진다")

	local real, player = start(t, { studio = false })
	netOf(player).Action:FireServer("DebugGiant")
	real:run(1)
	t.eq(raidOf(real), nil, "실제 서버에서는 무시한다")
end, 20)

test("첫 환생 뒤에 가까운 거인의 때를 알려 준다. 거인 단추는 다른 것과 겹치지 않는다", function(t)
	local sim, client = near(t, 400, { studio = false })
	local entry = entryOf(sim, client)
	local p = entry.profile
	for i = 1, 10 do
		p.owned[i], p.gates[i] = true, true
	end
	p.best, p.equipped, p.wear = 10, 10, 1e9
	serverModule(sim, "PlayerService").changed(entry)
	sim:run(0.5)
	netOf(client).Action:FireServer("Rebirth")
	sim:run(16)
	if client:find(HUD .. "RebirthPanel").Visible then
		client:keyPress(Enum.KeyCode.R) -- 창을 닫아야 조용한 30초가 흐른다
	end
	t.ok(
		sim:runUntil(function()
			return client:sees("분 뒤 거인이 옵니다")
		end, 60),
		"알려 준다"
	)
	p.giant.stones = 5
	serverModule(sim, "PlayerService").changed(entry)
	sim:run(1)
	local pieces = 0
	local workspace = client.world.dm:GetService("Workspace")
	for _, item in workspace:GetDescendants() do
		pieces += if item.Name == "GiantStatue" then 1 else 0
	end
	t.ok(pieces >= 8, "성 앞에 작은 거인상이 선다 " .. pieces)
end, 20)

test("환생 연출로 글자가 숨은 동안 거인이 끝나면, 받은 것은 연출 뒤에 알린다", function(t)
	local sim, client = start(t, { studio = false })
	local GiantHud = client:require("ReplicatedStorage.Client.GiantHud")
	local root = client:require("ReplicatedStorage.Client.Hud").root()
	local now = EPOCH + sim.sched.now
	root.Visible = false
	GiantHud.onNews({
		id = 1,
		startsAt = now - 100,
		folks = 1,
		gone = 240,
		storm = false,
		result = "down",
		resultAt = now,
		hits = 0,
		cells = 77,
		gold = 5,
		totalGold = 5,
		prize = true,
		stone = true,
	})
	sim:run(6)
	t.ok(not client:sees("거인 격파!"), "숨어 있는 동안은 기다린다")
	root.Visible = true
	sim:run(1)
	t.ok(client:sees("거인 격파!"), "연출 뒤에 알린다")
	t.ok(client:sees("거인의 돌 +1"), "받은 것도")
end)

test("오늘의 불꽃: 성 앞에서는 성벽 위, 마차 길에서는 내 앞에서 터진다", function(t)
	local sim, client = start(t, { studio = false })
	local entry = entryOf(sim, client)
	local p = entry.profile
	for i = 1, 10 do
		p.owned[i], p.gates[i] = true, true
	end
	p.best, p.equipped = 10, 10
	serverModule(sim, "PlayerService").changed(entry)
	local RareFx = client:require("ReplicatedStorage.Client.RareFx")
	local Layout = client:require("ReplicatedStorage.Shared.Layout")
	local me = sim.engine:wrap(client.world.dm:GetService("Players")).LocalPlayer
	local function sparks()
		local list = {}
		for _, item in client.world.dm:GetService("Workspace"):GetDescendants() do
			if item.Name == "Firework" and item.CFrame.Position.Y > 0 and item.CFrame.Position.Y < 400 then
				table.insert(list, item.CFrame.Position)
			end
		end
		return list
	end
	sim:run(1)
	RareFx.flames(me, 3)
	sim:run(0.2)
	local castle = sparks()
	t.ok(#castle >= 10, "불꽃 " .. #castle)
	for _, at in castle do
		t.ok(math.abs(at.Z - Layout.WALL_Z - 9) < 20, "성벽 자리")
	end
	sim:run(6)
	netOf(client).Action:FireServer("Place", "wagon")
	t.ok(
		sim:runUntil(function()
			return me:GetAttribute("Place") == "wagon" and Layout.zoneOf(client:position().X, client:position().Z) == nil
		end, 10),
		"마차 길"
	)
	sim:run(1)
	RareFx.flames(me, 3)
	sim:run(0.2)
	local field = sparks()
	t.ok(#field >= 10, "불꽃 " .. #field)
	for _, at in field do
		t.ok((at - client:position()).Magnitude < 75, "내 앞")
	end
end)

-- 눈에 보이는 화살이 정말 목표에 닿는가. 사람을 막는 투명 벽에 걸리면 허공에서 멈춘다.
for _, touch in { false, true } do
	test(
		"화살이 투명 벽에 걸리지 않고 마차, 수정, 거인에 닿는다 " .. (if touch then "(휴대전화)" else "(PC)"),
		function(t)
			local sim, client = start(t, { studio = true, client = { touch = touch } })
			local entry = entryOf(sim, client)
			local p = entry.profile
			for i = 1, 10 do
				p.owned[i], p.gates[i] = true, i < 8
			end
			p.best, p.equipped, p.speedLv = 8, 8, 20
			serverModule(sim, "PlayerService").changed(entry)
			sim:run(0.5)
			local Layout = client:require("ReplicatedStorage.Shared.Layout")
			local FireControl = client:require("ReplicatedStorage.Client.FireControl")
			local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
			local ends = {}
			local was = ArrowFx.volley
			ArrowFx.volley = function(from, to, ...)
				table.insert(ends, to)
				return was(from, to, ...)
			end
			local function shoot(aim, label, front)
				table.clear(ends)
				if touch then
					if not FireControl.auto() then
						client:keyPress(Enum.KeyCode.T)
					end
				else
					client:aimAt(aim)
					client:mouseDown()
				end
				sim:run(6)
				if not touch then
					client:mouseUp()
				end
				t.ok(#ends > 5, label .. " 쏜 수 " .. #ends)
				for _, at in ends do
					if at.Z > front then
						t.ok(false, string.format("%s: 화살이 z %.1f 에서 멈췄다(목표 앞 %.1f)", label, at.Z, front))
						return
					end
				end
			end
			for _, name in { "wagon", "rock" } do
				netOf(client).Action:FireServer("Place", name)
				sim:run(2)
				local area = Layout.Fields[name]
				shoot(Vector3.new((Layout.fieldStart(name)), area.top + 7, area.targetZ), name, area.targetZ + 12)
				sim:run(1)
			end
			netOf(client).Action:FireServer("DebugGiant")
			sim:run(1)
			client:click(HUD .. "GiantButton")
			t.ok(
				sim:runUntil(function()
					return client:position().X < -900
				end, 70),
				"거인의 섬"
			)
			sim:run(25)
			if not touch and FireControl.auto() then
				client:keyPress(Enum.KeyCode.T)
			end
			shoot(Vector3.new(Layout.Giant.x, 60, Layout.Giant.targetZ), "거인", Layout.Giant.targetZ + 40)
		end,
		20
	)
end

test("맵에서 사람은 막고 화살은 지나가는 것은 모두 광선의 목록에서 빠진다", function(t)
	local sim, client = start(t)
	local ArrowRay = client:require("ReplicatedStorage.Client.ArrowRay")
	local world = client.world.dm:GetService("Workspace").ArrowWorld
	local body = sim.engine:wrap(client.world.dm:GetService("Players")).LocalPlayer.Character
	local seen = {}
	for _, item in world:GetDescendants() do
		if item:IsA("BasePart") and item.CanCollide and not item.CanQuery then
			seen[item.Name] = (seen[item.Name] or 0) + 1
			-- 바로 위에서 내려다본 광선이 그 파트의 윗면에서 멈추지 않는다
			local top = item.CFrame.Position + Vector3.new(0, item.Size.Y / 2, 0)
			local at = ArrowRay.cast(body, top + Vector3.new(0, 1, 0), Vector3.new(0, -3, 0))
			t.ok(at == nil or math.abs(at.Y - top.Y) > 0.01 or item.Size.Y < 1, "걸린다: " .. item:GetFullName())
		end
	end
	local names = {}
	for name, count in seen do
		table.insert(names, name .. " " .. count)
	end
	table.sort(names)
	print("        " .. table.concat(names, ", "))
	t.ok(seen.Barrier == 12, "마차 길, 채석장, 거인의 섬의 벽 " .. tostring(seen.Barrier))

	-- 잠깐 빼고 다시 넣기(무너진 성)
	local land = world:FindFirstChild("Grass", true)
	local from = Vector3.new(land.CFrame.Position.X, 30, land.CFrame.Position.Z)
	local function hits()
		return ArrowRay.cast(body, from, Vector3.new(0, -60, 0)) ~= nil
	end
	t.eq(hits(), true, "땅에 맞는다")
	ArrowRay.skip(sim.engine:wrap(world))
	t.eq(hits(), false, "빼면 지나간다")
	ArrowRay.heed(sim.engine:wrap(world))
	t.eq(hits(), true, "넣으면 다시 맞는다")
end)
