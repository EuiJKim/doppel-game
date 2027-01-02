-- 도감, 별난 화살, 오늘의 일: 확률과 꼭 주는 때, 겹치지 않음, 저장, 날짜, 30일 모의, 화면.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Journey = require("../harness/Journey")
local Sim = Check.Sim
local test = Check.test
local HUD = Bot.HUD
local entryOf, start, serverModule = Bot.entryOf, Bot.start, Bot.serverModule
local Enum, Vector3 = Sim.R.Enum, Sim.R.Vector3

local DAY = 86400
local NOON = 20800 * DAY + 3 * 3600 -- 한국 시각 낮 열두 시

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Codex", "Daily", "Giant", "Skills" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function dice(seed)
	return function()
		seed = (seed * 1664525 + 1013904223) % 4294967296
		return seed / 4294967296
	end
end

local function never()
	return 0.999999
end

local function bits(mask)
	local count = 0
	while mask > 0 do
		count += mask % 2
		mask //= 2
	end
	return count
end

-- n번 화살까지 가진 사람.
local function holding(m, n)
	local profile = m.Profile.new()
	for i = 1, math.min(n, 10) do
		profile.owned[i], profile.gates[i] = true, true
	end
	if n > 10 then
		profile.tier, profile.tierGate = n, n
	end
	profile.equipped, profile.best = n, n
	profile.rebirths = 1 -- 오늘의 일은 첫 환생 뒤에 있다
	return profile
end

Check.group("3판: 도감과 오늘의 일")

test("별난 화살: 적어 둔 확률과 꼭 주는 때가 그대로다", function(t)
	local m = modules(t)
	local Codex = m.Codex
	for kind, def in Codex.Rare do
		local profile = holding(m, 10)
		local roll = dice(40 + kind)
		-- 다른 종류는 다 모은 것으로 두고 이 종류만 센다
		for other = 1, 3 do
			profile.codex.rare[other] = if other == kind then 0 else 1023
		end
		local gaps, gap, longest = 0, 0, 0
		local goal = if kind == 3 then 400 else 2500
		local got = 0
		while got < goal do
			gap += 1
			local what, body = Codex.kill(profile, 10, false, true, roll)
			if what > 0 then
				assert(what == kind and body >= 1 and body <= 10)
				got += 1
				gaps += gap
				longest = math.max(longest, gap)
				gap = 0
				if profile.codex.rare[kind] == 1023 then
					profile.codex.rare[kind] = 0
				end
			end
		end
		local p, most = def.chance, def.most
		local mean = (1 - (1 - p) ^ most) / p
		t.near(gaps / got, mean, mean * (if kind == 3 then 0.12 else 0.06), def.name .. ": 평균 몇 마리에 하나인가")
		t.ok(longest <= most, def.name .. ": 많아야 " .. most .. "마리 (가장 길 때 " .. longest .. ")")
		-- 운이 아주 나쁘면 정확히 그 마리째에 나온다
		local poor = holding(m, 10)
		for other = 1, 3 do
			poor.codex.rare[other] = if other == kind then 0 else 1023
		end
		for index = 1, most do
			local left = poor.codex.left[kind]
			t.ok(left == most - index + 1, "적힌 남은 수")
			local what = Codex.kill(poor, 3, false, true, never)
			assert((what > 0) == (index == most), def.name .. " " .. index .. "번째")
		end
	end
end, 8)

test(
	"별난 화살: 겹치지 않고, 한 마리가 둘을 주지 않고, 다 모으면 그친다. 낮은 성에서는 안 나온다",
	function(t)
		local m = modules(t)
		local Codex = m.Codex
		local profile = holding(m, 10)
		local count, kills = 0, 0
		while count < 30 do
			kills += 1
			local before = table.clone(profile.codex.rare)
			local kind, body = Codex.kill(profile, kills % 6 + 5, false, true, never)
			if kind > 0 then
				count += 1
				t.eq(bit32.btest(before[kind], 2 ^ (body - 1)), false, "없던 몸통에 붙는다")
				t.eq(profile.codex.rare[kind], before[kind] + 2 ^ (body - 1), "그 칸 하나만 찬다")
			end
			for other = 1, 3 do
				assert(other == kind or profile.codex.rare[other] == before[other], "나머지는 그대로")
				assert(profile.codex.left[other] >= 1, "남은 수는 1 아래로 내려가지 않는다")
			end
		end
		t.ok(kills <= 12000 * 10 + 3, "가장 운이 나빠도 " .. kills .. "마리면 서른 칸")
		t.eq(
			Codex.kill(profile, 10, false, true, function()
				return 0
			end),
			0,
			"다 모은 뒤에는 나오지 않는다"
		)
		-- 맨 앞 보스의 몸통이 비어 있으면 그것부터: 들고 있는 화살에 바로 빛이 붙는다
		local fresh = holding(m, 16)
		local kind, body = Codex.kill(fresh, 10, true, true, function()
			return 0
		end)
		t.eq({ kind, body }, { 3, 10 }, "은하 달")
		t.eq(Codex.glowOf(fresh, 10), 3, "들고 있는 달에 은하의 빛")
		t.eq(Codex.glowOf(fresh, 9), 0, "없는 몸통에는 없다")

		-- 실제 규칙으로: 9번 화살을 가지고 1번 성을 잡으면 안 나온다
		local Rules = m.Rules
		local low = holding(m, 9)
		local session = Rules.newSession(low)
		for _ = 1, 400 do
			local _, loot = Rules.resolveShot(low, session, 1, never, NOON)
			assert(loot and loot.rare == 0)
		end
		t.eq(low.codex.left, { 300, 2000, 12000 }, "낮은 성에서는 남은 수도 줄지 않는다")
		t.eq(low.codex.rare, { 0, 0, 0 }, "낮은 성에서는 안 나온다")
		t.eq(Codex.bossKills(low, 1), 400, "잡은 수는 센다")
	end,
	3
)

test("도감: 102칸 열다섯 줄, 이미 한 것은 바로 차고, 다 모아도 힘과 골드가 1.5배를 넘지 않는다", function(t)
	local m = modules(t)
	local Codex, F = m.Codex, m.Formulas
	local none = m.Profile.new()
	local have, all = Codex.count(Codex.lines(none))
	t.eq(all, 102, "모든 칸")
	t.eq(have, 1, "처음에는 빛 하나")
	t.eq(Codex.full(none), 0, "찬 줄 없음")
	t.eq(Codex.scale(none), 1, "힘 그대로")

	local old =
		m.Profile.sanitize({ v = 3, best = 23, kills = { 3, 9, 60, 70, 80, 90, 100, 110, 120, 130 }, deepKills = 120, peak = "1e12" })
	t.eq(old.codex.deep, { 0, 0, 0, 0, 20, 20, 20, 20, 20, 20 }, "깊은 성에서 잡은 것은 고루 나눈다")
	local lines = Codex.lines(old)
	t.eq({ lines[1].have, lines[2].have, lines[3].have }, { 6, 6, 1 }, "23번이면 앞의 두 줄은 다 찼다")
	t.eq({ lines[10].have, lines[11].have }, { 10, 8 }, "보스 판")
	t.eq({ lines[12].have, lines[13].have, lines[14].have }, { 4, 2, 0 }, "빛 판")
	t.eq(Codex.full(old), 4, "찬 줄 넷")
	for _, line in lines do
		t.eq(line.have == #line.cells, Codex.full(old) > 0 and table.find({ 1, 2, 10, 12 }, line.id) ~= nil, "줄 " .. line.title)
	end
	local sorted = Codex.order(lines)
	t.eq(sorted[1].id, 11, "거의 찬 줄이 맨 위")
	t.eq(sorted[15].have, #sorted[15].cells, "다 찬 줄은 맨 아래")
	local power, gold = F.powerScale(old), F.goldScale(old)
	old.codex.rare[1] = 1023
	t.near(F.powerScale(old) / power, 1.15 / 1.12, 1e-9, "한 줄에 힘 3%")
	t.near(F.goldScale(old) / gold, 1.15 / 1.12, 1e-9, "한 줄에 골드 3%")

	local full = holding(m, 120)
	full.peak = 1e60
	full.codex.rare = { 1023, 1023, 1023 }
	for i = 1, 10 do
		full.kills[i] = 50
	end
	full.giant.stones = 40
	t.eq(Codex.full(full), 15, "모두 찼다")
	t.near(Codex.scale(full), 1.45, 1e-9, "다 모아도 1.45배")
	t.ok(Codex.scale(full) <= 1.5, "1.5배를 넘지 않는다")
	local _, every = Codex.count(Codex.lines(full))
	t.eq((Codex.count(Codex.lines(full))), every, "102칸 모두")

	-- 상 고르기: 못 얻은 것과 이상한 값은 거절한다
	t.eq(Codex.shown(old, "bow"), 2, "저절로 가장 좋은 활")
	t.eq(Codex.wear(old, "bow", 1), true, "얼음으로")
	t.eq(Codex.shown(old, "bow"), 1, "얼음 활")
	t.eq(Codex.wear(old, "bow", Codex.OFF), true, "끈다")
	t.eq(Codex.shown(old, "bow"), 0, "보통 활")
	for _, bad in
		{
			{ "bow", 3 },
			{ "bow", 99 },
			{ "bow", 0 / 0 },
			{ "bow", 1.5 },
			{ "sky", 3 },
			{ "glow", 2 },
			{ "none", 1 },
			{ 3, 1 },
			{ "bow", "1" },
		}
	do
		t.eq(Codex.wear(old, bad[1], bad[2]), false, "거절 " .. tostring(bad[1]) .. " " .. tostring(bad[2]))
	end
end)

test("도감과 일의 저장: 저장하고 읽어도 그대로고, 망가진 저장도 견딘다", function(t)
	local m = modules(t)
	local Profile, Codex, Daily, Rules = m.Profile, m.Codex, m.Daily, m.Rules
	local serde = require("@lune/serde")
	local p = holding(m, 30)
	p.codex.deep[7], p.codex.rare, p.codex.left = 77, { 1023, 5, 512 }, { 3, 1999, 1 }
	Codex.wear(p, "glow", 2)
	Codex.wear(p, "floor", Codex.OFF)
	Rules.turnDaily(p, NOON)
	p.daily.cards[1].jobs[1].have = 1
	p.daily.colors, p.daily.flame = 2 ^ 27 + 1, 28
	local text = serde.encode("json", Profile.pack(p))
	local back = Profile.sanitize(serde.decode("json", text))
	t.eq(back.codex, p.codex, "도감이 그대로")
	t.eq(back.daily, p.daily, "일이 그대로")
	t.ok(#serde.encode("json", Profile.pack(p).codex) + #serde.encode("json", Profile.pack(p).daily) < 600, "저장이 작다")
	local copied = Profile.copy(p)
	copied.codex.rare[1], copied.daily.cards[1].jobs[1].have = 0, 0
	t.eq({ p.codex.rare[1], p.daily.cards[1].jobs[1].have }, { 1023, 1 }, "복사본을 고쳐도 원본은 그대로")
	t.eq(m.Config.SAVE_VERSION, 6, "칸이 늘었으므로 판 번호도 올랐다(옛 서버가 새 칸을 지우지 못하게)")

	-- 아무 값이나 넣어 본다. 읽은 것은 늘 바로 쓸 수 있어야 한다
	local roll = dice(5)
	local junk = { -1, 0 / 0, 1 / 0, -1 / 0, 1e300, "3", "", true, {}, { {} }, 2.5, 1023, 1024, 7 }
	local function bad()
		return junk[math.floor(roll() * #junk) + 1]
	end
	for _ = 1, 3000 do
		local raw = {
			v = 3,
			best = bad(),
			deepKills = bad(),
			codex = if roll() < 0.1
				then bad()
				else {
					deep = { bad(), bad(), bad(), bad(), bad(), bad(), bad() },
					rare = if roll() < 0.2 then bad() else { bad(), bad(), bad() },
					left = if roll() < 0.2 then bad() else { bad(), bad(), bad() },
					wear = { bow = bad(), glow = bad(), sky = bad(), floor = bad(), what = bad() },
				},
			daily = if roll() < 0.1
				then bad()
				else {
					day = bad(),
					count = bad(),
					colors = bad(),
					flame = bad(),
					cards = {
						{
							day = bad(),
							jobs = { { kind = bad(), need = bad(), have = bad() }, { kind = 2, need = 2, have = bad() }, { kind = 7 } },
						},
						bad(),
						{ day = 3, jobs = { { kind = 1, need = 1, have = bad() }, { kind = 2, need = 2 }, { kind = 7 } } },
					},
				},
		}
		local clean = Profile.sanitize(raw)
		assert(Profile.sanitize(Profile.pack(clean)).codex.rare[1] == clean.codex.rare[1])
		for kind, def in Codex.Rare do
			local mask, left = clean.codex.rare[kind], clean.codex.left[kind]
			assert(mask >= 0 and mask <= 1023 and mask % 1 == 0, "비트")
			assert(left >= 1 and left <= def.most and left % 1 == 0, "남은 수")
		end
		Codex.kill(clean, 7, true, true, roll)
		assert(Codex.full(clean) <= 15)
		for slot in Codex.SLOTS do
			assert(Codex.shown(clean, slot) <= Codex.SLOTS[slot])
		end
		clean.rebirths = math.max(1, clean.rebirths)
		Rules.turnDaily(clean, NOON)
		assert(#clean.daily.cards <= Daily.KEEP)
		for _, card in clean.daily.cards do
			for _, job in card.jobs do
				assert(job.have >= 0 and job.have <= job.need and job.need >= 1 and Daily.text(job))
			end
			assert(Daily.colorName(Daily.colorOf(card.day)))
		end
		assert(
			Daily.dayOf(NOON) == clean.daily.day or clean.daily.day <= Daily.dayOf(NOON) + 30,
			"다음 날부터 다시 카드가 온다"
		)
	end
	t.ok(true, "3,000가지 망가진 저장")
end, 3)

test("환생해도 도감, 남은 수, 오늘의 일은 그대로다", function(t)
	local m = modules(t)
	local Rules = m.Rules
	local p = holding(m, 12)
	p.wear = 1e9
	p.codex.rare, p.codex.left, p.codex.deep[6] = { 3, 0, 1 }, { 100, 7, 11000 }, 44
	Rules.turnDaily(p, NOON)
	p.daily.cards[1].jobs[2].have = 1
	local codex, daily = m.Codex.copy(p.codex), m.Daily.copy(p.daily)
	local session = Rules.newSession(p)
	t.eq((Rules.rebirth(p, session, NOON)), true, "환생한다")
	t.eq(p.codex, codex, "도감")
	t.eq(p.daily, daily, "오늘의 일")
	-- 환생한 바로 그때 떨어지던 것은 아무 일도 하지 않는다(별난 화살이 두 번 나오지 않는다)
	session.finale = nil
	t.eq((Rules.landFinale(p, session, never, NOON)), nil, "떨어지던 것은 없다")
	for _ = 1, 7 do
		p.gates[1] = true
		session.bossHp[1] = 1
		p.owned[2], p.best, p.equipped = false, 12, 1
		for i = 2, 10 do
			p.owned[i] = false
		end
		Rules.resolveShot(p, session, 1, never, NOON)
	end
	t.eq(p.codex.rare[2], 1, "이어진 남은 수 7마리째에 무지개")
end)

test("오늘의 일: 날이 바뀌면 카드가 오고, 사흘치까지 쌓이고, 시계가 뒤로 가도 잃지 않는다", function(t)
	local m = modules(t)
	local Rules, Daily = m.Rules, m.Daily
	local p = holding(m, 10)
	t.eq(Rules.turnDaily(p, NOON), true, "첫날")
	t.eq(#p.daily.cards, 1, "카드 하나")
	local first = Daily.copy(p.daily).cards[1]
	t.eq(Rules.turnDaily(p, NOON + 3600), false, "같은 날")
	t.eq(Rules.turnDaily(p, NOON + 12 * 3600 - 1), false, "자정 1초 전")
	t.eq(Rules.turnDaily(p, NOON + 12 * 3600), true, "한국 시각 자정")
	t.eq(#p.daily.cards, 2, "못 한 카드가 남아 둘")
	t.eq(p.daily.cards[1], first, "앞의 것이 그대로")
	-- 시계가 뒤로
	local before = Daily.copy(p.daily)
	t.eq(Rules.turnDaily(p, NOON - 5 * DAY), false, "닷새 뒤로")
	t.eq(p.daily, before, "아무것도 안 바뀐다")
	t.eq(Rules.turnDaily(p, NOON + DAY - 3600), false, "제때로 돌아와도 같은 날은 한 번")
	-- 여러 날 쉬면 셋까지
	Rules.turnDaily(p, NOON + 9 * DAY)
	t.eq(#p.daily.cards, 3, "셋까지")
	t.eq(p.daily.cards[1], first, "가장 오래된 것도 남는다")
	t.eq(p.daily.cards[3].day, Daily.dayOf(NOON + 9 * DAY), "비어 있던 자리에는 오늘 것")
	Rules.turnDaily(p, NOON + 10 * DAY)
	t.eq(#p.daily.cards, 3, "더 쌓이지 않는다")
	t.eq(p.daily.cards[1], first, "그래도 사라지지 않는다")
	-- 다 한 카드는 다음 날 치우고 새것이 온다
	for _, job in p.daily.cards[1].jobs do
		job.have = job.need
	end
	Rules.turnDaily(p, NOON + 11 * DAY)
	t.eq(#p.daily.cards, 3, "다시 셋")
	t.ok(p.daily.cards[1].day ~= first.day, "다 한 것은 치웠다")
	-- 터무니없이 앞선 날짜가 적혀 있으면 오늘로 고치고, 다음 날부터 온다
	p.daily.day, p.daily.cards = 9e6, {}
	Rules.turnDaily(p, NOON + 12 * DAY)
	t.eq(p.daily.day, Daily.dayOf(NOON + 12 * DAY), "오늘로 고친다")
	Rules.turnDaily(p, NOON + 13 * DAY)
	t.eq(#p.daily.cards, 1, "다음 날 카드")

	-- 어느 날이든: 짧은 것 둘과 긴 것 하나, 같은 일이 둘 없고, 안 열린 곳의 일은 없다
	local seen = {}
	for day = 0, 400 do
		for _, tier in { 1, 10 } do
			local one = holding(m, tier)
			if tier == 1 then
				one.gates = table.create(10, false)
			end
			one.daily.count = day % 20
			Rules.turnDaily(one, NOON + day * DAY)
			local card = one.daily.cards[1]
			local ids = {}
			for index, job in card.jobs do
				local def = Daily.Jobs[job.kind]
				assert(def.long == (index == 3), "짧은 것 둘, 긴 것 하나")
				assert(not ids[def.id], "같은 일이 둘 없다")
				assert(not def.place or Rules.placeOpen(one, def.place), "안 열린 곳의 일은 없다")
				assert(
					job.need == (if index == 3 and day % 20 >= 7 then math.ceil(def.need * 2 / 3) else def.need),
					"둘째 주부터 긴 일은 2/3"
				)
				ids[def.id] = true
				seen[job.kind] = true
			end
		end
	end
	for kind, def in Daily.Jobs do
		t.ok(seen[kind], "언젠가 나온다: " .. def.text)
	end
	local names = {}
	for color = 1, Daily.COLORS do
		names[Daily.colorName(color)] = true
	end
	local count = 0
	for _ in names do
		count += 1
	end
	t.eq(count, 28, "이름이 다른 스물여덟 색")
end, 3)

test("오늘의 일: 쏜 결과로 채워지고, 상은 한 번씩만, 셋 다 하면 그날의 불꽃 색을 얻는다", function(t)
	local m = modules(t)
	local Rules, Daily = m.Rules, m.Daily
	local p = holding(m, 10)
	local function job(kind, need)
		return { kind = kind, need = need, have = 0 }
	end
	p.daily.day = Daily.dayOf(NOON)
	p.daily.cards = {
		{ day = p.daily.day - 1, jobs = { job(2, 1), job(4, 2), job(9, 2) } },
		{ day = p.daily.day, jobs = { job(5, 1), job(1, 1), job(7, 1) } },
	}
	local function note(result, loot)
		result.totalGold = 0
		return Rules.noteDaily(p, result, loot), result.daily or 0
	end
	local gold = p.gold
	t.eq(#(note({ flag = false })), 0, "맞히기만 해서는 아무것도")
	local done = note({ flag = true }, { golden = true, arrow = 0 })
	t.eq({ #done, p.daily.cards[1].jobs[3].have, p.daily.cards[2].jobs[1].have }, { 0, 1, 0 }, "보스는 오래된 카드부터")
	local got
	done, got = note({ flag = true, finale = true }, { golden = false, arrow = 3 })
	t.eq({ #done, done[1].all, p.daily.cards[1].jobs[2].have }, { 1, false, 1 }, "큰 한 방으로 잡으면 둘 다 센다")
	t.ok(got > 0 and p.gold == gold + got, "골드 " .. got)
	done = note({ flag = true }, { golden = false, arrow = 0 })
	t.eq(done[1].text, "보스 1마리", "앞의 카드가 끝나면 다음 카드로")
	note({ flag = true, field = { place = "wagon", train = true } })
	t.eq(p.daily.cards[2].jobs[2].have, 1, "황금 기차")
	done = note({ flag = true, field = { place = "rock", train = false } })
	t.eq(done[1].all, false, "수정")
	done, got = note({ flag = false, finale = true })
	local color = Daily.colorOf(p.daily.day - 1)
	t.eq({ #done, done[1].all, done[1].color }, { 1, true, color }, "앞의 카드를 다 했다")
	t.eq({ Daily.hasColor(p.daily, color), p.daily.flame }, { true, color }, "그날의 색을 얻어 켠다")
	t.ok(got > 0, "마지막 일에도 골드")
	done = note({ flag = true })
	t.eq({ done[1].all, done[1].color }, { true, color % 28 + 1 }, "성문으로 오늘 것도 끝")
	gold = p.gold
	for _ = 1, 5 do
		t.eq(#(note({ flag = true, finale = true }, { golden = true, arrow = 2 })), 0, "다 한 뒤에는 상이 없다")
	end
	t.eq(p.gold, gold, "골드도 그대로")
	t.eq(Daily.pickFlame(p, 0), true, "불꽃을 끈다")
	t.eq(p.daily.flame, Daily.OFF, "꺼졌다")
	t.eq(Daily.pickFlame(p, (color + 5) % 28 + 1), false, "없는 색은 못 켠다")
	t.eq(Daily.pickFlame(p, 0 / 0), false, "이상한 값")
	t.eq(Daily.pickFlame(p, color), true, "다시 켠다")
end)

test("나가고 들어와도 얻은 것은 남고, 얻는 순간 나가도 잃지 않는다", function(t)
	local sim, client, store = start(t, { studio = false })
	local entry = entryOf(sim, client)
	local m = { Rules = client:require("ReplicatedStorage.Shared.Rules") }
	t.eq(m.Rules ~= nil, true, "규칙")
	local p = entry.profile
	p.gates[1] = true
	entry.session.gateHp[1] = 0
	entry.session.bossHp[1] = 1
	p.codex.left[3] = 1 -- 다음 보스가 은하를 꼭 준다
	serverModule(sim, "PlayerService").changed(entry)
	sim:run(0.3)
	Bot.faceStage(client, 1)
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			return p.codex.rare[3] > 0
		end, 10),
		"은하를 얻었다"
	)
	client:mouseUp()
	local mask = p.codex.rare[3]
	sim:removeClient(client) -- 아직 떠오르고 있을 때 나간다
	sim:run(3)
	local again = sim:addClient({ userId = client.userId })
	t.ok(
		sim:runUntil(function()
			return again:state() ~= nil
		end, 20),
		"다시 들어온다"
	)
	t.eq(again:state().profile.codex.rare[3], mask, "은하 칸이 남아 있다")
	t.ok(store.sets >= 1, "저장했다")
	t.eq(sim:errors(), {}, "오류가 없다")
end, 3)

test(
	"얻는 순간: 늦게 눈에 띄고 2초 만에 꽂히고, 쏘기는 멈추지 않고, 무지개부터는 모두가 본다",
	function(t)
		local sim, client = start(t, { studio = false })
		local other = sim:addClient({ userId = 1002, name = "Friend", displayName = "친구" })
		sim:runUntil(function()
			return other:state() ~= nil
		end, 20)
		local entry = entryOf(sim, client)
		local p = entry.profile
		for i = 1, 10 do
			p.owned[i], p.gates[i] = true, true
		end
		p.equipped, p.best, p.powerLv = 10, 10, 60
		entry.session = serverModule(sim, "PlayerService") and client:require("ReplicatedStorage.Shared.Rules").newSession(p)
		serverModule(sim, "PlayerService").changed(entry)
		sim:run(0.3)
		p.codex.left[2] = 1
		local RareFx = client:require("ReplicatedStorage.Client.RareFx")
		local shown, landed
		local show = RareFx.show
		RareFx.show = function(...)
			shown = sim.sched.now
			return show(...)
		end
		RareFx.landed:Connect(function(kind, body)
			landed = { sim.sched.now, kind, body }
		end)
		local shots = 0
		sim.engine:signalFor(client.world.remotes.Hit, "OnClientEvent"):Connect(function()
			shots += 1
		end)
		client:moveTo(client:require("ReplicatedStorage.Shared.Layout").stageX(10), 0)
		local x, y, z = client:require("ReplicatedStorage.Shared.Layout").targetCenter(10, true)
		client:aimAt(Vector3.new(x, y, z))
		client:mouseDown()
		t.ok(
			sim:runUntil(function()
				return shown ~= nil
			end, 10),
			"무지개를 얻었다"
		)
		local folder = client.world.dm:GetService("Workspace"):FindFirstChild("ArrowCodex")
		local glow = folder:FindFirstChild("PrizeGlow")
		sim:run(0.3)
		t.ok(glow.CFrame.Position.Y < -50, "아직은 안 보인다")
		sim:run(0.35)
		t.ok(glow.CFrame.Position.Y < 4 and glow.CFrame.Position.Y > 0, "0.5초 뒤 바닥의 조각 사이에서 반짝인다")
		local before = shots
		t.ok(
			sim:runUntil(function()
				return landed ~= nil
			end, 5),
			"도감에 꽂혔다"
		)
		t.near(landed[1] - shown, 0.5 + RareFx.SECONDS, 0.1, "늦은 0.5초 뒤 2초")
		t.near(RareFx.SECONDS, 2, 1e-6, "2초")
		t.eq(landed[2], 2, "무지개")
		t.ok(shots > before, "그동안에도 쏘고 맞혔다")
		t.eq(folder:FindFirstChild("PrizeGlow"), nil, "작은 빛은 치웠다")
		t.eq(client:require("ReplicatedStorage.Client.Trophy").busy(), false, "날던 것도 치웠다")
		local theirs = other.world.dm:GetService("Workspace"):FindFirstChild("ArrowCodex")
		t.ok(theirs ~= nil and theirs:FindFirstChild("Streak") ~= nil, "친구의 하늘에도 한 줄이 지나간다")
		sim:run(5)
		t.eq(theirs:FindFirstChild("Streak"), nil, "지나간 것은 치웠다")
		client:mouseUp()

		-- 반짝은 나만
		local value = client.serverPlayer:GetAttribute("RareShow")
		p.codex.left[1] = 1
		client:mouseDown()
		sim:runUntil(function()
			return p.codex.rare[1] > 0
		end, 10)
		client:mouseUp()
		sim:run(1)
		t.eq(client.serverPlayer:GetAttribute("RareShow"), value, "반짝은 알리지 않는다")
		t.eq(sim:errors(), {}, "오류가 없다")
	end,
	5
)

test("눈에 보이는 상: 재질 활, 발밑 무늬, 조각상, 하늘, 모두가 보는 불꽃", function(t)
	local sim, client = start(t, { studio = false })
	local other = sim:addClient({ userId = 1002, name = "Friend", displayName = "친구" })
	sim:runUntil(function()
		return other:state() ~= nil
	end, 20)
	local entry = entryOf(sim, client)
	local PlayerService = serverModule(sim, "PlayerService")
	local Rules = client:require("ReplicatedStorage.Shared.Rules")
	local Theme = client:require("ReplicatedStorage.Shared.Theme")
	local p = entry.profile
	for i = 1, 10 do
		p.owned[i], p.gates[i], p.kills[i] = true, true, i * 10
	end
	p.tier, p.equipped, p.best, p.peak, p.tierGate = 28, 28, 28, 1e18, 28
	p.codex.rare = { 1023, 0, 0 }
	p.rebirths = 1
	entry.session = Rules.newSession(p)
	PlayerService.changed(entry)
	client:moveTo(client:require("ReplicatedStorage.Shared.Layout").stageX(10), 0)
	other:moveTo(client:require("ReplicatedStorage.Shared.Layout").stageX(10) + 12, 0)
	sim:run(16) -- 환생한 사람으로 바꿨으므로 환생 연출이 지나간다
	if client:find(HUD .. "RebirthPanel").Visible then
		client:keyPress(Enum.KeyCode.R)
	end
	client:moveTo(client:require("ReplicatedStorage.Shared.Layout").stageX(10), 0)
	sim:run(5)
	local function limb(viewer)
		for _, player in viewer.world.dm:GetService("Players"):GetChildren() do
			if player:IsA("Player") and player.UserId == client.userId then
				return player.Character:FindFirstChildOfClass("Tool").UpperLimb
			end
		end
		return nil
	end
	t.eq(limb(client).Color, Theme.finishes[3].base, "내 활이 수정이다")
	t.eq(limb(other).Color, Theme.finishes[3].base, "친구에게도 수정으로 보인다")
	local mine = client.world.dm:GetService("Workspace").ArrowCodex
	local theirs = other.world.dm:GetService("Workspace").ArrowCodex
	local count = Bot.countChildren
	t.eq(count(mine, "Floor"), 10, "발밑의 여섯 뿔 별")
	t.eq(count(theirs, "Floor"), 10, "친구에게도 보인다")
	t.eq(count(mine, "Pedestal"), 10, "보스 머리 열")
	t.ok(count(mine, "Head") >= 50 and count(mine, "Head") <= 110, "머리 조각 " .. count(mine, "Head"))
	t.eq(count(mine, "SkyStar"), 36, "반짝이는 하늘")
	t.eq(count(mine, "SkyNear"), 16, "성벽 앞에 내려온 별")
	-- 상이 성에 가리거나 화면 밖에 있지 않다: 시작 화면의 위아래 안에 든다
	local Layout = client:require("ReplicatedStorage.Shared.Layout")
	for _, part in mine:GetChildren() do
		if part.Name == "SkyNear" or part.Name == "Head" then
			local at = part.CFrame.Position
			local share = Layout.startScreen(10, at.Y, at.Z)
			assert(at.Z > Layout.WALL_Z and share > 0.05 and share < 1, part.Name .. " " .. share)
		end
	end
	for _, part in mine:GetChildren() do
		assert(part.Name ~= "Floor" or part.CFrame.Position.Y > 0.25, "발밑 무늬가 돌바닥 위에 있다")
	end
	t.eq(count(theirs, "SkyStar"), 0, "하늘은 내 화면에만")
	print("        도감이 더한 파트 " .. #mine:GetChildren())

	-- 창: 거의 찬 줄이 위, 확률과 남은 수, 켜고 끄기
	client:keyPress(Enum.KeyCode.V)
	sim:run(0.2)
	local list = HUD .. "CodexPanel.List."
	t.eq(client:find(HUD .. "CodexPanel").Visible, true, "도감이 열린다")
	local lines = entry.profile
		and client:require("ReplicatedStorage.Shared.Codex").order(client:require("ReplicatedStorage.Shared.Codex").lines(p))
	t.eq(client:find(list .. "Line" .. lines[1].id).LayoutOrder, 1, "거의 찬 줄이 맨 위")
	t.eq(
		client:text(list .. "Line8.Info"),
		"보스 1/1,000 · 많아야 2,000마리 · 가장 높은 성만 · 11~20번의 빛은 1~10번 칸",
		"확률과 남은 수. 11번부터는 짝의 칸이라는 말도 한다"
	)
	t.eq(client:click(list .. "Line3.Wear1"), true, "수정 활을 끈다")
	sim:run(0.6)
	t.ok(limb(client).Color ~= Theme.finishes[3].base, "보통 활로 돌아왔다")
	t.eq(client:click(list .. "Line1.Wear1"), true, "얼음 활을 켠다")
	t.eq(client:click(list .. "Line7.Wear2"), true, "하늘을 끈다")
	t.eq(client:click(list .. "Line10.Wear1"), true, "조각상을 끈다")
	t.eq(client:click(list .. "Line4.Wear1"), false, "못 얻은 황금 활은 단추가 없다")
	sim:run(0.6)
	t.eq(limb(other).Color, Theme.finishes[1].base, "친구에게도 얼음 활")
	t.eq(count(mine, "SkyStar"), 0, "하늘이 비었다")
	t.eq(count(mine, "Pedestal"), 0, "조각상이 없다")
	client:keyPress(Enum.KeyCode.V)

	-- 오늘의 일을 다 하면 친구의 화면에서도 터진다
	local card = entry.profile.daily.cards[1]
	for index, job in card.jobs do
		job.kind, job.need, job.have = ({ 2, 4, 5 })[index], 1, if index == 3 then 0 else 1
	end
	entry.session.bossHp[10] = 1
	PlayerService.changed(entry)
	sim:run(0.2)
	Bot.faceStage(client, 10)
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			return p.daily.colors > 0
		end, 20),
		"셋 다 했다"
	)
	client:mouseUp()
	sim:run(1.2)
	t.ok(count(mine, "Firework") > 0 and count(theirs, "Firework") > 0, "둘 다 불꽃을 본다")
	client:keyPress(Enum.KeyCode.B)
	sim:run(0.2)
	t.eq(client:find(HUD .. "DailyPanel").Visible, true, "오늘의 일이 열린다")
	t.ok(
		string.find(client:text(HUD .. "DailyPanel.Card1.Title"), "얻음", 1, true),
		"얻은 불꽃: " .. client:text(HUD .. "DailyPanel.Card1.Title")
	)
	local flame = p.daily.flame
	t.eq(client:click(HUD .. "DailyPanel.Flames.Flame" .. flame), true, "켜진 색을 누르면 꺼진다")
	sim:run(0.3)
	t.eq(p.daily.flame, -1, "꺼졌다")
	for _, text in { "남은 시간", "서두", "끊", "연속" } do
		for _, item in client:find(HUD .. "DailyPanel"):GetDescendants() do
			if item:IsA("TextLabel") or item:IsA("TextButton") then
				t.eq(string.find(item.Text, text, 1, true), nil, "재촉하는 말이 없다")
			end
		end
	end
	client:keyPress(Enum.KeyCode.B)
	-- 도감이 열린 채 환생해도 탈이 없고 칸이 남는다
	p.wear = 1e9
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Rebirth")
	sim:run(16)
	t.eq(p.rebirths, 2, "환생했다")
	t.eq(p.codex.rare[1], 1023, "도감은 그대로")
	t.eq(sim:errors(), {}, "오류가 없다")
end, 8)

test(
	"처음 20분은 조용하다: 도감은 첫 별난 화살부터, 오늘의 일은 첫 환생 뒤부터, 같은 때의 글씨는 둘까지",
	function(t)
		local sim, client = start(t, { studio = false })
		local entry = entryOf(sim, client)
		local PlayerService = serverModule(sim, "PlayerService")
		local Banner = client:require("ReplicatedStorage.Client.Banner")
		local p = entry.profile
		local said, most = {}, 0
		local show = Banner.show
		Banner.show = function(text, ...)
			show(text, ...)
			table.insert(said, text)
			most = math.max(most, 1 + Banner.waiting())
		end
		local Hud = client:require("ReplicatedStorage.Client.Hud")
		local toasts, toast = {}, Hud.toast
		Hud.toast = function(text, ...)
			table.insert(toasts, text)
			return toast(text, ...)
		end
		local function has(list, word)
			local count = 0
			for _, text in list do
				count += if string.find(text, word, 1, true) then 1 else 0
			end
			return count
		end
		local function visible(name)
			return client:find(HUD .. name).Visible
		end
		t.eq(
			{ visible("CodexButton"), visible("DailyButton"), #p.daily.cards },
			{ false, false, 0 },
			"처음에는 단추도 카드도 없다"
		)
		client:keyPress(Enum.KeyCode.V)
		client:keyPress(Enum.KeyCode.B)
		t.eq({ visible("CodexPanel"), visible("DailyPanel") }, { false, false }, "키로도 안 열린다")
		-- 첫 환생 전에 줄이 차도 글씨는 없다
		for i = 1, 10 do
			p.owned[i], p.gates[i], p.kills[i] = i <= 6, i <= 6, 1
		end
		p.equipped, p.best, p.powerLv = 6, 6, 40
		PlayerService.changed(entry)
		sim:run(8)
		t.eq(has(said, "한 줄 완성"), 0, "줄은 조용히 찬다")
		-- 새 화살과 별난 화살이 한 보스에게서 함께 나온다
		Bot.faceStage(client, 6)
		p.codex.left[1], p.pity[6] = 1, 1e6
		entry.session.bossHp[6] = 1
		client:mouseDown()
		t.ok(
			sim:runUntil(function()
				return p.codex.rare[1] > 0
			end, 10),
			"첫 반짝 화살"
		)
		client:mouseUp()
		t.eq(p.best, 7, "새 화살도 함께")
		sim:run(1)
		t.eq(visible("CodexButton"), false, "꽂히기 전에는 아직 없다")
		sim:run(5)
		t.eq(visible("CodexButton"), true, "꽂히면 도감이 처음 보인다")
		t.eq({ has(said, "반짝 "), has(said, "7. ") }, { 1, 1 }, "두 글씨가 모두 나왔다")
		t.ok(most <= 2, "같은 때의 글씨는 둘까지: " .. most)
		t.eq(has(said, "한 줄 완성"), 0, "첫 환생 전에는 줄이 차도 글씨가 없다")
		-- 첫 환생을 마치면 오늘의 일이 한 번 알려진다
		t.eq(#p.daily.cards, 0, "아직 카드가 없다")
		p.wear = 1e9
		client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Rebirth")
		sim:run(16)
		t.eq({ p.rebirths, #p.daily.cards }, { 1, 1 }, "첫 환생에 카드 하나")
		if client:find(HUD .. "RebirthPanel").Visible then
			t.eq(visible("DailyButton"), false, "별을 쓰는 동안에는 감춘다")
			client:keyPress(Enum.KeyCode.R)
		end
		sim:run(1)
		t.eq(visible("DailyButton"), true, "창을 닫으면 나타난다")
		sim:run(32) -- 환생한 뒤 30초는 글을 아낀다
		t.eq(has(toasts, "오늘의 일이 생겼습니다"), 1, "한 번만 알린다")
		t.eq(sim:errors(), {}, "오류가 없다")
	end,
	5
)

test("30일 모의: 칸이 차는 날, 힘의 합, 오늘의 일이 걸리는 시간", function(t)
	local m = modules(t)
	local P = Journey.percentile
	for _, minutes in { 30, 60 } do
		local people = 8
		local out = { scale = {}, cells = {}, best = {}, rebirths = {}, week = {}, castle = {}, stones = {} }
		local first, full, daily = { {}, {}, {} }, { {}, {}, {} }, {}
		for seed = 1, people do
			local me = Journey.new(m, seed)
			local days = 0
			Journey.days(me, minutes, 30, function(day)
				if day == 7 then
					table.insert(out.week, (m.Codex.count(m.Codex.lines(me.profile))))
				end
				days = day
				if day == 2 or day == 7 or day == 30 then
					daily[day] = daily[day] or {}
					-- 그날 셋을 다 하는 데 걸린 분(못 했으면 그날 논 시간)
					local took = minutes
					for _, item in me.daily do
						if item.all and item.time > (day - 1) * minutes * 60 then
							took = (item.time - (day - 1) * minutes * 60) / 60
							break
						end
					end
					table.insert(daily[day], took)
				end
			end)
			assert(days == 30)
			for kind = 1, 3 do
				local count, one, ten = 0, 99, 99
				for _, item in me.rares do
					if item.kind == kind then
						count += 1
						local day = item.time // (minutes * 60) + 1
						if count == 1 then
							one = day
						end
						if count == 10 then
							ten = day
						end
					end
				end
				assert(count == bits(me.profile.codex.rare[kind]), "겹친 것이 없다")
				table.insert(first[kind], one)
				table.insert(full[kind], ten)
			end
			table.insert(out.scale, m.Codex.scale(me.profile))
			table.insert(out.cells, (m.Codex.count(m.Codex.lines(me.profile))))
			table.insert(out.best, me.profile.best)
			table.insert(out.rebirths, me.profile.rebirths)
			table.insert(out.castle, me.spent.castle / (me.spent.castle + me.spent.wagon + me.spent.rock + me.spent.giant))
			table.insert(out.stones, me.profile.giant.stones)
		end
		print(
			string.format(
				"        하루 %d분: 7일 %d칸, 30일 %d칸, 힘과 골드 %.2f배(가장 클 때 %.2f), 최고 화살 %d, 환생 %d, 성에 있는 시간 %.0f%%, 거인의 돌 %d",
				minutes,
				P(out.week, 0.5),
				P(out.cells, 0.5),
				P(out.scale, 0.5),
				P(out.scale, 1),
				P(out.best, 0.5),
				P(out.rebirths, 0.5),
				P(out.castle, 0.5) * 100,
				P(out.stones, 0.5)
			)
		)
		for kind, def in m.Codex.Rare do
			print(
				string.format(
					"          %s: 첫 하나 %d일, 한 줄 %d일 (99는 30일 뒤)",
					def.name,
					P(first[kind], 0.5),
					P(full[kind], 0.5)
				)
			)
		end
		print(
			string.format(
				"          오늘의 일 셋: 2일째 %.1f분, 7일째 %.1f분, 30일째 %.1f분 (느린 10%%: %.1f, %.1f, %.1f)",
				P(daily[2], 0.5),
				P(daily[7], 0.5),
				P(daily[30], 0.5),
				P(daily[2], 0.9),
				P(daily[7], 0.9),
				P(daily[30], 0.9)
			)
		)
		t.ok(P(out.scale, 1) <= 1.5, "힘과 골드는 1.5배 아래")
		t.ok(P(first[1], 0.5) <= 2, "반짝은 이틀 안에 하나")
		t.ok(P(full[1], 0.5) >= 2 and P(full[1], 0.5) <= 14, "반짝 한 줄은 이틀에서 두 주")
		t.ok(P(first[2], 0.5) <= 7, "무지개는 첫 주에 하나")
		t.ok(P(daily[7], 0.5) < minutes * 0.7, "일 때문에 더 오래 하지 않는다")
	end
end, 60)
