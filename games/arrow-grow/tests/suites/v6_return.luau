-- 6판 일 5: 꽂아 둔 화살, 밀린 마차.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local Vector3 = Sim.R.Vector3

Check.group("6판: 돌아온 사람")

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Rules", "Profile" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

-- 3번 화살까지 가졌고, 다음 보스가 꼭 준다.
local function third(m)
	local profile = m.Profile.new()
	for i = 1, 3 do
		profile.owned[i], profile.gates[i] = true, true
	end
	profile.equipped, profile.best, profile.rebirths = 3, 3, 1
	profile.pity[3] = 1000
	local session = m.Rules.newSession(profile)
	return profile, session
end

local function dice()
	return 0.999
end

test("폭주의 마지막 한 방이 준 화살도 센다. 꽂아 둔 화살이 준 첫 화살 하나만 뺀다", function(t)
	local m = modules(t)
	for _, gift in { 0, 1 } do
		for _, left in { 1, 3 } do
			local profile, session = third(m)
			profile.rampage, profile.gift = left, gift
			local _, loot = m.Rules.resolveShot(profile, session, 3, dice, 100)
			t.eq({ loot.arrow, profile.leapt, profile.gift }, { 4, 1 - gift, 0 }, string.format("선물 %d, 남은 %d", gift, left))
		end
	end
	-- 폭주가 아니면 세지 않는다.
	local profile, session = third(m)
	session.bossHp[3] = 1
	local _, loot = m.Rules.resolveShot(profile, session, 3, dice, 100)
	t.eq({ loot.arrow, profile.leapt }, { 4, 0 }, "제 힘으로 얻은 화살")
	-- 못 얻고 폭주가 끝나면 선물도 끝난다.
	profile, session = third(m)
	profile.pity[3], profile.rampage, profile.gift = 0, 1, 1
	_, loot = m.Rules.resolveShot(profile, session, 3, dice, 100)
	t.eq({ loot.arrow, profile.rampage, profile.gift }, { 0, 0, 0 }, "선물이 남지 않는다")
	profile, session = third(m)
	profile.gates[3], session.gateHp[3], profile.rampage, profile.gift = false, 10, 1, 1
	local result = m.Rules.resolveShot(profile, session, 3, dice, 100)
	t.eq({ result.flag, profile.rampage, profile.gift }, { true, 0, 0 }, "성문에서 끝나도 같다")
end)

test("꽂아 둔 화살이 있으면 계속 쏘기는 그것을 볼 때까지 기다린다", function(t)
	for _, case in { { plant = 0 }, { plant = 2 }, { plant = 2, press = true }, { plant = 2, seen = true } } do
		local label = string.format("크기 %d, 누름 %s, 봄 %s ", case.plant, tostring(case.press), tostring(case.seen))
		local sim = t.sim({})
		sim:startServer({ store = Sim.newStore("ok") })
		Bot.serverModule(sim, "PlayerService").onLoaded(function(entry)
			entry.profile.plant, entry.profile.autoFire = case.plant, true
		end)
		local client = sim:addClient({})
		local looked = false
		client:require("ReplicatedStorage.Client.Planted").seen = function()
			return looked
		end
		t.ok(
			sim:runUntil(function()
				return client:state() ~= nil
			end, 20),
			label .. "들어왔다"
		)
		local FireControl = client:require("ReplicatedStorage.Client.FireControl")
		sim:run(1)
		t.eq(FireControl.auto(), case.plant == 0, label .. "처음")
		if case.press then
			client:mouseDown()
			sim:run(0.1)
			t.eq(FireControl.auto(), true, label .. "바로 켠다")
			client:mouseUp()
		elseif case.seen then
			looked = true
			sim:run(0.1)
			t.eq(FireControl.auto(), true, label .. "켠다")
		elseif case.plant > 0 then
			sim:run(5)
			t.eq(FireControl.auto(), false, label .. "기다린다")
			sim:run(3)
			t.eq(FireControl.auto(), true, label .. "8초면 켠다")
		end
	end
end, 5)

test("쏘아 뽑은 화살이 날아가는 동안 결과를 미룬다", function(t)
	local sim, client = Bot.start(t)
	local Return = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Return")
	local once = 2
	Return.loose = function()
		local size = once
		once = 0
		return size
	end
	local launched, shown
	client:require("ReplicatedStorage.Client.Planted").launch = function(_, size)
		launched = { size, sim.sched.now }
		return 0.45
	end
	local ClientState = client:require("ReplicatedStorage.Client.ClientState")
	local applyHit = ClientState.applyHit
	ClientState.applyHit = function(result)
		if result.planted then
			shown = sim.sched.now
		end
		return applyHit(result)
	end
	Bot.faceStage(client, 1)
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	t.ok(launched ~= nil and shown ~= nil, "뽑히고 보인다")
	t.eq(launched[1], 2, "크기")
	t.near(shown - launched[2], 0.45, 0.05, "그만큼 늦게")
	t.eq(client.player:GetAttribute("FinaleShow"), 1001, "옆 사람에게는 큰 한 방처럼 보인다")
end, 3)

----------------------------------------------------------------------------------------------------
-- 규칙

local HOUR = 3600
local DAY = 20000 -- 아무 날
local NOON = DAY * 86400 + 3 * HOUR -- 그날 한낮(날짜는 한국 시각 자정에 바뀐다)

local function rules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Daily", "Formulas", "Profile", "Return", "Rules" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

-- n번 화살까지 가진 사람. gate 면 그 성의 문이 아직 서 있다.
local function owner(m, n, gate)
	local profile = m.Profile.new()
	for i = 1, math.min(n, 10) do
		profile.owned[i], profile.gates[i], profile.kills[i] = true, true, 1
	end
	if n > 10 then
		profile.tier, profile.tierGate = n, if gate then n - 1 else n
	elseif gate then
		profile.gates[n] = false
	end
	profile.equipped, profile.best, profile.rebirths = n, n, 1
	return profile, m.Rules.newSession(profile)
end

-- 폭주가 끝날 때까지 가장 높은 성을 0.5초마다 맞힌다. 무너질 때마다 적는다.
local function spree(m, profile, session, roll, now)
	local falls, steps = {}, 0
	local slot = math.min(m.Profile.bestOwned(profile), 10)
	local size = m.Return.loose(profile, session, slot, now)
	while profile.rampage > 0 and steps < 200 do
		steps += 1
		slot = math.min(m.Profile.bestOwned(profile), 10)
		local result, loot = m.Rules.resolveShot(profile, session, slot, roll, now)
		if result.rampage then
			table.insert(falls, {
				kind = if result.kind == m.Rules.KIND_GATE then "gate" else "boss",
				arrow = if loot then loot.arrow else 0,
			})
		end
		now += 0.5
	end
	return falls, size, now
end

test(
	"꽂아 둔 화살: 비운 시간만큼 자란다. 시계가 거꾸로 가거나 첫 보스도 못 잡았으면 안 자란다",
	function(t)
		local m = rules(t)
		for _, case in
			{
				{ 7 + 59 / 60, 0 },
				{ 8, 1 },
				{ 19.9, 1 },
				{ 20, 2 },
				{ 71.9, 2 },
				{ 72, 3 },
				{ 167, 3 },
				{ 168, 4 },
				{ 5000, 4 },
				{ -30, 0 },
			}
		do
			local profile = owner(m, 3)
			profile.loadAt = NOON - case[1] * HOUR
			m.Return.grant(profile, NOON)
			t.eq({ profile.plant, profile.plantDay }, { case[2], if case[2] > 0 then m.Daily.dayOf(NOON) else 0 }, case[1] .. "시간")
		end
		local new = m.Profile.new()
		new.loadAt = NOON - 30 * HOUR
		m.Return.grant(new, NOON)
		t.eq(new.plant, 0, "첫 보스도 못 잡았다")
		new.kills[1] = 1
		m.Return.grant(new, NOON)
		t.eq(new.plant, 2, "첫 보스를 잡았다")
		local never = owner(m, 3)
		m.Return.grant(never, NOON)
		t.eq(never.plant, 0, "떠난 때를 모른다")
	end
)

test("꽂아 둔 화살: 하루에 한 번. 안 뽑으면 남아서 커지기만 한다", function(t)
	local m = rules(t)
	local profile, session = owner(m, 3)
	local function leave(now, hours)
		profile.loadAt = now - hours * HOUR
		m.Return.grant(profile, now)
		profile.loadAt = now
		return profile.plant
	end
	t.eq(leave(NOON, 9), 1, "첫날")
	t.eq(leave(NOON + 60, 0.01), 1, "안 뽑고 나갔다 와도 남아 있다")
	t.eq(leave(NOON + 72 * HOUR, 72), 3, "사흘 뒤에는 커져 있다")
	t.eq(leave(NOON + 82 * HOUR, 9), 3, "다시 작아지지 않는다")
	t.eq(m.Return.loose(profile, session, 3, 100), 3, "뽑는다")
	t.eq(profile.plant, 0, "뽑혔다")

	profile.rampage, profile.gift = 0, 0
	local late = (m.Daily.dayOf(NOON) + 10) * 86400 - 9 * HOUR + 8.5 * HOUR -- 아침 8시 반
	t.eq(leave(late, 8), 1, "아침")
	m.Return.loose(profile, session, 3, 100)
	t.eq(leave(late + 9 * HOUR, 9), 0, "같은 날 저녁에는 없다")
	t.eq(leave(late + 24 * HOUR, 20), 2, "이튿날 아침")

	-- 앞날이 적혀 있어도 다음 날에는 온다.
	m.Return.loose(profile, session, 3, 100)
	profile.plantDay = m.Daily.dayOf(NOON) + 900
	t.eq(leave(NOON, 20), 0, "오늘은 받은 것으로 친다")
	t.eq(leave(NOON + 24 * HOUR, 20), 2, "다음 날")
end)

test("꽂아 둔 화살은 가장 높은 성을 부술 수 있을 때만 뽑힌다. 환생해도 남는다", function(t)
	local m = rules(t)
	local profile, session = owner(m, 4)
	profile.plant = 2
	t.eq(m.Return.loose(profile, session, 3, 100), 0, "아래 성")
	profile.equipped = 2
	t.eq(m.Return.loose(profile, session, 4, 100), 0, "튕기는 화살")
	profile.equipped, session.quiet = 4, 101
	t.eq(m.Return.loose(profile, session, 4, 100), 0, "뛴 뒤의 쉼")
	t.eq(m.Return.loose(profile, session, 0, 102), 0, "없는 자리")
	t.eq({ profile.plant, profile.rampage, profile.gift }, { 2, 0, 0 }, "그대로 기다린다")
	profile.rampage, session.rampageAt = 15, 500
	t.eq(m.Return.loose(profile, session, 4, 102), 2, "뽑힌다")
	t.eq({ profile.rampage, session.rampageAt }, { m.Profile.MAX_RAMPAGE, 0 }, "남은 폭주와 더하고 17에서 멈춘다")
	t.eq(m.Return.loose(profile, session, 4, 102), 0, "한 번뿐이다")

	local old, seat = owner(m, 8)
	old.plant, old.wear = 3, 1e9
	t.eq(m.Rules.rebirth(old, seat, 200), true, "환생")
	t.eq(old.plant, 3, "남아 있다")
	t.eq(m.Return.loose(old, seat, m.Profile.bestOwned(old), 200), 3, "새 판에서 뽑는다")
end)

test("뽑은 뒤 정한 수만큼 무너지고, 마지막 보스가 새 화살을 준다 (4번 성, 12번 성)", function(t)
	local m = rules(t)
	for _, n in { 4, 12 } do
		for _, gate in { false, true } do
			for size, most in { 3, 5, 5, 5 } do
				local label = string.format("%d번 성, 문 %s, 크기 %d: ", n, tostring(gate), size)
				local profile, session = owner(m, n, gate)
				profile.plant = size
				local falls, got, now = spree(m, profile, session, dice, 100)
				t.eq({ got, #falls }, { size, most }, label .. "무너진 수")
				t.eq(falls[1].kind, if gate then "gate" else "boss", label .. "첫 것")
				for index, fall in falls do
					t.eq(fall.arrow, if index == most then n + 1 else 0, label .. index .. "번째")
				end
				t.eq({ profile.leapt, profile.gift, profile.plant }, { 0, 0, 0 }, label .. "제 힘으로 친다")
				t.ok(now - 100 <= 8, label .. "8초 안에 끝난다 " .. now - 100)
			end
		end
	end
	-- 도중에 운으로 나오면 남은 수가 다음 성에서 이어진다. 새 성의 문도 하나로 센다.
	for _, n in { 4, 12 } do
		local profile, session = owner(m, n)
		profile.plant = 2
		local early = true
		local roll = m.Rules.rollLoot
		m.Rules.rollLoot = function(who, stage, _, golden, rampaged)
			if early then
				early = false
				who.pity[math.min(stage, 10)] = 1000
				who.tierPity = 1000
			end
			return roll(who, stage, dice, golden, rampaged)
		end
		local falls = spree(m, profile, session, dice, 100)
		m.Rules.rollLoot = roll
		local kinds = {}
		for index, fall in falls do
			kinds[index] = fall.kind .. fall.arrow
		end
		t.eq(kinds, { "boss" .. n + 1, "gate0", "boss0", "boss0", "boss0" }, n .. "번 성: 첫 보스에서 운으로")
		t.eq({ profile.leapt, profile.gift }, { 0, 0 }, n .. "번 성: 첫 화살은 안 센다")
	end
end)

test("선물로 얻은 첫 화살은 별 기록에 들고, 둘째부터는 폭주로 센다", function(t)
	local m = rules(t)
	local ones, twos = 0, 0
	for seed = 1, 150 do
		local state = seed * 7919 % 2147483647
		local function roll()
			state = state * 48271 % 2147483647
			return state / 2147483647
		end
		local n = 2 + seed % 12
		local profile, session = owner(m, n)
		profile.plant = 2
		spree(m, profile, session, roll, 100)
		local best = m.Profile.bestOwned(profile)
		local gained = best - n
		t.ok(gained >= 1, seed .. ": 꼭 하나는 얻는다")
		t.eq(profile.leapt, gained - 1, seed .. ": 첫 하나만 뺀다")
		ones += if gained == 1 then 1 else 0
		twos += if gained > 1 then 1 else 0
		if gained == 1 then
			local with = m.Formulas.rebirthStars(best, m.Formulas.ownReach(profile, best), 8, 0)
			t.eq(with, m.Formulas.rebirthStars(best, best, 8, 0), seed .. ": 별이 줄지 않는다")
			t.eq(m.Rules.patience(profile), m.Config.Deep.patience, seed .. ": 보장 시간도 그대로다")
		end
	end
	t.ok(ones > 20 and twos > 5, string.format("둘 다 나왔다 %d, %d", ones, twos))
end)

test("꽂아 둔 화살과 밀린 마차의 저장: 망가진 값을 거르고, 옛 저장도 읽는다", function(t)
	local m = rules(t)
	local profile = owner(m, 7)
	profile.plant, profile.plantDay, profile.rampage, profile.gift = 3, 20100, 4, 1
	profile.away, profile.rushLeft = 1, 12.25
	local again = m.Profile.sanitize(m.Profile.pack(profile))
	local function five(p)
		return { p.plant, p.plantDay, p.gift, p.away, p.rushLeft }
	end
	t.eq(five(again), { 3, 20100, 1, 1, 12.25 }, "그대로 돌아온다")
	local function clean(change)
		local raw = m.Profile.pack(profile)
		for key, value in change do
			raw[key] = value
		end
		return five(m.Profile.sanitize(raw))
	end
	t.eq(clean({ plant = 9, plantDay = -3, gift = 7, rushLeft = 99 }), { 4, 0, 1, 1, 30 }, "한도")
	t.eq(clean({ plant = "x", plantDay = 0 / 0, gift = {}, away = "y" }), { 0, 0, 0, 0, 0 }, "수가 아니다")
	t.eq(clean({ rampage = 0 }), { 3, 20100, 0, 1, 12.25 }, "폭주가 없으면 선물도 없다")
	t.eq(clean({ rushLeft = 0.7 }), { 3, 20100, 1, 0, 0 }, "1초도 안 남았다")
	t.eq(clean({ away = 40000, rushLeft = 0 }), { 3, 20100, 1, 40000, 0 }, "아직 안 부순 30초")
	local old = m.Profile.pack(profile)
	old.v = 4
	for _, key in { "plant", "plantDay", "gift", "away", "rushLeft" } do
		old[key] = nil
	end
	t.eq(five(m.Profile.sanitize(old)), { 0, 0, 0, 0, 0 }, "4판의 저장")
end)

test("밀린 마차: 나중에 하고 나가도, 부수다 나가도 남은 만큼만 남는다", function(t)
	local m = rules(t)
	local now = NOON
	local profile, session
	-- 저장하고 나갔다가 seconds 뒤에 들어온다.
	local function leave(seconds)
		m.Rules.fillLoad(profile, session.place, now)
		m.Return.keep(profile, session, now)
		now += seconds
		profile = m.Profile.sanitize(m.Profile.pack(profile))
		session = m.Rules.newSession(profile)
		m.Return.grant(profile, now)
		m.Rules.arrive(profile, session, now)
		m.Return.restore(profile, session)
	end
	local function fresh()
		now = NOON
		profile, session = owner(m, 7)
		profile.loadAt = now
		leave(9 * HOUR)
		t.ok(session.away > 0, "밀린 마차가 있다")
	end
	local function enter()
		m.Rules.enterPlace(profile, session, "wagon", now)
		return math.max(0, session.rushEnd - now)
	end

	fresh()
	leave(40 * 60)
	t.near(session.away, 9 * HOUR, 1, "나중에 → 나감 → 40분 뒤: 비운 시간도 그대로")
	t.near(enter(), 30, 1e-6, "30초가 남아 있다")
	now += 18
	leave(40 * 60)
	t.near(enter(), 12, 1e-6, "12초 남기고 나갔다")
	t.ok(session.rushHp > 0 and session.fields.wagon.maxHp > 0 and session.fields.wagon.jam, "마차의 체력")
	now += 2
	m.Rules.enterPlace(profile, session, "castle", now)
	leave(40 * 60)
	t.near(enter(), 10, 1e-6, "성으로 돌아온 뒤 나갔다")

	for _, left in { 0.7, 0, -5 } do
		fresh()
		enter()
		now += 30 - left
		leave(40 * 60)
		t.eq({ session.away, session.rushLeft, enter() }, { 0, 0, 0 }, left .. "초를 남겼다")
	end

	fresh()
	local total = 0
	for _ = 1, 6 do
		local left = enter()
		local spend = math.min(left, 6.5)
		total += if left > 0 then spend else 0
		now += spend
		leave(600)
	end
	t.ok(total <= 30 + 1e-6 and total >= 29, "나갔다 와도 모두 합쳐 30초다 " .. total)

	-- 새로 받은 30초가 있으면 남은 것은 버린다.
	fresh()
	enter()
	now += 20
	leave(5 * HOUR)
	t.near(enter(), 30, 1e-6, "새 30초")
end)

----------------------------------------------------------------------------------------------------
-- 화면

local function planted(client)
	return client:require("ReplicatedStorage.Client.Planted").folder():GetChildren()
end

local function topOf(parts)
	local top = 0
	for _, part in parts do
		local cf, size = part.CFrame, part.Size
		top = math.max(
			top,
			cf.Position.Y
				+ (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
		)
	end
	return top
end

-- 크기 plant 인 화살이 꽂힌 채로 들어온다.
local function arrive(t, tier, plant, more)
	local sim = t.sim({})
	sim:startServer({ store = Sim.newStore("ok") })
	local m = {}
	for _, name in { "Rules", "Profile", "Config" } do
		m[name] = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
	end
	local entry
	Bot.serverModule(sim, "PlayerService").onLoaded(function(made)
		entry = made
		local profile, session = owner(m, tier)
		profile.plant = plant
		for key, value in profile do
			made.profile[key] = value
		end
		for key, value in session do
			made.session[key] = value
		end
		if more then
			more(made)
		end
	end)
	local client = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"들어왔다"
	)
	return sim, client, entry
end

test("꽂아 둔 화살: 눈앞에서 자라 서 있다가, 쏘면 뽑혀 날아가고, 작은 것이 다시 꽂힌다", function(t)
	for _, case in { { 4, 2 }, { 7, 1 }, { 12, 4 } } do
		local tier, size = case[1], case[2]
		local label = string.format("%d번 성, 크기 %d: ", tier, size)
		local sim, client, entry = arrive(t, tier, size)
		local Planted = client:require("ReplicatedStorage.Client.Planted")
		local Layout = client:require("ReplicatedStorage.Shared.Layout")
		local slot = math.min(tier, 10)
		sim:run(0.3)
		t.ok(select(2, Planted.standing()) < Planted.height(slot, size) * 0.9, label .. "처음에는 작다")
		sim:run(1.5)
		t.near(select(2, Planted.standing()), Planted.height(slot, size), 0.01, label .. "다 자랐다")
		local parts = planted(client)
		t.ok(#parts >= 3 and #parts <= 5, label .. "파트 " .. #parts)
		t.near(topOf(parts), Planted.height(slot, size), Planted.height(slot, size) * 0.06 + 1, label .. "키")
		local right = Layout.stageX(slot) - client:require("ReplicatedStorage.Shared.Config").Stages[slot].bossH * 0.31
		for _, part in parts do
			t.eq({ part.CanCollide, part.CanQuery, part.CanTouch }, { false, false, false }, label .. "아무것도 막지 않는다")
			t.ok(part.Position.X < right, label .. "보스 앞이 아니다")
		end
		sim:run(1.5)
		t.eq(Planted.seen(), true, label .. "보았다")

		local Trophy = client:require("ReplicatedStorage.Client.Trophy")
		local shown = false
		local show = Trophy.show
		Trophy.show = function(...)
			shown = true
			return show(...)
		end
		local x, y, z = Layout.targetCenter(slot, true)
		client:aimAt(Vector3.new(x, y, z))
		client:mouseDown()
		t.ok(
			sim:runUntil(function()
				return entry.profile.plant == 0
			end, 3),
			label .. "뽑혔다"
		)
		sim:run(0.2)
		t.eq((Planted.standing()), -1, label .. "날아가는 중")
		t.ok(#planted(client) >= 3, label .. "날아가는 것이 보인다")
		t.ok(
			sim:runUntil(function()
				return shown
			end, 9),
			label .. "새 화살이 나온다"
		)
		client:mouseUp()
		sim:run(6)
		t.eq(entry.profile.best > tier, true, label .. "새 화살")
		t.eq((Planted.standing()), 0, label .. "작은 것이 꽂혀 있다")
		t.eq(#planted(client), 3, label .. "남은 파트가 없다")
		t.eq(sim:errors(), {}, label .. "오류가 없다")
	end
end, 8)

test("계속 쏘기가 켜진 채 들어와도 꽂아 둔 화살을 먼저 본다", function(t)
	for _, case in { { plant = 2 }, { plant = 2, press = -8 }, { plant = 2, press = 8 }, { plant = 0 } } do
		local label = string.format("크기 %d, 누름 %s: ", case.plant, tostring(case.press))
		local sim, client, entry = arrive(t, 3, case.plant, function(entry)
			entry.profile.autoFire = true
		end)
		local wore = entry.profile.wear
		sim:run(2)
		if case.plant == 0 then
			t.ok(entry.profile.wear > wore, label .. "바로 쏜다")
		else
			t.eq({ entry.profile.wear, entry.profile.plant }, { wore, 2 }, label .. "2초 동안 한 발도 안 나갔다")
			if case.press then
				-- 서버가 세우는 자리는 좌우 5~8 가운데 아무 데나다. 화면 가운데를 그대로 쏘면 끝자리에서는 보스를 빗나간다.
				-- 가장 먼 두 자리에서 보스를 겨누고 누른다.
				local Layout = client:require("ReplicatedStorage.Shared.Layout")
				local x, z = Layout.startPoint(3)
				client:moveTo(x + case.press, z)
				client:aimAt(Vector3.new(Layout.targetCenter(3, true)))
				client:mouseDown()
				sim:run(0.6)
				client:mouseUp()
				t.eq(entry.profile.plant, 0, label .. "누르면 바로 뽑힌다")
			else
				sim:run(4)
				t.ok(entry.profile.wear > wore and entry.profile.plant == 0, label .. "조금 뒤 저절로 쏜다")
			end
		end
		t.eq(sim:errors(), {}, label .. "오류가 없다")
	end
end, 5)

test(
	"꽂아 둔 화살이 있으면 밀린 마차는 그 폭주가 끝난 뒤 왼쪽에 알린다. 쏘는 동안 가운데를 덮지 않는다",
	function(t)
		local sim, client, entry = arrive(t, 7, 2, function(entry)
			entry.session.away = 9 * HOUR
			entry.profile.plantDay = DAY
			entry.firstPlant = true
		end)
		local card = client:find(Bot.HUD .. "AwayCard")
		local Planted = client:require("ReplicatedStorage.Client.Planted")
		local button = client:find(Bot.HUD .. "WagonButton")
		local edge = button:FindFirstChildOfClass("UIStroke")
		local covered, told, words, breath = false, 0, 0, 0
		local function watch(seconds)
			for _ = 1, math.ceil(seconds / 0.1) do
				sim:run(0.1)
				covered = covered or card.Visible
				if client:sees("밤새 마차") then
					told += 1
					t.ok(Planted.standing() <= 0 and entry.profile.rampage == 0, "꽂은 화살과 폭주가 먼저다")
				end
				breath = math.max(breath, if button.Visible then edge.Transparency else 0)
				if client:sees("내일은 더 커져 있어요") then
					words += 1
				end
			end
		end
		watch(5)
		t.eq({ told, breath }, { 0, 0 }, "꽂혀 있는 동안에는 없다")
		local Layout = client:require("ReplicatedStorage.Shared.Layout")
		local function aim(stage, gateBroken)
			local x, y, z = Layout.targetCenter(stage, gateBroken)
			client:aimAt(Vector3.new(x, y, z))
		end
		aim(7, true)
		client:mouseDown()
		-- 새 화살을 일찍 얻으면 다음 성으로 옮겨 마저 쓴다.
		for _ = 1, 40 do
			watch(0.5)
			if entry.profile.rampage == 0 then
				break
			end
			local best = math.min(entry.profile.best, 10)
			if best > 7 then
				client:moveTo(Layout.stageX(best), 0)
				aim(best, entry.profile.gates[best])
			end
		end
		t.eq({ entry.profile.plant, entry.profile.rampage }, { 0, 0 }, "다 썼다")
		t.eq(told, 0, "끝난 바로 그때에는 아직 없다")
		watch(16) -- 손을 떼지 않고 계속 쏜다
		client:mouseUp()
		t.ok(told >= 50 and told <= 70, "쉬었다가 왼쪽에 6초 알린다 " .. told)
		t.ok(breath > 0.5, "마차 길 단추의 테두리가 숨 쉰다 " .. breath)
		t.eq(covered, false, "가운데의 카드는 한 번도 안 뜬다")
		t.ok(entry.session.away > 0, "마차는 그대로 기다린다")
		t.ok(words > 0, "내일은 더 커져 있다고 말한다")
		t.eq(entry.firstPlant, false, "한 번만")
		t.eq(client:click(Bot.HUD .. "WagonButton"), true, "마차 길로")
		sim:run(2)
		t.ok(entry.session.rushEnd > 0, "그 30초가 시작된다")
		t.eq(client:click(Bot.HUD .. "WagonButton"), false, "다 왔다")
		local faint = 0
		client:keyPress(Sim.R.Enum.KeyCode.G)
		for _ = 1, 20 do
			sim:run(0.1)
			faint = math.max(faint, if button.Visible then edge.Transparency else 0)
		end
		t.eq(faint, 0, "가 본 뒤에는 숨 쉬지 않는다")
		t.eq(sim:errors(), {}, "오류가 없다")
	end,
	5
)

test("저장하고 나갔다 오면 꽂아 둔 화살이 자라 있고, 남긴 밀린 마차도 그대로다", function(t)
	local serde = require("@lune/serde")
	local sim, client, store = Bot.start(t)
	local entry = Bot.entryOf(sim, client)
	local key = "u_" .. client.userId
	local m = { Rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules") }
	m.Profile = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Profile")
	local profile, session = owner(m, 7)
	for name, value in profile do
		entry.profile[name] = value
	end
	for name, value in session do
		entry.session[name] = value
	end
	entry.session.away = 9 * HOUR
	entry.dirty = true
	sim:removeClient(client)
	sim:run(8)
	local raw = serde.decode("json", store.data[key])
	t.near(raw.away, 9 * HOUR, 1, "안 부순 마차가 저장됐다")
	raw.loadAt -= 30 * 60
	store.data[key] = serde.encode("json", raw)
	local sim2, again = Bot.start(t, { store = store })
	local back = Bot.entryOf(sim2, again)
	t.eq({ back.profile.plant, back.session.away }, { 0, 9 * HOUR }, "30분 뒤: 마차만 남아 있다")
	sim2:run(1)
	t.eq(again:find(Bot.HUD .. "AwayCard").Visible, true, "선물이 없으면 카드는 바로 뜬다")
	back.dirty = true
	sim2:removeClient(again)
	sim2:run(8)

	raw = serde.decode("json", store.data[key])
	raw.loadAt -= 73 * HOUR
	store.data[key] = serde.encode("json", raw)
	local sim3, third3 = Bot.start(t, { store = store })
	local grown = Bot.entryOf(sim3, third3)
	t.eq({ grown.profile.plant, grown.firstPlant }, { 3, true }, "사흘 뒤")
	t.ok(grown.profile.plantDay > 0, "받은 날")
	t.ok(grown.session.away > 70 * HOUR, "마차는 새 30초다")
	sim3:run(3)
	t.eq(third3:find(Bot.HUD .. "AwayCard").Visible, false, "카드는 기다린다")
	t.eq(sim3:errors(), {}, "오류가 없다")
end, 5)

test("환생하거나 움직임을 줄여도 꽂아 둔 화살이 남거나 겹치지 않는다", function(t)
	local sim, client, entry = arrive(t, 8, 3, function(entry)
		entry.profile.wear = 1e9
		entry.profile.calm = true
	end)
	local Planted = client:require("ReplicatedStorage.Client.Planted")
	sim:run(0.5)
	t.near(select(2, Planted.standing()), Planted.height(8, 3), 0.01, "움직임 줄이기: 처음부터 다 자라 있다")
	local m = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules")
	sim.sched:spawn(function()
		m.rebirth(entry.profile, entry.session, 100)
		Bot.serverModule(sim, "PlayerService").changed(entry)
	end)
	sim:run(0.6)
	t.eq(#planted(client), 0, "환생 연출 동안에는 없다")
	sim:run(14)
	t.eq(entry.profile.plant, 3, "남아 있다")
	t.eq((Planted.standing()), 3, "새 성 앞에 다시 선다")
	t.ok(#planted(client) <= 5, "한 벌뿐이다 " .. #planted(client))
	t.eq(sim:errors(), {}, "오류가 없다")
end, 5)

test("들어오자마자 눌러도 다 자란 화살이 뽑힌다", function(t)
	for _, case in { { 4, 2, 0 }, { 4, 2, 0.3 }, { 10, 4, 0 }, { 4, 2, 0.8 }, { 4, 2, 2 } } do
		local tier, size, delay = case[1], case[2], case[3]
		local label = string.format("%d번 성, 크기 %d, %.1f초에 누름: ", tier, size, delay)
		local sim, client, entry = arrive(t, tier, size)
		local Planted = client:require("ReplicatedStorage.Client.Planted")
		local Layout = client:require("ReplicatedStorage.Shared.Layout")
		sim:run(delay)
		client:aimAt(Vector3.new(Layout.targetCenter(tier, true)))
		client:mouseDown()
		local tallest, flying, launched = 0, 0, false
		for _ = 1, 180 do
			sim:run(1 / 60)
			if Planted.standing() == -1 and entry.profile.plant == 0 then
				launched = true
				local parts = planted(client)
				flying += if #parts > 0 then 1 / 60 else 0
				for _, part in parts do
					tallest = math.max(tallest, part.Size.Z)
				end
			end
		end
		client:mouseUp()
		t.eq(launched, true, label .. "뽑혔다")
		t.ok(tallest >= Planted.height(tier, size) * 0.98, label .. "제 키로 날아간다 " .. tallest)
		t.ok(flying > 0.3 and flying < 0.75, label .. "닿기까지 " .. flying)
		t.eq(sim:errors(), {}, label .. "오류가 없다")
	end
end, 5)

test("꽂아 둔 화살의 깃은 크기마다 화면 안에 있고, 벽과 다른 색이다", function(t)
	for _, tier in { 1, 4, 10 } do
		local sim, client, entry = arrive(t, tier, 0)
		local Layout = client:require("ReplicatedStorage.Shared.Layout")
		local Theme = client:require("ReplicatedStorage.Shared.Theme")
		local wallH = client:require("ReplicatedStorage.Shared.Config").Stages[tier].wallH
		local x, z = Layout.startPoint(tier)
		local view = Layout.startView(Vector3.new(x, 3, z))
		local high = math.tan(math.rad(Layout.CAMERA_FOV / 2))
		for _, size in { 0, 2, 3, 4 } do
			local label = string.format("%d번 성, 크기 %d: ", tier, size)
			entry.profile.plant = size
			Bot.serverModule(sim, "PlayerService").changed(entry)
			sim:run(2)
			t.eq((client:require("ReplicatedStorage.Client.Planted").standing()), size, label .. "섰다")
			local parts = planted(client)
			if size == 0 then
				t.ok(topOf(parts) >= wallH * 0.19, label .. "무릎보다 크다")
			end
			for index = 2, 3 do
				local part = parts[index]
				local seen = view:PointToObjectSpace(part.Position)
				local right, up = seen.X / -seen.Z / (high * 16 / 9), seen.Y / -seen.Z / high
				t.ok(math.abs(right) < 0.95 and math.abs(up) < 0.95, string.format("%s깃이 화면 안 %.2f %.2f", label, right, up))
				local wall = Theme.stageLook(tier).wall
				local away = math.abs(part.Color.R - wall.R) + math.abs(part.Color.G - wall.G) + math.abs(part.Color.B - wall.B)
				t.ok(away > 0.5, label .. "깃의 색 " .. away)
			end
		end
		t.eq(sim:errors(), {}, "오류가 없다")
	end
end, 5)

test("밀린 마차 카드는 남은 초를 그대로 말한다", function(t)
	for _, left in { 0, 12.3 } do
		local sim, client = arrive(t, 7, 0, function(entry)
			entry.session.away = if left > 0 then 1 else 9 * HOUR
			entry.session.rushLeft = left
		end)
		sim:run(1)
		t.eq(client:find(Bot.HUD .. "AwayCard").Visible, true, left .. ": 카드")
		local title = client:find(Bot.HUD .. "AwayCard.Title").Text
		local sub = client:find(Bot.HUD .. "AwayCard.Sub").Text
		t.eq(string.find(sub, if left > 0 then "13초" else "30초", 1, true) ~= nil, true, left .. ": " .. sub)
		t.eq(string.find(title, if left > 0 then "부수다 만" else "밤새", 1, true) ~= nil, true, left .. ": " .. title)
		-- 기차가 온다는 말은 30초를 다 받을 때만 한다.
		t.eq(string.find(sub, "기차", 1, true) ~= nil, left == 0, left .. ": 기차")
		t.eq(client:click(Bot.HUD .. "AwayCard.Later"), true, left .. ": 나중에")
		sim:run(1)
		t.eq(client:find(Bot.HUD .. "AwayCard").Visible, false, left .. ": 닫힌다")
	end
end, 3)

test("내일 이야기는 작은 화살이 꽂힌 성 앞에 섰을 때 한다", function(t)
	local sim, client, entry = arrive(t, 4, 2, function(entry)
		entry.profile.plantDay = DAY
		entry.firstPlant = true
	end)
	local Rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules")
	local roll = Rules.rollLoot
	Rules.rollLoot = function(who, stage, _, golden, rampaged)
		return roll(who, stage, dice, golden, rampaged) -- 운이 없다: 마지막 보스가 새 화살을 준다
	end
	local Layout = client:require("ReplicatedStorage.Shared.Layout")
	client:aimAt(Vector3.new(Layout.targetCenter(4, true)))
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			return entry.profile.plant == 0 and entry.profile.rampage == 0
		end, 12),
		"다 썼다"
	)
	client:mouseUp()
	t.eq(entry.profile.best, 5, "새 화살")
	local function says(seconds)
		for _ = 1, seconds * 10 do
			sim:run(0.1)
			if client:sees("내일은 더 커져 있어요") then
				return true
			end
		end
		return false
	end
	t.eq(says(7), false, "무너진 옛 성 앞에서는 말하지 않는다")
	local x, z = Layout.startPoint(5)
	client:moveTo(x, z)
	t.eq(says(2), false, "막 왔다")
	t.eq(says(3), true, "작은 화살 앞에서 말한다")
	t.eq((client:require("ReplicatedStorage.Client.Planted").standing()), 0, "작은 것이 꽂혀 있다")
	sim:run(8)
	t.eq(says(4), false, "한 번만")
	t.eq(sim:errors(), {}, "오류가 없다")
end, 5)

test("첫날: 선물을 받은 적이 없는 사람에게도 4번 성부터 내일 이야기를 한 번 한다", function(t)
	local sim, client = Bot.start(t)
	local entry = Bot.entryOf(sim, client)
	local m = { Rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules") }
	m.Profile = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Profile")
	local Layout = client:require("ReplicatedStorage.Shared.Layout")
	local function stay(tier, seconds)
		local profile, session = owner(m, tier)
		profile.rebirths = 0
		for name, value in profile do
			entry.profile[name] = value
		end
		for name, value in session do
			entry.session[name] = value
		end
		sim.sched:spawn(function()
			Bot.serverModule(sim, "PlayerService").changed(entry)
		end)
		client:moveTo(Layout.startPoint(tier))
		local said = 0
		for _ = 1, seconds * 10 do
			sim:run(0.1)
			said += if client:sees("내일 오면 커져 있어요") then 1 else 0
		end
		return said
	end
	t.eq({ entry.profile.plantDay, entry.profile.plant }, { 0, 0 }, "첫날이다")
	t.eq(stay(1, 6), 0, "1번 성")
	t.eq(stay(3, 6), 0, "3번 성: 아직 바쁘다")
	t.ok(stay(4, 8) > 10, "4번 성에서 말한다")
	t.eq((client:require("ReplicatedStorage.Client.Planted").standing()), 0, "말하는 것이 눈앞에 꽂혀 있다")
	sim:run(8)
	t.eq(stay(5, 8), 0, "한 번만")
	t.eq(client:sees("더 커져 있어요"), false, "받은 적이 있는 사람의 글은 아니다")
	t.eq(sim:errors(), {}, "오류가 없다")
end, 5)

test("첫 보스를 잡기 전에는 작은 화살이 안 서고, 잡으면 꽂힌다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	local entry = Bot.entryOf(sim, client)
	local Planted = client:require("ReplicatedStorage.Client.Planted")
	sim:run(3)
	t.eq({ (Planted.standing()), #planted(client) }, { -1, 0 }, "첫 화면에는 보스만 있다")
	entry.profile.kills[1] = 1
	sim.sched:spawn(function()
		Bot.serverModule(sim, "PlayerService").changed(entry)
	end)
	sim:run(1)
	t.eq({ (Planted.standing()), #planted(client) }, { 0, 3 }, "잡은 뒤에는 꽂혀 있다")
	t.eq(sim:errors(), {}, "오류가 없다")
end, 5)
