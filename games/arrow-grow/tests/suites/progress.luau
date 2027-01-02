-- 3판의 진행: 환생과 끝없는 성을 실제 Rules 로 빠르게 돌려, 통과 기준(docs/v3/numbers.md 8절의 3-1 몫)을 지키는지 본다.
-- 수치(Config.luau)를 바꿔서 실패하면 tools/journey.sh 로 표를 보고, 기준이 지금도 맞는지 먼저 생각한다.

local Balance = require("../harness/Balance")
local Check = require("../harness/Check")
local Journey = require("../harness/Journey")
local test = Check.test

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

-- 사람 count 명을 하루 minutes 분씩 days 일 놀게 한다.
local function crowd(m, count, minutes, days, options)
	local list = {}
	for seed = 1, count do
		local me = Journey.new(m, seed, options)
		me.out = Journey.days(me, minutes, days)
		list[seed] = me
	end
	return list
end

local function pick(list, read)
	local out = {}
	for _, me in list do
		local value = read(me)
		if value then
			table.insert(out, value)
		end
	end
	return out
end

local function median(list)
	return Journey.percentile(list, 0.5)
end

local function average(list)
	local total = 0
	for _, value in list do
		total += value
	end
	return total / #list
end

Check.group("3판: 진행")

test("첫 환생 12~18분, 한 판 8~25분, 환생 뒤 3분에 화살이 쏟아진다", function(t)
	local m = modules(t)
	local list = crowd(m, 9, 120, 20)
	t.between(
		median(pick(list, function(me)
			return me.runs[1].time / 60
		end)),
		12,
		18,
		"첫 환생(분)"
	)
	for index = 1, 100 do
		local found = pick(list, function(me)
			return me.runs[index] and me.runs[index].seconds / 60
		end)
		if t.ok(#found >= 7, "환생 " .. index .. "번까지 간다") then
			t.between(median(found), 8, 25, "한 판의 길이(분) " .. index)
		end
		local burst = pick(list, function(me)
			return Journey.burst(me, index, 180)
		end)
		t.ok(median(burst) >= (if index >= 5 then 6 else 3), string.format("환생 %d번 뒤 3분의 화살(%d)", index, median(burst)))
	end
	t.ok(median(pick(list, function(me)
		return me.runs[1].stars
	end)) >= 16, "첫 환생의 별은 16개부터(기차 6 + 새 기록 10)")
	-- 빛의 단계는 차례대로 오르고, 첫날 안에 넷을 본다
	for _, me in list do
		for level = 2, #me.lights do
			t.ok(me.lights[level] >= me.lights[level - 1], "빛의 단계는 차례대로")
		end
		t.ok(#me.lights >= 4 and me.lights[4] < 3600, "한 시간 안에 빛 4단계")
	end
end, 30)

test("하루 30분인 사람도 30일째까지 기록을 세우고, 새 일이 오래 비지 않는다", function(t)
	local m = modules(t)
	local list = crowd(m, 12, 30, 30)
	local fresh = median(pick(list, function(me)
		return me.out[30].best - me.out[20].best
	end))
	t.ok(fresh >= 5, string.format("마지막 열흘의 새 기록 %d개", fresh))
	local first, later = {}, {}
	for _, me in list do
		for _, gap in Journey.gaps(me.big, 0, 1800) do
			table.insert(first, gap)
		end
		for _, gap in Journey.gaps(me.big, 1800, 30 * 1800) do
			table.insert(later, gap)
		end
	end
	t.ok(Journey.percentile(first, 1) <= 600, string.format("첫날 빈틈 10분 안(%.0f초)", first[#first]))
	t.ok(Journey.percentile(later, 0.99) <= 900, string.format("그 뒤 99%%가 15분 안(%.0f초)", Journey.percentile(later, 0.99)))
end, 12)

test("하루 120분인 사람도 7일 뒤 빈틈 99%가 12분, 가장 긴 것이 20분 안이고, 첫날은 10분 안", function(t)
	local list = crowd(modules(t), 12, 120, 30)
	local first, later = {}, {}
	for _, me in list do
		for _, gap in Journey.gaps(me.big, 0, 7200) do
			table.insert(first, gap / 60)
		end
		for _, gap in Journey.gaps(me.big, 7 * 7200, 30 * 7200) do
			table.insert(later, gap / 60)
		end
	end
	local p = Journey.percentile
	print(
		string.format(
			"        첫날 가장 긴 것 %.1f분 · 7일 뒤 99%% %.1f분, 가장 긴 것 %.1f분",
			p(first, 1),
			p(later, 0.99),
			p(later, 1)
		)
	)
	t.ok(p(first, 1) <= 10, string.format("첫날 %.1f분", p(first, 1)))
	t.ok(p(later, 0.99) <= 12, string.format("99%% %.1f분", p(later, 0.99)))
	t.ok(p(later, 1) <= 20, string.format("가장 긴 것 %.1f분", p(later, 1)))
end, 60)

test("깊은 번호에서 9분을 쏘았으면 다음 보스가 꼭 주고, 그 시각은 저장된다", function(t)
	local m = modules(t)
	local Rules, Profile, patience = m.Rules, m.Profile, m.Config.Deep.patience
	local function never()
		return 0.9999
	end
	local function at(seconds)
		local p = Profile.new()
		for i = 1, 10 do
			p.owned[i] = true
		end
		p.tier, p.equipped, p.best, p.tierAt = 20, 20, 20, 100
		p.paceNow[#p.paceNow] = 100 + seconds
		return p
	end
	t.eq(Rules.rollLoot(at(patience - 1), 20, never).arrow, 0, "아직")
	local p = at(patience)
	local loot = Rules.rollLoot(p, 20, never)
	t.eq({ loot.arrow, loot.guaranteed }, { 21, true }, "꼭 준다")
	t.eq(p.tierAt, 100 + patience, "새 번호부터 다시 센다")
	t.eq(Rules.rollLoot(p, 21, never).arrow, 0, "바로 또 주지는 않는다")
	t.eq(Rules.rollLoot(at(patience), 19, never).arrow, 0, "지나온 번호에서는 아니다")
	t.eq(Profile.sanitize(Profile.pack(p)).tierAt, 100 + patience, "저장된다")
	local old = Profile.pack(at(300))
	old.tierAt = nil
	t.eq(Profile.sanitize(old).tierAt, 400, "옛 저장은 지금부터 센다")
	for _, bad in { -5, 1e9, "x", 0 / 0 } do
		old.tierAt = bad
		local read = Profile.sanitize(old).tierAt
		t.ok(read >= 0 and read <= 400, "이상한 값: " .. tostring(bad))
	end
	p.wear, p.best = 1e6, 40
	t.eq((Rules.rebirth(p, Rules.newSession(p), 1)), true, "환생")
	t.eq(p.tierAt, 0, "새 판은 0부터")
end)

test("환생한 뒤 첫 성문은 10초면 부서지고, 골드는 그대로다. 그다음 문은 보통 문이다", function(t)
	local m = modules(t)
	local Rules, F = m.Rules, m.Formulas
	-- 30일째의 사람처럼: 최고 62번, 시작 화살 47번, 골드 0
	local function fresh()
		local p = m.Profile.new()
		for i = 1, 10 do
			p.owned[i] = true
		end
		p.rebirths, p.best, p.tier, p.equipped, p.starLv.power = 160, 62, 47, 47, 40
		p.speedLv = 24
		return p
	end
	local p = fresh()
	local s = Rules.newSession(p)
	s.charge, s.greeted = -1e9, 1e9
	local plain = F.stageDef(47).gateHp / F.dps(p)
	t.ok(plain > 600, string.format("보통 문이면 %.0f초 걸린다", plain))
	local now, shots, gold = 1e9, 0, 0
	local result
	repeat
		now += 1 / F.attackSpeed(p.speedLv)
		result = Rules.resolveShot(p, s, 10, function()
			return 0.9999
		end, now)
		s.charge = -1e9
		shots += 1
		gold += result.gold
		t.ok(result.damage <= F.shotDamage(p) * F.forks(47, false, 160) + 1, "피해 숫자는 부풀리지 않는다")
	until result.flag or shots > 2000
	t.between(shots / F.attackSpeed(p.speedLv), 3, 11, "부수는 데 든 초")
	t.ok(gold >= F.gateGold(47, F.goldScale(p)), "문의 골드를 다 받았다")
	t.eq(Rules.gateCrack(p, 47), 1, "한 번뿐이다")
	local first = fresh()
	first.rebirths = 0
	t.eq(Rules.gateCrack(first, 47), 1, "첫 판에는 없다")
	t.eq(Rules.gateCrack(fresh(), 46), 1, "가장 높은 성에서만")
	local early = m.Profile.new()
	early.rebirths, early.starLv.power = 3, 20
	t.eq(Rules.gateCrack(early, 1), 1, "이미 쉬운 문은 그대로다")
end)

test("환생을 일찍 하든 늦게 하든, 서툴든 잘하든 30일 결과가 비슷하다", function(t)
	local m = modules(t)
	local function best(options)
		return average(pick(crowd(m, 8, 60, 30, options), function(me)
			return me.out[30].best
		end))
	end
	local rate = best({})
	t.near(best({ rebirth = "early" }) / rate, 1, 0.1, "일찍 환생하는 사람")
	t.near(best({ rebirth = "late" }) / rate, 1, 0.1, "늦게 환생하는 사람")
	local clumsy = best({ efficiency = 0.6 })
	t.ok(clumsy >= rate * 0.9, string.format("서툰 사람(60%%) %.1f, 보통 %.1f", clumsy, rate))
end, 25)

test("빠른 모의와 한 발씩 쏜 결과가 맞고, 환생하지 않아도 끝이 막히지 않는다", function(t)
	local m = modules(t)
	local function first(exact)
		return median(pick(crowd(m, 60, 30, 1, { exact = exact }), function(me)
			return me.runs[1].time
		end))
	end
	local fast, slow = first(false), first(true)
	t.near(fast / slow, 1, 0.15, string.format("첫 환생 %.0f초 대 %.0f초", fast, slow))
	local never = crowd(m, 4, 60, 2, { rebirth = "never" })
	t.ok(median(pick(never, function(me)
		return me.out[2].best
	end)) >= 11, "환생 없이도 두 시간이면 달을 넘는다")
end, 12)

-- 1판에서 잰 초당 화살(docs/v2/metrics.md). 첫 판의 성마다 이보다 적으면 안 된다.
local V1_ARROWS = { 2.0, 2.5, 3.3, 4.3, 5.2 }

test("쏟아지고 부서지는 맛: 첫 판의 1~6번 성", function(t)
	local s = Balance.summary(modules(t), 150, { efficiency = 0.85, last = 6 })
	t.between(s.stages[1].time.p50 / 60, 0.1, 0.5, "첫 화살(강철)은 금방 나온다(분)") -- 첫 보스가 꼭 준다. 그 전에는 0.5~2.5
	t.ok(s.stages[5].arrows.p50 >= 15, "5번 성에서 초당 15발 이상")
	for i, stage in s.stages do
		t.between(stage.time.p50 / math.max(stage.kills.p50, 1), 8, 45, "보스 한 마리쯤에 드는 시간(초) " .. i)
		t.ok(stage.arrows.p50 >= (V1_ARROWS[i] or 0), "초당 화살이 1판의 같은 성 이상 " .. i)
		t.ok(stage.breaks.p50 >= 50, string.format("분당 부서짐 50 이상 %d번 성(%.1f)", i, stage.breaks.p50))
		t.ok(stage.breakGap.p50 <= 4, string.format("부서짐 사이 빈틈 4초 안 %d번 성(%.1f)", i, stage.breakGap.p50))
		t.ok(stage.rewardEvery.p50 <= 2, string.format("보상 간격 2초 안 %d번 성(%.2f)", i, stage.rewardEvery.p50))
		t.ok(stage.rewardGap.p50 <= 6, string.format("보상 빈틈 6초 안 %d번 성(%.1f)", i, stage.rewardGap.p50))
	end
	t.ok(s.fledShare <= 0.1, string.format("황금 보스를 놓치는 비율 10%% 안(%.1f%%)", s.fledShare * 100))
end, 12)

test("쏟아지고 부서지는 맛: 환생 0, 5, 20, 60번의 힘에서", function(t)
	local m = modules(t)
	for _, rebirths in { 0, 5, 20, 60 } do
		local rows = {}
		for seed = 1, 4 do
			local me = Journey.new(m, seed, {})
			while me.profile.rebirths < rebirths do
				Journey.play(me, me.time + 1)
			end
			local from = me.time
			while me.time < from + 900 do
				Journey.play(me, me.time + 120)
				table.insert(rows, Journey.sample(me, 90))
			end
		end
		local function at(key)
			return median(pick(rows, function(row)
				return row[key]
			end))
		end
		t.ok(at("arrows") >= 15, string.format("초당 화살 15 이상(환생 %d번, %.1f)", rebirths, at("arrows")))
		t.ok(at("breaks") >= 50, string.format("분당 부서짐 50 이상(환생 %d번, %.0f)", rebirths, at("breaks")))
		t.ok(at("breakGap") <= 4, string.format("부서짐 빈틈 4초 안(환생 %d번, %.1f)", rebirths, at("breakGap")))
		t.ok(at("rewardEvery") <= 2, string.format("보상 간격 2초 안(환생 %d번, %.2f)", rebirths, at("rewardEvery")))
		t.ok(at("rewardGap") <= 6, string.format("보상 빈틈 6초 안(환생 %d번, %.1f)", rebirths, at("rewardGap")))
	end
end, 20)

test("120번 성까지 모든 수가 유한하고, 조각 골드의 합이 보스 골드와 맞는다", function(t)
	local m = modules(t)
	local F, Config, Rules = m.Formulas, m.Config, m.Rules
	local seed = 7
	local function roll()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local names = {}
	for n = 1, Config.MAX_STAGE do
		local arrow, stage = F.arrowDef(n), F.stageDef(n)
		t.ok(names[arrow.name] == nil, "이름이 겹치지 않는다 " .. arrow.name)
		names[arrow.name] = true
		t.ok(stage.bossHp < 1e150 and stage.gold < 1e100 and arrow.damage < 1e100, "유한하다 " .. n)
		local profile = m.Profile.new()
		if n <= 10 then
			for i = 1, n do
				profile.owned[i] = true
			end
		else
			profile.tier = n
			profile.tierEnh = 7
		end
		profile.equipped, profile.best = n, n
		profile.magnetLv, profile.starLv.gold, profile.starLv.power = 37, 11, 23
		local session = Rules.newSession(profile)
		session.charge, session.goldenStreak = -1e9, -1e9
		local slot = m.Layout.slot(n)
		t.eq(Rules.stageAt(session, slot), n, "그 번호의 성이 서 있다 " .. n)
		-- 몇 번에 나눠 부수든 합이 같다
		local paid, torn = 0, 0 -- 문에 깔린 첫 보스의 갑옷 몫은 성문과 함께 온다
		for _, kind in { "gate", "boss" } do
			local before, cells = profile.gold, 0
			local hp = if kind == "gate" then stage.gateHp else stage.bossHp
			local result
			repeat
				session.finale = { at = 0, slot = slot, damage = hp * (0.02 + 0.2 * roll()), shotId = 0 }
				result = Rules.landFinale(profile, session, function()
					return 0.999
				end, 1)
				cells += result.cells
			until result.flag
			local scale = F.goldScale(profile)
			local want = if kind == "gate" then F.gateGold(n, scale) else F.bossGold(n, false, scale)
			if kind == "gate" then
				torn = result.crushed
				local grains = stage.armorCells * (if n > Config.TIERS then Config.Deep.goldGrains else 1)
				paid = F.goldForCells(
					math.floor(F.bossGold(n, false, scale) / 2),
					grains,
					F.cellsGone(grains, session.bossHp[slot], stage.bossHp)
				)
			else
				cells += torn
			end
			local got = profile.gold - before + (if kind == "gate" then -paid else paid + session.rain.gold)
			t.ok(math.abs(got - want) <= want * 1e-12, string.format("%s %d: 받은 골드 %g, 정한 골드 %g", kind, n, got, want))
			t.eq(cells, if kind == "gate" then stage.gateCells else stage.armorCells, "조각을 모두 떼었다 " .. n)
			assert(want == want and want < math.huge)
		end
		t.ok(#F.formatNumber(stage.bossHp) <= 24 and F.formatNumber(stage.bossHp) ~= "", "읽을 수 있는 글자 " .. n)
	end
	t.eq(F.findArrow(Config.MAX_STAGE + 1), nil, "끝 너머는 없다")
	t.eq(F.arrowDef(11).name, "그랜드 피아노", "11번의 이름")
	t.eq(F.arrowDef(21).name, "얼음 통나무", "21번의 이름")
	t.eq(F.stageDef(21).bossName, "얼음 성의 왕", "21번 보스의 이름")
end, 3)
