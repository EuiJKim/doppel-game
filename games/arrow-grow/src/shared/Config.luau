--!strict
-- 게임의 숫자와 이름은 모두 이 파일에 있다. 난이도나 확률을 바꾸려면 여기만 고치면 된다.

local Types = require(script.Parent:WaitForChild("Types"))

local Config = {}

Config.SAVE_VERSION = 2
Config.STORE_NAME = "ArrowGrow_v1" -- 저장소 이름. 바꾸면 기존 저장 자료와 끊어진다
Config.AUTOSAVE_SECONDS = 60

Config.TIERS = 10 -- 화살 종류 수이자 성 개수

-- 화살. 활은 바뀌지 않고 화살만 바뀐다.
Config.Arrows = {
	{
		name = "나무 화살",
		short = "나무",
		damage = 10,
		matName = "나무 조각",
		length = 3.4,
		thickness = 0.22,
		forks = 1,
		body = 0,
	},
	{
		name = "강철 화살",
		short = "강철",
		damage = 40,
		matName = "강철 조각",
		length = 4.0,
		thickness = 0.28,
		forks = 2,
		body = 0,
	},
	{
		name = "금 화살",
		short = "금",
		damage = 160,
		matName = "금 조각",
		length = 4.8,
		thickness = 0.36,
		forks = 2,
		body = 0,
	},
	{
		name = "다이아몬드 화살",
		short = "다이아",
		damage = 640,
		matName = "다이아 조각",
		length = 6.0,
		thickness = 0.48,
		forks = 3,
		body = 0,
	},
	{
		name = "거대 통나무",
		short = "통나무",
		damage = 2560,
		matName = "거목 조각",
		length = 15,
		thickness = 1.5,
		forks = 3,
		body = 3.3,
	},
	{
		name = "기차",
		short = "기차",
		damage = 10240,
		matName = "쇳조각",
		length = 18,
		thickness = 1.2,
		forks = 4,
		body = 6,
	},
	{
		name = "고래",
		short = "고래",
		damage = 40960,
		matName = "진주",
		length = 18,
		thickness = 1.2,
		forks = 4,
		body = 8,
	},
	{
		name = "성",
		short = "성",
		damage = 163840,
		matName = "성돌",
		length = 16,
		thickness = 1.2,
		forks = 5,
		body = 10,
	},
	{
		name = "화산",
		short = "화산",
		damage = 655360,
		matName = "용암석",
		length = 16,
		thickness = 1.2,
		forks = 5,
		body = 12,
	},
	{
		name = "달",
		short = "달",
		damage = 2621440,
		matName = "달돌",
		length = 14,
		thickness = 1.2,
		forks = 6,
		body = 14,
	},
} :: { Types.ArrowDef }

-- 성. n번 성문은 n번 화살 이상으로만 부술 수 있고, n번 보스는 n+1번 화살을 확률로 떨어뜨린다.
-- 마지막 성의 보스는 화살 대신 스킨(불씨 꼬리)을 떨어뜨린다.
Config.Stages = {
	{
		gateName = "나무 성문",
		bossName = "통나무 대장",
		gateHp = 300,
		bossHp = 360,
		gold = 20, -- 성문 조각이 18개라 조각마다 1골드 이상 나오려면 18보다 커야 한다
		matMin = 1,
		matMax = 3,
		dropChance = 0.25,
		pity = 8,
		gateCells = 18,
		armorCells = 8,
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
		gateHp = 6500,
		bossHp = 5200,
		gold = 50,
		matMin = 1,
		matMax = 3,
		dropChance = 0.12,
		pity = 20,
		gateCells = 20,
		armorCells = 8,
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
		gateHp = 40000,
		bossHp = 36000,
		gold = 250,
		matMin = 1,
		matMax = 3,
		dropChance = 0.08,
		pity = 30,
		gateCells = 24,
		armorCells = 10,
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
		gateHp = 360000,
		bossHp = 300000,
		gold = 1250,
		matMin = 1,
		matMax = 3,
		dropChance = 0.06,
		pity = 40,
		gateCells = 26,
		armorCells = 10,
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
		gateHp = 1800000,
		bossHp = 1700000,
		gold = 6000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.045,
		pity = 55,
		gateCells = 28,
		armorCells = 10,
		gateW = 30,
		gateH = 38,
		bossH = 31,
		castleW = 124,
		wallH = 50,
		towerH = 72,
		towerW = 20,
	},
	{
		gateName = "기차역 성문",
		bossName = "무쇠 역장",
		gateHp = 12000000,
		bossHp = 12000000,
		gold = 24000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.027,
		pity = 90,
		gateCells = 30,
		armorCells = 12,
		gateW = 31,
		gateH = 41,
		bossH = 34,
		castleW = 120,
		wallH = 53,
		towerH = 74,
		towerW = 20,
	},
	{
		gateName = "바닷속 성문",
		bossName = "심해 대왕",
		gateHp = 60000000,
		bossHp = 60000000,
		gold = 100000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.018,
		pity = 130,
		gateCells = 30,
		armorCells = 12,
		gateW = 32,
		gateH = 44,
		bossH = 37,
		castleW = 120,
		wallH = 56,
		towerH = 77,
		towerW = 20,
	},
	{
		gateName = "구름 성문",
		bossName = "천둥 장군",
		gateHp = 350000000,
		bossHp = 350000000,
		gold = 400000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.012,
		pity = 180,
		gateCells = 30,
		armorCells = 12,
		gateW = 33,
		gateH = 47,
		bossH = 40,
		castleW = 120,
		wallH = 59,
		towerH = 80,
		towerW = 20,
	},
	{
		gateName = "불의 산문",
		bossName = "용암 군주",
		gateHp = 1600000000,
		bossHp = 1600000000,
		gold = 1600000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.009,
		pity = 240,
		gateCells = 30,
		armorCells = 12,
		gateW = 34,
		gateH = 51,
		bossH = 44,
		castleW = 120,
		wallH = 63,
		towerH = 84,
		towerW = 20,
	},
	{
		gateName = "밤하늘의 문",
		bossName = "별지기",
		gateHp = 8000000000,
		bossHp = 8000000000,
		gold = 6400000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.01,
		pity = 200,
		gateCells = 30,
		armorCells = 12,
		gateW = 36,
		gateH = 55,
		bossH = 48,
		castleW = 120,
		wallH = 67,
		towerH = 88,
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
	maxLevel = 24, -- 24강이면 1초에 8발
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

-- 폭풍: 맞히고 있으면 차고, 가득 차면 저절로 시작한다. 끝에 큰 한 방이 저절로 나간다. 모두 서버가 센다.
Config.Storm = {
	fillSeconds = 20, -- 맞힌 화살 하나가 (1 / 공격 속도)초만큼 채운다
	baseSeconds = 5,
	perLevel = 0.5,
	maxLevel = 10, -- 10강이면 10초
	costBase = 2000,
	costGrowth = 3,
	unlockStage = 3, -- 이 성의 문을 부수면 강화할 수 있다
	multiplier = 2, -- 폭풍 동안 화살 수와 피해
	finaleSeconds = 3, -- 큰 한 방 = 이만큼 쏜 피해
	finaleDelay = 0.7, -- 큰 한 방이 떨어지는 시간(초). 그동안 보통 화살은 그대로 맞는다
	startCharge = 0.5, -- 접속했을 때 차 있는 정도
}

-- 황금 보스
Config.Golden = {
	chance = 0.05,
	pity = 30, -- 이만큼 안 나오면 반드시
	first = 6, -- 아직 황금 보스를 만난 적이 없는 사람에게는 늦어도 이 마리째
	hpScale = 0.6,
	goldScale = 10,
	matBonus = 5,
	seconds = 20,
}

-- 성벽 조각. 내 화면에서만 부서지고 골드는 주지 않는다.
Config.Wall = { cells = 40, strayShare = 0.25, straysPerCell = 2, minGap = 1.2, regrowSeconds = 25, finaleCells = 5 }

-- 그리는 한도. 넘치면 그림만 줄이고 피해는 그대로다. 실제 기기에서 확인하지 못한 값이다.
Config.Draw = {
	desktop = { own = 60, others = 30, debris = 120, numbers = 8, hitSounds = 10, stick = 0.6 },
	touch = { own = 30, others = 12, debris = 60, numbers = 5, hitSounds = 8, stick = 0.4 },
	bodiesPerSecond = 1.5, -- 큰 몸통(통나무, 기차, 달 ...)은 1초에 이만큼만 그리고 나머지는 작은 것으로 쏟는다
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
	{
		id = "meteor",
		name = "별똥별 꼬리",
		desc = "별지기가 낮은 확률로 떨어뜨린다",
		source = "boss",
		passId = 0,
		price = 0,
	},
	{ id = "sky", name = "하늘빛 꼬리", desc = "맑은 하늘색 빛", source = "pass", passId = 0, price = 49 },
	{ id = "rose", name = "장미 꼬리", desc = "분홍빛 꽃잎", source = "pass", passId = 0, price = 49 },
	{ id = "rainbow", name = "무지개 꼬리", desc = "일곱 빛깔", source = "pass", passId = 0, price = 99 },
} :: { Types.SkinDef }

-- 보스가 떨어뜨리는 스킨. 그 성의 다음 화살을 가진 뒤에 굴린다.
Config.BossSkins = {
	{ stage = 5, id = "ember", chance = 0.025, pity = 100 },
	{ stage = 10, id = "meteor", chance = 0.01, pity = 200 },
}

return Config
