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
		t.ok(stage.gateHp > 0 and stage.bossHp > 0 and stage.gold > 0, "체력과 골드 " .. i)
		t.ok(stage.bossH < stage.gateH, "보스가 성문보다 작아야 문으로 나올 수 있다 " .. i)
		t.ok(stage.gateH < stage.wallH and stage.wallH < stage.towerH, "성문 < 성벽 < 탑 " .. i)
		t.ok(stage.gateW + 2 * stage.towerW + 8 <= stage.castleW, "성 폭 안에 문과 탑이 들어간다 " .. i)
		if i > 1 then
			local prevArrow, prevStage = Config.Arrows[i - 1], Config.Stages[i - 1]
			t.ok(arrow.damage > prevArrow.damage, "화살은 뒤로 갈수록 세다 " .. i)
			t.ok(stage.gateHp > prevStage.gateHp and stage.bossHp > prevStage.bossHp, "성은 뒤로 갈수록 단단하다 " .. i)
			t.ok(stage.gold > prevStage.gold, "골드는 뒤로 갈수록 많다 " .. i)
			t.ok(stage.dropChance <= prevStage.dropChance, "뒤로 갈수록 드롭이 귀하다 " .. i)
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
	t.ok(ids[Config.BOSS_SKIN], "보스 스킨이 목록에 있다")
	t.eq(bossSkins, 1, "보스가 주는 스킨은 하나")
	t.ok(Config.AUTOSAVE_SECONDS >= 30, "자동 저장 간격은 너무 짧지 않게")
end)

test("피해·비용·속도 계산", function(t)
	local m = modules(t)
	local F, Config = m.Formulas, m.Config
	t.eq(F.arrowDamage(1, 0), 10, "나무 화살 기본 피해")
	t.eq(F.arrowDamage(1, 5), 20, "나무 화살 5강(+100%)")
	t.eq(F.arrowDamage(1, 10), 30, "나무 화살 10강(3배)")
	t.eq(F.arrowDamage(5, 10), 7680, "거대 화살 10강")
	t.eq(F.arrowDamage(9, 0), 0, "없는 화살")
	t.eq(F.attackSpeed(0), 2, "기본 공격 속도")
	t.eq(F.attackSpeed(Config.Speed.maxLevel), 6, "최고 공격 속도")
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
		gates = { true, 1, false },
		kills = "many",
		pity = { 3 },
		skins = { "ember", "sky", "ember", 5, "nope", "default" },
		skin = "nope",
		seconds = 12.9,
	})
	t.eq(broken.gold, 0, "골드는 0 아래로 못 간다")
	t.eq(broken.mats, { 3, 0, 0, 2, 1e15 }, "재료: 이상한 값은 0, 소수는 버림, 너무 큰 값은 자름")
	t.eq(broken.owned, { true, true, false, true, false }, "첫 화살은 늘 가진다, true 만 인정")
	t.eq(broken.enh, { Config.Enhance.maxLevel, 0, 4, 0, 0 }, "강화는 0~최고 사이")
	t.eq(broken.equipped, 4, "가진 화살이면 그대로 든다")
	t.eq(broken.speedLv, Config.Speed.maxLevel, "공격 속도 상한")
	t.eq(broken.critLv, 0, "치명타 하한")
	t.eq(broken.gates, { true, false, false, false, false }, "true 만 인정")
	t.eq(broken.kills, { 0, 0, 0, 0, 0 }, "표가 아니면 0")
	t.eq(broken.pity, { 3, 0, 0, 0, 0 }, "모자란 칸은 0")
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
	t.eq(Profile.totalKills({ kills = { 1, 2, 3, 4, 5 } }), 15, "잡은 수 합")
	t.eq(Profile.bestOwned(broken), 4, "가장 좋은 화살")
end)

test("화살 한 발: 튕김, 성문, 보스", function(t)
	local m = modules(t)
	local Rules, Profile, Config = m.Rules, m.Profile, m.Config
	local profile = Profile.new()
	local session = Rules.newSession(profile)
	t.eq(session.gateHp, { 250, 2500, 15000, 90000, 550000 }, "처음 성문 체력")
	t.eq(session.bossHp[1], 300, "처음 보스 체력")

	-- 나무 화살로 2번 성문: 튕긴다
	local blocked = Rules.resolveShot(profile, session, 2, constant(0.9))
	t.eq(blocked.kind, Rules.KIND_BLOCKED, "튕김")
	t.eq(blocked.damage, 0, "튕기면 피해 없음")
	t.eq(session.gateHp[2], 2500, "튕기면 체력 그대로")
	t.eq(blocked.maxHp, 2500, "튕겨도 체력 정보는 준다")

	-- 1번 성문: 치명타 아님(0.9), 10씩 깎인다
	local hit = Rules.resolveShot(profile, session, 1, constant(0.9))
	t.eq(hit.kind, Rules.KIND_GATE, "성문에 맞음")
	t.eq(hit.damage, 10, "피해 10")
	t.eq(hit.crit, false, "치명타 아님")
	t.eq(hit.hp, 240, "남은 체력")
	t.eq(hit.maxHp, 250, "최대 체력")
	t.eq(hit.flag, false, "아직 안 부서짐")

	-- 치명타(주사위 0.01 < 5%)
	local crit = Rules.resolveShot(profile, session, 1, constant(0.01))
	t.eq(crit.crit, true, "치명타")
	t.eq(crit.damage, 10 * Config.Crit.multiplier, "치명타 피해 2배")
	t.eq(crit.hp, 220, "치명타 뒤 체력")

	-- 성문을 부술 때까지
	local shots = 0
	local last
	repeat
		last = Rules.resolveShot(profile, session, 1, constant(0.9))
		shots += 1
	until last.flag
	t.eq(shots, 22, "남은 220을 10씩")
	t.eq(last.hp, 0, "성문 체력 0")
	t.eq(profile.gates[1], true, "성문 부서짐 기록")
	t.eq(session.bossHp[1], 300, "보스가 가득 찬 체력으로 나온다")

	-- 보스: 죽기 직전까지
	for _ = 1, 29 do
		local result, loot = Rules.resolveShot(profile, session, 1, constant(0.9))
		t.eq(result.kind, Rules.KIND_BOSS, "보스에 맞음")
		t.eq(loot, nil, "아직 전리품 없음")
	end
	t.eq(session.bossHp[1], 10, "보스 체력 10 남음")

	-- 마지막 한 발: 치명타 아님(0.9), 재료 주사위 0.5 -> 2개, 드롭 주사위 0.99 -> 실패
	local kill, loot = Rules.resolveShot(profile, session, 1, dice({ 0.9, 0.5, 0.99 }))
	t.eq(kill.flag, true, "보스 쓰러짐")
	t.eq(kill.hp, 0, "쓰러진 순간 체력 0")
	t.eq(session.bossHp[1], 300, "바로 다시 가득 찬다(즉시 젠)")
	t.ok(loot ~= nil, "전리품이 있다")
	t.eq(loot.gold, 10, "골드")
	t.eq(loot.mats, 2, "재료 2개")
	t.eq(loot.arrow, 0, "화살은 안 나옴")
	t.eq(loot.pity, 1, "천장 1 쌓임")
	t.eq(loot.pityMax, 8, "천장 한도")
	t.eq(profile.gold, 10, "골드가 더해짐")
	t.eq(profile.mats[1], 2, "재료가 더해짐")
	t.eq(profile.kills[1], 1, "잡은 수")
	t.eq(profile.pity[1], 1, "천장 기록")
	t.eq(profile.owned[2], false, "강철 화살 아직 없음")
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
	high.owned = { true, false, true, false, false }
	high.equipped = 3
	Rules.rollLoot(high, 1, dice({ 0, 0 }))
	t.eq(high.owned[2], true, "강철 화살 획득")
	t.eq(high.equipped, 3, "더 좋은 화살을 들고 있으면 그대로")

	-- 마지막 보스는 스킨
	local king = Profile.new()
	local skinLoot = Rules.rollLoot(king, Config.TIERS, dice({ 0.5, 0.0 }))
	t.eq(skinLoot.skin, Config.BOSS_SKIN, "스킨 획득")
	t.eq(skinLoot.arrow, 0, "화살은 아님")
	t.ok(Profile.hasEarnedSkin(king, Config.BOSS_SKIN), "스킨 기록")
	t.eq(king.skin, "default", "스킨은 자동으로 바꾸지 않는다")
	local skinAgain = Rules.rollLoot(king, Config.TIERS, dice({ 0.5 }))
	t.eq(skinAgain.skin, "", "스킨은 한 번만")
	t.eq(#king.skins, 2, "스킨 중복 없음")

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
	t.eq((Rules.enhance(profile, 6)), false, "6번 화살 없음")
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
	local none = { false, false, false, false, false }
	local all = { true, true, true, true, true }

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

test("기본 수치로 끝까지 갈 수 있고, 걸리는 시간이 정해 둔 범위 안이다", function(t)
	local m = modules(t)
	local Balance = require("../harness/Balance")
	local s = Balance.summary(m, 300, { efficiency = 0.85 })
	local minutes = function(seconds)
		return seconds / 60
	end
	-- 수치(Config.luau)를 바꿔서 이 시험이 실패하면, tools/balance.sh 로 표를 보고 아래 범위를 뜻에 맞게 고치면 된다.
	t.between(minutes(s.stages[1].time.p50), 0.5, 2.5, "첫 화살(강철)은 금방 나온다(분)")
	t.between(minutes(s.allArrows.p50), 10, 40, "화살 5종을 모두 모으는 시간(분, 보통)")
	t.between(minutes(s.total.p50), 15, 75, "마지막 스킨까지(분, 보통)")
	t.ok(minutes(s.total.max) < 150, "운이 아주 나빠도 끝이 있다(천장)")
	for i, stage in s.stages do
		t.between(stage.gate.p50, 10, 90, "성문 하나를 부수는 시간(초) " .. i)
		t.between(stage.time.p50 / math.max(stage.kills.p50, 1), 8, 45, "보스 한 마리쯤에 드는 시간(초) " .. i)
		t.ok(stage.kills.max <= m.Config.Stages[i].pity, "천장을 넘지 않는다 " .. i)
		if i > 1 then
			t.ok(stage.time.p50 > s.stages[i - 1].time.p50, "뒤로 갈수록 오래 걸린다 " .. i)
		end
	end
	-- 강화를 전혀 사지 않아도 끝낼 수는 있다
	local bare = Balance.summary(m, 60, { efficiency = 0.85, upgrades = false })
	t.ok(bare.allArrows.p50 > s.allArrows.p50 * 1.5, "강화를 사면 눈에 띄게 빨라진다")
	t.ok(minutes(bare.total.max) < 600, "강화 없이도 끝은 있다")
end)
