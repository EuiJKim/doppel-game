-- 규칙과 계산만 따로 확인한다(화면, 통신 없이). 모듈은 빌드된 장소 파일에서 읽어 온다.

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test

-- 서버 세계만 만들어 공용 모듈을 불러온다(스크립트는 돌리지 않는다).
local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local function load(name)
		return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return {
		Config = load("Config"),
		Formulas = load("Formulas"),
		Korean = load("Korean"),
		Layout = load("Layout"),
		Profile = load("Profile"),
		Rules = load("Rules"),
		Theme = load("Theme"),
		Signal = load("Signal"),
	},
		sim
end

-- 미리 정한 수열을 차례로 돌려주는 주사위.
local function dice(values)
	local index = 0
	return function()
		index += 1
		local value = values[index]
		assert(value ~= nil, "주사위 값이 모자란다(" .. index .. "번째)")
		return value
	end
end

local function constant(value)
	return function()
		return value
	end
end

-- 앞 칸만 적고 나머지 성은 같은 값으로 채운 배열.
local function fill(head, rest)
	local list = table.clone(head)
	for i = #head + 1, 10 do
		list[i] = rest
	end
	return list
end

-- 폭풍과 황금 보스가 끼어들지 않는 세션(한 발의 피해만 볼 때).
local function plainSession(m, profile)
	local session = m.Rules.newSession(profile)
	session.charge = -1e9
	session.goldenStreak = -1e9
	return session
end

Check.group("규칙과 계산")

test("설정값이 서로 맞는다", function(t)
	local m = modules(t)
	local Config, Theme = m.Config, m.Theme
	t.eq(#Config.Arrows, Config.TIERS, "화살 종류 수")
	t.eq(#Config.Stages, Config.TIERS, "성 개수")
	t.eq(#Theme.Arrows, Config.TIERS, "화살 색 수")
	t.eq(#Theme.Stages, Config.TIERS, "성 색 수")
	t.eq(#Theme.Mats, Config.TIERS, "재료 색 수")
	for i = 1, Config.TIERS do
		local arrow, stage = Config.Arrows[i], Config.Stages[i]
		t.ok(arrow.name ~= "" and arrow.matName ~= "" and arrow.short ~= "", "화살 이름 " .. i)
		t.ok(stage.gateName ~= "" and stage.bossName ~= "", "성 이름 " .. i)
		t.ok(stage.dropChance > 0 and stage.dropChance <= 1, "드롭 확률 범위 " .. i)
		t.ok(stage.pity >= 0 and stage.pity % 1 == 0, "천장은 0 이상의 정수 " .. i)
		t.ok(stage.matMin >= 1 and stage.matMax >= stage.matMin, "재료 개수 범위 " .. i)
		t.ok(arrow.forks >= 1 and arrow.forks % 1 == 0, "갈래 수는 1 이상의 정수 " .. i)
		t.ok(stage.gateCells >= 1 and stage.armorCells >= 1, "조각 수 " .. i)
		t.ok(stage.gold >= stage.gateCells, "성문 조각마다 1골드 이상 나온다 " .. i)
		t.ok(math.floor(stage.gold / 2) >= stage.armorCells, "갑옷 조각마다 1골드 이상 나온다 " .. i)
		t.ok(stage.gateHp > 0 and stage.bossHp > 0 and stage.gold > 0, "체력과 골드 " .. i)
		t.ok(stage.bossH < stage.gateH, "보스가 성문보다 작아야 문으로 나올 수 있다 " .. i)
		t.ok(stage.gateH < stage.wallH and stage.wallH < stage.towerH, "성문 < 성벽 < 탑 " .. i)
		t.ok(stage.gateW + 2 * stage.towerW + 8 <= stage.castleW, "성 폭 안에 문과 탑이 들어간다 " .. i)
		if i > 1 then
			local prevArrow, prevStage = Config.Arrows[i - 1], Config.Stages[i - 1]
			t.ok(arrow.damage > prevArrow.damage, "화살은 뒤로 갈수록 세다 " .. i)
			t.ok(arrow.forks >= prevArrow.forks, "갈래는 줄지 않는다 " .. i)
			t.ok(stage.gateHp > prevStage.gateHp and stage.bossHp > prevStage.bossHp, "성은 뒤로 갈수록 단단하다 " .. i)
			t.ok(stage.gold > prevStage.gold, "골드는 뒤로 갈수록 많다 " .. i)
			-- 마지막 성은 화살이 아니라 꼬리를 주므로 따로 정한다.
			t.ok(i == Config.TIERS or stage.dropChance <= prevStage.dropChance, "뒤로 갈수록 드롭이 귀하다 " .. i)
			-- 새 화살(강화 0)이 이전 화살(최고 강화)보다 세야 "바로 바꿔 드는" 규칙이 옳다.
			t.ok(
				m.Formulas.arrowDamage(i, 0) > m.Formulas.arrowDamage(i - 1, Config.Enhance.maxLevel),
				"새 화살 > 이전 화살 최고 강화 " .. i
			)
		end
	end
	local ids = {}
	local bossSkins = 0
	for _, skin in Config.Skins do
		t.ok(ids[skin.id] == nil, "스킨 id 중복 없음 " .. skin.id)
		ids[skin.id] = true
		t.ok(skin.source == "free" or skin.source == "boss" or skin.source == "pass", "스킨 출처 " .. skin.id)
		t.ok(Theme.Skins[skin.id] ~= nil, "스킨 색 정의 " .. skin.id)
		if skin.source == "boss" then
			bossSkins += 1
		end
	end
	t.ok(ids.default, "기본 스킨이 있다")
	for _, def in Config.BossSkins do
		t.ok(ids[def.id], "보스 스킨이 목록에 있다 " .. def.id)
		t.ok(def.stage >= 1 and def.stage <= Config.TIERS, "보스 스킨의 성 " .. def.id)
		t.ok(def.chance > 0 and def.pity > 0, "보스 스킨의 확률과 천장 " .. def.id)
	end
	t.eq(bossSkins, 2, "보스가 주는 스킨은 둘(불씨, 별똥별)")
	t.eq(#Config.BossSkins, bossSkins, "보스 스킨마다 떨어뜨리는 보스가 있다")
	t.ok(Config.AUTOSAVE_SECONDS >= 30, "자동 저장 간격은 너무 짧지 않게")
end)

test("피해·비용·속도 계산", function(t)
	local m = modules(t)
	local F, Config = m.Formulas, m.Config
	t.eq(F.arrowDamage(1, 0), 10, "나무 화살 기본 피해")
	t.eq(F.arrowDamage(1, 5), 20, "나무 화살 5강(+100%)")
	t.eq(F.arrowDamage(1, 10), 30, "나무 화살 10강(3배)")
	t.eq(F.arrowDamage(5, 10), 7680, "통나무 10강")
	t.eq(F.arrowDamage(10, 10), 7864320, "달 10강")
	t.eq(F.arrowDamage(11, 0), 0, "없는 화살")
	t.eq(F.attackSpeed(0), 2, "기본 공격 속도")
	t.eq(F.attackSpeed(Config.Speed.maxLevel), 8, "최고 공격 속도")
	t.near(F.critChance(0), 0.05, 1e-9, "기본 치명타")
	t.near(F.critChance(Config.Crit.maxLevel), 0.5, 1e-9, "최고 치명타")
	t.eq(F.enhanceCost(0), 2, "0강 -> 1강 재료")
	t.eq(F.enhanceCost(9), 20, "9강 -> 10강 재료")
	t.eq(F.enhanceCost(10), nil, "10강이면 더 못 올린다")
	t.eq(F.speedCost(0), 30, "공격 속도 첫 비용")
	t.eq(F.speedCost(1), 51, "공격 속도 둘째 비용")
	t.eq(F.speedCost(Config.Speed.maxLevel), nil, "공격 속도 최고")
	t.eq(F.critCost(0), 40, "치명타 첫 비용")
	t.eq(F.critCost(Config.Crit.maxLevel), nil, "치명타 최고")
	t.ok(F.canDamageStage(2, 2) and F.canDamageStage(3, 2) and not F.canDamageStage(1, 2), "성문은 같은 등급 이상의 화살로만")
	local total = 0
	for level = 0, Config.Enhance.maxLevel - 1 do
		total += F.enhanceCost(level)
	end
	t.eq(total, 110, "0강 -> 10강에 드는 재료 합")
	-- 비용은 단계가 오를수록 늘어난다
	for level = 1, Config.Speed.maxLevel - 1 do
		t.ok(F.speedCost(level) > F.speedCost(level - 1), "공격 속도 비용 증가 " .. level)
	end
	local profile = m.Profile.new()
	t.near(F.dps(profile), 10 * 2 * 1.05, 1e-6, "처음 1초 피해")
	profile.equipped = 10
	t.near(F.dps(profile), 2621440 * 6 * 2 * 1.05, 1, "1초 피해에는 갈래가 들어간다")
	-- 갈래와 폭풍
	t.eq({ F.forks(1), F.forks(2), F.forks(4), F.forks(10) }, { 1, 2, 3, 6 }, "화살마다 갈래 수")
	t.eq(F.forks(10, true), 12, "폭풍이면 2배")
	t.eq(F.forks(99), 1, "없는 화살은 한 발")
	t.eq(F.stormSeconds(0), 5, "처음 폭풍 길이")
	t.eq(F.stormSeconds(Config.Storm.maxLevel), 10, "최고 폭풍 길이")
	t.eq(F.stormCost(0), 2000, "폭풍 첫 비용")
	t.eq(F.stormCost(1), 6000, "폭풍 둘째 비용")
	t.eq(F.stormCost(Config.Storm.maxLevel), nil, "폭풍 최고")
	for _, level in { 0, 7, 24 } do
		t.near(F.stormCharge(level) * F.attackSpeed(level) * 20, 1, 1e-9, "공격 속도가 어떻든 20초 맞히면 찬다 " .. level)
	end
	t.eq(F.finaleDamage(2, 0, 0), 40 * 2 * 2 * 3, "큰 한 방 = 3초 쏜 피해")
	t.near(F.expectedKills(0.25, 0), 4, 1e-9, "천장 없는 평균")
	t.near(F.expectedKills(0.25, 8), (1 - 0.75 ^ 8) / 0.25, 1e-9, "천장 있는 평균")
	t.ok(F.expectedKills(0.25, 8) < 4, "천장이 있으면 평균이 줄어든다")
	t.eq(F.expectedKills(0, 5), 5, "확률 0이면 천장만큼")
end)

test("숫자와 확률을 글자로", function(t)
	local F = modules(t).Formulas
	t.eq(F.formatNumber(0), "0")
	t.eq(F.formatNumber(999), "999")
	t.eq(F.formatNumber(1000), "1,000")
	t.eq(F.formatNumber(9999), "9,999")
	t.eq(F.formatNumber(10000), "1만")
	t.eq(F.formatNumber(12345), "1.2만")
	t.eq(F.formatNumber(550000), "55만")
	t.eq(F.formatNumber(99999999), "9999.9만")
	t.eq(F.formatNumber(100000000), "1억")
	t.eq(F.formatNumber(340000000), "3.4억")
	t.eq(F.formatNumber(8000000000), "80억")
	t.eq(F.formatNumber(999999999999), "9999.9억")
	t.eq(F.formatNumber(1000000000000), "1조")
	t.eq(F.formatNumber(5600000000000), "5.6조")
	t.eq(F.formatNumber(1e15), "1000조")
	t.eq(F.formatNumber(-1500), "-1,500")
	t.eq(F.formatNumber(12.6), "13")
	t.eq(F.formatPercent(0.25), "25%")
	t.eq(F.formatPercent(0.025), "2.5%")
	t.eq(F.formatPercent(0.06), "6%")
	t.eq(F.formatPercent(1), "100%")
	t.eq(F.formatPercent(0.5), "50%")
end)

test("한글 조사", function(t)
	local K = modules(t).Korean
	t.eq(K.object("금 화살"), "금 화살을")
	t.eq(K.object("통나무 대장"), "통나무 대장을")
	t.eq(K.object("철갑 기사"), "철갑 기사를")
	t.eq(K.subject("성의 왕"), "성의 왕이")
	t.eq(K.subject("수정 거인"), "수정 거인이")
	t.eq(K.subject("철갑 기사"), "철갑 기사가")
	t.eq(K.conjunction("나무 조각"), "나무 조각과")
	t.eq(K.conjunction("나무"), "나무와")
	t.eq(K.by("강철 화살"), "강철 화살로")
	t.eq(K.by("나무"), "나무로")
	t.eq(K.by("검"), "검으로")
	t.eq(K.object("Arrow"), "Arrow을(를)")
	t.eq(K.by("Arrow"), "Arrow(으)로")
	t.eq(K.object(""), "을(를)")
end)

test("저장 자료 고치기", function(t)
	local m = modules(t)
	local Profile, Config = m.Profile, m.Config
	local fresh = Profile.new()
	t.eq(Profile.sanitize(nil), fresh, "없는 자료는 새 자료")
	t.eq(Profile.sanitize("garbage"), fresh, "글자는 새 자료")
	t.eq(Profile.sanitize(42), fresh, "숫자는 새 자료")
	t.eq(Profile.sanitize({}), fresh, "빈 표는 새 자료")

	local broken = Profile.sanitize({
		gold = -50,
		mats = { 3, "x", 0 / 0, 2.9, 1e30 },
		owned = { false, true, "yes", true },
		enh = { 99, -3, 4.7 },
		equipped = 4,
		speedLv = 999,
		critLv = -1,
		stormLv = 99,
		gates = { true, 1, false },
		kills = "many",
		pity = { 3 },
		skins = { "ember", "sky", "ember", 5, "nope", "default" },
		skin = "nope",
		seconds = 12.9,
	})
	t.eq(broken.gold, 0, "골드는 0 아래로 못 간다")
	t.eq(broken.mats, fill({ 3, 0, 0, 2, 1e15 }, 0), "재료: 이상한 값은 0, 소수는 버림, 너무 큰 값은 자름")
	t.eq(broken.owned, fill({ true, true, false, true }, false), "첫 화살은 늘 가진다, true 만 인정")
	t.eq(broken.enh, fill({ Config.Enhance.maxLevel, 0, 4 }, 0), "강화는 0~최고 사이")
	t.eq(broken.equipped, 4, "가진 화살이면 그대로 든다")
	t.eq(broken.speedLv, Config.Speed.maxLevel, "공격 속도 상한")
	t.eq(broken.critLv, 0, "치명타 하한")
	t.eq(broken.stormLv, Config.Storm.maxLevel, "폭풍 상한")
	t.eq(broken.gates, fill({ true }, false), "true 만 인정")
	t.eq(broken.kills, fill({}, 0), "표가 아니면 0")
	t.eq(broken.pity, fill({ 3 }, 0), "모자란 칸은 0")
	t.eq(broken.skins, { "default", "ember" }, "보스 스킨만 저장으로 인정(산 스킨은 로블록스가 기억)")
	t.eq(broken.skin, "default", "없는 스킨은 기본으로")
	t.eq(broken.seconds, 12, "초는 정수")

	local notOwned = Profile.sanitize({ owned = { true, true }, equipped = 5 })
	t.eq(notOwned.equipped, 2, "가지지 않은 화살을 들고 있으면 가진 것 중 가장 좋은 것으로")

	-- 복사본을 고쳐도 원본은 그대로다
	local copy = Profile.copy(broken)
	copy.mats[1] = 777
	copy.skins[1] = "x"
	t.eq(broken.mats[1], 3, "깊은 복사(재료)")
	t.eq(broken.skins[1], "default", "깊은 복사(스킨)")
	t.eq(Profile.totalKills({ kills = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 } }), 55, "잡은 수 합")
	t.eq(Profile.bestOwned(broken), 4, "가장 좋은 화살")
end)

test("화살 한 발: 튕김, 성문, 보스", function(t)
	local m = modules(t)
	local Rules, Profile, Config = m.Rules, m.Profile, m.Config
	local profile = Profile.new()
	local session = Rules.newSession(profile)
	t.eq(session.gateHp, { 300, 6500, 40000, 360000, 1.8e6, 1.2e7, 6e7, 3.5e8, 1.6e9, 8e9 }, "처음 성문 체력")
	t.eq(session.bossHp[1], 360, "처음 보스 체력")
	t.eq(session.charge, 0.5, "폭풍 게이지는 절반 찬 채로 시작")
	t.eq(session.stormEnd, 0, "폭풍은 아직")
	session = plainSession(m, profile)

	-- 나무 화살로 2번 성문: 튕긴다
	local blocked = Rules.resolveShot(profile, session, 2, constant(0.9), 0)
	t.eq(blocked.kind, Rules.KIND_BLOCKED, "튕김")
	t.eq(blocked.damage, 0, "튕기면 피해 없음")
	t.eq(session.gateHp[2], 6500, "튕기면 체력 그대로")
	t.eq(blocked.maxHp, 6500, "튕겨도 체력 정보는 준다")
	t.eq(session.charge, -1e9, "튕기면 폭풍도 차지 않는다")

	-- 없는 성
	t.eq(Rules.resolveShot(profile, session, 11, constant(0.9), 0).kind, Rules.KIND_MISS, "없는 성은 빗나감")

	-- 1번 성문: 치명타 아님(0.9), 10씩 깎인다
	local hit = Rules.resolveShot(profile, session, 1, constant(0.9), 0)
	t.eq(hit.kind, Rules.KIND_GATE, "성문에 맞음")
	t.eq(hit.damage, 10, "피해 10")
	t.eq(hit.forks, 1, "나무 화살은 한 발")
	t.eq(hit.crit, false, "치명타 아님")
	t.eq(hit.hp, 290, "남은 체력")
	t.eq(hit.maxHp, 300, "최대 체력")
	t.eq(hit.flag, false, "아직 안 부서짐")
	t.eq({ hit.cells, hit.gold }, { 0, 0 }, "한 조각(16.7)에는 모자란다")

	-- 치명타(주사위 0.01 < 5%)
	local crit = Rules.resolveShot(profile, session, 1, constant(0.01), 0)
	t.eq(crit.crit, true, "치명타")
	t.eq(crit.damage, 10 * Config.Crit.multiplier, "치명타 피해 2배")
	t.eq(crit.hp, 270, "치명타 뒤 체력")
	t.eq({ crit.cells, crit.gold, crit.totalGold }, { 1, 1, 1 }, "첫 조각이 떨어지고 골드가 나온다")

	-- 성문을 부술 때까지
	local shots, cells, gold = 0, 1, 1
	local last
	repeat
		last = Rules.resolveShot(profile, session, 1, constant(0.9), 0)
		shots += 1
		cells += last.cells
		gold += last.gold
	until last.flag
	t.eq(shots, 27, "남은 270을 10씩")
	t.eq(last.hp, 0, "성문 체력 0")
	t.eq(cells, 18, "조각은 모두 18개")
	t.eq(gold, 20, "성문 골드의 합은 보스 한 마리 몫")
	t.eq(profile.gold, 20, "실제로 받은 골드")
	t.eq(profile.gates[1], true, "성문 부서짐 기록")
	t.eq(session.bossHp[1], 360, "보스가 가득 찬 체력으로 나온다")

	-- 보스: 죽기 직전까지
	cells, gold = 0, 0
	for _ = 1, 35 do
		local result, loot = Rules.resolveShot(profile, session, 1, constant(0.9), 0)
		t.eq(result.kind, Rules.KIND_BOSS, "보스에 맞음")
		t.eq(loot, nil, "아직 전리품 없음")
		cells += result.cells
		gold += result.gold
	end
	t.eq(session.bossHp[1], 10, "보스 체력 10 남음")
	t.eq(cells, 7, "갑옷 여덟 조각 가운데 일곱")
	t.eq(gold, 8, "갑옷 골드 10의 7/8")

	-- 마지막 한 발: 치명타 아님(0.9), 재료 주사위 0.5 -> 2개, 드롭 0.99 -> 실패, 황금 보스 0.99 -> 실패
	local kill, loot = Rules.resolveShot(profile, session, 1, dice({ 0.9, 0.5, 0.99, 0.99 }), 0)
	t.eq(kill.flag, true, "보스 쓰러짐")
	t.eq(kill.hp, 0, "쓰러진 순간 체력 0")
	t.eq({ kill.cells, kill.gold }, { 1, 2 }, "마지막 조각과 나머지 갑옷 골드")
	t.eq(kill.golden, false, "다음도 보통 보스")
	t.eq(session.bossHp[1], 360, "바로 다시 가득 찬다(즉시 젠)")
	t.ok(loot ~= nil, "전리품이 있다")
	t.eq(loot.gold, 10, "쓰러질 때 나머지 절반")
	t.eq(loot.mats, 2, "재료 2개")
	t.eq(loot.arrow, 0, "화살은 안 나옴")
	t.eq(loot.pity, 1, "천장 1 쌓임")
	t.eq(loot.pityMax, 8, "천장 한도")
	t.eq(profile.gold, 40, "성문 20 + 보스 20")
	t.eq(kill.totalGold, 40, "결과에 적힌 골드 = 받은 골드")
	t.eq(profile.mats[1], 2, "재료가 더해짐")
	t.eq(profile.kills[1], 1, "잡은 수")
	t.eq(profile.pity[1], 1, "천장 기록")
	t.eq(profile.owned[2], false, "강철 화살 아직 없음")
end)

test(
	"조각 골드: 어떻게 깎아도 합이 꼭 맞고, 한 번에 여러 조각을 넘거나 한 발에 쓰러져도 같다",
	function(t)
		local m = modules(t)
		local Rules, Profile, Config, F = m.Rules, m.Profile, m.Config, m.Formulas
		local seed = 99
		local function lcg()
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end
		-- 강화와 치명타를 바꿔 가며 성문 하나와 보스 하나를 부순다. enh 가 크면 한 발에 여러 조각이 넘어간다.
		for stage = 1, Config.TIERS do
			for _, tier in { stage, math.min(stage + 1, 10), math.min(stage + 3, 10), 10 } do
				for _, golden in { false, true } do
					local profile = Profile.new()
					profile.equipped = tier
					profile.enh[tier] = math.floor(lcg() * 11)
					profile.critLv = math.floor(lcg() * 16)
					profile.owned[math.min(stage + 1, 10)] = true
					local session = plainSession(m, profile)
					local def = Config.Stages[stage]
					local cells, gold, result, loot = 0, 0, nil, nil
					repeat
						result = Rules.resolveShot(profile, session, stage, lcg, 0)
						cells += result.cells
						gold += result.gold
						t.ok(result.cells >= 0 and result.gold >= 0, "줄어들지 않는다")
					until result.flag
					if cells ~= def.gateCells or gold ~= def.gold or profile.gold ~= def.gold then
						t.fail(string.format("성문 %d, 화살 %d: 조각 %d, 골드 %d", stage, tier, cells, gold))
					end
					if golden then
						session.goldenEnd[stage] = 100
						session.bossHp[stage] = F.bossHp(stage, true)
					end
					cells, gold = 0, 0
					repeat
						result, loot = Rules.resolveShot(profile, session, stage, lcg, 0)
						cells += result.cells
						gold += result.gold
					until result.flag
					local total = F.bossGold(stage, golden)
					if cells ~= def.armorCells or gold + loot.gold ~= total or profile.gold ~= def.gold + total then
						t.fail(string.format("보스 %d, 화살 %d: 조각 %d, 골드 %d + %d", stage, tier, cells, gold, loot.gold))
					end
					t.eq(result.totalGold, profile.gold, "결과의 골드 = 자료의 골드")
				end
			end
		end
		-- 조각 수와 체력
		t.eq(F.cellsGone(18, 300, 300), 0, "가득이면 0")
		t.eq(F.cellsGone(18, 0, 300), 18, "0이면 모두")
		t.eq(F.cellsGone(18, 1e-6, 300), 17, "조금이라도 남으면 마지막 조각은 붙어 있다")
		t.eq(F.cellsGone(18, 150, 300), 9, "절반")
		t.eq(F.cellsGone(8, 315, 360), 1, "경계에 딱 맞으면 떨어진다")
	end
)

test("갈래: 한 발마다 제 피해를 다 준다", function(t)
	local m = modules(t)
	for tier = 1, m.Config.TIERS do
		local profile = m.Profile.new()
		profile.equipped = tier
		local result = m.Rules.resolveShot(profile, plainSession(m, profile), 1, constant(0.9), 0)
		t.eq(result.forks, m.Config.Arrows[tier].forks, "갈래 수 " .. tier)
		t.eq(result.damage, m.Config.Arrows[tier].damage * m.Config.Arrows[tier].forks, "피해 " .. tier)
	end
end)

test("폭풍: 맞혀야 차고, 저절로 시작하고, 2배이고, 끝나면 큰 한 방이 한 번 실린다", function(t)
	local m = modules(t)
	local Rules, Profile, F = m.Rules, m.Profile, m.Formulas
	local profile = Profile.new()
	profile.equipped = 5
	profile.gates[5] = true
	local session = Rules.newSession(profile)
	session.goldenStreak = -1e9
	local now = 1000 -- 서버 시각은 0에서 시작하지 않는다
	local function shoot()
		now += 0.5
		session.bossHp[5] = m.Config.Stages[5].bossHp -- 체력을 채워 가며 피해만 본다
		return Rules.resolveShot(profile, session, 5, constant(0.9), now)
	end
	local base = 2560 * 3

	-- 절반에서 시작하므로 10초(20발)에 찬다
	for n = 1, 19 do
		local result = shoot()
		t.eq({ result.damage, result.stormEnd }, { base, 0 }, "아직 보통 " .. n)
		t.near(result.charge, 0.5 + n / 40, 1e-9, "게이지 " .. n)
	end
	local began = shoot()
	t.eq(began.damage, base, "채운 그 한 발은 보통 피해")
	t.eq(began.stormEnd, now + 5, "저절로 시작해 5초")
	t.eq(began.charge, 0, "게이지는 비워진다")
	t.ok(Rules.inStorm(session, now), "폭풍 중")

	-- 폭풍 중: 화살 수와 피해가 2배(4배가 아니다), 게이지는 차지 않는다
	local stormEnd = began.stormEnd
	for n = 1, 9 do
		local result = shoot()
		t.eq({ result.forks, result.damage, result.charge, result.stormEnd }, { 6, base * 2, 0, stormEnd }, "폭풍 " .. n)
		t.eq(result.finale, false, "아직 끝이 아니다")
	end

	-- 끝난 뒤 처음 맞힌 화살에 큰 한 방
	now = stormEnd - 0.5
	t.eq(Rules.inStorm(session, stormEnd), false, "끝나는 순간은 폭풍이 아니다")
	local function land(at)
		session.bossHp[5] = m.Config.Stages[5].bossHp
		return (Rules.landFinale(profile, session, constant(0.9), at))
	end
	local call = shoot()
	local calledAt = now
	t.eq({ call.incoming, call.damage }, { true, base }, "큰 한 방이 떨어지기 시작하고, 그 화살은 보통 피해")
	t.eq({ call.stormEnd, call.charge }, { 0, 0 }, "폭풍이 끝나고 빈 게이지에서 다시")
	t.eq(land(calledAt + 0.6), nil, "닿기 전에는 아무 일도 없다")
	local after = shoot()
	t.eq({ after.incoming, after.damage }, { false, base }, "떨어지는 동안에도 보통 화살은 맞고, 큰 한 방은 한 번뿐")
	local finale = land(calledAt + 0.71)
	t.eq({ finale.finale, finale.damage }, { true, F.finaleDamage(5, 0, 0) }, "0.7초 뒤 3초 쏜 피해")
	t.eq(finale.hp, m.Config.Stages[5].bossHp - F.finaleDamage(5, 0, 0), "체력이 그만큼 준다")
	t.eq(land(calledAt + 9), nil, "한 번만 닿는다")
	t.near(after.charge, 1 / 40, 1e-9, "다시 찬다")

	-- 쏘지 않고 오래 쉬어도 큰 한 방은 하나만 남는다
	session.charge = 1
	shoot()
	now += 3600
	t.eq(shoot().incoming, true, "쉬고 온 뒤 첫 화살")
	t.eq(shoot().incoming, false, "그다음은 보통")

	-- 튕기는 화살은 큰 한 방을 써 버리지 않는다
	session.charge = 1
	shoot()
	now += 60
	t.eq(Rules.resolveShot(profile, session, 6, constant(0.9), now).incoming, false, "튕김에는 실리지 않는다")
	t.eq(shoot().incoming, true, "맞힐 때까지 남아 있다")

	-- 강화하면 길어진다
	profile.stormLv = 10
	session.charge = 1
	t.near(shoot().stormEnd - now, 10, 1e-9, "최고 강화는 10초")
end)

test("황금 보스: 첫 번째는 여섯 마리째, 그 뒤로는 30마리 안에, 20초가 지나면 달아난다", function(t)
	local m = modules(t)
	local Rules, Profile, Config = m.Rules, m.Profile, m.Config
	local profile = Profile.new()
	profile.equipped = 10 -- 한 발에 쓰러뜨린다
	profile.owned[2] = true
	profile.gates[1] = true
	local session = Rules.newSession(profile)
	session.charge = -1e9
	local now = 500
	local function kill()
		now += 1
		return Rules.resolveShot(profile, session, 1, constant(0.9), now)
	end

	for n = 1, 4 do
		t.eq(kill().golden, false, "보통 보스 " .. n)
	end
	local fifth = kill()
	t.eq(fifth.golden, true, "다섯 마리를 잡으면 여섯째는 황금 보스")
	t.eq(fifth.goldenEnd, now + 20, "20초")
	t.eq(session.bossHp[1], 216, "체력은 60%")
	local goldBefore, matsBefore = profile.gold, profile.mats[1]
	local golden, loot = kill()
	t.eq(golden.maxHp, 216, "황금 보스의 최대 체력")
	t.eq(loot.golden, true, "황금 보스를 잡았다")
	t.eq(profile.gold - goldBefore, 200, "골드 10배")
	t.eq(golden.gold + loot.gold, 200, "갑옷 몫 + 쓰러질 때 몫")
	t.eq(profile.mats[1] - matsBefore, loot.mats, "재료")
	t.eq(loot.mats, 3 + Config.Golden.matBonus, "재료 덤")
	t.eq(golden.golden, false, "이어서 또 나오지는 않는다")

	-- 그다음은 30마리째에 반드시
	local count = 1 -- 지금 서 있는 보스
	while not kill().golden do
		count += 1
		assert(count < 100, "황금 보스가 나오지 않는다")
	end
	t.eq(count + 1, Config.Golden.pity, "30마리째")

	-- 시간이 지나면 달아난다: 다음 화살은 가득 찬 보통 보스에 맞는다
	profile.equipped = 1
	local hurt = kill()
	t.eq({ hurt.golden, hurt.hp }, { true, 206 }, "아직 황금 보스")
	now = hurt.goldenEnd - 1
	local fled = kill()
	t.eq({ fled.golden, fled.goldenEnd, fled.maxHp, fled.hp }, { false, 0, 360, 350 }, "달아나고 보통 보스")
	t.eq(fled.flag, false, "잡은 것으로 치지 않는다")

	-- 확률로도 나온다(재료, 황금 주사위 0.01)
	local lucky = Profile.new()
	lucky.equipped, lucky.owned[2], lucky.gates[1] = 10, true, true
	local s2 = Rules.newSession(lucky)
	s2.charge = -1e9
	t.eq(Rules.resolveShot(lucky, s2, 1, dice({ 0.9, 0.5, 0.01 }), 0).golden, true, "5% 확률")

	-- 새 화살을 얻은 그 순간에는 나오지 않는다(떠날 사람이므로)
	local leaving = Profile.new()
	leaving.equipped, leaving.gates[1] = 10, true
	local s3 = Rules.newSession(leaving)
	s3.charge = -1e9
	s3.goldenStreak = 50
	local got, arrowLoot = Rules.resolveShot(leaving, s3, 1, dice({ 0.9, 0.5, 0.0 }), 0)
	t.eq({ arrowLoot.arrow, got.golden }, { 2, false }, "새 화살과 겹치지 않는다")
	t.eq(Rules.resolveShot(leaving, s3, 1, dice({ 0.9, 0.5 }), 0).golden, true, "남아서 더 잡으면 다음에 나온다")
end)

test("세션 복사본을 고쳐도 원본은 그대로다", function(t)
	local m = modules(t)
	local session = m.Rules.newSession(m.Profile.new())
	local copy = m.Rules.copySession(session)
	t.eq(copy, session, "같은 내용")
	copy.goldenEnd[1], copy.gateHp[1], copy.bossHp[1] = 5, 5, 5
	t.eq({ session.goldenEnd[1], session.gateHp[1], session.bossHp[1] }, { 0, 300, 360 }, "원본은 그대로")
end)

test("드롭: 확률, 천장, 이미 가진 뒤", function(t)
	local m = modules(t)
	local Rules, Profile, Config = m.Rules, m.Profile, m.Config

	-- 확률로 얻는다(주사위 0.2 < 0.25)
	local profile = Profile.new()
	local loot = Rules.rollLoot(profile, 1, dice({ 0, 0.2 }))
	t.eq(loot.mats, 1, "재료 최소")
	t.eq(loot.arrow, 2, "강철 화살 획득")
	t.eq(loot.guaranteed, false, "확률로 얻음")
	t.eq(profile.owned[2], true, "가짐")
	t.eq(profile.equipped, 2, "바로 바꿔 든다")
	t.eq(profile.pity[1], 0, "천장 초기화")

	-- 이미 가졌으면 드롭 주사위를 굴리지 않는다(주사위 하나만 쓴다)
	local again = Rules.rollLoot(profile, 1, dice({ 0.999 }))
	t.eq(again.mats, 3, "재료 최대")
	t.eq(again.arrow, 0, "또 나오지 않는다")
	t.eq(profile.pity[1], 0, "천장도 안 쌓인다")

	-- 천장: 운이 계속 없어도 8번째에는 반드시
	local unlucky = Profile.new()
	for kill = 1, 7 do
		local l = Rules.rollLoot(unlucky, 1, dice({ 0.5, 0.99 }))
		t.eq(l.arrow, 0, kill .. "번째는 실패")
		t.eq(l.pity, kill, "천장 " .. kill)
	end
	local eighth = Rules.rollLoot(unlucky, 1, dice({ 0.5 })) -- 천장이면 드롭 주사위를 굴리지 않는다
	t.eq(eighth.arrow, 2, "8번째는 반드시")
	t.eq(eighth.guaranteed, true, "천장으로 얻음")
	t.eq(unlucky.pity[1], 0, "천장 초기화")

	-- 낮은 화살을 들고 있어도 더 높은 화살을 들고 있을 때는 바꾸지 않는다
	local high = Profile.new()
	high.owned = fill({ true, false, true }, false)
	high.equipped = 3
	Rules.rollLoot(high, 1, dice({ 0, 0 }))
	t.eq(high.owned[2], true, "강철 화살 획득")
	t.eq(high.equipped, 3, "더 좋은 화살을 들고 있으면 그대로")

	-- 5번 보스는 기차가 먼저이고, 기차를 가진 뒤에야 불씨 꼬리를 굴린다
	local king = Profile.new()
	t.eq(Rules.specialDrop(king, 5), { arrow = 6, skin = "", chance = 0.045, pity = 55 }, "먼저 기차")
	local train = Rules.rollLoot(king, 5, dice({ 0.5, 0.0 }))
	t.eq(train.arrow, 6, "기차 획득")
	t.eq(train.skin, "", "꼬리는 아직 굴리지 않는다")
	t.eq(#king.skins, 1, "꼬리 없음")
	t.eq(Rules.specialDrop(king, 5), { arrow = 0, skin = "ember", chance = 0.025, pity = 100 }, "이제 불씨 꼬리")
	for kill = 1, 99 do
		t.eq(Rules.rollLoot(king, 5, dice({ 0.5, 0.03 })).skin, "", "꼬리 확률은 2.5% " .. kill)
	end
	local ember = Rules.rollLoot(king, 5, dice({ 0.5 }))
	t.eq({ ember.skin, ember.guaranteed, ember.pityMax }, { "ember", true, 100 }, "꼬리도 천장이 있다")
	t.eq(Rules.specialDrop(king, 5), nil, "다 얻었다")
	t.eq(Rules.rollLoot(king, 5, dice({ 0.5 })).skin, "", "꼬리는 한 번만")

	-- 마지막 보스는 화살이 없으므로 바로 별똥별 꼬리
	local last = Profile.new()
	local skinLoot = Rules.rollLoot(last, Config.TIERS, dice({ 0.5, 0.0 }))
	t.eq(skinLoot.skin, "meteor", "스킨 획득")
	t.eq(skinLoot.arrow, 0, "화살은 아님")
	t.ok(Profile.hasEarnedSkin(last, "meteor"), "스킨 기록")
	t.eq(last.skin, "default", "스킨은 자동으로 바꾸지 않는다")
	local skinAgain = Rules.rollLoot(last, Config.TIERS, dice({ 0.5 }))
	t.eq(skinAgain.skin, "", "스킨은 한 번만")
	t.eq(#last.skins, 2, "스킨 중복 없음")

	-- 다른 보스는 꼬리를 주지 않는다
	for _, stage in { 1, 4, 6, 9 } do
		local p = Profile.new()
		p.owned[stage + 1] = true
		t.eq(Rules.specialDrop(p, stage), nil, "줄 것이 없다 " .. stage)
	end

	-- 실제 확률: 많이 굴려서 천장 포함 평균이 식과 맞는지
	local rng = Sim.Engine.R and nil
	local seed = 12345
	local function lcg()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local kills, drops = 0, 0
	for _ = 1, 4000 do
		local p = Profile.new()
		repeat
			kills += 1
		until Rules.rollLoot(p, 2, lcg).arrow == 3
		drops += 1
	end
	local expected = m.Formulas.expectedKills(Config.Stages[2].dropChance, Config.Stages[2].pity)
	t.near(kills / drops, expected, expected * 0.06, "2번 보스의 평균 마릿수(천장 포함)")
	local _ = rng
end)

test("강화와 장착", function(t)
	local m = modules(t)
	local Rules, Profile, Config = m.Rules, m.Profile, m.Config
	local profile = Profile.new()

	local ok, why = Rules.enhance(profile, 1)
	t.eq(ok, false, "재료 없이는 강화 못 함")
	t.eq(why, "나무 조각이 부족합니다", "까닭")
	profile.mats[1] = 5
	t.eq((Rules.enhance(profile, 1)), true, "강화 성공")
	t.eq(profile.enh[1], 1, "1강")
	t.eq(profile.mats[1], 3, "재료 2개 씀")
	t.eq((Rules.enhance(profile, 1)), false, "다음 강화는 4개가 필요")
	t.eq(profile.mats[1], 3, "실패하면 재료 그대로")
	t.eq((Rules.enhance(profile, 2)), false, "없는 화살은 강화 못 함")
	t.eq((Rules.enhance(profile, 0)), false, "0번 화살 없음")
	t.eq((Rules.enhance(profile, 11)), false, "11번 화살 없음")
	t.eq((Rules.enhance(profile, 1.5)), false, "소수 번호 거절")
	t.eq((Rules.enhance(profile, "1")), false, "글자 번호 거절")
	t.eq((Rules.enhance(profile, nil)), false, "nil 거절")
	t.eq((Rules.enhance(profile, 0 / 0)), false, "NaN 거절")

	profile.mats[1] = 1000
	for _ = 1, 20 do
		Rules.enhance(profile, 1)
	end
	t.eq(profile.enh[1], Config.Enhance.maxLevel, "최고 강화에서 멈춘다")
	t.eq(profile.mats[1], 1000 - (110 - 2), "쓴 재료 합(1강은 이미 올렸다)")
	local _, maxed = Rules.enhance(profile, 1)
	t.eq(maxed, "더 강화할 수 없습니다", "최고일 때 까닭")

	t.eq((Rules.upgradeSpeed(profile)), false, "골드 없이는 못 올림")
	profile.gold = 30
	t.eq((Rules.upgradeSpeed(profile)), true, "공격 속도 올림")
	t.eq(profile.gold, 0, "골드 30 씀")
	t.eq(profile.speedLv, 1, "1단계")
	profile.gold = 39
	t.eq((Rules.upgradeCrit(profile)), false, "40이 필요")
	profile.gold = 40
	t.eq((Rules.upgradeCrit(profile)), true, "치명타 올림")
	t.eq(profile.critLv, 1, "1단계")
	profile.gold = 1e12
	for _ = 1, 50 do
		Rules.upgradeSpeed(profile)
		Rules.upgradeCrit(profile)
	end
	t.eq(profile.speedLv, Config.Speed.maxLevel, "공격 속도 상한")
	t.eq(profile.critLv, Config.Crit.maxLevel, "치명타 상한")

	-- 폭풍 길이는 3번 성문을 부순 뒤에
	profile.gold = 1e12
	local stormOk, stormWhy = Rules.upgradeStorm(profile)
	t.eq({ stormOk, stormWhy }, { false, "3번 성문을 부수면 열립니다" }, "아직 잠겨 있다")
	t.eq(profile.gold, 1e12, "골드 그대로")
	profile.gates[3] = true
	profile.gold = 1999
	t.eq((Rules.upgradeStorm(profile)), false, "2,000이 필요")
	profile.gold = 2000
	t.eq((Rules.upgradeStorm(profile)), true, "폭풍 올림")
	t.eq({ profile.gold, profile.stormLv }, { 0, 1 }, "골드를 쓰고 1단계")
	profile.gold = 1e12
	for _ = 1, 30 do
		Rules.upgradeStorm(profile)
	end
	t.eq(profile.stormLv, Config.Storm.maxLevel, "폭풍 상한")

	t.eq((Rules.equipArrow(profile, 2)), false, "없는 화살은 못 든다")
	profile.owned[3] = true
	t.eq((Rules.equipArrow(profile, 3)), true, "가진 화살은 든다")
	t.eq(profile.equipped, 3, "든 화살")
	t.eq((Rules.equipArrow(profile, 1)), true, "낮은 화살로도 바꿀 수 있다")
	t.eq((Rules.equipArrow(profile, {})), false, "표 거절")

	local paid = { sky = true }
	t.eq(Rules.ownsSkin(profile, paid, "default"), true, "기본 스킨")
	t.eq(Rules.ownsSkin(profile, paid, "sky"), true, "산 스킨")
	t.eq(Rules.ownsSkin(profile, paid, "rose"), false, "안 산 스킨")
	t.eq(Rules.ownsSkin(profile, paid, "ember"), false, "아직 못 얻은 보스 스킨")
	t.eq(Rules.ownsSkin(profile, paid, "zzz"), false, "없는 스킨")
	t.eq((Rules.equipSkin(profile, paid, "sky")), true, "산 스킨 장착")
	t.eq(profile.skin, "sky", "장착됨")
	t.eq((Rules.equipSkin(profile, paid, "rose")), false, "안 산 스킨은 못 씀")
	t.eq((Rules.equipSkin(profile, paid, 5)), false, "숫자 거절")
	t.eq(profile.skin, "sky", "그대로")
end)

test("맵 배치와 맞았는지 판정", function(t)
	local m = modules(t)
	local Layout, Config = m.Layout, m.Config
	local none = fill({}, false)
	local all = fill({}, true)

	for i = 1, Config.TIERS do
		local x = Layout.stageX(i)
		t.eq(Layout.zoneOf(x, 0), i, "성 앞은 그 성 구역 " .. i)
		t.eq(Layout.zoneOf(x, Layout.WALL_Z - 5), i, "통로 안도 그 성 구역 " .. i)
		-- 성 앞 한가운데에서 정면으로 쏘면 그 성의 목표에 맞는다(성문일 때도, 보스일 때도)
		for _, gates in { none, all } do
			local ax, ay, az = Layout.targetCenter(i, gates[i])
			local stage, distance = Layout.pickStage(x, 4.5, 10, ax, ay, az, gates, Config.Combat.range, Config.Combat.hitPadding)
			t.eq(stage, i, "정면에서 맞음 " .. i)
			t.ok(distance > 30 and distance < 80, "거리 " .. i)
		end
		-- 하늘이나 등 뒤로 쏘면 안 맞는다
		t.eq((Layout.pickStage(x, 4.5, 10, x, 500, 10, none, Config.Combat.range, Config.Combat.hitPadding)), nil, "하늘 " .. i)
		t.eq((Layout.pickStage(x, 4.5, 10, x, 4.5, 200, none, Config.Combat.range, Config.Combat.hitPadding)), nil, "등 뒤 " .. i)
		-- 보스는 성문 앞에, 숨는 자리는 통로 안에
		local _, _, bossZ = Layout.bossFeet(i)
		t.ok(bossZ > Layout.WALL_Z, "보스는 성벽 앞에 선다 " .. i)
		t.ok(Layout.bossHideZ(i) < Layout.WALL_Z - Layout.WALL_THICK, "숨는 자리는 통로 안 " .. i)
		local bw, bh, bd = Layout.bossSize(i)
		t.ok(bw < Config.Stages[i].gateW, "보스 폭 < 문 폭 " .. i)
		t.ok(Layout.bossHideZ(i) - bd / 2 > Layout.WALL_Z - Layout.ALCOVE_DEPTH, "숨은 보스가 통로 뒷벽을 뚫지 않는다 " .. i)
		t.eq(bh, Config.Stages[i].bossH, "보스 키")
		if i > 1 then
			-- 성과 성이 겹치지 않는다
			local leftEdge = x - Config.Stages[i].castleW / 2
			local prevRight = Layout.stageX(i - 1) + Config.Stages[i - 1].castleW / 2
			t.near(leftEdge - prevRight, Layout.CASTLE_GAP, 1e-6, "성 사이 간격 " .. i)
		end
	end
	t.eq(Layout.zoneOf(Layout.SPAWN_X, Layout.SPAWN_Z), nil, "시작 지점은 어느 성 구역도 아니다")
	t.eq(Layout.zoneOf(Layout.stageX(1), 200), nil, "너무 멀면 구역 밖")
	t.ok(Layout.ISLAND_MAX_X > Layout.stageX(Config.TIERS) + Config.Stages[Config.TIERS].castleW / 2, "섬이 마지막 성보다 넓다")

	-- 멀리서는 안 맞는다(사거리)
	local x1 = Layout.stageX(1)
	local ax, ay, az = Layout.targetCenter(1, false)
	t.eq((Layout.pickStage(x1, 4.5, 250, ax, ay, az, none, Config.Combat.range, Config.Combat.hitPadding)), nil, "사거리 밖")
	-- 같은 자리에서 1번 성 앞에 서서 2번 성문을 겨누면 2번에 맞는다
	local bx, by, bz = Layout.targetCenter(2, false)
	t.eq(
		(Layout.pickStage(x1, 4.5, 20, bx, by, bz, none, Config.Combat.range, Config.Combat.hitPadding)),
		2,
		"옆 성을 겨누면 옆 성"
	)
	-- 겨눈 점이 제자리(길이 0)거나 NaN 이면 안 맞는다
	t.eq((Layout.pickStage(1, 2, 3, 1, 2, 3, none, 260, 1.5)), nil, "길이 0")
	t.eq((Layout.pickStage(1, 2, 3, 0 / 0, 2, 3, none, 260, 1.5)), nil, "NaN")

	-- 광선과 상자
	local box = { minX = -1, maxX = 1, minY = -1, maxY = 1, minZ = -1, maxZ = 1 }
	t.near(Layout.rayBox(0, 0, 10, 0, 0, -1, box, 0), 9, 1e-9, "정면")
	t.eq(Layout.rayBox(0, 0, 10, 0, 0, 1, box, 0), nil, "반대 방향")
	t.eq(Layout.rayBox(5, 0, 10, 0, 0, -1, box, 0), nil, "옆으로 빗나감")
	t.near(Layout.rayBox(1.4, 0, 10, 0, 0, -1, box, 0.5), 8.5, 1e-9, "여유를 주면 스쳐도 맞음")
	t.eq(Layout.rayBox(0, 0, 0, 0, 0, -1, box, 0), 0, "안에서 쏘면 거리 0")
end)

test("신호 도구", function(t)
	local m, sim = modules(t)
	local signal = m.Signal.new()
	local got = {}
	-- 모듈 안에서 task.spawn 을 쓰므로 스케줄러 위에서 돌린다
	sim.sched:spawn(function()
		local a = signal:Connect(function(value)
			table.insert(got, "a" .. value)
		end)
		signal:Connect(function(value)
			table.insert(got, "b" .. value)
		end)
		signal:Fire(1)
		a:Disconnect()
		signal:Fire(2)
		a:Disconnect() -- 두 번 끊어도 문제없다
	end)
	t.eq(got, { "a1", "b1", "b2" }, "연결, 울림, 끊기")
end)

Check.group("밸런스")

-- 1판에서 잰 초당 화살(docs/v2/metrics.md). 2판은 성마다 이보다 적으면 안 된다.
local V1_ARROWS = { 2.0, 2.5, 3.3, 4.3, 5.2 }

test("기본 수치로 끝까지 갈 수 있고, 걸리는 시간이 정해 둔 범위 안이다", function(t)
	local m = modules(t)
	local Balance = require("../harness/Balance")
	local s = Balance.summary(m, 200, { efficiency = 0.85 })
	local minutes = function(seconds)
		return seconds / 60
	end
	-- 수치(Config.luau)를 바꿔서 이 시험이 실패하면, tools/balance.sh 로 표를 보고 아래 범위를 뜻에 맞게 고치면 된다.
	t.between(minutes(s.stages[1].time.p50), 0.5, 2.5, "첫 화살(강철)은 금방 나온다(분)")
	t.between(minutes(s.stages[5].start.p50), 9, 15, "거대 통나무까지(분, 설계 11:55)")
	t.between(minutes(s.allArrows.p50), 65, 95, "달까지(분, 설계 1:19:15)")
	t.between(minutes(s.total.p50), 80, 130, "별똥별 꼬리까지(분, 보통)")
	t.ok(minutes(s.total.max) < 300, "운이 아주 나빠도 끝이 있다(천장)")
	for i, stage in s.stages do
		t.between(stage.gate.p50, 10, 90, "성문 하나를 부수는 시간(초) " .. i)
		t.between(stage.time.p50 / math.max(stage.kills.p50, 1), 8, 45, "보스 한 마리쯤에 드는 시간(초) " .. i)
		local pity = if i < m.Config.TIERS then m.Config.Stages[i].pity else m.Config.BossSkins[2].pity
		t.ok(stage.kills.max <= pity, "천장을 넘지 않는다 " .. i)
		if i > 1 and i < m.Config.TIERS then
			t.ok(stage.time.p50 > s.stages[i - 1].time.p50, "뒤로 갈수록 오래 걸린다 " .. i)
		end
	end

	-- 설계의 통과 기준(docs/design-v2.md)
	t.ok(s.stages[5].arrows.p50 >= 15, "5번 성에서 초당 15발 이상")
	for i, stage in s.stages do
		t.ok(stage.arrows.p50 >= (V1_ARROWS[i] or 0), "초당 화살이 1판의 같은 성 이상 " .. i)
		t.ok(stage.breaks.p50 >= 50, string.format("분당 부서짐 50 이상 %d번 성(%.1f)", i, stage.breaks.p50))
		t.ok(stage.breakGap.p50 <= 4, string.format("부서짐 사이 빈틈 4초 안 %d번 성(%.1f)", i, stage.breakGap.p50))
		t.ok(stage.rewardEvery.p50 <= 2, string.format("보상 간격 2초 안 %d번 성(%.2f)", i, stage.rewardEvery.p50))
		t.ok(stage.rewardGap.p50 <= 6, string.format("보상 빈틈 6초 안 %d번 성(%.1f)", i, stage.rewardGap.p50))
	end
	t.ok(s.fledShare <= 0.1, string.format("황금 보스를 놓치는 비율 10%% 안(%.1f%%)", s.fledShare * 100))

	-- 강화를 전혀 사지 않아도 끝낼 수는 있다
	local bare = Balance.summary(m, 5, { efficiency = 0.85, upgrades = false })
	t.ok(bare.allArrows.p50 > s.allArrows.p50 * 1.5, "강화를 사면 눈에 띄게 빨라진다")
	t.ok(minutes(bare.total.max) < 2400, "강화 없이도 끝은 있다")
end, 20)
