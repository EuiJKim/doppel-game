-- 환생과 끝없는 성까지 이어지는 진행을 잰다. 화면과 통신 없이 실제 Rules/Formulas/Config 로 돌린다.
--   빠른 모의(기본): 성문 하나, 보스 하나를 쓰러뜨리는 데 걸리는 시간을 평균으로 셈하고,
--     쓰러진 결과(골드, 재료, 화살, 천장, 황금 보스, 다음 성)는 모두 Rules 가 정하게 한다. 30일도 금방 돈다.
--   exact: 화살을 한 발씩 쏜다. 느리지만 빠른 모의가 맞는지 견줄 때 쓴다.
--
-- 사람 모형은 가정이고 tools/sim_v3.py 와 같다: 85%를 맞히고, 살 수 있으면 싼 것부터 바로 사고,
-- 다음 화살까지 3분 넘게 걸릴 것 같으면 환생하고, 별은 싼 것부터 쓴다. 늘 가장 높은 성에서 싸운다.
-- 마차 길과 채석장에는 단추의 숫자를 보고 간다: 짐이 찼고, 다음 화살까지 아직 남았고, 그곳 것을 부술 힘이 있으면
-- 가서 짐이 떨어질 때까지 부수고 돌아온다(파이썬 모의는 몇 초를 아낄지 셈해서 가지만, 사람은 그렇게 하지 않는다).

local Journey = {}

local WALK = 8 -- 첫 판에 성 사이를 걷는 시간(초)
local HOP = 3 -- 그 뒤로 "다음 성으로" 단추를 누르고 쏘기 시작할 때까지(초)
local SHOW = 15 -- 환생 연출(초)
local GO_LOAD = { wagon = 15, rock = 2 } -- 짐이 이만큼 보이면 간다
local FIRST_STAY = 60 -- 막 열린 곳은 힘이 모자라도 구경하러 간다. 이만큼 있다가 돌아온다(초)
local REST = 90 -- 구경하고 돌아와서 이만큼은 성에서 싸운다(초)
local GO_LEFT = 20 -- 다음 화살이 이보다 빨리 나올 것 같으면 안 간다(초)
local GO_KILL = { wagon = 5, rock = 60 } -- 하나를 부수는 데 이보다 오래 걸리면 안 간다(초)
local SLOW = 10 -- 부수는 데 이보다 오래 걸리면 조각마다 나눠 셈한다(초)
local STAY = 150 -- 한 번 가서 이보다 오래 있지 않는다(초)
local LATE = { early = 0, rate = 180, late = 600 } -- 다음 화살이 이보다 오래 걸릴 것 같으면 환생한다

local function rng(seed)
	local state = (seed * 2654435761 + 12345) % 4294967296
	return function()
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
end

-- 새 사람 하나. options: efficiency(0.85), rebirth("early"/"rate"/"late"/"never"), exact, profile(이어서 할 자료)
function Journey.new(m, seed, options)
	options = options or {}
	local profile = options.profile or m.Profile.new()
	return {
		m = m,
		roll = rng(seed),
		aim = rng(seed + 700001),
		efficiency = options.efficiency or 0.85,
		when = options.rebirth or "rate",
		exact = options.exact == true,
		-- 가는 곳: "all"(셋 다), "castle", "wagon"(성과 마차 길), "rock"(성과 채석장)
		mode = options.mode or "all",
		pick = options.pick or "even", -- 스킬을 찍는 법
		ups = {}, -- 레벨이 오른 때
		leaps = {}, -- 여러 단계를 뛴 때
		stay = nil, -- 마차 길이나 채석장에 있으면 떠날 때
		spent = { castle = 0, wagon = 0, rock = 0, giant = 0 },
		skipGiant = options.giant == false, -- 거인에게 가지 않는 사람
		giants = {}, -- 거인을 도운 때와 받은 골드
		visits = {}, -- 옮긴 때
		seen = {}, -- 가 본 곳
		profile = profile,
		session = m.Rules.newSession(profile),
		time = 0,
		slept = 0, -- 접속하지 않은 시간의 합
		runStart = 0,
		moved = true, -- 새 성으로 막 옮겨 왔는가
		kills = 0,
		runs = {}, -- 환생한 판마다 { start, time, seconds, tier, stars, reached }
		big = {}, -- 새 화살과 환생이 일어난 때
		arrows = {}, -- 화살을 얻은 때
		records = {}, -- 기록을 세운 때
		reached = {}, -- 이번 판에서 화살마다 얻은 때
		first = {}, -- 화살마다 처음 얻은 때
		lights = { 0 }, -- 빛의 단계마다 오른 때
		buys = 0,
		gift = 0, -- 거저 얻은 폭풍이 더 해 주는 만큼(맞힌 화살 수로)
		daily = {}, -- 오늘의 일이 끝난 때
		rares = {}, -- 별난 화살을 얻은 때
	}
end

-- Rules 에 주는 서버 시각. 접속하지 않은 동안에도 흐른다.
local function clock(me)
	return 1e9 + me.slept + me.time
end

-- 맞은 한 번의 평균 피해(치명타, 폭풍, 큰 한 방까지 평균으로).
local function average(me)
	local m, profile = me.m, me.profile
	local F = m.Formulas
	local base = F.shotDamage(profile) * F.forks(profile.equipped, false, profile.rebirths)
	local fill = m.Config.Storm.fillSeconds / me.efficiency
	local K = m.Skills
	local storm = F.stormLength(profile)
	local crit = 1 + F.critChance(profile.critLv) * (F.critPower(profile) - 1)
	local finale = F.finaleSeconds(profile.finaleLv) / me.efficiency * (1 + K.sum(profile, "finale")) * (1 + K.sum(profile, "echo"))
	fill = fill * (1 - K.sum(profile, "chain")) * (1 - K.sum(profile, "left")) / (1 + K.sum(profile, "fill"))
	local all = base * (crit * (fill + m.Config.Storm.multiplier * (1 + K.sum(profile, "stormPower")) * storm) + finale) / (fill + storm)
	if me.session.place == "castle" then
		local slot = m.Layout.slot(m.Profile.bestOwned(profile))
		all *= 1 + K.sum(profile, if profile.gates[slot] then "boss" else "gate")
	end
	return all
end

-- 폭풍 하나가 보통 때보다 더 맞히는 만큼(평균으로 맞히는 화살 수).
local function free(me)
	local F, Storm = me.m.Formulas, me.m.Config.Storm
	local rate = F.rate(me.profile) * me.efficiency
	return rate * (Storm.multiplier - 1) * F.stormSeconds(me.profile.stormLv) + rate * Storm.finaleSeconds / me.efficiency
end

local function killTime(me, hp)
	-- 새 성에 처음 왔거나 조각 비가 내렸으면 폭풍 하나를 거저 얻는다.
	hp -= me.gift * average(me)
	return math.max(1, hp / average(me) + 0.5) / (me.m.Formulas.rate(me.profile) * me.efficiency)
end

-- 이번에 칠 만큼: 오래 걸리는 것은 조각 하나씩 부순다(조각이 준 골드로 바로 강화를 사기 때문이다). 피해와 걸리는 초.
local function bite(me, hp, maxHp, cells)
	local whole = killTime(me, hp)
	local piece = maxHp / cells * (1 + 1e-9)
	if whole <= SLOW or hp <= piece then
		return 1e300, whole
	end
	return piece, whole * piece / hp
end

-- 지금 싸우는 성의 번호와 자리.
local function front(me)
	local best = me.m.Profile.bestOwned(me.profile)
	return best, me.m.Layout.slot(best)
end

-- 다음 화살까지 걸릴 시간(초)의 어림.
local function remain(me)
	local m = me.m
	local stage, slot = front(me)
	local special = m.Rules.specialDrop(me.profile, stage)
	if not special then
		return math.huge
	end
	local left = math.max(1, special.pity - m.Rules.pityOf(me.profile, stage))
	local count = (1 - (1 - special.chance) ^ left) / special.chance
	local seconds = count * killTime(me, m.Formulas.bossHp(stage, false))
	if not me.profile.gates[slot] then
		seconds += killTime(me, m.Formulas.stageDef(stage).gateHp / m.Rules.gateCrack(me.profile, stage))
	end
	return seconds
end

local function light(me)
	local level = me.m.Rules.touchPeak(me.profile)
	for i = #me.lights + 1, level do
		me.lights[i] = me.time
	end
end

local function spend(me, seconds)
	me.time += seconds
	me.struck = seconds
	me.spent[me.session.place] += seconds
	me.m.Rules.wear(me.profile, seconds)
end

-- 오른 레벨의 점수를 쓴다. pick: 갈래 이름이면 그 갈래부터 다 채우고, "even" 이면 돌아가며, "none" 이면 안 쓴다.
local BRANCHES = { "fire", "storm", "crush", "luck" }
function Journey.spend(me)
	local Skills, profile = me.m.Skills, me.profile
	while me.pick ~= "none" and Skills.points(profile) > 0 do
		local to, least = nil, math.huge
		for _, id in BRANCHES do
			local spent = Skills.spent(profile, id)
			local rank = if id == me.pick then -1 else spent
			if spent < 15 and rank < least then
				to, least = id, rank
			end
		end
		assert(Skills.take(profile, to, Skills.spent(profile, to) + 1))
	end
end

-- 오른 레벨을 적고 점수를 쓴다.
function Journey.learn(me)
	for _ = #me.ups + 2, me.profile.level do
		table.insert(me.ups, me.time)
	end
	Journey.spend(me)
end

-- Rules 가 돌려준 결과를 적는다.
local function took(me, result, loot, best)
	-- 여러 초를 한 번에 친 것은 그동안 1초마다 맞힌 것으로 센다.
	local rules, now = me.m.Rules, clock(me)
	for at = math.ceil(math.max(me.session.xpAt, now - (me.struck or 0))) + 1, now - 1 do
		rules.noteXp(me.profile, me.session, { kind = result.kind, cells = 0, crushed = 0 }, nil, at)
	end
	rules.noteXp(me.profile, me.session, result, loot, now)
	Journey.learn(me)
	for _, job in me.m.Rules.noteDaily(me.profile, result, loot) do
		table.insert(me.daily, { time = me.time, all = job.all })
	end
	if loot and loot.rare > 0 then
		table.insert(me.rares, { time = me.time, kind = loot.rare, body = loot.rareBody })
	end
	if not loot then
		if result.flag or (result.gold > 0 and not me.exact) then
			me.buys += me.m.Rules.buyAll(me.profile)
			light(me)
		end
		return
	end
	me.kills += 1
	me.rained = loot.rain
	if loot.arrow > 0 then
		me.moved = true
		if loot.leap > 1 then
			table.insert(me.leaps, { time = me.time, steps = loot.leap, arrow = loot.arrow })
		end
		me.reached[loot.arrow] = me.time
		me.first[loot.arrow] = me.first[loot.arrow] or me.time
		table.insert(me.big, me.time)
		table.insert(me.arrows, me.time)
		if me.profile.best > best then
			table.insert(me.records, me.time)
		end
	end
	me.buys += me.m.Rules.buyAll(me.profile)
	light(me)
end

local function rebirth(me)
	local profile = me.profile
	local tier = me.m.Profile.bestOwned(profile)
	local ok, why, stars = me.m.Rules.rebirth(profile, me.session, clock(me))
	me.m.Rules.turnDaily(profile, clock(me)) -- 첫 환생을 하면 오늘의 일이 생긴다
	assert(ok, why)
	table.insert(me.runs, {
		start = me.runStart,
		time = me.time,
		seconds = me.time - me.runStart,
		tier = tier,
		stars = stars,
		reached = me.reached,
	})
	me.m.Rules.spendStars(profile, me.session)
	Journey.learn(me)
	me.time += SHOW
	me.runStart = me.time
	me.reached = {}
	me.moved = true
	table.insert(me.big, me.time)
	light(me)
end

local function wants(me)
	return me.when ~= "never" and me.profile.rampage == 0 and me.m.Rules.canRebirth(me.profile) and remain(me) > LATE[me.when]
end

-- 그곳의 것을 부술 만큼 센가(아니면 사람은 안 간다).
local function strong(me, place)
	local hp = me.m.Formulas.bossHp(me.m.Profile.bestOwned(me.profile), false) * me.m.Config.Field[place].hp
	return killTime(me, hp) < GO_KILL[place]
end

-- 짐이 차서 갈 만한 곳. 없으면 nil.
local function choose(me)
	local m, profile = me.m, me.profile
	if me.mode == "castle" or not m.Rules.placeOpen(profile, "wagon") then
		return nil
	end
	m.Rules.fillLoad(profile, "castle", clock(me))
	for _, place in { "wagon", "rock" } do
		if (me.mode == "all" or me.mode == place) and not me.seen[place] and m.Rules.placeOpen(profile, place) then
			return place
		end
	end
	if me.back and me.time < me.back + REST then
		return nil
	end
	for _, place in { "rock", "wagon" } do
		if
			(me.mode == "all" or me.mode == place)
			and profile.load[place] >= GO_LOAD[place] - 0.01
			and m.Rules.placeOpen(profile, place)
			and strong(me, place)
			and remain(me) > GO_LEFT
		then
			return place
		end
	end
	return nil
end
Journey.choose, Journey.clock = choose, clock

-- 옮긴 것을 적는다. 처음 구경하고 돌아왔으면 바로 다시 가지 않는다.
function Journey.note(me, place)
	if place == "castle" then
		me.back = if me.tour then me.time else nil
	end
	me.tour = place ~= "castle" and not me.seen[place]
	me.seen[place] = true
end

local function move(me, place)
	me.time += HOP
	if place ~= "castle" and not me.session.fields[place] then
		me.gift = free(me) / 2 -- 이번 판에 처음 온 곳: 첫 명중에서 폭풍이 터진다
	end
	assert(me.m.Rules.enterPlace(me.profile, me.session, place, clock(me)))
	me.stay = if place == "castle" then nil else me.time + (if me.seen[place] then STAY else FIRST_STAY)
	Journey.note(me, place)
	table.insert(me.visits, me.time)
end

-- 마차 하나나 수정 하나(exact 면 화살 한 번).
local function field(me)
	local m, profile, session = me.m, me.profile, me.session
	local place = session.place
	local target = session.fields[place]
	if not target.loaded or me.time >= me.stay then
		move(me, "castle")
		return
	end
	local result
	if me.exact then
		spend(me, 1 / m.Formulas.rate(profile))
		if session.finale then
			local landed, loot = m.Rules.landFinale(profile, session, me.roll, clock(me))
			if landed then
				took(me, landed, loot, profile.best)
			end
		end
		if me.aim() >= me.efficiency or not m.Layout.fieldUp(place, session.fields[place], clock(me)) then
			return
		end
		result = m.Rules.resolveShot(profile, session, 0, me.roll, clock(me), place)
	else
		local damage, seconds = bite(me, target.hp, target.maxHp, target.cells)
		me.gift = 0
		spend(me, math.max(0, target.bornAt - clock(me)) + seconds)
		session.finale = { at = 0, slot = 0, damage = damage, shotId = 0, place = place }
		result = m.Rules.landFinale(profile, session, me.roll, clock(me))
	end
	took(me, result, nil, profile.best)
end

-- 단추가 떠 있으면 거인에게 간다. 혼자 있는 서버로 친다: 떠나는 12초 전부터 쓰러진 뒤 13초까지.
local function giant(me)
	local G, now = me.m.Giant, clock(me)
	if not G or me.skipGiant then
		return false
	end
	local start = G.startFor(now)
	if me.lastGiant == start or now < start - G.LEAD or now > start + G.FIGHT - G.GO_LEFT then
		return false
	end
	me.lastGiant = start
	if me.stay then
		move(me, "castle")
	end
	move(me, "giant")
	me.stay = nil
	local raid = G.new(start)
	local every = 1 / me.m.Formulas.rate(me.profile)
	local from = me.time
	me.time += math.max(0, start - clock(me))
	while raid.result == "fight" do
		me.time += every
		me.m.Rules.wear(me.profile, every)
		if me.aim() < me.efficiency then
			G.hit(raid, 1, every, clock(me))
		end
		G.expire(raid, clock(me))
	end
	me.time += if raid.result == "down" then G.DOWN_STAY else G.LEAVE_STAY
	me.m.Skills.gain(me.profile, me.m.Config.Level.giant)
	Journey.learn(me)
	local gold, _, stone = 0, false, false
	if raid.people[1] then
		gold, _, stone = G.pay(raid, raid.people[1], me.profile)
	end
	if stone then
		for _, job in me.m.Rules.noteGiant(me.profile) do
			table.insert(me.daily, { time = me.time, all = job.all })
		end
	end
	me.spent.giant += me.time - from
	table.insert(me.giants, { time = me.time, gold = gold, result = raid.result })
	me.buys += me.m.Rules.buyAll(me.profile)
	light(me)
	move(me, "castle")
	return true
end

-- 성문 하나나 보스 하나(exact 면 화살 한 번).
local function step(me)
	local m, profile, session = me.m, me.profile, me.session
	if not me.exact and giant(me) then
		return
	end
	if me.moved then
		me.moved = false
		me.time += if profile.rebirths == 0 then WALK else HOP
	end
	if not me.stay and wants(me) then
		rebirth(me)
		return
	end
	if me.stay then
		field(me)
		return
	end
	local place = if session.finale then nil else choose(me)
	if place then
		move(me, place)
		return
	end
	local stage, slot = front(me)
	stage = m.Rules.stageAt(session, slot)
	local best = profile.best
	if me.exact then
		local rate = m.Formulas.rate(profile)
		spend(me, 1 / rate)
		if session.finale then
			local result, loot = m.Rules.landFinale(profile, session, me.roll, clock(me))
			if result then
				took(me, result, loot, best)
				_, slot = front(me)
			end
		end
		if me.aim() < me.efficiency then
			local result, loot = m.Rules.resolveShot(profile, session, slot, me.roll, clock(me))
			took(me, result, loot, best)
		end
		return
	end
	local golden = profile.gates[slot] and session.goldenEnd[slot] > clock(me)
	local hp = if profile.gates[slot] then m.Formulas.bossHp(stage, golden) else m.Formulas.stageDef(stage).gateHp
	local def = m.Formulas.stageDef(stage)
	me.gift = 0
	if not profile.gates[slot] and stage > session.greeted then
		session.greeted = stage
		me.gift = free(me) / 2 -- 차 있던 게이지의 반쯤은 버려진다
	elseif me.rained then
		me.rained = false
		me.gift = free(me) / 2
	end
	local damage, seconds
	if profile.gates[slot] then
		damage, seconds = bite(me, session.bossHp[slot], hp, def.armorCells)
	else
		local crack = m.Rules.gateCrack(profile, stage)
		damage, seconds = bite(me, session.gateHp[slot] / crack, hp / crack, def.gateCells)
	end
	me.gift = 0
	if profile.rampage > 0 then
		damage, seconds = 1e300, math.max(m.Rules.rampageGap(profile.rampage), session.quiet - clock(me) + 0.01) -- 뛴 뒤의 쉼
	elseif session.topple == stage and profile.gates[slot] then
		damage, seconds = 1e300, 1
	end
	if golden and clock(me) + seconds > session.goldenEnd[slot] then
		spend(me, session.goldenEnd[slot] - clock(me)) -- 못 잡고 놓친다
		return
	end
	spend(me, seconds)
	-- 그만큼의 피해를 한 번에 넣어, 조각 골드부터 보상까지 모두 Rules 가 셈하게 한다.
	session.finale = { at = 0, slot = slot, damage = damage, shotId = 0 }
	local at = if golden then math.min(clock(me), session.goldenEnd[slot] - 1e-6) else clock(me)
	local result, loot = m.Rules.landFinale(profile, session, me.roll, at)
	took(me, result, loot, best)
end

-- 그 시각(초)까지 논다.
function Journey.play(me, untilTime)
	while me.time < untilTime do
		step(me)
	end
end

-- 하루 minutes 분씩 days 일. 하루가 끝날 때마다 each 를 부른다. 그날마다의 { rebirths, best } 를 돌려준다.
function Journey.days(me, minutes, days, each)
	local out = {}
	for day = 1, days do
		if day > 1 then
			if me.stay then
				move(me, "castle")
			end
			me.m.Rules.fillLoad(me.profile, "castle", clock(me))
			me.slept += 24 * 3600 - minutes * 60 -- 접속하지 않은 시간
			me.m.Rules.arrive(me.profile, me.session, clock(me))
		end
		me.m.Rules.turnDaily(me.profile, clock(me))
		Journey.play(me, day * minutes * 60)
		if each then
			each(day)
		end
		out[day] = { rebirths = me.profile.rebirths, best = me.profile.best, peak = me.profile.peak }
	end
	return out
end

-- times 가운데 from 이상 to 미만에서 이웃한 것의 사이.
function Journey.gaps(times, from, to)
	local list = {}
	for i = 2, #times do
		if times[i - 1] >= from and times[i] < to then
			table.insert(list, times[i] - times[i - 1])
		end
	end
	return list
end

-- i번째 환생 뒤 처음 seconds 초 동안 얻은 화살 수. 아직 그만큼 하지 않았으면 nil.
function Journey.burst(me, index, seconds)
	local run = me.runs[index]
	if not run or me.time < run.time + SHOW + seconds then
		return nil
	end
	local from = run.time + SHOW
	local count = 0
	for _, at in me.arrows do
		if at > from and at <= from + seconds then
			count += 1
		end
	end
	local climbed = count -- 오른 번호. 세 단계를 뛰면 알림은 한 번이어도 화살은 셋이다
	for _, leap in me.leaps do
		if leap.time > from and leap.time <= from + seconds then
			climbed += leap.steps - 1
		end
	end
	return count, climbed
end

-- 하룻밤 비우고 돌아와 밀린 마차를 부수는 30초를 한 발씩 쏜다. 자료는 건드리지 않는다.
function Journey.morning(me, hours)
	local m = me.m
	local profile = m.Profile.sanitize(m.Profile.pack(me.profile))
	local session = m.Rules.newSession(profile)
	local now = clock(me) + hours * 3600
	m.Rules.buyAll(profile)
	m.Rules.arrive(profile, session, now)
	local row = { waiting = profile.load.wagon, broken = 0, trains = 0, gold = 0, frag = 0, gap = 0 }
	if session.away <= 0 or not m.Rules.enterPlace(profile, session, "wagon", now) then
		return nil
	end
	local before, last, from = profile.gold, now, now
	local wait = 1 / m.Formulas.rate(profile)
	while now + wait < from + m.Config.Field.wagon.rushSeconds do
		now += wait
		if me.aim() < me.efficiency and m.Layout.fieldUp("wagon", session.fields.wagon, now) then
			local result = m.Rules.resolveShot(profile, session, 0, me.roll, now, "wagon")
			if result.gold > 0 then
				row.gap, last = math.max(row.gap, now - last), now
			end
			if result.flag then
				row.broken += 1
				row.trains += if result.field.train then 1 else 0
				row.frag += result.field.frag
			end
		end
	end
	row.gold = profile.gold - before
	row.bought = m.Rules.buyAll(profile) -- 그 골드로 한 번에 오르는 강화
	return row
end

function Journey.percentile(list, p)
	table.sort(list)
	return list[math.clamp(math.floor(p * (#list - 1) + 0.5) + 1, 1, math.max(1, #list))]
end

-- 지금 힘 그대로 seconds 초를 한 발씩 쏘며 쏟아지고 부서지는 정도를 잰다(성벽과 길가의 벽은 화면에만 있어 여기서 따로 센다).
-- place 가 있으면 먼저 그곳으로 옮긴다. 옮기는 3초도 빈틈에 들어간다. 잰 뒤에는 성으로 돌아온다.
function Journey.sample(me, seconds, place)
	if place and not (strong(me, place) and me.m.Rules.placeOpen(me.profile, place)) then
		return nil
	end
	local m = me.m
	local Config, F, Rules = m.Config, m.Formulas, m.Rules
	local out = { arrows = 0, breaks = 0, breakGap = 0, rewards = 0, rewardGap = 0, kills = 0 }
	local start = me.time
	local lastBreak, lastReward = start, start
	local strays, wallAt, wallDown = 0, -math.huge, {}
	if place then
		me.profile.load[place] = Config.Field[place].load -- 짐이 찼을 때 간다
		move(me, place)
	end
	-- 짐이 떨어지면 거기까지만 잰다. 빈 것은 일부러 적게 주어 돌아가게 한다.
	while me.time < start + seconds and (not place or me.session.fields[place].loaded) do
		local _, slot = front(me)
		local rate = F.rate(me.profile)
		me.time += 1 / rate
		local now = me.time
		local forks = F.forks(me.profile.equipped, Rules.inStorm(me.session, clock(me)), me.profile.rebirths)
		out.arrows += math.min(forks, Config.Draw.desktop.own / rate)
		local hit = me.aim() < me.efficiency
		local broke = false
		while wallDown[1] and now - wallDown[1] >= Config.Wall.regrowSeconds do
			table.remove(wallDown, 1)
		end
		strays += if hit then Config.Wall.strayShare * (forks - 1) else 0.6 * forks
		if strays >= Config.Wall.straysPerCell and now - wallAt >= Config.Wall.minGap and #wallDown < Config.Wall.cells then
			strays = 0
			wallAt = now
			table.insert(wallDown, now)
			broke = true
		end
		local function use(result, loot)
			broke = broke or result.cells > 0 or result.flag or result.finale
			local extra = result.field
			if result.flag or result.gold > 0 or (extra and extra.mats + extra.crystals > 0) then
				out.rewards += 1
				out.rewardGap = math.max(out.rewardGap, now - lastReward)
				lastReward = now
			end
			if result.flag then
				out.kills += 1
				Rules.buyAll(me.profile)
			end
		end
		if me.session.finale then
			local result, loot = Rules.landFinale(me.profile, me.session, me.roll, clock(me))
			if result then
				use(result, loot)
				_, slot = front(me)
			end
		end
		if hit and place then
			if m.Layout.fieldUp(place, me.session.fields[place], clock(me)) then
				use(Rules.resolveShot(me.profile, me.session, 0, me.roll, clock(me), place))
			end
		elseif hit then
			use(Rules.resolveShot(me.profile, me.session, slot, me.roll, clock(me)))
		end
		if broke then
			out.breaks += 1
			out.breakGap = math.max(out.breakGap, now - lastBreak)
			lastBreak = now
		end
	end
	seconds = me.time - start
	local breakGap = math.max(out.breakGap, me.time - lastBreak)
	local rewardGap = math.max(out.rewardGap, me.time - lastReward)
	if place then
		move(me, "castle")
	end
	return {
		arrows = out.arrows / seconds,
		breaks = out.breaks / seconds * 60,
		breakGap = breakGap,
		rewardEvery = seconds / math.max(1, out.rewards),
		rewardGap = rewardGap,
		kills = out.kills / seconds * 60,
	}
end

return Journey
