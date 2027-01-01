-- 환생과 끝없는 성까지 이어지는 진행을 잰다. 화면과 통신 없이 실제 Rules/Formulas/Config 로 돌린다.
--   빠른 모의(기본): 성문 하나, 보스 하나를 쓰러뜨리는 데 걸리는 시간을 평균으로 셈하고,
--     쓰러진 결과(골드, 재료, 화살, 천장, 황금 보스, 다음 성)는 모두 Rules 가 정하게 한다. 30일도 금방 돈다.
--   exact: 화살을 한 발씩 쏜다. 느리지만 빠른 모의가 맞는지 견줄 때 쓴다.
--
-- 사람 모형은 가정이고 tools/sim_v3.py 와 같다: 85%를 맞히고, 살 수 있으면 싼 것부터 바로 사고,
-- 다음 화살까지 3분 넘게 걸릴 것 같으면 환생하고, 별은 싼 것부터 쓴다. 늘 가장 높은 성에서 싸운다.

local Journey = {}

local WALK = 8 -- 첫 판에 성 사이를 걷는 시간(초)
local HOP = 3 -- 그 뒤로 "다음 성으로" 단추를 누르고 쏘기 시작할 때까지(초)
local SHOW = 15 -- 환생 연출(초)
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
		profile = profile,
		session = m.Rules.newSession(profile),
		time = 0,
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
	}
end

-- 맞은 한 번의 평균 피해(치명타, 폭풍, 큰 한 방까지 평균으로).
local function average(me)
	local m, profile = me.m, me.profile
	local F = m.Formulas
	local base = F.shotDamage(profile) * F.forks(profile.equipped, false, profile.rebirths)
	local fill = m.Config.Storm.fillSeconds / me.efficiency
	local storm = F.stormSeconds(profile.stormLv)
	local crit = 1 + F.critChance(profile.critLv) * (m.Config.Crit.multiplier - 1)
	local finale = m.Config.Storm.finaleSeconds / me.efficiency
	return base * (crit * (fill + m.Config.Storm.multiplier * storm) + finale) / (fill + storm)
end

-- 폭풍 하나가 보통 때보다 더 맞히는 만큼(평균으로 맞히는 화살 수).
local function free(me)
	local F, Storm = me.m.Formulas, me.m.Config.Storm
	local rate = F.attackSpeed(me.profile.speedLv) * me.efficiency
	return rate * (Storm.multiplier - 1) * F.stormSeconds(me.profile.stormLv) + rate * Storm.finaleSeconds / me.efficiency
end

local function killTime(me, hp)
	-- 새 성에 처음 왔거나 조각 비가 내렸으면 폭풍 하나를 거저 얻는다.
	hp -= me.gift * average(me)
	return math.max(1, hp / average(me) + 0.5) / (me.m.Formulas.attackSpeed(me.profile.speedLv) * me.efficiency)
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
		seconds += killTime(me, m.Formulas.stageDef(stage).gateHp)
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
	me.m.Rules.wear(me.profile, seconds)
end

-- Rules 가 돌려준 결과를 적는다.
local function took(me, result, loot, best)
	if not loot then
		if result.flag then
			me.buys += me.m.Rules.buyAll(me.profile)
			light(me)
		end
		return
	end
	me.kills += 1
	me.rained = loot.rain
	if loot.arrow > 0 then
		me.moved = true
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
	local ok, why, stars = me.m.Rules.rebirth(profile, me.session)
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
	me.time += SHOW
	me.runStart = me.time
	me.reached = {}
	me.moved = true
	table.insert(me.big, me.time)
	light(me)
end

local function wants(me)
	return me.when ~= "never" and me.m.Rules.canRebirth(me.profile) and remain(me) > LATE[me.when]
end

-- 성문 하나나 보스 하나(exact 면 화살 한 번).
local function step(me)
	local m, profile, session = me.m, me.profile, me.session
	if me.moved then
		me.moved = false
		me.time += if profile.rebirths == 0 then WALK else HOP
	end
	if wants(me) then
		rebirth(me)
		return
	end
	local stage, slot = front(me)
	local best = profile.best
	if me.exact then
		local rate = m.Formulas.attackSpeed(profile.speedLv)
		spend(me, 1 / rate)
		if session.finale then
			local result, loot = m.Rules.landFinale(profile, session, me.roll, me.time)
			if result then
				took(me, result, loot, best)
				_, slot = front(me)
			end
		end
		if me.aim() < me.efficiency then
			local result, loot = m.Rules.resolveShot(profile, session, slot, me.roll, me.time)
			took(me, result, loot, best)
		end
		return
	end
	local golden = profile.gates[slot] and session.goldenEnd[slot] > me.time
	local hp = if golden
		then m.Formulas.bossHp(stage, true)
		elseif profile.gates[slot] then session.bossHp[slot]
		else m.Formulas.stageDef(stage).gateHp
	me.gift = 0
	if not profile.gates[slot] and stage > session.greeted then
		session.greeted = stage
		me.gift = free(me) / 2 -- 차 있던 게이지의 반쯤은 버려진다
	elseif me.rained then
		me.rained = false
		me.gift = free(me) / 2
	end
	local seconds = killTime(me, hp)
	if golden and me.time + seconds > session.goldenEnd[slot] then
		spend(me, session.goldenEnd[slot] - me.time) -- 못 잡고 놓친다
		return
	end
	spend(me, seconds)
	-- 한 번에 쓰러뜨리는 피해를 넣어, 조각 골드부터 보상까지 모두 Rules 가 셈하게 한다.
	session.finale = { at = 0, slot = slot, damage = 1e300, shotId = 0 }
	local clock = if golden then session.goldenEnd[slot] - 1e-6 else me.time
	local result, loot = m.Rules.landFinale(profile, session, me.roll, clock)
	took(me, result, loot, best)
end

-- 그 시각(초)까지 논다.
function Journey.play(me, untilTime)
	while me.time < untilTime do
		step(me)
	end
end

-- 하루 minutes 분씩 days 일. 그날마다의 { rebirths, best } 를 돌려준다.
function Journey.days(me, minutes, days)
	local out = {}
	for day = 1, days do
		Journey.play(me, day * minutes * 60)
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
	return count
end

function Journey.percentile(list, p)
	table.sort(list)
	return list[math.clamp(math.floor(p * (#list - 1) + 0.5) + 1, 1, math.max(1, #list))]
end

-- 지금 힘 그대로 seconds 초를 한 발씩 쏘며 쏟아지고 부서지는 정도를 잰다(성벽은 화면에만 있어 여기서 따로 센다).
function Journey.sample(me, seconds)
	local m = me.m
	local Config, F, Rules = m.Config, m.Formulas, m.Rules
	local out = { arrows = 0, breaks = 0, breakGap = 0, rewards = 0, rewardGap = 0, kills = 0 }
	local start = me.time
	local lastBreak, lastReward = start, start
	local strays, wallAt, wallDown = 0, -math.huge, {}
	while me.time < start + seconds do
		local _, slot = front(me)
		local rate = F.attackSpeed(me.profile.speedLv)
		me.time += 1 / rate
		local now = me.time
		local forks = F.forks(me.profile.equipped, Rules.inStorm(me.session, now), me.profile.rebirths)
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
			if result.flag or result.gold > 0 then
				out.rewards += 1
				out.rewardGap = math.max(out.rewardGap, now - lastReward)
				lastReward = now
			end
			if loot then
				out.kills += 1
				Rules.buyAll(me.profile)
			end
		end
		if me.session.finale then
			local result, loot = Rules.landFinale(me.profile, me.session, me.roll, now)
			if result then
				use(result, loot)
				_, slot = front(me)
			end
		end
		if hit then
			use(Rules.resolveShot(me.profile, me.session, slot, me.roll, now))
		end
		if broke then
			out.breaks += 1
			out.breakGap = math.max(out.breakGap, now - lastBreak)
			lastBreak = now
		end
	end
	return {
		arrows = out.arrows / seconds,
		breaks = out.breaks / seconds * 60,
		breakGap = math.max(out.breakGap, me.time - lastBreak),
		rewardEvery = seconds / math.max(1, out.rewards),
		rewardGap = math.max(out.rewardGap, me.time - lastReward),
		kills = out.kills / seconds * 60,
	}
end

return Journey
