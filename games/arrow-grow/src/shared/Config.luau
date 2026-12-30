--!strict
-- 게임의 숫자와 이름은 모두 이 파일에 있다. 난이도나 확률을 바꾸려면 여기만 고치면 된다.

local Types = require(script.Parent:WaitForChild("Types"))

local Config = {}

Config.SAVE_VERSION = 1
Config.STORE_NAME = "ArrowGrow_v1" -- 저장소 이름. 바꾸면 기존 저장 자료와 끊어진다
Config.AUTOSAVE_SECONDS = 60

Config.TIERS = 5 -- 화살 종류 수이자 성 개수

-- 화살. 활은 바뀌지 않고 화살만 바뀐다.
Config.Arrows = {
	{ name = "나무 화살", short = "나무", damage = 10, matName = "나무 조각", length = 3.4, thickness = 0.22 },
	{ name = "강철 화살", short = "강철", damage = 40, matName = "강철 조각", length = 4.0, thickness = 0.28 },
	{ name = "금 화살", short = "금", damage = 160, matName = "금 조각", length = 4.8, thickness = 0.36 },
	{ name = "다이아몬드 화살", short = "다이아", damage = 640, matName = "다이아 조각", length = 6.0, thickness = 0.48 },
	{ name = "거대 화살", short = "거대", damage = 2560, matName = "거목 조각", length = 15, thickness = 1.5 },
} :: { Types.ArrowDef }

-- 성. n번 성문은 n번 화살 이상으로만 부술 수 있고, n번 보스는 n+1번 화살을 확률로 떨어뜨린다.
-- 마지막 성의 보스는 화살 대신 스킨(불씨 꼬리)을 떨어뜨린다.
Config.Stages = {
	{
		gateName = "나무 성문",
		bossName = "통나무 대장",
		gateHp = 250,
		bossHp = 300,
		gold = 10,
		matMin = 1,
		matMax = 3,
		dropChance = 0.25,
		pity = 8,
		gateW = 14,
		gateH = 16,
		bossH = 12,
		castleW = 64,
		wallH = 24,
		towerH = 34,
		towerW = 12,
	},
	{
		gateName = "강철 성문",
		bossName = "철갑 기사",
		gateHp = 2500,
		bossHp = 2000,
		gold = 50,
		matMin = 1,
		matMax = 3,
		dropChance = 0.10,
		pity = 25,
		gateW = 16,
		gateH = 19,
		bossH = 15,
		castleW = 72,
		wallH = 28,
		towerH = 40,
		towerW = 13,
	},
	{
		gateName = "황금 성문",
		bossName = "황금 골렘",
		gateHp = 15000,
		bossHp = 13000,
		gold = 250,
		matMin = 1,
		matMax = 3,
		dropChance = 0.06,
		pity = 40,
		gateW = 19,
		gateH = 23,
		bossH = 18,
		castleW = 84,
		wallH = 33,
		towerH = 47,
		towerW = 15,
	},
	{
		gateName = "수정 성문",
		bossName = "수정 거인",
		gateHp = 90000,
		bossHp = 85000,
		gold = 1250,
		matMin = 1,
		matMax = 3,
		dropChance = 0.04,
		pity = 60,
		gateW = 23,
		gateH = 28,
		bossH = 22,
		castleW = 98,
		wallH = 39,
		towerH = 56,
		towerW = 17,
	},
	{
		gateName = "거인의 성문",
		bossName = "성의 왕",
		gateHp = 550000,
		bossHp = 550000,
		gold = 6000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.025,
		pity = 100,
		gateW = 30,
		gateH = 38,
		bossH = 31,
		castleW = 124,
		wallH = 50,
		towerH = 72,
		towerW = 20,
	},
} :: { Types.StageDef }

-- 화살 강화: 그 화살의 재료를 써서 피해를 올린다. 실패는 없다.
Config.Enhance = {
	maxLevel = 10,
	damagePerLevel = 0.2, -- 1강마다 피해 +20% (10강이면 3배)
	costBase = 2, -- 0강 -> 1강에 드는 재료 수
	costStep = 2, -- 한 단계 오를 때마다 더 드는 재료 수
}

-- 공격 속도: 마우스를 누르고 있을 때 1초에 나가는 화살 수.
Config.Speed = {
	base = 2.0,
	perLevel = 0.25,
	maxLevel = 16, -- 16강이면 1초에 6발
	costBase = 30,
	costGrowth = 1.7,
}

-- 치명타: 확률로 피해가 배로 들어간다.
Config.Crit = {
	base = 0.05,
	perLevel = 0.03,
	maxLevel = 15, -- 15강이면 50%
	multiplier = 2,
	costBase = 40,
	costGrowth = 1.7,
}

Config.Combat = {
	range = 260, -- 이보다 먼 목표는 맞지 않는다(스터드)
	arrowSpeed = 260, -- 화살이 날아가는 빠르기(스터드/초). 보이는 것에만 쓴다
	hitPadding = 1.5, -- 맞는 범위를 목표보다 조금 넉넉하게 잡는다(스터드)
	bucketSize = 3, -- 서버가 한꺼번에 받아 주는 화살 수(통신이 몰려 올 때 대비)
	rateTolerance = 1.15, -- 서버가 허용하는 발사 빠르기 여유(15%)
	actionsPerSecond = 15, -- 강화 같은 요청을 1초에 받는 한도
}

-- 스킨. 화살의 꼬리 빛과 맞았을 때 튀는 빛만 바꾼다. 세기는 바꾸지 않는다.
Config.Skins = {
	{ id = "default", name = "기본", desc = "처음부터 쓰는 꼬리", source = "free", passId = 0, price = 0 },
	{
		id = "ember",
		name = "불씨 꼬리",
		desc = "성의 왕이 낮은 확률로 떨어뜨린다",
		source = "boss",
		passId = 0,
		price = 0,
	},
	{ id = "sky", name = "하늘빛 꼬리", desc = "맑은 하늘색 빛", source = "pass", passId = 0, price = 49 },
	{ id = "rose", name = "장미 꼬리", desc = "분홍빛 꽃잎", source = "pass", passId = 0, price = 49 },
	{ id = "rainbow", name = "무지개 꼬리", desc = "일곱 빛깔", source = "pass", passId = 0, price = 99 },
} :: { Types.SkinDef }

Config.BOSS_SKIN = "ember" -- 마지막 보스가 떨어뜨리는 스킨

return Config
