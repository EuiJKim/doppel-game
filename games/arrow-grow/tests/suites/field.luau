-- 마차 길과 채석장: 조각마다 나눠 주는 몫의 합, 쌓인 짐과 시각, 밀린 마차, 그곳을 오가는 진행의 기준.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Journey = require("../harness/Journey")
local Sim = Check.Sim
local test = Check.test
local HUD = Bot.HUD
local serverModule, entryOf, start = Bot.serverModule, Bot.entryOf, Bot.start
local Enum, Vector3 = Sim.R.Enum, Sim.R.Vector3

local NOW = 1.8e9 -- 지금쯤의 서버 시각
local HOUR = 3600

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function dice(seed)
	return function()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
end

-- n번 화살까지 가진 사람의 자료.
local function holding(m, n)
	local profile = m.Profile.new()
	for i = 1, math.min(n, 10) do
		profile.owned[i] = true
		profile.gates[i] = i < n
	end
	if n > 10 then
		profile.tier = n
	end
	profile.equipped, profile.best = n, n
	profile.loadAt = NOW
	return profile
end

local function enter(t, m, profile, session, place, now)
	local ok, why = m.Rules.enterPlace(profile, session, place, now)
	t.ok(ok, "들어간다 " .. place .. " " .. why)
end

-- 그곳의 것에 정한 피해를 준다.
local function strike(m, profile, session, place, damage, now)
	session.finale = { at = 0, slot = 0, damage = damage, shotId = 0, place = place }
	return (m.Rules.landFinale(profile, session, dice(1), now))
end

Check.group("3판: 마차 길과 채석장")

test("어떻게 나눠 부수고, 떠났다 돌아와도 받는 합과 줄어드는 짐이 정확하다(120번까지)", function(t)
	local m = modules(t)
	local Rules, F = m.Rules, m.Formulas
	local roll = dice(11)
	for n = 5, 120 do
		local profile = holding(m, n)
		profile.magnetLv, profile.eyeLv, profile.starLv.gold, profile.starLv.crystal = n, n % 9, 7, n % 5
		local session = Rules.newSession(profile)
		for _, place in { "wagon", "rock" } do
			enter(t, m, profile, session, place, NOW)
			for round = 1, if place == "wagon" then 13 else 3 do
				local target = table.clone(session.fields[place])
				t.eq(target.hp, target.maxHp, "새것은 체력이 가득")
				local gold, mats, crystals, frag = profile.gold, F.matsOf(profile, n), profile.crystals, profile.frag
				local load, cells = profile.load[place], 0
				local sum = { gold = 0, mats = 0, crystals = 0, frag = 0 }
				local result
				repeat
					if roll() < 0.1 and target.loaded and session.fields[place].hp < target.maxHp then
						-- 부수다 말고 성에 다녀온다(그사이 짐은 차지 않게 같은 시각)
						enter(t, m, profile, session, "castle", NOW)
						enter(t, m, profile, session, place, NOW)
						assert(session.fields[place].id == target.id, "부수던 것이 그대로 있다")
					end
					result = strike(m, profile, session, place, target.maxHp * 0.3 * roll(), NOW)
					cells += result.cells
					sum.gold += result.gold
					sum.mats += result.field.mats
					sum.crystals += result.field.crystals
					sum.frag += result.field.frag
				until result.flag
				assert(cells == target.cells, "조각을 모두 떼었다")
				assert(math.abs(sum.gold - target.gold) <= target.gold * 1e-12, "골드의 합 " .. n)
				assert(math.abs(profile.gold - gold - target.gold) <= (profile.gold + 1) * 1e-12, "가진 골드 " .. n)
				assert(sum.mats == target.mats and F.matsOf(profile, n) - mats == target.mats, "재료의 합 " .. n)
				assert(sum.crystals == target.crystals and profile.crystals - crystals == target.crystals, "수정의 합 " .. n)
				assert(sum.frag == target.frag and profile.frag - frag == target.frag, "별 조각 " .. n)
				assert(math.abs(load - profile.load[place] - (if target.loaded then 1 else 0)) < 1e-9, "짐은 꼭 하나 준다")
				if place == "wagon" then
					assert(target.train == (round == 12), "열두 번째만 황금 기차 " .. round)
					assert((target.frag > 0) == (target.train and target.loaded), "별 조각은 짐이 찬 기차만")
				else
					assert(target.loaded == (round <= 2), "짐 두 덩어리 뒤에는 잔 수정")
				end
			end
		end
	end
	t.ok(true, "116개 번호")
	-- 빈 것은 15%
	local profile = holding(m, 9)
	local session = Rules.newSession(profile)
	enter(t, m, profile, session, "wagon", NOW)
	local full = session.fields.wagon.gold
	t.eq(full, math.floor(0.84 * 1600000 + 1e-6), "마차의 골드는 보스의 0.84배")
	profile.load.wagon = 0.5
	strike(m, profile, session, "wagon", 1e300, NOW)
	strike(m, profile, session, "wagon", 1e300, NOW)
	t.near(session.fields.wagon.gold / full, 0.15, 0.001, "빈 마차는 15%")
	t.eq(session.fields.wagon.loaded, false, "짐이 하나가 안 되면 빈 것이 온다")
end, 5)

test("짐은 비운 동안만 차고, 시계가 거꾸로 가도 새지 않는다", function(t)
	local m = modules(t)
	local Rules = m.Rules
	local p = holding(m, 8)
	p.load.wagon, p.load.rock = 0, 0
	Rules.fillLoad(p, "castle", NOW + 60)
	t.near(p.load.wagon, 5, 1e-9, "마차 1분에 다섯 대")
	t.near(p.load.rock, 0.28, 1e-9, "수정 3분 반에 하나")
	Rules.fillLoad(p, "wagon", NOW + 120)
	t.near(p.load.wagon, 5, 1e-9, "서 있는 곳은 안 찬다")
	t.near(p.load.rock, 0.56, 1e-9, "다른 곳은 찬다")
	Rules.fillLoad(p, "castle", NOW - 5000)
	t.near(p.load.wagon, 5, 1e-9, "시계가 거꾸로 가면 아무것도 안 준다")
	Rules.fillLoad(p, "castle", NOW - 5000 + 60)
	t.near(p.load.wagon, 10, 1e-9, "거기서부터 다시 센다")
	Rules.fillLoad(p, "castle", NOW + 1e7)
	t.eq({ p.load.wagon, p.load.rock }, { 30, 2 }, "접속해 있는 동안의 한도")

	-- 잘게 나눠 세어도 한 번에 센 것과 같다
	local a, b = holding(m, 8), holding(m, 8)
	a.load.wagon, b.load.wagon = 1, 1
	for i = 1, 300 do
		Rules.fillLoad(a, "castle", NOW + i)
	end
	Rules.fillLoad(b, "castle", NOW + 300)
	t.near(a.load.wagon, b.load.wagon, 1e-6, "잘게 센 것과 같다")

	-- 접속하지 않은 동안
	for _, case in { { 0, 8, 120 }, { 30, 2, 60 }, { 30, 100, 120 }, { 0, 0.05, 15 }, { 120, 5, 120 }, { 100, 0.1, 101.5 } } do
		local q = holding(m, 8)
		q.load.wagon, q.load.rock = case[1], 0
		local session = Rules.newSession(q)
		Rules.arrive(q, session, NOW + case[2] * HOUR)
		t.near(q.load.wagon, case[3], 1e-6, string.format("%d대에서 %.2f시간 비움", case[1], case[2]))
		t.ok(q.load.rock <= 2, "수정은 두 덩어리까지")
		t.eq(session.away > 0, case[2] >= 1, "한 시간부터 밀린 마차")
	end
	local back = holding(m, 8)
	back.load.wagon = 3
	local session = Rules.newSession(back)
	Rules.arrive(back, session, NOW - 9 * HOUR)
	t.eq({ back.load.wagon, session.away }, { 3, 0 }, "저장한 시각이 앞날이어도 주지 않는다")
	local fresh = m.Profile.new()
	session = Rules.newSession(fresh)
	Rules.arrive(fresh, session, NOW)
	t.eq({ fresh.load.wagon, session.away, fresh.loadAt }, { 30, 0, NOW }, "처음 온 사람은 가득 찬 채로 지금부터 센다")
	-- 아직 안 열린 사람에게는 밀린 마차가 없다
	local early = holding(m, 2)
	session = Rules.newSession(early)
	Rules.arrive(early, session, NOW + 20 * HOUR)
	t.eq({ early.load.wagon, session.away }, { 30, 0 }, "안 열린 마차 길")

	-- 망가진 저장
	for _, bad in { 0 / 0, -5, 1e300, "많이", false } do
		local raw = m.Profile.pack(holding(m, 8))
		raw.load = { wagon = bad, rock = bad }
		raw.loadAt = bad
		local q = m.Profile.sanitize(raw)
		t.ok(q.load.wagon >= 0 and q.load.wagon <= 120 and q.load.rock >= 0 and q.load.rock <= 2, "한도 안 " .. tostring(bad))
		Rules.arrive(q, Rules.newSession(q), NOW)
		t.ok(q.load.wagon <= 120 and q.loadAt == NOW, "센 뒤에도 한도 안 " .. tostring(bad))
	end
	-- 소수로 남은 짐도 저장했다 읽어도 같다
	local part = holding(m, 8)
	part.load.wagon, part.load.rock = 7.375, 1.25
	t.eq(m.Profile.sanitize(m.Profile.pack(part)).load, part.load, "조각만큼 줄어든 짐")
end)

test("열리는 때, 환생이 겹칠 때, 남는 것", function(t)
	local m = modules(t)
	local Rules = m.Rules
	local p = holding(m, 3)
	local session = Rules.newSession(p)
	t.eq((Rules.enterPlace(p, session, "wagon", NOW)), false, "3번 성문 전에는 못 간다")
	t.eq(session.place, "castle", "그대로 성")
	p.gates[3] = true
	enter(t, m, p, session, "wagon", NOW)
	t.eq((Rules.enterPlace(p, session, "rock", NOW)), false, "4번 성문 전에는 채석장이 없다")
	for _, bad in { "moon", 3, {} } do
		t.eq((Rules.enterPlace(p, session, bad, NOW)), false, "없는 곳")
	end

	local late = holding(m, 12)
	late.wear = m.Formulas.wearNeed(0)
	late.crystals, late.blastLv, late.eyeLv, late.finaleLv, late.frag = 55, 3, 2, 1, 4
	session = Rules.newSession(late)
	enter(t, m, late, session, "rock", NOW)
	strike(m, late, session, "rock", session.fields.rock.maxHp / 2, NOW)
	enter(t, m, late, session, "wagon", NOW)
	strike(m, late, session, "wagon", session.fields.wagon.maxHp / 2, NOW)
	local crystals = late.crystals
	-- 큰 한 방이 마차에 떨어지는 사이에 환생한다
	session.finale = { at = NOW + 0.7, slot = 0, damage = 1e300, shotId = 9, place = "wagon" }
	local ok, _, stars = Rules.rebirth(late, session, NOW)
	t.eq(ok, true, "환생한다")
	t.eq(stars, 12 + 10 * (12 - 5) + 4, "별 조각이 별이 된다")
	t.eq(late.frag, 0, "별 조각은 비었다")
	t.eq({ late.crystals, late.blastLv, late.eyeLv, late.finaleLv }, { crystals, 3, 2, 1 }, "수정과 수정 강화는 남는다")
	t.near(late.load.wagon, 29.5, 1e-9, "쌓인 짐은 남는다")
	t.near(late.load.rock, 1.5, 1e-9, "남은 수정도")
	t.eq({ session.place, session.fields.wagon, session.fields.rock }, { "castle" }, "지난 판의 마차와 수정은 없다")
	t.eq((Rules.landFinale(late, session, dice(3), NOW + 5)), nil, "떨어지던 것도 사라졌다")
	t.eq({ late.gold, late.frag }, { 0, 0 }, "새 판으로 넘어온 골드가 없다")
	t.ok(Rules.placeOpen(late, "wagon") and Rules.placeOpen(late, "rock"), "한 번 연 곳은 열려 있다")
	enter(t, m, late, session, "rock", NOW + 1)
	t.near(
		session.fields.rock.maxHp,
		3 * 360 * m.Config.Field.rock.firstHp,
		1e-6,
		"새 판의 체력으로, 첫 수정은 금이 간 채 선다"
	)

	-- 떨어지던 큰 한 방의 곳이 비었으면 아무 일도 없다
	local none = Rules.newSession(late)
	none.finale = { at = 0, slot = 1, damage = 1e9, shotId = 0, place = "rock" }
	t.eq((Rules.landFinale(late, none, dice(3), NOW)), nil, "없는 것은 안 맞는다")
	t.eq(none.finale, nil, "그리고 사라진다")

	-- 낮은 화살을 들고 가면 그 화살의 재료가 나온다
	local low = holding(m, 7)
	low.equipped = 4
	session = Rules.newSession(low)
	enter(t, m, low, session, "rock", NOW)
	strike(m, low, session, "rock", 1e300, NOW)
	t.eq({ low.mats[4], low.mats[7], low.crystals }, { 12, 0, 12 }, "든 화살의 재료")
end)

test("수정 강화와 모자란 것 한 줄", function(t)
	local m = modules(t)
	local Rules, F = m.Rules, m.Formulas
	local p = holding(m, 6)
	p.speedLv, p.critLv = 24, 15
	local before = F.shotDamage(p)
	t.eq((Rules.upgradeBlast(p)), false, "수정이 없으면 못 산다")
	p.crystals = 10
	t.eq((Rules.upgradeBlast(p)), true, "열 개로 산다")
	t.eq(p.crystals, 0, "쓴 만큼 준다")
	t.near(F.shotDamage(p) / before, 1.1, 1e-3, "피해 1.1배")
	t.eq({ F.blastCost(1), F.eyeCost(0), F.finaleCost(0), F.finaleCost(20) }, { 13, 15, 15 }, "값")
	p.crystals = 15
	local finale = F.finaleDamage(p)
	t.eq((Rules.upgradeFinale(p)), true, "큰 한 방")
	t.near(F.finaleDamage(p) / finale, 3.5 / 3, 1e-3, "3.5초만큼")
	p.crystals, p.gold = 200, 0
	t.ok(Rules.canBuyAny(p), "수정만 있어도 살 것이 있다")
	t.ok(Rules.buyAll(p) >= 8, "모두 사기가 수정도 쓴다")
	t.ok(p.crystals < 15 and p.blastLv > 1 and p.eyeLv > 0, "골고루 산다")

	local need = Rules.needAt(p, "wagon")
	t.eq({ need.upgrade, need.what, need.short }, { "골드 자석", "골드", 400 }, "마차 길은 골드")
	p.gold = 400
	t.eq(Rules.needAt(p, "wagon"), nil, "살 수 있으면 모자란 것이 없다")
	need = Rules.needAt(p, "rock")
	t.eq({ need.upgrade, need.what, need.short }, { "화살 강화", "쇳조각", 2 }, "채석장은 든 화살의 재료")
	p.enh[6] = 10
	t.eq(Rules.needAt(p, "rock").what, "수정", "다 강화했으면 수정")

	-- 눈썰미와 수정 별은 성의 재료에도 걸린다. 소수는 확률로 준다.
	p.eyeLv, p.starLv.crystal = 5, 2
	local roll, total = dice(5), 0
	for _ = 1, 4000 do
		total += Rules.rollLoot(p, 1, roll, false).mats
	end
	t.near(total / 4000, 2 * 1.5 * 1.5, 0.1, "평균 재료")
end)

test("밤새 밀린 마차: 30초 동안 폭풍이 꺼지지 않고 쉴 새 없이 온다", function(t)
	local m = modules(t)
	local Rules, F, Layout = m.Rules, m.Formulas, m.Layout
	local p = holding(m, 12)
	p.speedLv, p.powerLv = 24, 60
	p.load.wagon = 30
	local session = Rules.newSession(p)
	local now = NOW + 9 * HOUR
	Rules.arrive(p, session, now)
	t.eq(p.load.wagon, 120, "밤새 가득")
	enter(t, m, p, session, "wagon", now)
	t.eq(session.away, 0, "한 번뿐")
	local roll, aim = dice(77), dice(78)
	local broken, trains, lastGold, gap, from = 0, 0, now, 0, now
	while now < from + 30 - 1 / 8 - 1e-6 do
		now += 1 / 8
		t.ok(Rules.inStorm(session, now) or now >= from + 30, "폭풍이 이어진다")
		local target = session.fields.wagon
		if aim() < 0.85 and Layout.fieldUp("wagon", target, now) then
			t.eq(Layout.fieldX("wagon", target, now), Layout.Fields.wagon.x, "가운데 서 있다")
			local result = Rules.resolveShot(p, session, 0, roll, now, "wagon")
			if result.gold > 0 then
				gap = math.max(gap, now - lastGold)
				lastGold = now
			end
			if result.flag then
				broken += 1
				trains += if result.field.train then 1 else 0
			end
		end
	end
	t.between(broken, 40, 90, "30초에 부순 마차")
	t.ok(trains >= 4, string.format("황금 기차 %d대", trains))
	t.ok(gap < 1.5, string.format("골드가 %.1f초 넘게 안 비었다", gap))
	t.near(p.load.wagon, math.max(0, 120 - broken), 1, "부순 만큼 짐이 줄었다")
	local result = Rules.resolveShot(p, session, 0, roll, now + 0.2, "wagon")
	t.eq(result.incoming, true, "끝나면 큰 한 방")
	t.eq(session.fields.wagon.jam or session.fields.wagon.bornAt >= from + 30, true, "그 뒤로는 다시 지나간다")
	strike(m, p, session, "wagon", 1e300, now + 1)
	t.eq(session.fields.wagon.jam, false, "밀린 것이 아니다")
	t.ok(F.stormSeconds(0) == 5, "폭풍 길이는 그대로")
end)

test("움직이는 마차: 늦게 온 화살도 맞고, 다른 곳을 쏘면 안 맞는다", function(t)
	local m = modules(t)
	local Layout = m.Layout
	local p = holding(m, 5)
	local session = m.Rules.newSession(p)
	enter(t, m, p, session, "wagon", NOW)
	local target = session.fields.wagon
	local x, z = Layout.fieldStart("wagon")
	t.eq(Layout.placeOf(x, z), "wagon", "시작 자리는 마차 길")
	t.eq(Layout.placeOf(Layout.fieldStart("rock")), "rock", "채석장")
	for i = 1, 10 do
		t.eq(Layout.placeOf(Layout.startPoint(i)), "castle", "성 앞은 성 " .. i)
	end
	t.eq(Layout.placeOf(Layout.SPAWN_X, Layout.SPAWN_Z), "castle", "시작점")
	local function hits(ax, at)
		return Layout.hitsField(x, 4.5, z, ax, 7, Layout.Fields.wagon.targetZ, "wagon", target, at, m.Config.Combat.range)
	end
	local seen = 0
	for i = 0, 400 do
		local at = NOW + i * 0.1
		local up = Layout.fieldUp("wagon", target, at)
		local center = Layout.fieldX("wagon", target, at)
		t.ok(math.abs(center - x) <= Layout.WAGON_RUN + 1e-9, "길 안에 있다")
		t.eq(hits(center, at), up, "가운데를 쏘면 보일 때만 맞는다")
		if Layout.fieldUp("wagon", target, at + 0.3) and up then
			seen += 1
			t.ok(hits(center, at + 0.3) or Layout.fieldX("wagon", target, at + 0.3) < center, "0.3초 늦게 와도 맞는다")
		end
		t.eq(hits(x + 75, at), false, "먼 옆은 안 맞는다")
	end
	t.ok(seen > 300, "대부분의 때에 보인다")
	t.eq(hits(Layout.fieldX("wagon", target, NOW), NOW - 0.1), false, "나오기 전에는 안 맞는다")
	t.eq(Layout.fieldX("wagon", target, NOW + 12.5), Layout.fieldX("wagon", target, NOW), "지나간 마차는 다시 온다")
	t.eq(hits(0 / 0, NOW + 1), false, "숫자가 아닌 것")
end)

local function crowd(m, count, minutes, days, options)
	local list = {}
	for seed = 1, count do
		local me = Journey.new(m, seed, options)
		me.out = Journey.days(me, minutes, days)
		list[seed] = me
	end
	return list
end

local function median(list, read)
	local out = {}
	for _, item in list do
		table.insert(out, read(item))
	end
	return Journey.percentile(out, 0.5)
end

test("셋을 섞는 것이 가장 좋고, 어느 곳도 시간의 70%를 넘지 않는다", function(t)
	local m = modules(t)
	local best = {}
	for _, mode in { "castle", "wagon", "rock", "all" } do
		local list = crowd(m, 8, 60, 30, { mode = mode })
		best[mode] = median(list, function(me)
			return me.out[30].best
		end)
		if mode == "all" then
			for _, place in { "castle", "wagon", "rock" } do
				local share = median(list, function(me)
					return me.spent[place] / (me.spent.castle + me.spent.wagon + me.spent.rock)
				end)
				t.between(share, 0.05, 0.7, "시간의 몫 " .. place)
			end
		end
	end
	for _, mode in { "castle", "wagon", "rock" } do
		t.ok(best.all > best[mode] + 2, string.format("섞은 30일 %d, %s만 더 간 30일 %d", best.all, mode, best[mode]))
	end
	t.ok(best.wagon > best.castle and best.rock > best.castle, "하나만 더 가도 성만 간 것보다 낫다")
end, 25)

test("마차 길과 채석장도 쏟아지고 부서진다: 환생 0, 5, 20, 60번의 힘에서", function(t)
	local m = modules(t)
	for _, rebirths in { 0, 5, 20, 60 } do
		local rows = { wagon = {}, rock = {} }
		for seed = 1, 4 do
			local me = Journey.new(m, seed, {})
			while me.profile.rebirths < rebirths or not m.Rules.placeOpen(me.profile, "rock") do
				Journey.play(me, me.time + 1)
			end
			local from = me.time
			while me.time < from + 900 do
				Journey.play(me, me.time + 60)
				for place, list in rows do
					if not me.stay then
						table.insert(list, Journey.sample(me, 90, place))
					end
				end
			end
		end
		for place, list in rows do
			t.ok(#list >= 4, string.format("%s를 쟀다(환생 %d번, %d번)", place, rebirths, #list))
			local function check(key, low, high, name)
				t.between(
					median(list, function(row)
						return row[key]
					end),
					low,
					high,
					string.format("%s %s(환생 %d번)", place, name, rebirths)
				)
			end
			check("arrows", 15, 60, "초당 화살")
			check("breaks", 50, 1e9, "분당 부서짐")
			check("breakGap", 0, 4, "옮기는 3초를 넣은 부서짐 빈틈")
			check("rewardEvery", 0, 2, "보상 간격")
			check("rewardGap", 0, 6, "보상 빈틈")
		end
	end
end, 25)

test("보통 사람의 아침: 밀린 마차가 30초 안에 줄줄이 부서지고 강화가 여럿 오른다", function(t)
	local m = modules(t)
	for _, day in { 1, 7, 30, 60 } do
		local rows = {}
		for seed = 1, 8 do
			local me = Journey.new(m, seed, {})
			Journey.days(me, 60, day)
			table.insert(rows, Journey.morning(me, 23))
		end
		t.eq(#rows, 8, "누구에게나 밀린 마차가 있다")
		local function of(key)
			return median(rows, function(row)
				return row[key]
			end)
		end
		for _, row in rows do
			-- 120대가 밀려 있다. 30초 안에 동나지 않아야 하므로 110까지다.
			t.between(row.broken, 40, 110, string.format("%d일째: 누구나 마흔 대 넘게, 동나지 않게", day))
		end
		t.ok(of("trains") >= 4, string.format("%d일째: 기차 %d대", day, of("trains")))
		t.ok(of("gap") <= 2, string.format("%d일째: 골드 빈틈 %.1f초", day, of("gap")))
		t.ok(of("bought") >= 2, string.format("%d일째: 강화 %d번", day, of("bought")))
	end
end, 15)

test("밀린 마차는 빨리 터질 뿐, 짐 하나가 주는 것은 보통 마차와 같다", function(t)
	local m = modules(t)
	for _, n in { 5, 12, 40, 110 } do
		for _, power in { 0, 30, 200 } do
			-- 같은 짐 120대를 한 사람은 밀린 30초로 시작하고, 한 사람은 보통으로 부순다
			local sums = {}
			for _, rush in { true, false } do
				local p = holding(m, n)
				p.powerLv, p.load.wagon = power, 120
				local session = m.Rules.newSession(p)
				session.away = if rush then 9 * HOUR else 0
				enter(t, m, p, session, "wagon", NOW)
				session.wagons = 7 -- 기차의 차례를 맞춘다
				local broken = 0
				while p.load.wagon >= 1 - 1e-6 do
					broken += if strike(m, p, session, "wagon", 1e300, NOW + broken * 0.3).flag then 1 else 0
				end
				t.eq(broken, 120, "짐의 수만큼")
				table.insert(sums, { p.gold, p.frag })
			end
			t.eq(sums[1], sums[2], string.format("%d번 화살, 화살 힘 %d", n, power))
		end
	end
	-- 짐이 적으면 그 짐이 30초를 채우고, 약한 화살을 들고 들어가도 체력은 가장 좋은 화살로 정한다
	local p = holding(m, 12)
	p.speedLv = 24
	t.ok(m.Formulas.rushHp(p, 12, 15) > m.Formulas.rushHp(p, 12, 120) * 2, "적을수록 단단하다")
	local strong = m.Formulas.rushHp(p, 12, 120)
	p.equipped = 1
	t.eq(m.Formulas.rushHp(p, 12, 120), strong, "든 화살과 상관없다")
end)

test("깊은 성의 골드는 조각보다 잘게 나뉘어도 합이 꼭 맞고, 갑자기 비지 않는다", function(t)
	local m = modules(t)
	local F = m.Formulas
	local roll = dice(9)
	for _, n in { 11, 12, 37, 80, 120 } do
		local p = holding(m, n)
		p.tierGate, p.magnetLv = 0, 3
		p.gates[10] = false
		local session = m.Rules.newSession(p)
		local want = F.gateGold(n, F.goldScale(p))
		local hp, sum, quiet, count = F.stageDef(n).gateHp, 0, 0, 0
		local result
		repeat
			session.finale = { at = 0, slot = 10, damage = hp / 300 * (0.5 + roll()), shotId = 0 }
			result = m.Rules.landFinale(p, session, roll, NOW)
			sum += result.gold
			count += 1
			quiet += if result.gold > 0 and result.cells == 0 then 1 else 0
		until result.flag
		-- 무너진 문에 깔린 첫 보스의 갑옷 몫도 함께 왔다
		local grains = F.stageDef(n).armorCells * m.Config.Deep.goldGrains
		local armor = math.floor(F.bossGold(n, false, F.goldScale(p)) / 2)
		want += F.goldForCells(armor, grains, F.cellsGone(grains, session.bossHp[10], F.stageDef(n).bossHp))
		t.near(sum, want, want * 1e-12, "성문 골드의 합 " .. n)
		t.ok(quiet >= 40, string.format("조각 사이에도 금화가 튄다: %d번", quiet))
	end
	local gaps = {}
	for seed = 1, 12 do -- 몇 명만 재면 우연에 흔들린다
		local me = Journey.new(m, seed, {})
		while me.profile.rebirths < 60 do
			Journey.play(me, me.time + 1)
		end
		local from = me.time
		while me.time < from + 900 do
			Journey.play(me, me.time + 60)
			if not me.stay then
				table.insert(gaps, Journey.sample(me, 90).rewardGap)
			end
		end
	end
	t.ok(
		Journey.percentile(gaps, 0.9) < 5,
		string.format("환생 60번의 보상 빈틈, 열에 아홉: %.1f초", Journey.percentile(gaps, 0.9))
	)
end, 10)

-- 아래는 진짜 서버와 화면을 함께 돌린다.

local function resync(sim, entry)
	sim.sched:spawn(function()
		serverModule(sim, "PlayerService").changed(entry)
	end)
	sim:run(0.5)
end

local function shared(sim, name)
	return sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
end

-- 서버 자료를 n번까지 가진 센 사람으로 바꾼다.
local function give(sim, client, n)
	local entry = entryOf(sim, client)
	local m = { Profile = shared(sim, "Profile"), Rules = shared(sim, "Rules"), Layout = shared(sim, "Layout") }
	local loadAt = entry.profile.loadAt
	for key, value in holding(m, n) do
		entry.profile[key] = value
	end
	entry.profile.loadAt = loadAt
	entry.profile.speedLv, entry.profile.powerLv = 24, 30
	for key, value in m.Rules.newSession(entry.profile) do
		entry.session[key] = value
	end
	resync(sim, entry)
	return entry, m
end

-- 그곳의 것을 겨눈다.
local function aimField(client, m, place)
	local x, y, z = m.Layout.fieldStart(place)
	local spot = m.Layout.Fields[place]
	client:aimAt(Vector3.new(x, 7, spot.targetZ))
	return x, y, z
end

test("단추 한 번에 마차 길로 가서 부수고, 채석장을 거쳐 성으로 돌아온다", function(t)
	local sim, client = start(t, { studio = false })
	sim:run(1)
	t.eq(client:find(HUD .. "WagonButton").Visible, false, "처음에는 마차 길이 없다")
	t.eq(client:find(HUD .. "RockButton").Visible, false, "채석장도")
	local entry, m = give(sim, client, 8)
	sim:run(1)
	t.eq(client:text(HUD .. "WagonButton.Title"), "마차 길 · 짐 30대 (Z)", "찬 것을 숫자로")
	t.eq(client:text(HUD .. "RockButton.Title"), "채석장 · 수정 2개 (C)", "수정도")
	t.ok(client:sees("까지 골드 "), "다음 강화에 모자란 것")
	t.eq(client:click(HUD .. "WagonButton"), true, "누른다")
	sim:run(1.2)
	t.eq(m.Layout.placeOf(client:position().X, client:position().Z), "wagon", "몸이 옮겨졌다")
	t.eq(entry.session.place, "wagon", "서버도 안다")
	t.eq(client:find(HUD .. "WagonButton").Visible, false, "서 있는 곳의 단추는 없다")
	t.ok(string.find(client:text(HUD .. "Target.Title"), "마차"), "목표 막대가 마차")
	aimField(client, m, "wagon")
	local load = entry.profile.load.wagon
	client:mouseDown()
	sim:run(12)
	client:mouseUp()
	sim:run(2)
	t.ok(entry.profile.gold > 0, "골드를 얻었다")
	t.ok(entry.profile.load.wagon < load - 2, "짐이 줄었다")
	Bot.sameProfile(t, client, entry, "마차 길을 다녀온 자료")

	client:keyPress(Enum.KeyCode.C)
	sim:run(1.2)
	t.eq(entry.session.place, "rock", "C 로 채석장")
	aimField(client, m, "rock")
	client:mouseDown()
	sim:run(12)
	client:mouseUp()
	sim:run(2)
	t.ok(entry.profile.crystals > 0, "수정을 얻었다")
	t.eq(client:text(HUD .. "Resources.Crystals.Count"), tostring(entry.profile.crystals), "수정 칸")
	Bot.sameProfile(t, client, entry, "채석장을 다녀온 자료")

	t.eq(client:find(HUD .. "NextButton").Visible, true, "돌아가는 단추")
	t.eq(client:click(HUD .. "NextButton"), true, "성으로")
	sim:run(1.2)
	t.eq(entry.session.place, "castle", "성")
	t.eq(m.Layout.placeOf(client:position().X, client:position().Z), "castle", "몸도 성")
	t.eq(sim:errors(), {}, "오류가 없다")
end)

test("밤새 밀린 마차: 접속하면 카드가 뜨고, 30초 뒤 결과와 저장이 맞는다", function(t)
	local sim, client, store = start(t, { studio = false })
	local entry = give(sim, client, 9)
	entry.profile.load.wagon = 2
	sim:removeClient(client)
	sim:run(8)
	t.ok(store.data["u_" .. client.userId] ~= nil, "나갈 때 저장됐다")

	-- 아홉 시간 뒤의 새 서버
	local serde = require("@lune/serde")
	local raw = serde.decode("json", store.data["u_" .. client.userId])
	t.near(raw.load.wagon, 2, 0.2, "남은 짐")
	raw.loadAt -= 9 * HOUR
	raw.plantDay = 1e6 -- 꽂아 둔 화살은 오늘 이미 받았다. 있으면 카드는 그 뒤에 뜬다(v6_return)
	store.data["u_" .. client.userId] = serde.encode("json", raw)
	local sim2, again = start(t, { studio = false, store = store })
	sim2:run(1)
	local card = again:find(HUD .. "AwayCard")
	t.eq(card.Visible, true, "카드가 뜬다")
	t.eq(again:text(HUD .. "AwayCard.Title"), "밤새 마차 120대가 밀렸습니다!", "몇 대인지")
	local later, m = entryOf(sim2, again), { Layout = shared(sim2, "Layout") }
	t.eq(again:click(HUD .. "AwayCard.Go"), true, "부수러 가기")
	sim2:run(1.2)
	t.eq(card.Visible, false, "카드는 사라진다")
	t.ok(later.session.rushEnd > 0, "30초가 시작됐다")
	aimField(again, m, "wagon")
	again:mouseDown()
	local peak, seen = 0, {}
	for _ = 1, 36 do
		sim2:run(1)
		peak = math.max(peak, later.profile.gold)
		for _, text in again:visibleTexts() do
			if string.find(text, "격파!") then
				seen[text] = true
			end
		end
	end
	again:mouseUp()
	t.ok(next(seen) ~= nil, "몇 대를 부쉈는지 보인다")
	t.ok(peak > 0, "골드가 쌓였다")
	t.ok(later.profile.load.wagon < 120, "짐이 줄었다")
	sim2:removeClient(again)
	sim2:run(8)
	-- 바로 다시 들어오면 카드가 또 뜨지 않는다
	local sim3, third = start(t, { studio = false, store = store })
	sim3:run(1)
	t.eq(third:find(HUD .. "AwayCard").Visible, false, "한 번뿐이다")
	t.eq(sim2:errors(), {}, "오류가 없다")
end, 20)

test("옮기는 중에 날아온 발사, 다시 태어남, 나감이 겹쳐도 짐과 골드가 새지 않는다", function(t)
	local sim, client, store = start(t, { studio = false })
	local entry, m = give(sim, client, 8)
	aimField(client, m, "wagon")
	client:mouseDown()
	sim:run(0.5)
	client:keyPress(Enum.KeyCode.Z)
	sim:run(2)
	t.eq(entry.session.place, "wagon", "쏘면서 옮겨도 마차 길에 있다")
	client:mouseUp()
	sim:run(1.5)
	-- 못 연 곳, 없는 곳을 달라고 해도 아무 일이 없다
	local Net = client:require("ReplicatedStorage.Shared.Net")
	for _, bad in { "moon", 7, true } do
		Net.Action:FireServer("Place", bad)
		sim:run(0.3)
	end
	t.eq(entry.session.place, "wagon", "그대로")
	local load = entry.profile.load.wagon
	client:spawnCharacter()
	sim:run(1)
	t.eq(entry.session.place, "castle", "다시 태어나면 성")
	t.ok(math.abs(entry.profile.load.wagon - load) < 0.5, "짐은 그대로")
	client:click(HUD .. "WagonButton")
	sim:run(1.2)
	aimField(client, m, "wagon")
	client:mouseDown()
	sim:run(3)
	sim:removeClient(client)
	sim:run(8)
	local serde = require("@lune/serde")
	local raw = serde.decode("json", store.data["u_" .. client.userId])
	t.near(tonumber(raw.gold), entry.profile.gold, entry.profile.gold * 1e-9 + 1, "나가는 순간까지의 골드")
	t.near(raw.load.wagon, entry.profile.load.wagon, 1e-6, "나가는 순간까지의 짐")
	t.eq(sim:errors(), {}, "오류가 없다")
end)
