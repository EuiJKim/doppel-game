-- 여러 단계 뛰기와 폭주, 레벨, 네 갈래 스킬, 먹구름.

local serde = require("@lune/serde")

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local HUD = Bot.HUD
local serverModule, entryOf, start, faceStage = Bot.serverModule, Bot.entryOf, Bot.start, Bot.faceStage
local Enum, R = Sim.R.Enum, Sim.R
local PANEL = HUD .. "SkillPanel."

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills", "Codex" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function constant(value)
	return function()
		return value
	end
end

-- 1번부터 n번까지 가진 사람.
local function holding(m, n)
	local profile = m.Profile.new()
	for i = 1, math.min(n, 10) do
		profile.owned[i] = true
		profile.gates[i] = true
	end
	if n > 10 then
		profile.tier = n
		profile.gates[10] = false
	end
	profile.equipped, profile.best, profile.rebirths = n, n, 1
	return profile
end

-- 지금 성의 보스를 한 방에 쓰러뜨릴 수 있게 하고, 꼭 새 화살이 나오게 한다.
local function ready(m, profile, session)
	local best = m.Profile.bestOwned(profile)
	local slot = math.min(best, 10)
	profile.gates[slot] = true
	session.bossHp[slot] = 1
	m.Rules.nextIsSure(profile)
	return slot
end

local function resync(sim, entry)
	sim.sched:spawn(function()
		serverModule(sim, "PlayerService").changed(entry)
	end)
	sim:run(0.5)
end

-- 서버의 사람을 n번 화살까지 가진 사람으로 바꾼다.
local function give(sim, client, n)
	local entry = entryOf(sim, client)
	local m = {}
	for _, name in { "Config", "Profile", "Rules", "Formulas", "Skills" } do
		m[name] = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
	end
	for key, value in holding(m, n) do
		if key ~= "rebirths" then -- 바뀌면 화면이 환생 연출을 시작한다
			entry.profile[key] = value
		end
	end
	for key, value in m.Rules.newSession(entry.profile) do
		entry.session[key] = value
	end
	resync(sim, entry)
	return entry, m
end

-- 세계에 떠 있는 글(피해 숫자와 같은 자리)에 그 글이 있는가.
local function overhead(client, text)
	local folder = client:require("ReplicatedStorage.Client.ArrowFx").folder()
	for _, item in folder:GetDescendants() do
		if item:IsA("TextLabel") and string.find(item.Text, text, 1, true) then
			return true
		end
	end
	return false
end

local function act(sim, client, name, arg)
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer(name, arg)
	sim:run(0.15)
end

Check.group("여러 단계 뛰기, 레벨, 스킬")

test("뛰기의 확률은 적힌 그대로이고, 오래 못 뛰면 꼭 뛴다", function(t)
	local m = modules(t)
	local rng = R.Random and R.Random.new(7) or nil
	local function roll()
		return if rng then rng:NextNumber() else math.random()
	end
	local profile = m.Profile.new()
	local count = { 0, 0, 0 }
	local since, longest = { 0, 0 }, { 0, 0 }
	for _ = 1, 200000 do
		-- 꼭 주는 때를 끄고 확률만 센다
		profile.leapWait[1], profile.leapWait[2] = 0, 0
		count[m.Rules.rollLeap(profile, roll)] += 1
	end
	t.near(count[2] / 200000, 1 / 60, 0.0015, "2단계 1/60")
	t.near(count[3] / 200000, 1 / 300, 0.0007, "3단계 1/300")
	profile = m.Profile.new()
	for _ = 1, 3000 do
		local steps = m.Rules.rollLeap(profile, constant(0.999))
		for index = 1, 2 do
			since[index] = if steps == index + 1 then 0 else since[index] + 1
			longest[index] = math.max(longest[index], since[index])
		end
	end
	t.ok(longest[1] <= m.Config.Leap.twoMost, "2단계는 늦어도 120개째 " .. longest[1])
	t.ok(longest[2] <= m.Config.Leap.threeMost - 1 + 1, "3단계는 늦어도 450개째 " .. longest[2])
	profile.skills.luck = 8
	local two, three = m.Formulas.leapChance(profile)
	t.near(two, 1 / 40, 1e-9, "네 잎 클로버 1.5배")
	t.near(three, 1 / 200, 1e-9, "네 잎 클로버 1.5배")
end)

test("처음 온 사람의 첫 화살은 뛰지 않는다", function(t)
	local m = modules(t)
	local profile = m.Profile.new()
	local session = m.Rules.newSession(profile)
	profile.gates[1] = true
	session.bossHp[1] = 1
	local _, loot = m.Rules.resolveShot(profile, session, 1, constant(0), 1000)
	t.eq({ loot.arrow, loot.leap }, { 2, 1 }, "2번 하나만")
	t.eq(profile.leapWait, { 0, 0 }, "세지도 않는다")
end)

test("길가에서 3단계: 지나친 성의 것을 모두 받고, 새 성의 보스가 한 방에 무너진다", function(t)
	local m = modules(t)
	local Rules, F = m.Rules, m.Formulas
	local profile = holding(m, 3)
	local session = Rules.newSession(profile)
	local slot = ready(m, profile, session)
	profile.leapWait[2] = m.Config.Leap.threeMost
	local before = profile.gold
	local scale = F.goldScale(profile)
	local result, loot = Rules.resolveShot(profile, session, slot, constant(0.9), 1000)
	t.eq({ loot.arrow, loot.leap }, { 6, 3 }, "3번에서 6번으로")
	t.eq({ profile.owned[4], profile.owned[5], profile.owned[6] }, { true, true, true }, "건너뛴 화살도 가진 것이다")
	t.eq({ profile.gates[4], profile.gates[5], profile.gates[6] }, { true, true, false }, "지나친 성문은 부서졌다")
	local skipped = 0
	for n = 4, 5 do
		skipped += F.gateGold(n, scale) + F.bossGold(n, false, scale)
	end
	t.near(loot.gold, F.bossGold(3, false, scale) / 2 + skipped, 2, "지나친 성의 골드")
	t.eq(result.totalGold, profile.gold, "결과의 골드는 지금 가진 골드다")
	t.ok(profile.gold - before >= skipped, "정말 받았다")
	t.eq(profile.leaps, { 0, 1 }, "횟수를 센다")
	t.eq(profile.rampage, 13, "폭주: 문 하나와 보스 열둘")
	t.ok(profile.leapPower > 1, "뛰어넘은 만큼 세진다")
	t.near(
		F.bossHp(6, false) / F.shotDamage(profile) / profile.leapPower * profile.leapPower,
		F.bossHp(6, false) / F.shotDamage(profile),
		1,
		"셈이 맞는다"
	)
	-- 폭주: 맞기만 하면 무너진다
	local now, falls = 1000, 0
	local last = math.huge
	for _ = 1, 400 do
		now += 0.2
		local hit = Rules.resolveShot(profile, session, 6, constant(0.9), now)
		if hit.rampage then
			falls += 1
			t.ok(hit.flag, "한 방에 무너진다")
			t.eq(hit.rampage, 13 - falls, "남은 수")
			local gap = Rules.rampageGap(hit.rampage)
			t.ok(gap < last, "점점 빨라진다")
			last = gap
		end
		if profile.rampage == 0 then
			break
		end
	end
	t.eq(falls, 13, "약속한 수만큼")
end)

test("끝없는 성에서 3단계: 지나친 성이 10번 자리에 차례로 서고 무너진다", function(t)
	local m = modules(t)
	local Rules = m.Rules
	local profile = holding(m, 20)
	local session = Rules.newSession(profile)
	local slot = ready(m, profile, session)
	profile.leapWait[2] = m.Config.Leap.threeMost
	local _, loot = Rules.resolveShot(profile, session, slot, constant(0.9), 1000)
	t.eq({ loot.arrow, loot.leap, loot.nextStage }, { 23, 3, 21 }, "21번 성부터 선다")
	t.eq(profile.rampage, 17, "두 성의 문과 보스 넷, 그리고 열셋")
	local stages, now = { session.deep }, 1000
	for _ = 1, 600 do
		now += 0.2
		Rules.resolveShot(profile, session, 10, constant(0.9), now)
		if session.deep ~= stages[#stages] then
			table.insert(stages, session.deep)
		end
		if profile.rampage == 0 then
			break
		end
	end
	t.eq(stages, { 21, 22, 23 }, "한 성씩 오른다")
	t.eq(session.climb, false, "다 올랐다")
	t.eq(profile.tier, 23, "새 화살은 그대로")
	-- 끝에서는 120번을 넘지 않는다
	local top = holding(m, 119)
	local there = Rules.newSession(top)
	ready(m, top, there)
	top.leapWait[2] = m.Config.Leap.threeMost
	local _, final = Rules.resolveShot(top, there, 10, constant(0.9), 1000)
	t.eq({ final.arrow, final.leap }, { 120, 1 }, "120번에서 멈춘다")
	t.eq(top.leaps, { 0, 0 }, "뛰지 못한 것은 세지 않는다")
end)

test("9번에서 뛰어 10번을 넘어도 셈이 맞고, 폭주는 나갔다 와도 남고, 환생하면 사라진다", function(t)
	local m = modules(t)
	local Rules, Profile = m.Rules, m.Profile
	for from = 7, 10 do
		for index = 1, 2 do
			local profile = holding(m, from)
			local session = Rules.newSession(profile)
			local slot = ready(m, profile, session)
			profile.leapWait[index] = if index == 2 then 450 else 120
			local _, loot = Rules.resolveShot(profile, session, slot, constant(0.9), 1000)
			t.eq(loot.arrow, from + index + 1, string.format("%d번에서 %d단계", from, index + 1))
			t.eq(Profile.bestOwned(profile), from + index + 1, "가진 화살")
			local saved = serde.decode("json", serde.encode("json", Profile.pack(profile)))
			local back = Profile.sanitize(saved)
			t.eq(
				{ back.rampage, back.leaps, back.leapWait },
				{ profile.rampage, profile.leaps, profile.leapWait },
				"저장해도 남는다"
			)
			t.near(back.leapPower / profile.leapPower, 1, 1e-9, "힘도 남는다")
			local again = Rules.newSession(back)
			local now = 5000
			for _ = 1, 2000 do
				now += 0.3
				Rules.resolveShot(back, again, math.min(Profile.bestOwned(back), 10), constant(0.9), now)
				if back.rampage == 0 then
					break
				end
			end
			t.eq(back.rampage, 0, "돌아와서 끝까지 쓴다")
			back.rampage = 5
			back.wear = m.Formulas.wearNeed(back.rebirths)
			t.ok(Rules.rebirth(back, again, now), "환생")
			t.eq({ back.rampage, back.leapPower }, { 0, 1 }, "새 판은 처음부터")
			t.eq(back.leaps, profile.leaps, "뛴 횟수는 남는다")
		end
	end
end)

test("뛴 뒤에도 막히지 않는다: 새 성은 다음 성만큼만 단단하게 느껴진다", function(t)
	local m = modules(t)
	local F = m.Formulas
	for from = 1, 117 do
		for to = from + 2, from + 3 do
			local power = F.leapPower(from, to, 1)
			t.ok(power >= 1, "약해지지 않는다")
			t.ok(
				F.hardness(to, 1) / power <= F.hardness(from + 1, 1) * 1.000001 or power == 1,
				string.format("%d번에서 %d번", from, to)
			)
		end
		t.eq(F.leapPower(from, from + 1, 1), 1, "한 단계는 그대로")
	end
end)

test("레벨: 조각 하나가 1, 첫 레벨업은 3분 안, 환생해도 남고, 다 찍은 뒤로는 별 조각", function(t)
	local m = modules(t)
	local Skills, Rules = m.Skills, m.Rules
	t.eq(Skills.need(1), 80, "첫 레벨")
	local profile = m.Profile.new()
	local session = Rules.newSession(profile)
	session.xpAt, session.xpFront = 1000, true
	local function hit(cells, loot, now)
		local result = { kind = Rules.KIND_BOSS, cells = cells, crushed = 0 }
		return Rules.noteXp(profile, session, result, loot, now), result
	end
	local ups, result = hit(5, nil, 1000)
	t.eq({ ups, result.level, result.xp }, { 0, 1, 5 }, "조각 하나가 1, 결과에 실어 보낸다")
	hit(500, nil, 1000)
	t.eq(profile.xp, 60, "한꺼번에 무너져도 주머니에 든 만큼만")
	hit(500, nil, 1000.5)
	t.eq(profile.xp, 63, "주머니는 1초에 6씩 찬다")
	t.eq((hit(0, { golden = true, arrow = 5 }, 1000.5)), 1, "황금 보스와 새 화살 20씩은 주머니 밖")
	t.eq({ profile.level, profile.xp }, { 2, 23 }, "남은 것은 이어진다")
	t.eq(Skills.points(profile), 1, "점수 하나")
	profile.level, profile.xp, profile.frag = 61, 0, 0
	t.eq(Skills.points(profile), 60, "61레벨이면 모두 채운다")
	t.eq(Skills.ALL, 60, "네 갈래 60점")
	t.eq(Skills.gain(profile, Skills.need(61)), 1, "62레벨")
	t.eq({ Skills.points(profile), profile.frag }, { 60, 3 }, "점수 대신 별 조각")
	profile = holding(m, 7)
	profile.level, profile.skills = 9, { fire = 4, luck = 4 }
	profile.wear = m.Formulas.wearNeed(1)
	t.ok(Rules.rebirth(profile, Rules.newSession(profile), 0), "환생")
	t.eq({ profile.level, profile.xp, profile.skills }, { 9, 200, { fire = 4, luck = 4 } }, "레벨과 스킬은 남는다")
end)

-- 그곳에서 seconds 초 동안 쏘아 받은 경험치(1분에).
local function pace(m, n, where, seconds, rebirths)
	local Rules = m.Rules
	local profile = holding(m, n)
	profile.rebirths = rebirths
	local session = Rules.newSession(profile)
	local now, slot, place = 1e6, math.min(n, 10), "castle"
	if where == "low" then
		slot = math.max(1, slot - 3)
	elseif where == "one" then
		slot = 1
	elseif where ~= "front" then
		profile.load.wagon, profile.load.rock = 60, 60
		place = where
		Rules.enterPlace(profile, session, where, now)
	end
	local function total()
		local sum = profile.xp
		for level = 1, profile.level - 1 do
			sum += m.Skills.need(level)
		end
		return sum
	end
	local began = total()
	local step = 1 / m.Formulas.rate(profile)
	local roll = constant(0.99)
	for _ = 1, math.floor(seconds / step) do
		now += step
		local result, loot = Rules.landFinale(profile, session, roll, now)
		if result then
			Rules.noteXp(profile, session, result, loot, now)
		end
		if place == "castle" or m.Layout.fieldUp(place, session.fields[place], now) then
			result, loot = Rules.resolveShot(profile, session, if place == "castle" then slot else 0, roll, now, place)
			Rules.noteXp(profile, session, result, loot, now)
		end
	end
	return (total() - began) * 60 / seconds
end

test(
	"경험치의 빠르기: 어디서 쏘든 1분에 370을 넘지 않고, 낮은 성이 더 빠르지 않고, 막힌 성에서도 굶지 않는다",
	function(t)
		local m = modules(t)
		for _, n in { 5, 8 } do
			for _, rebirths in { 0, 30 } do
				local label = n .. "번 화살, 환생 " .. rebirths .. ": "
				local front = pace(m, n, "front", 600, rebirths)
				for _, where in { "low", "one" } do
					local got = pace(m, n, where, 600, rebirths)
					t.ok(got <= front + 1, label .. where .. " " .. got .. ", 맨 앞 " .. front)
					t.ok(got >= 60, label .. where .. " 굶지 않는다")
				end
				for _, where in { "front", "wagon", "rock" } do
					local got = pace(m, n, where, 600, rebirths)
					t.ok(got >= 60 and got <= 370, label .. where .. " " .. got)
				end
			end
		end
		local stuck = pace(m, 9, "front", 60, 0)
		t.ok(stuck >= 60, "막힌 성 " .. stuck)
	end
)

test("10번 위로 뛰어도 쓰러진 자리에 보통 보스가 다시 선다", function(t)
	local m = modules(t)
	for _, case in { { 8, 3 }, { 9, 2 }, { 9, 3 } } do
		for _, golden in { false, true } do
			local profile = holding(m, case[1])
			profile.leapWait[case[2] - 1] = 1e6
			local session = m.Rules.newSession(profile)
			local slot = ready(m, profile, session)
			if golden then
				session.goldenEnd[slot] = 1100
			end
			local result, loot = nil, nil
			for shot = 1, 40 do
				if loot and loot.arrow > 0 then
					break
				end
				result, loot = m.Rules.resolveShot(profile, session, slot, constant(0.5), 1000 + shot * 0.1, "castle")
			end
			local label = case[1] .. "번에서 " .. case[2] .. "단계" .. (if golden then ", 황금" else "")
			t.eq({ loot.arrow, loot.leap }, { case[1] + case[2], case[2] }, label)
			t.eq(session.bossHp[slot], m.Formulas.bossHp(slot, false), label .. ": 체력이 가득")
			t.eq({ result.nextHp, session.goldenEnd[slot] }, { session.bossHp[slot], 0 }, label .. ": 보통 보스")
			t.eq(m.Rules.stageAt(session, 10), case[1] + case[2], label .. ": 새 성은 10번 자리")
		end
	end
end)

test("별 기록은 제 힘으로 닿은 번호만 적고, 폭주가 남았으면 환생을 권하지 않는다", function(t)
	local m = modules(t)
	local profile = holding(m, 12)
	profile.record, profile.leapt, profile.wear = 7, 3, 1e9
	t.eq(m.Formulas.ownReach(profile, 12), 9, "제 힘으로 9번")
	local ok, _, stars = m.Rules.rebirth(profile, m.Rules.newSession(profile), 1e6)
	t.eq(
		{ ok, stars, profile.record },
		{ true, 12 + 2 * m.Config.Rebirth.recordStars, 9 },
		"별은 번호만큼 + 제 힘의 새 기록 둘"
	)
	t.eq(profile.leapt, 0, "새 판")
	profile = holding(m, 30)
	profile.wear = 1e6
	t.eq(m.Rules.rebirthPays(profile), true, "막혔으면 권한다")
	profile.rampage = 5
	t.eq(m.Rules.rebirthPays(profile), false, "폭주 중에는 권하지 않는다")
end)

test("폭주가 폭풍을 늘리는 것은 새 폭풍으로 알리지 않는다", function(t)
	local sim, client = start(t)
	local entry, m = give(sim, client, 12)
	faceStage(client, 10)
	entry.profile.rampage = 12
	entry.profile.leapPower = 1e9
	resync(sim, entry)
	local CS = client:require("ReplicatedStorage.Client.ClientState")
	local began, hits = 0, 0
	local old = CS.applyHit
	CS.applyHit = function(result)
		local news = old(result)
		began += if news.stormBegan then 1 else 0
		hits += if result.flag then 1 else 0
		return news
	end
	client:keyPress(Enum.KeyCode.T)
	sim:run(14)
	t.ok(hits >= 4, "무너진 수 " .. hits)
	t.ok(began >= 1 and began <= 2, "폭풍이 시작했다고 알린 수 " .. began)
	t.ok(m ~= nil, "모듈")
end)

test("스킬: 차례로 차고, 두 번 눌러도 한 번, 없는 점수로는 못 찍고, 다시 찍기는 무료다", function(t)
	local m = modules(t)
	local Skills = m.Skills
	local profile = m.Profile.new()
	t.eq(Skills.take(profile, "fire", 1), false, "점수가 없다")
	profile.level = 5
	for _, bad in
		{ { "fire", 2 }, { "fire", 0 }, { "none", 1 }, { nil, 1 }, { "fire", "1" }, { "fire", 0 / 0 }, { {}, 1 }, { "fire", 1.5 } }
	do
		t.eq(Skills.take(profile, bad[1], bad[2]), false, "거짓 요청")
	end
	t.eq(Skills.take(profile, "fire", 1), true, "찍는다")
	t.eq(Skills.take(profile, "fire", 1), false, "같은 것을 두 번 눌러도 한 번")
	t.eq(Skills.points(profile), 3, "하나만 썼다")
	t.near(Skills.sum(profile, "rate"), 0.05, 1e-9, "빠른 손 하나")
	Skills.take(profile, "fire", 2)
	Skills.take(profile, "fire", 3)
	Skills.take(profile, "fire", 4)
	t.eq(Skills.big(profile, "fire"), 1, "큰 칸이 열렸다")
	t.eq(m.Formulas.drawnForks(profile, false), m.Formulas.forks(1, false, 0) + 1, "화살이 하나 더 나간다")
	t.eq(Skills.take(profile, "fire", 5), false, "점수를 다 썼다")
	t.eq(Skills.reset(profile), true, "다시 찍기")
	t.eq({ Skills.points(profile), Skills.total(profile) }, { 4, 0 }, "모두 돌려받는다")
	t.eq(Skills.reset(profile), false, "되돌릴 것이 없다")
	t.eq(#m.Config.Skills, 4, "네 갈래")
	for _, branch in m.Config.Skills do
		t.eq(Skills.size(branch), 15, branch.name)
		t.ok(#branch.cells >= 5 and #branch.cells <= 7, "칸은 다섯에서 일곱")
		profile.level = 999
		for n = 1, 15 do
			t.ok(Skills.take(profile, branch.id, n), branch.name .. n)
		end
		t.eq(Skills.take(profile, branch.id, 16), false, "끝")
		t.eq(Skills.nextCell(profile, branch), nil, "다 찼다")
		t.eq(Skills.big(profile, branch.id), 3, "큰 칸 셋")
	end
	t.eq(Skills.look(profile), 3333, "남에게 보이는 숫자")
	t.eq(Skills.bigIn(3201, 1), 1, "연사")
	t.eq(Skills.bigIn(3201, 3), 2, "파괴")
	t.eq(Skills.bigIn("x", 1), 0, "이상한 값")
end)

test("칸에 적힌 숫자와 실제 효과가 같다", function(t)
	local m = modules(t)
	local F, Skills = m.Formulas, m.Skills
	for _, branch in m.Config.Skills do
		local before = setmetatable({}, {
			__index = function()
				return 0
			end,
		})
		for _, cell in branch.cells do
			for key, value in cell.give do
				local said = false
				-- 같은 이름의 칸은 더해지므로, 큰 칸은 앞 칸을 다 찍은 사람이 실제로 얻는 만큼을 적는다
				local real = math.floor(((1 + before[key] + value) / (1 + before[key]) - 1) * 100 + 0.5)
				local forms = { value * 100, value, 1 + value }
				if cell.big and (key == "clone" or key == "fill") then
					forms = { real }
				end
				for _, form in forms do
					local text = string.format("%g", form)
					if string.find(cell.text, text, 1, true) then
						said = true
					end
				end
				t.ok(said, cell.name .. ": 글에 숫자가 있다 - " .. key)
				before[key] += value * cell.ranks
			end
		end
	end
	local function with(skills)
		local profile = holding(m, 6)
		profile.skills = skills
		return profile
	end
	local plain = with({})
	t.near(F.rate(with({ fire = 3 })) / F.rate(plain), 1.15, 1e-9, "빠른 손 셋")
	t.near(F.shotDamage(with({ fire = 4 })) / F.shotDamage(plain), 1.15, 0.01, "한 갈래 더")
	local three = m.Config.Skills[1].cells[7]
	t.near(
		F.shotDamage(with({ fire = 15 })) / F.shotDamage(with({ fire = 14 })),
		1 + tonumber(string.match(three.text, "피해 %+(%d+)%%")) / 100,
		0.006,
		"분신 셋: 찍기 전후의 실제 피해"
	)
	t.ok(string.find(m.Config.Skills[2].cells[5].text, "더 남습니다", 1, true), "남은 비는 앞 칸의 15%에 더해진다")
	t.near(F.critPower(with({ fire = 7 })), F.critPower(plain) + 0.3, 1e-9, "날카로운 촉")
	t.near(F.stormLength(with({ storm = 7 })), F.stormLength(plain) + 2.1, 1e-9, "긴 비")
	t.near(F.stormCharge(with({ storm = 3 })) / F.stormCharge(plain), 1.24, 1e-9, "먹구름")
	t.near(F.goldScale(with({ luck = 3 })) / F.goldScale(plain), 1.24, 1e-9, "금손")
	local base = m.Rules.specialDrop(plain, 6)
	t.near(m.Rules.specialDrop(with({ luck = 14 }), 6).chance / base.chance, 1.15, 1e-9, "화살 부르기")
	t.eq(m.Rules.specialDrop(with({ luck = 14 }), 6).pity, base.pity, "꼭 주는 때는 그대로")
	t.eq(Skills.sum(plain, "gate"), 0, "안 찍으면 아무것도 없다")
end)

test("튀는 돌: 깎인 만큼의 골드도 주어서 보스 하나의 골드는 그대로다", function(t)
	local m = modules(t)
	local Rules = m.Rules
	local function farm(skills)
		local profile = holding(m, 4)
		profile.skills = skills
		local session = Rules.newSession(profile)
		profile.pity[4] = 0
		local now, kills = 1000, 0
		local start = profile.gold
		while kills < 4 do
			now += 0.5
			session.charge = 0
			local hit, loot = Rules.resolveShot(profile, session, 4, constant(0.999), now)
			if loot then
				kills += 1
				t.eq(loot.arrow, 0, "화살은 안 나온다")
				t.near(hit.nextHp, session.bossHp[4], 1e-6, "새 보스의 체력을 알린다")
			end
			if kills == 3 and loot then
				start = profile.gold
			end
		end
		return profile.gold - start, session
	end
	local plain = farm({})
	local chipped, session = farm({ crush = 4 })
	t.near(chipped, plain, 3, "골드의 합")
	t.near(session.bossHp[4], m.Formulas.bossHp(4, false) * 0.85, 1, "15% 깎여 나온다")
end)

test("쌍둥이 한 방은 두 번만, 폭풍은 잇따라 셋까지, 줄줄이 무너지기는 다음 보스 하나만", function(t)
	local m = modules(t)
	local Rules = m.Rules
	local profile = holding(m, 20)
	profile.skills = { crush = 8 }
	profile.gates[10] = true
	local session = Rules.newSession(profile)
	session.charge = 1
	local roll = constant(0.999)
	local hit = Rules.resolveShot(profile, session, 10, roll, 1000)
	t.ok(hit.stormEnd > 0, "폭풍이 시작됐다")
	local now = hit.stormEnd + 0.1
	hit = Rules.resolveShot(profile, session, 10, roll, now)
	t.ok(hit.incoming, "큰 한 방이 떨어진다")
	local first = session.finale.damage
	local landed = {}
	for _ = 1, 40 do
		now += 0.1
		local result = Rules.landFinale(profile, session, roll, now)
		if result then
			table.insert(landed, result)
			if session.finale then
				t.near(session.finale.damage / first, 0.6, 0.01, "둘째는 60%")
			end
		end
	end
	t.eq(#landed, 2, "두 번 떨어진다")
	t.eq({ landed[1].again == true, landed[2].again == true }, { true, false }, "둘째는 또 부르지 않는다")

	profile.skills = { storm = 15 }
	local chained = 0
	local always = constant(0)
	now = 2000
	session.charge, session.finale = 1, nil
	for _ = 1, 6 do
		hit = Rules.resolveShot(profile, session, 10, always, now)
		if hit.stormEnd <= now then
			break
		end
		now = hit.stormEnd + 0.1
		hit = Rules.resolveShot(profile, session, 10, always, now)
		session.finale = nil
		if not hit.chain then
			break
		end
		chained += 1
		now += 1
	end
	t.eq(chained, 3, "잇따라 셋까지")

	-- 앞의 성(화살이 안 나오는 곳)에서 쓰러뜨려 옆 성을 덮친다
	profile = holding(m, 6)
	profile.skills = { crush = 15 }
	session = Rules.newSession(profile)
	session.bossHp[4] = 1
	hit = Rules.resolveShot(profile, session, 4, constant(0.2), 3000)
	t.eq({ hit.topple, session.topple }, { true, 4 }, "25%에 걸렸다")
	session.bossHp[6] = m.Formulas.bossHp(6, false)
	t.eq(Rules.resolveShot(profile, session, 6, constant(0.999), 3000.5).flag, false, "다른 성의 보스에게 쓸 수는 없다")
	t.eq(Rules.resolveShot(profile, session, 4, constant(0.999), 3001).flag, true, "한 방에 쓰러진다")
	t.eq(session.topple, 0, "하나뿐이다")
end)

test("뛰어서 앞선 기록은 시작 화살을 높이지 않는다: 환생 뒤 쏟아지는 새 화살이 줄지 않게", function(t)
	local m = modules(t)
	local Rules, F = m.Rules, m.Formulas
	local profile = holding(m, 30)
	profile.starLv.start = 999
	local before = F.startArrow(profile)
	profile.leapWait[2] = m.Config.Leap.threeMost
	while Rules.rollLoot(profile, 30, constant(0.5)).arrow == 0 do
	end
	t.eq({ profile.best, profile.leapt, profile.lead }, { 33, 2, 2 }, "3단계를 뛰어 2만큼 앞섰다")
	t.eq(F.startArrow(profile), before + 1, "한 단계 오른 것과 같다")
	profile.rampage = 5
	while Rules.rollLoot(profile, 33, constant(0.5)).arrow == 0 do
	end
	t.eq({ profile.best, profile.lead }, { 34, 3 }, "폭주가 준 화살도 뺀다")
	t.eq(F.startArrow(profile), before + 1, "그대로다")
	local back = m.Profile.sanitize(m.Profile.pack(profile))
	t.eq({ back.leapt, back.lead }, { 3, 3 }, "저장해도 남는다")
	back.wear = 1e9
	t.eq((Rules.rebirth(back, Rules.newSession(back), 1000)), true, "환생")
	t.eq(back.leapt, 0, "새 판은 0부터")
end)

test("뛴 판에서도 보통 천장으로 얻은 화살은 제 힘이다: 앞당긴 보장만 뺀다", function(t)
	local m = modules(t)
	local Rules = m.Rules
	local never = constant(0.9999)
	local profile = holding(m, 5)
	profile.leapt = 2
	profile.pity[5] = m.Formulas.stageDef(5).pity - 1
	local loot = Rules.rollLoot(profile, 5, never)
	t.eq({ loot.arrow, loot.guaranteed, profile.leapt }, { 6, true, 2 }, "5번 성의 천장")
	for _, case in { { 160, 3 }, { 560, 2 } } do
		profile = holding(m, 15)
		profile.leapt, profile.tierAt = 2, 0
		for _ = 1, case[1] do
			Rules.wear(profile, 1)
		end
		loot = Rules.rollLoot(profile, 15, never)
		t.eq({ loot.arrow, profile.leapt }, { 16, case[2] }, case[1] .. "초 만의 보장")
	end
	-- 깊은 성의 마릿수 천장도 제 힘이다
	profile = holding(m, 15)
	profile.leapt, profile.tierPity = 2, m.Formulas.stageDef(15).pity - 1
	loot = Rules.rollLoot(profile, 15, never)
	t.eq({ loot.arrow, profile.leapt }, { 16, 2 }, "깊은 성의 마릿수 천장")
end)

test("3번 성을 뛰어넘어 열린 마차 길도 첫 차는 황금 기차다", function(t)
	local m = modules(t)
	local Rules = m.Rules
	for _, index in { 1, 2 } do
		local profile = holding(m, 2)
		local session = Rules.newSession(profile)
		local slot = ready(m, profile, session)
		t.eq(Rules.placeOpen(profile, "wagon"), false, "아직 닫혀 있다")
		profile.load.wagon = 0
		profile.leapWait[index] = if index == 2 then m.Config.Leap.threeMost else m.Config.Leap.twoMost
		local _, loot = Rules.resolveShot(profile, session, slot, constant(0.9), 1000)
		t.eq(loot.arrow, 3 + index, "뛰었다")
		t.ok(Rules.enterPlace(profile, session, "wagon", 1005), "마차 길로 간다")
		t.eq(profile.load.wagon >= m.Config.Field.wagon.load - 1, true, "짐이 가득하다")
		t.eq(session.fields.wagon.train, true, "첫 차는 기차")
	end
end)

test("10번 자리에서 뛰면 폭주는 뛰는 그림이 끝난 뒤에 시작하고, 수는 그대로다", function(t)
	local m = modules(t)
	local Rules = m.Rules
	for steps = 2, 3 do
		local profile = holding(m, 12)
		local session = Rules.newSession(profile)
		local slot = ready(m, profile, session)
		profile.leapWait[steps - 1] = if steps == 3 then m.Config.Leap.threeMost else m.Config.Leap.twoMost
		Rules.resolveShot(profile, session, slot, constant(0.9), 1000)
		local falls, first, hits = profile.rampage, nil, 0
		t.ok(falls > 0, "폭주가 걸렸다")
		for index = 1, 80 do
			local now = 1000 + index * 0.1
			local result = Rules.resolveShot(profile, session, 10, constant(0.9), now)
			if profile.rampage < falls then
				first = now - 1000
				break
			end
			hits += if result.damage > 0 then 1 else 0
		end
		local show = m.Config.Leap.show[steps]
		t.ok(first and first >= show - 1e-6 and first <= show + 0.11, steps .. "단계: 첫 폭주 " .. tostring(first))
		t.ok(hits >= math.floor(show / 0.1) - 1, "그동안에도 화살은 맞는다 " .. hits)
		t.eq(profile.rampage, falls - 1, "하나씩 센다")
	end
end)

test("4판 저장은 그대로 읽히고 1레벨에서 시작한다. 이상한 값은 바로잡는다", function(t)
	local m = modules(t)
	local Profile = m.Profile
	local old = Profile.pack(holding(m, 30))
	old.v = 4
	for _, key in { "level", "xp", "skills", "leapWait", "leaps", "leapPower", "rampage" } do
		old[key] = nil
	end
	old = serde.decode("json", serde.encode("json", old))
	local p = Profile.sanitize(old)
	t.eq(p.v, 5, "새 판")
	t.eq(
		{ p.level, p.xp, p.skills, p.leapWait, p.leaps, p.leapPower, p.rampage },
		{ 1, 0, {}, { 0, 0 }, { 0, 0 }, 1, 0 },
		"새 자료의 처음 값"
	)
	local fresh = Profile.pack(p)
	for key, value in old do
		if key ~= "v" and key ~= "peak" then
			t.eq(fresh[key], value, "그대로 " .. key)
		end
	end
	local bad = Profile.sanitize({
		v = 5,
		level = 3,
		xp = 1e9,
		skills = { fire = 99, storm = -3, hack = 5, luck = "7" },
		leapPower = -5,
		rampage = 1e9,
		leaps = "x",
		leapWait = { "a", 0 / 0 },
	})
	t.eq(bad.skills, {}, "레벨보다 많이 준 점수는 되돌린다")
	t.ok(bad.xp < m.Skills.need(3), "경험치는 다음 레벨을 넘지 않는다")
	t.eq(bad.leapPower, 1, "힘은 1보다 작지 않다")
	t.ok(bad.rampage <= 17, "폭주의 끝")
	t.eq({ bad.leaps, bad.leapWait }, { { 0, 0 }, { 0, 0 } }, "이상한 수")
	t.eq(Profile.sanitize({ v = 5, level = 9, skills = { fire = 3, luck = 5 } }).skills, { fire = 3, luck = 5 }, "맞는 것은 그대로")
end)

test("화면: 레벨이 오르면 쏘기를 멈추지 않고 알리고, 단추로 찍고, 되돌린다", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	faceStage(client, 1)
	t.eq(client:find(HUD .. "SkillButton").Visible, false, "1레벨에는 단추가 없다")
	entry.profile.xp = 78
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			return client:state().profile.level == 2
		end, 15),
		"조각을 부수면 레벨이 오른다"
	)
	sim:run(0.4)
	t.ok(overhead(client, "레벨 2!"), "머리 위에 뜬다")
	t.eq(client:find(HUD .. "SkillButton").Visible, true, "단추가 나타난다")
	t.ok(client:text(HUD .. "SkillButton.Label"):find("스킬 1점!", 1, true) ~= nil, "점수가 적힌다")
	local shots = 0
	sim.engine:signalFor(sim.server.remotes.Shoot, "OnServerEvent"):Connect(function()
		shots += 1
	end)
	client:keyPress(Enum.KeyCode.Q)
	t.eq(client:find(HUD .. "SkillPanel").Visible, true, "창이 열린다")
	sim:run(2)
	t.ok(shots >= 2, "창이 열려 있어도 계속 쏜다 " .. shots)
	local take = PANEL .. "Branch_storm.Take"
	t.eq(client:text(take), "찍기", "누를 수 있다")
	t.eq(client:text(PANEL .. "Branch_storm.NextName"), "먹구름", "다음 칸의 이름")
	client:click(take)
	client:click(take) -- 답이 오기 전에 한 번 더
	sim:run(0.5)
	t.eq(entry.profile.skills, { storm = 1 }, "한 번만 찍힌다")
	t.ok(client:text(PANEL .. "Branch_storm.Title"):find("1/15", 1, true) ~= nil, "화면도 안다")
	t.ok(client:text(PANEL .. "Foot"):find("1/60", 1, true) ~= nil, "뛰기의 확률을 보인다")
	client:click(PANEL .. "Reset")
	sim:run(0.2)
	t.eq(entry.profile.skills, { storm = 1 }, "한 번은 물어본다")
	client:click(PANEL .. "Reset")
	sim:run(0.5)
	t.eq(entry.profile.skills, {}, "모두 되돌린다")
	act(sim, client, "Skill", { "fire", 5 })
	act(sim, client, "Skill", "fire")
	act(sim, client, "Skill", { { "fire" }, { 1 } })
	act(sim, client, "Skill", nil)
	t.eq(entry.profile.skills, {}, "거짓 신호는 버린다")
	t.eq(entry.levelStat.Value, entry.profile.level, "순위표의 레벨")
	client:mouseUp()
	t.eq(#sim:errors(), 0, "오류가 없다")
end, 6)

-- 낱말 단위로 줄을 바꿀 때의 줄 수(한글은 글자 크기의 0.92배로 어림).
local function linesOf(text, size, room)
	local function long(word)
		local sum = 0
		for _, code in utf8.codes(word) do
			sum += if code > 0x1100 then 0.92 else 0.6
		end
		return sum * size
	end
	local lines, at = 1, 0
	for word in string.gmatch(text, "%S+") do
		local wide = long(word)
		if at > 0 and at + 0.28 * size + wide > room then
			lines, at = lines + 1, 0
		end
		at += (if at > 0 then 0.28 * size else 0) + wide
	end
	return lines
end

test("강화 창과 알림: 휴대전화에서 글자가 11픽셀 이상이고 잘리지 않는다", function(t)
	for _, view in { { 568, 320 }, { 667, 375 }, { 844, 390 }, { 1024, 768 } } do
		local size = R.Vector2.new(view[1], view[2])
		local sim, client = start(t, { client = { touch = true, viewport = size } })
		sim:run(6.5)
		local scale = client:find("ArrowHud.Root"):FindFirstChildOfClass("UIScale").Scale
		for _, n in { 1, 9, 117 } do
			local entry, m = give(sim, client, n)
			local p = entry.profile
			p.gold, p.crystals = 123456789, 123456
			p.speedLv, p.critLv, p.powerLv, p.magnetLv = 9, 9, 120, 120
			p.stormLv, p.blastLv, p.eyeLv, p.finaleLv = 5, 120, 120, 3
			for tier = 1, 10 do
				p.enh[tier], p.mats[tier] = 9, 12345
			end
			if n == 1 then
				p.speedLv, p.critLv, p.powerLv, p.magnetLv, p.stormLv = 0, 0, 0, 0, 0
			end
			resync(sim, entry)
			client:click(HUD .. "ArrowCard.UpgradeButton")
			sim:run(0.4)
			local window = client:find(HUD .. "UpgradePanel")
			t.eq(window.Visible, true, "열린다")
			local label = string.format("%dx%d, %d번: ", view[1], view[2], n)
			local wide = window.Size.X.Offset - 28
			local function check(item, room)
				if not item.Visible or item.Text == "" then
					return
				end
				t.ok(item.TextSize * scale >= 11, label .. item.Name .. " 크기 " .. item.TextSize * scale)
				local long = 0
				for _, code in utf8.codes(item.Text) do
					long += (if code > 0x1100 then 0.92 elseif code == 0x20 then 0.28 else 0.6) * item.TextSize
				end
				t.ok(long <= room, string.format("%s%s %d/%d %s", label, item.Name, long, room, item.Text))
			end
			for _, name in { "Title", "BuyAll", "ToSkins", "Gold", "Close" } do
				local item = window:FindFirstChild(name)
				check(item, if name == "Title" then 76 else item.Size.X.Offset)
			end
			local gold = window:FindFirstChild("Gold")
			local left = window.Size.X.Offset + gold.Position.X.Offset - gold.Size.X.Offset
			local skins = window:FindFirstChild("ToSkins")
			t.ok(left >= skins.Position.X.Offset + skins.Size.X.Offset, label .. "골드와 단추가 안 겹친다")
			local seen = 0
			for _, row in window:FindFirstChild("List"):GetChildren() do
				if row:IsA("Frame") and row.Visible then
					seen += 1
					for _, item in row:GetChildren() do
						if item:IsA("TextLabel") or item:IsA("TextButton") then
							check(item, item.Size.X.Offset + item.Size.X.Scale * (wide + row.Size.X.Offset))
						end
					end
					local cost = row:FindFirstChild("Cost")
					t.ok(cost.Position.Y.Offset + cost.Size.Y.Offset <= row.Size.Y.Offset, label .. "값이 줄 안에")
				end
			end
			t.ok(seen >= 10, "줄 " .. seen)
			client:click(HUD .. "UpgradePanel.Close")
			sim:run(0.2)
			t.ok(m ~= nil, "모듈")
		end
		local Hud = client:require("ReplicatedStorage.Client.Hud")
		Hud.toast("스킬을 하나 찍을 수 있습니다! 쏘면서 골라도 됩니다", nil, 5)
		local toast
		for _, item in client:find(HUD .. "Toasts"):GetChildren() do
			if item.Name == "Toast" and string.find(item.Text, "스킬을 하나", 1, true) then
				toast = item
			end
		end
		t.ok(toast and toast.TextSize * scale >= 11, "알림의 글자")
		local room = client:find(HUD .. "Toasts").Size
		local lines = linesOf(toast.Text, toast.TextSize, room.X.Offset - 20)
		t.ok(toast.Size.Y.Offset >= lines * toast.TextSize, "알림의 높이 " .. toast.Size.Y.Offset)
		t.ok(toast.Size.Y.Offset <= room.Y.Offset, "알림 자리 안")
		sim:run(4)
		t.ok(toast.Parent ~= nil, "4초 뒤에도 읽을 수 있다")
		t.eq(#sim:errors(), 0, "오류가 없다")
	end
end, 20)

test("컴퓨터의 작은 창에서도 스킬 단추가 다른 단추를 덮지 않는다", function(t)
	for _, view in { { 640, 480 }, { 800, 600 }, { 1024, 768 }, { 1280, 720 } } do
		local sim, client = start(t, { client = { viewport = R.Vector2.new(view[1], view[2]) } })
		local entry = give(sim, client, 6)
		entry.profile.level = 5
		resync(sim, entry)
		sim:run(0.5)
		local function rect(name)
			local item = client:find(HUD .. name)
			t.eq(item.Visible, true, name)
			local wrapped = sim.engine:wrap(item)
			local at, long = wrapped.AbsolutePosition, wrapped.AbsoluteSize
			return { at.X, at.Y, at.X + long.X, at.Y + long.Y }
		end
		local skill = rect("SkillButton")
		for _, name in { "RebirthButton", "AutoButton", "ArrowCard" } do
			local other = rect(name)
			local cross = math.min(skill[3], other[3]) - math.max(skill[1], other[1]) > 0.5
				and math.min(skill[4], other[4]) - math.max(skill[2], other[2]) > 0.5
			t.eq(cross, false, view[1] .. "x" .. view[2] .. " " .. name)
		end
	end
end, 5)

test(
	"스킬 창: 휴대전화에서 발사 단추가 아무것도 안 덮고, 글자가 11픽셀 이상이고, 가장 긴 글도 들어간다",
	function(t)
		for _, view in { { 568, 320 }, { 667, 375 }, { 740, 360 }, { 812, 375 }, { 1024, 768 }, { 1280, 720 } } do
			local size = R.Vector2.new(view[1], view[2])
			local touch = size.X < 1200
			local sim, client = start(t, { client = { touch = touch, viewport = size } })
			local entry = entryOf(sim, client)
			local m = modules(t)
			entry.profile.level = 30
			resync(sim, entry)
			sim:run(6.5) -- 발사 단추가 마지막으로 자리를 잡은 뒤
			local root = client:find("ArrowHud.Root")
			local scale = root:FindFirstChildOfClass("UIScale").Scale
			local label = size.X .. "x" .. size.Y .. " "
			local function rect(item, unscaled)
				local wrapped = sim.engine:wrap(item)
				local k = if unscaled then 1 else scale
				local at, long = wrapped.AbsolutePosition * k, wrapped.AbsoluteSize * k
				return { at.X, at.Y, at.X + long.X, at.Y + long.Y }
			end
			local function cross(a, b)
				return math.min(a[3], b[3]) - math.max(a[1], b[1]) > 0.5 and math.min(a[4], b[4]) - math.max(a[2], b[2]) > 0.5
			end
			local fire = touch and rect(client:find("ArrowHud.FireButton"), true)
			if touch then
				t.eq(cross(rect(client:find(HUD .. "SkillButton")), fire), false, label .. "단추와 발사")
				t.ok(client:click(HUD .. "ArrowCard.UpgradeButton"), "강화 창")
				sim:run(0.3)
				t.ok(rect(client:find(HUD .. "UpgradePanel"))[3] <= fire[1] - 3, label .. "강화 창도 발사 단추의 왼쪽")
				client:click(HUD .. "UpgradePanel.Close")
				sim:run(0.2)
			end
			t.ok(client:click(HUD .. "SkillButton"), "단추를 누른다")
			sim:run(0.3)
			local window = client:find(HUD .. "SkillPanel")
			t.eq(window.Visible, true, "열린다")
			local box = rect(window)
			t.ok(box[1] >= 0 and box[2] >= 0 and box[3] <= size.X and box[4] <= size.Y - Sim.Engine.TOPBAR_INSET, label .. "화면 안")
			if touch then
				t.ok(box[3] <= fire[1] - 3, label .. "발사 단추의 왼쪽")
				for _, item in window:GetDescendants() do
					if item:IsA("TextLabel") or item:IsA("TextButton") then
						local hidden = not item.Visible or item.Text == ""
						t.ok(hidden or item.TextSize * scale >= 11, label .. "글자 " .. item.Name)
					end
				end
				for _, name in { "Points", "Foot", "Reset" } do
					local item = window:FindFirstChild(name)
					t.eq(linesOf(item.Text, item.TextSize, item.Size.X.Offset + item.Size.X.Scale * window.Size.X.Offset), 1, label .. name)
				end
			end
			for _, branch in m.Config.Skills do
				local pillar = window:FindFirstChild("Branch_" .. branch.id)
				local take, text, name = pillar:FindFirstChild("Take"), pillar:FindFirstChild("NextText"), pillar:FindFirstChild("NextName")
				local a, b, c, d = rect(take), rect(text), rect(name), rect(pillar:FindFirstChild("Cell7"))
				t.ok(not touch or (a[4] - a[2] >= 43.5 and a[3] - a[1] >= 43.5), label .. "44픽셀")
				t.eq(
					{ cross(a, b), cross(a, c), cross(b, c), cross(c, d) },
					{ false, false, false, false },
					label .. branch.id .. " 겹치지 않는다"
				)
				t.ok(a[4] <= rect(pillar)[4] and b[4] <= rect(pillar)[4], label .. "기둥 안")
				for _, cell in branch.cells do
					local lines = linesOf(cell.text, text.TextSize, text.Size.X.Offset + text.Size.X.Scale * pillar.Size.X.Offset)
					t.ok(lines * text.TextSize * 1.15 * scale <= b[4] - b[2] + 1, string.format("%s%s: %d줄", label, cell.name, lines))
					local long = linesOf("★ " .. cell.name, name.TextSize, name.Size.X.Offset + name.Size.X.Scale * pillar.Size.X.Offset)
					t.eq(long, 1, label .. cell.name)
				end
			end
			if touch then
				for _, branch in m.Config.Skills do
					t.ok(client:click(PANEL .. "Branch_" .. branch.id .. ".Take"), "찍기")
					sim:run(0.3)
				end
				t.eq(entry.profile.skills, { fire = 1, storm = 1, crush = 1, luck = 1 }, label .. "넷 다 찍힌다")
			end
			t.eq(#sim:errors(), 0, "오류가 없다")
		end
	end,
	6
)

test("화면: 3단계를 뛰면 차례로 오르고, 모두에게 알리고, 폭주가 이어지고, 이름에 남는다", function(t)
	local sim, client = start(t)
	local other = sim:addClient({})
	sim:runUntil(function()
		return other:state() ~= nil
	end, 20)
	local entry, m = give(sim, client, 12)
	faceStage(client, 10)
	sim:run(0.5)
	client:keyPress(Enum.KeyCode.T) -- 계속 쏘기: 문과 보스를 저절로 겨눈다
	entry.profile.leapWait[2] = 450
	entry.profile.gates[10] = true
	entry.session.bossHp[10] = 1
	m.Rules.nextIsSure(entry.profile)
	resync(sim, entry)
	local texts = {}
	t.ok(
		sim:runUntil(function()
			return entry.profile.tier == 15
		end, 8),
		"12번에서 15번으로"
	)
	local told = false
	for _ = 1, 40 do
		sim:run(0.1)
		for _, text in { "1단계!", "2단계!", "3단계!", "3단계 뛰었다! 15." } do
			texts[text] = texts[text] or client:sees(text) or overhead(client, text)
		end
		told = told or other:sees("3단계를 한 번에 뛰어 15번")
	end
	t.eq(
		texts,
		{ ["1단계!"] = true, ["2단계!"] = true, ["3단계!"] = true, ["3단계 뛰었다! 15."] = true },
		"한 단계씩 보인다"
	)
	t.ok(told, "다른 사람에게도 알린다")
	t.ok(client:text(HUD .. "Storm.Label"):find("폭주!", 1, true) ~= nil, "남은 수가 적힌다")
	t.ok(
		sim:runUntil(function()
			return entry.profile.rampage == 0
		end, 60),
		"끝까지 무너진다"
	)
	sim:run(3)
	-- 폭주로 잡은 보스도 확률로 새 화살을 주므로 15번을 넘을 수 있다
	t.ok(entry.session.deep >= 15, "15번 성에 닿았다 " .. entry.session.deep)
	t.eq(entry.session.deep, m.Profile.bestOwned(entry.profile), "가장 높은 성에 선다")
	local humanoid = client.serverPlayer.Character:FindFirstChildOfClass("Humanoid")
	t.ok(humanoid.DisplayName:find("3단계 1번", 1, true) ~= nil, "이름표에 남는다: " .. humanoid.DisplayName)
	t.eq(#sim:errors(), 0, "오류가 없다")
end, 10)

test("길가에서 뛰면 지나친 성이 눈앞에서 차례로 무너지고, 가까이 온 환생에도 탈이 없다", function(t)
	local sim, client = start(t)
	local entry, m = give(sim, client, 5)
	local Rubble = client:require("ReplicatedStorage.Client.Rubble")
	faceStage(client, 5)
	sim:run(1)
	entry.profile.leapWait[2] = 450
	entry.profile.gates[5] = true
	entry.session.bossHp[5] = 1
	m.Rules.nextIsSure(entry.profile)
	resync(sim, entry)
	client:keyPress(Enum.KeyCode.T)
	t.ok(
		sim:runUntil(function()
			return entry.profile.best == 8
		end, 8),
		"5번에서 8번으로"
	)
	sim:run(4.5)
	t.eq(Rubble.isRuined(6), true, "보이는 옆 성(6번)이 무너졌다")
	entry.profile.wear = m.Formulas.wearNeed(entry.profile.rebirths)
	entry.profile.leapWait[2] = 0
	act(sim, client, "Rebirth")
	sim:run(8)
	t.eq(entry.profile.rampage, 0, "새 판에는 폭주가 없다")
	t.eq(#sim:errors(), 0, "오류가 없다")
end, 10)

test("먹구름: 찰수록 커지고, 반을 넘으면 화살촉이 나오고, 파트 수에 한도가 있다", function(t)
	local sim, client = start(t)
	local entry = give(sim, client, 12)
	local SkillFx = client:require("ReplicatedStorage.Client.SkillFx")
	local me = sim.engine:wrap(client.player)
	faceStage(client, 10)
	local sizes = {}
	for index, charge in { 0, 0.3, 0.7, 0.99 } do
		entry.session.charge = charge
		resync(sim, entry)
		sim:run(1.5)
		local size, tips = SkillFx.cloud()
		sizes[index] = { size = size, tips = tips }
	end
	t.ok(sizes[1].size < 0.1, "비었으면 없다")
	t.ok(sizes[2].size > sizes[1].size and sizes[3].size > sizes[2].size and sizes[4].size > sizes[3].size, "점점 커진다")
	t.eq({ sizes[2].tips, sizes[4].tips }, { 0, 6 }, "화살촉")
	t.ok(sizes[3].tips > 0 and sizes[3].tips < 6, "하나씩 나온다")
	entry.profile.level = 61
	entry.profile.skills = { fire = 15, storm = 15, crush = 15, luck = 15 }
	resync(sim, entry)
	sim:run(1)
	t.eq(SkillFx.count(me), SkillFx.PARTS, "가장 많을 때")
	t.eq(client.serverPlayer:GetAttribute("SkillLook"), 3333, "남에게도 보인다")
	client:mouseDown()
	sim:run(25)
	client:mouseUp()
	entry.profile.skills = {}
	resync(sim, entry)
	sim:run(1)
	t.ok(SkillFx.count(me) <= 11, "되돌리면 구름만 남는다")
	t.eq(#sim:errors(), 0, "오류가 없다")
end, 10)

test("남의 분신은 가까운 몇 사람만 그리고, 멀어지면 치운다", function(t)
	local sim, client = start(t)
	local other = sim:addClient({})
	sim:runUntil(function()
		return other:state() ~= nil
	end, 20)
	local entry = give(sim, other, 12)
	entry.profile.level, entry.profile.skills = 61, { fire = 15, storm = 8, luck = 8 }
	resync(sim, entry)
	faceStage(client, 10)
	faceStage(other, 10)
	other:mouseDown()
	sim:run(3)
	local SkillFx = client:require("ReplicatedStorage.Client.SkillFx")
	local seen = 0
	for _, player in client.world.dm:GetService("Players"):GetChildren() do
		if player ~= client.player then
			seen = SkillFx.count(sim.engine:wrap(player))
		end
	end
	t.eq(seen, 21 + 8 + 5, "분신 셋, 얼굴 있는 구름, 클로버")
	other:mouseUp()
	faceStage(other, 1)
	sim:run(1)
	local folder = client:require("ReplicatedStorage.Client.ArrowFx").folder():FindFirstChild("SkillFx")
	t.eq(Bot.countChildren(folder, "Clone"), 0, "치웠다")
	t.eq(#sim:errors(), 0, "오류가 없다")
end, 6)
