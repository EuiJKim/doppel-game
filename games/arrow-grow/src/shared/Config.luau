--!strict
-- 게임의 숫자와 이름은 모두 이 파일에 있다. 난이도나 확률을 바꾸려면 여기만 고치면 된다.

local Types = require(script.Parent:WaitForChild("Types"))

local Config = {}

-- 저장 칸을 늘려 게시할 때마다 올린다. 옛 서버는 번호가 더 큰 저장을 덮어쓰지 않으므로, 모르는 칸을 지우지 못한다.
Config.SAVE_VERSION = 6
Config.STORE_NAME = "ArrowGrow_v1" -- 저장소 이름. 바꾸면 기존 저장 자료와 끊어진다
Config.AUTOSAVE_SECONDS = 60

Config.TIERS = 10 -- 땅에 서 있는 성 개수이자, 아래 표에 하나씩 적어 둔 화살 수
Config.MAX_STAGE = 120 -- 화살과 성 번호의 끝. 11번부터는 아래 Deep 으로 셈한다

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
-- 10번 보스는 11번 화살과 따로 별똥별 꼬리도 굴린다.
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
		gateHp = 3900,
		bossHp = 5200,
		gold = 50,
		matMin = 1,
		matMax = 3,
		dropChance = 0.2, -- 2~5번 성: 처음 온 사람 열에 여덟 넘게 10분 안에 기차를 얻는다(tests/suites/v6_leap)
		pity = 7,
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
		gateHp = 22000,
		bossHp = 26000, -- 이 성에서 오래 막히지 않게 무르고 잘 나온다. 처음 하는 사람의 90%가 200초 안에 지나간다(tests/suites/review32)
		gold = 250,
		matMin = 1,
		matMax = 3,
		dropChance = 0.2,
		pity = 6,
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
		gateHp = 185000,
		bossHp = 300000,
		gold = 1250,
		matMin = 1,
		matMax = 3,
		dropChance = 0.1,
		pity = 12,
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
		gateHp = 950000,
		bossHp = 1700000,
		gold = 6000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.05,
		pity = 14, -- 더 풀면 큰 나무와 성의 왕을 짧게 보고 지나간다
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
		dropChance = 0.05,
		pity = 40,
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
		gateHp = 120000000,
		bossHp = 120000000,
		gold = 100000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.05,
		pity = 40,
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
		gateHp = 1200000000,
		bossHp = 1200000000,
		gold = 400000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.05,
		pity = 40,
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
		gateHp = 12000000000,
		bossHp = 12000000000,
		gold = 1600000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.05,
		pity = 40,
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
		gateHp = 120000000000,
		bossHp = 120000000000,
		gold = 6400000,
		matMin = 1,
		matMax = 3,
		dropChance = 0.05,
		pity = 40,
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

-- 끝없는 성(11번부터). 10번 성 자리에서 색과 재질만 바꿔 다시 선다.
-- 체력 10배, 화살 4배, 강화 비용 1.8배는 함께 움직여야 한다. 하나만 고치면 며칠 만에 숫자가 터진다.
Config.Deep = {
	hpGrowth = 10,
	goldGrowth = 4,
	damageGrowth = 4,
	dropChance = 0.08,
	pity = 25,
	patience = 540, -- 그 번호에 온 뒤 이만큼 쏘았으면, 못 얻은 횟수가 모자라도 다음에 잡는 보스가 꼭 준다(초)
	goldGrains = 3, -- 깊은 성의 골드는 조각 하나를 이만큼 더 잘게 나누어 준다. 조각이 안 떨어져도 금화가 튄다. 합은 같다
	armorCells = 24, -- 벽에 막혀 보스가 오래 버틸 때도 조각과 골드가 자주 떨어지게 한다
	firstBody = 5, -- 통나무부터 달까지 여섯 몸통을 돌려 쓴다
	finishes = { "얼음", "불", "수정", "황금", "무지개", "은하" },
}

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

-- 화살 힘: 모든 화살의 피해가 곱으로 오른다. 끝이 없다.
Config.Power = { perLevel = 1.15, costBase = 6000, costGrowth = 1.8 }

-- 골드 자석: 성문과 보스가 주는 골드가 는다. 끝이 없다.
Config.Magnet = { perLevel = 0.1, costBase = 400, costGrowth = 1.8 }

-- 수정으로 사는 강화. 환생해도 남는다.
Config.Blast = { perLevel = 0.1, costBase = 10, costStep = 3 } -- 폭발: 모든 화살의 피해
Config.Eye = { perLevel = 0.1, costBase = 15, costGrowth = 1.25 } -- 재료 눈썰미: 재료와 수정
Config.Finale = { perLevel = 0.5, maxLevel = 20, costBase = 15, costGrowth = 1.25 } -- 큰 한 방이 담는 시간(초)

-- 마차 길과 채석장. 체력과 골드는 지금 가진 가장 높은 화살 번호의 보스에 대한 배수다.
-- 짐은 그곳을 비운 동안 찬다. 짐이 떨어지면 빈 것이 나오고 empty 배만 준다.
Config.Field = {
	empty = 0.15,
	wagon = {
		name = "마차 길",
		unlockStage = 3, -- 이 성의 문을 한 번 부수면 열리고, 환생해도 열려 있다
		hp = 0.12,
		cells = 8,
		gold = 0.84,
		crossSeconds = 12, -- 이 시간 동안 지나가고, 못 부쉈으면 부서진 그대로 다시 온다
		gap = 0.5, -- 쓰러진 뒤 다음 것이 나오기까지(초)
		load = 30,
		perMinute = 5,
		awayPerHour = 15, -- 접속하지 않은 동안 쌓이는 짐
		awayLoad = 120,
		trainEvery = 12, -- 황금 기차가 오는 차례
		trainHp = 1,
		trainCells = 20,
		trainGold = 11,
		rushAway = 3600, -- 이보다 오래 비웠다가 들어오면 밀린 마차를 한꺼번에 부순다(초)
		rushSeconds = 30, -- 그동안은 폭풍이 꺼지지 않는다
		rushGap = 0.1,
		-- 밀린 마차는 그때의 힘에 맞춰 무르다. 며칠째든 30초에 이만큼 터진다. 주는 것과 쓰는 짐은 보통 마차와 같아서,
		-- 받는 골드의 합은 쌓인 짐(비운 시간)으로만 정해진다.
		rushCount = 70,
		rushAim = 0.85, -- 이만큼 맞힌다고 보고 맞춘다
		rushTrainHp = 3, -- 밀린 줄의 황금 기차 체력 = 밀린 마차의 이만큼
		rushTrain = 5, -- 밀린 마차 가운데 이 차례에 황금 기차가 있다
		fragPerArrow = 0.15, -- 짐이 찬 황금 기차가 주는 별 조각 = 화살 번호의 이만큼(적어도 1)
	},
	rock = {
		name = "채석장",
		unlockStage = 4,
		hp = 3,
		firstHp = 0.4, -- 이번 판에 처음 간 때의 첫 수정은 금이 가 있어 이만큼만 단단하다. 주는 것은 같다
		cells = 36,
		mats = 12,
		crystals = 12,
		gap = 1.5,
		load = 2,
		perMinute = 0.28,
	},
}

-- 환생
Config.Rebirth = {
	tier = 6, -- 이번 판에 이 화살을 얻어야 한다
	wearFirst = 720, -- 첫 판만: 운이 좋아 12분 안에 6번 화살을 얻어도 한 판을 맛본 뒤에 환생한다
	wearBase = 480, -- 활시위가 닳는 시간(쏘고 있는 초). 얕은 환생을 되풀이하지 못하게 한다
	wearStep = 15, -- 환생할 때마다 더
	wearMax = 1200,
	startRecord = 5, -- 첫 환생이 넘어야 하는 기록
	recordStars = 10, -- 지난 환생 기록을 넘은 화살마다 받는 별
	forksBase = 2, -- 환생한 사람은 모든 화살이 적어도 (이 값 + 환생 수) 갈래
	forksMax = 6,
	stuckSeconds = 180, -- 다음 화살이 이보다 오래 걸릴 것 같으면 환생이 낫다고 알린다
	firstGate = 10, -- 환생한 뒤의 첫 성문은 많아야 이만큼(초) 쏘면 부서진다. 골드가 하나도 없어 힘을 못 올리는 때다
	startBack = 15, -- 시작 화살은 최고 기록보다 이만큼 아래까지만
}

-- 별 강화. 환생해도 남는다. cost = base + step * 지금 단계
Config.Stars = {
	{ id = "power", name = "별의 힘", base = 3, step = 1, perLevel = 1.25 },
	{ id = "gold", name = "황금 별", base = 3, step = 2, perLevel = 0.25 },
	{ id = "crystal", name = "수정 별", base = 3, step = 2, perLevel = 0.25 },
	{ id = "start", name = "시작 화살", base = 2, step = 1, perLevel = 1 },
} :: { Types.StarDef }

-- 빛의 단계. 이제까지 가장 높았던 1초 피해가 need 를 넘으면 오르고, 내려가지 않는다.
-- parts(더하는 파트)와 rate(초당 입자)는 지금 쓰는 것 위에 더하는 상한이다. 실제 기기에서 확인하지 못한 값이다.
Config.LIGHT_MAX = 12 -- 그림이 있는 단계까지만 오른다
Config.Light = {
	{ name = "맨 화살", need = 0, parts = { desktop = 0, touch = 0 }, rate = { desktop = 0, touch = 0 } },
	{ name = "불씨", need = 500, parts = { desktop = 0, touch = 0 }, rate = { desktop = 10, touch = 6 } },
	{ name = "불꽃", need = 3e4, parts = { desktop = 4, touch = 2 }, rate = { desktop = 20, touch = 10 } },
	{ name = "번개", need = 1e6, parts = { desktop = 6, touch = 3 }, rate = { desktop = 12, touch = 6 } },
	{ name = "서리", need = 1e8, parts = { desktop = 8, touch = 4 }, rate = { desktop = 12, touch = 6 } },
	{ name = "꽃잎", need = 1e11, parts = { desktop = 8, touch = 4 }, rate = { desktop = 24, touch = 12 } },
	{ name = "무지개", need = 1e14, parts = { desktop = 8, touch = 4 }, rate = { desktop = 16, touch = 8 } },
	{ name = "오로라", need = 1e17, parts = { desktop = 10, touch = 5 }, rate = { desktop = 10, touch = 6 } },
	{ name = "유성", need = 1e20, parts = { desktop = 12, touch = 6 }, rate = { desktop = 20, touch = 10 } },
	{ name = "달무리", need = 1e25, parts = { desktop = 14, touch = 6 }, rate = { desktop = 16, touch = 8 } },
	{ name = "은하", need = 1e32, parts = { desktop = 14, touch = 6 }, rate = { desktop = 24, touch = 12 } },
	{ name = "새벽", need = 1e39, parts = { desktop = 16, touch = 8 }, rate = { desktop = 24, touch = 12 } },
}

-- 계속 쏘기: 이만큼 아무 조작이 없으면 멈춘다(초).
Config.AUTO_IDLE_SECONDS = 120

-- 한 발에 보스가 쓰러질 만큼 세지면 소식이 쏟아지므로 이 간격으로 모아 보인다(초).
Config.BATCH_SECONDS = 0.25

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

-- 새로 간 성의 첫 보스는 무너진 문에 깔려 체력이 이만큼 깎인 채 나온다.
Config.CRUSH = 0.4

-- 처음 온 사람의 1번 성: 첫 명중에 폭풍이 터지고, 첫 보스는 문에 깔려 체력이 이만큼 깎인 채 나오고, 꼭 2번 화살을 준다.
Config.FIRST_CRUSH = 0.87
Config.FIRST_GATE = 2.2 -- 그 사람의 첫 성문은 같은 화살에 이만큼 더 깎인다

-- 같은 곳에서 함께 쏘는 사람이 있으면: 폭풍이 그만큼 빨리 찬다. 한 사람이 성을 무너뜨리면 옆 사람의 폭풍이 cheer 만큼
-- 바로 차고 조각이 seconds 초 쏟아진다(gap 초에 한 번). 골드와 확률과 피해는 그대로다.
Config.Together = { charge = 1.2, cheer = 0.25, gap = 10, seconds = 3 }

-- 조각 비(shared/Rain): 새 일 없이 이만큼(초) 지나면 다음 보스에게서 쏟아지고 폭풍이 바로 터진다.
Config.Rain = { seconds = 45, fromStage = 2 }

-- 성벽 조각. 내 화면에서만 부서지고 골드는 주지 않는다.
Config.Wall = { cells = 40, strayShare = 0.25, straysPerCell = 2, minGap = 1.2, regrowSeconds = 25, finaleCells = 5 }

-- 성마다 크게 부서지는 장치(docs/design-castles.md).
-- **on 을 false 로 바꾸면 장치가 없던 때와 똑같다.** 사람이 둘을 견주어 볼 때 이것만 바꾼다.
-- 골드나 피해는 더 주지 않는다. 장치를 맞혀도 성문이나 보스를 맞힌 것과 같다.
Config.Toy = {
	on = true,
	-- 장치가 있는 성의 자리. 2, 4, 6~10번은 client/Toy02 ... Toy10 파일이 만든다. 파일이 비어 있으면 화면은 조용히 넘어간다.
	slots = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 },
	idle = 12, -- 성문이나 보스를 이만큼 맞히면 저절로 터진다(초)
	quick = { idle = 4, rebirths = 40 }, -- 환생할수록 빨라져, 이 번째부터는 이만큼에 터진다(초)
	shots = 3, -- 장치를 직접 맞히면 이만큼에 터진다(발)
	rest = 20, -- 터진 뒤 다시 서기까지. 그때 부서진 벽도 함께 솟는다(초)
	grace = 3, -- 터진 뒤에도 그 자리로 날아온 화살을 이만큼은 맞은 것으로 친다(초)
	look = 1.5, -- 휴대전화에서 장치를 톡 두드리면 이만큼 그리로 쏜다(초)
	moving = 30, -- 장치가 한 프레임에 옮기는 파트 수의 한도
}

-- 그리는 한도. own 은 1초에 그리는 내 화살, storm 은 폭풍 동안의 그것이다. 넘치면 그림만 줄이고 피해는 그대로다. 실제 기기에서 확인하지 못한 값이다.
Config.Draw = {
	desktop = { own = 60, storm = 60, others = 30, debris = 120, numbers = 8, hitSounds = 10, stick = 0.6 },
	touch = { own = 30, storm = 18, others = 12, debris = 40, numbers = 5, hitSounds = 8, stick = 0.4 },
	bodiesPerSecond = 1.5, -- 큰 몸통(통나무, 기차, 달 ...)은 1초에 이만큼만 그리고 나머지는 작은 것으로 쏟는다
}

-- 스킨. 화살의 꼬리 빛과 맞았을 때 튀는 빛만 바꾼다. 세기는 바꾸지 않는다.
Config.Skins = {
	{ id = "default", name = "기본", desc = "처음부터 쓰는 꼬리", source = "free" },
	{ id = "ember", name = "불씨 꼬리", desc = "성의 왕이 낮은 확률로 떨어뜨린다", source = "boss" },
	{ id = "meteor", name = "별똥별 꼬리", desc = "별지기가 낮은 확률로 떨어뜨린다", source = "boss" },
	{ id = "sky", name = "하늘빛 꼬리", desc = "맑은 하늘색 빛", source = "pass" },
	{ id = "rose", name = "장미 꼬리", desc = "분홍빛 꽃잎", source = "pass" },
	{ id = "rainbow", name = "색동 꼬리", desc = "여러 빛깔", source = "pass" },
} :: { Types.SkinDef }

-- 꾸미기 상점의 게임 패스 번호. 게시한 뒤 만들어서 적는다(README "꾸미기 팔기"). 0이면 "준비 중"이다.
-- 물건의 이름과 설명은 Shop.luau 에 있다. 값은 여기 적지 않는다: 로블록스에 등록한 값을 읽어 보인다.
Config.Passes = {
	sky = 0, -- 하늘빛 꼬리
	rose = 0, -- 장미 꼬리
	rainbow = 0, -- 색동 꼬리
	blast_flower = 0, -- 꽃 불꽃
	blast_star = 0, -- 별 불꽃
	floor_petal = 0, -- 꽃잎 발자국
	bow_wing = 0, -- 날개 활
	bow_moon = 0, -- 초승달 활
	cape_wave = 0, -- 물결 망토
	cape_star = 0, -- 별자리 망토
	stand = 0, -- 보물 진열대
	slots = 0, -- 꾸미기 저장 칸
} :: { [string]: number }

-- 보스가 떨어뜨리는 스킨. 그 성의 다음 화살을 가진 뒤에 굴린다.
-- apart 면 화살과 따로 굴린다: 화살을 먼저 얻게 하면 환생할 때마다 꼬리를 굴려 보지 못한다.
Config.BossSkins = {
	{ stage = 5, id = "ember", chance = 0.025, pity = 100, apart = false },
	{ stage = 10, id = "meteor", chance = 0.01, pity = 200, apart = true },
}

-- 레벨: 부순 조각 하나가 경험치 1. 환생해도 남는다. 다음 레벨에 드는 경험치 = base x 레벨 ^ power.
Config.Level = {
	base = 80,
	power = 1.45,
	max = 999,
	steady = 2, -- 어디서든 맞히고 있으면 1초에
	most = 6, -- 맨 앞의 성과 짐이 있는 섬에서 부순 조각까지 쳐서 1초에 많아야
	purse = 60, -- 모아 두는 한도. 한꺼번에 무너질 때 이만큼까지 한 번에 받는다
	golden = 20, -- 황금 보스
	arrow = 20, -- 새 화살
	rebirth = 200,
	giant = 600, -- 거인을 도움(3분 동안 부술 조각만큼)
	frag = 3, -- 네 갈래를 다 채울 점수가 나온 뒤로는 레벨마다 별 조각을 이만큼
}

-- 여러 단계 뛰기: 새 화살이 나올 때 한 번 굴린다. 팔지 않는다.
Config.Leap = {
	two = 1 / 60,
	twoMost = 120, -- 새 화살을 이만큼 얻을 때까지 안 나왔으면 꼭
	three = 1 / 300,
	threeMost = 450,
	bosses = { 0, 5, 12 }, -- 뛴 단계마다, 새 성에서 한 방에 쓰러지는 보스 수(폭주)
	gap = 1, -- 폭주에서 하나가 무너지고 다음 것이 무너지기까지(초). 남은 수가 많을수록 천천히 시작해 점점 빨라진다
	gapStep = 0.08,
	hush = 1.85, -- 뛴 순간부터 터질 때까지의 쉼(초). 서버는 그때 폭주를 시작하고, 화면은 그때 모두 터뜨린다
	echo = 0.35, -- 쌍둥이 둘째는 쉼이 끝나고 이만큼 더 있다가 떨어진다. 화면의 터짐은 화살이 날아간 만큼(0.34초까지) 늦다
	patience = 150, -- 뛴 판에서는 깊은 성의 보장(Config.Deep.patience)을 이만큼으로 앞당긴다(초)
}

-- 네 갈래 스킬. 점수 하나로 한 단계씩, 위에서 아래로 찬다. big 은 눈에 보이는 것이 달라지는 칸이다.
-- give 의 이름이 하는 일은 Formulas 와 Rules 에 있다. 숫자를 바꾸면 text 도 함께 고친다(tests/suites/skills 가 견준다).
Config.Skills = {
	{
		id = "fire",
		name = "연사",
		say = "더 빨리, 더 많이",
		cells = {
			{ name = "빠른 손", text = "쏘는 빠르기 +5%", ranks = 3, big = false, give = { rate = 0.05 } },
			{
				name = "한 갈래 더",
				text = "화살이 늘 하나 더 나가고 피해 +15%",
				ranks = 1,
				big = true,
				give = { damage = 0.15 },
			},
			{ name = "날카로운 촉", text = "치명타가 0.1배 더 셉니다", ranks = 3, big = false, give = { critPower = 0.1 } },
			{ name = "분신", text = "분신이 곁에서 함께 쏩니다. 피해 +20%", ranks = 1, big = true, give = { clone = 0.2 } },
			{ name = "단단한 화살대", text = "피해 +4%", ranks = 3, big = false, give = { damage = 0.04 } },
			{
				name = "척척 맞는 짝",
				text = "분신이 더 세집니다. 전체 피해 +4%",
				ranks = 3,
				big = false,
				give = { clone = 0.04 },
			},
			{ name = "분신 셋", text = "분신이 셋이 됩니다. 피해 +19%", ranks = 1, big = true, give = { clone = 0.25 } },
		},
	},
	{
		id = "storm",
		name = "폭풍",
		say = "하늘에서 쏟아진다",
		cells = {
			{ name = "먹구름", text = "폭풍이 8% 빨리 찹니다", ranks = 3, big = false, give = { fill = 0.08 } },
			{
				name = "번개 비",
				text = "폭풍에 번개가 섞입니다. 폭풍의 피해 +20%",
				ranks = 1,
				big = true,
				give = { stormPower = 0.2 },
			},
			{ name = "긴 비", text = "폭풍이 0.7초 길어집니다", ranks = 3, big = false, give = { length = 0.7 } },
			{
				name = "구름 친구",
				text = "먹구름이 따라다닙니다. 폭풍이 16% 빨리 차고 15%는 남습니다",
				ranks = 1,
				big = true,
				give = { fill = 0.2, left = 0.15 },
			},
			{ name = "남은 비", text = "폭풍이 끝나도 5%가 더 남습니다", ranks = 3, big = false, give = { left = 0.05 } },
			{ name = "굵은 비", text = "폭풍의 피해 +5%", ranks = 3, big = false, give = { stormPower = 0.05 } },
			{
				name = "폭풍이 폭풍을",
				text = "폭풍이 끝날 때 35%로 또 폭풍이 옵니다",
				ranks = 1,
				big = true,
				give = { chain = 0.35 },
			},
		},
	},
	{
		id = "crush",
		name = "파괴",
		say = "줄줄이 무너진다",
		cells = {
			{ name = "문 부수기", text = "성문에 주는 피해 +15%", ranks = 3, big = false, give = { gate = 0.15 } },
			{
				name = "튀는 돌",
				text = "무너진 조각이 다음 보스를 때려 체력 15%를 깎습니다",
				ranks = 1,
				big = true,
				give = { shard = 0.15 },
			},
			{ name = "보스 사냥", text = "보스에게 주는 피해 +5%", ranks = 3, big = false, give = { boss = 0.05 } },
			{
				name = "쌍둥이 한 방",
				text = "큰 한 방이 두 번 떨어집니다. 둘째는 60%입니다",
				ranks = 1,
				big = true,
				give = { echo = 0.6 },
			},
			{ name = "무거운 한 방", text = "큰 한 방의 피해 +10%", ranks = 3, big = false, give = { finale = 0.1 } },
			{
				name = "큰 파편",
				text = "튀는 돌이 보스 체력을 3% 더 깎습니다",
				ranks = 3,
				big = false,
				give = { shard = 0.03 },
			},
			{
				name = "줄줄이 무너지기",
				text = "25%로 옆 성까지 덮쳐 다음 보스가 한 방에 쓰러집니다",
				ranks = 1,
				big = true,
				give = { topple = 0.25 },
			},
		},
	},
	{
		id = "luck",
		name = "행운",
		say = "좋은 일이 자주",
		cells = {
			{ name = "금손", text = "골드 +8%", ranks = 3, big = false, give = { gold = 0.08 } },
			{
				name = "황금 쌍둥이",
				text = "황금 보스를 잡으면 30%로 하나 더 나옵니다",
				ranks = 1,
				big = true,
				give = { twin = 0.3 },
			},
			{
				name = "황금 냄새",
				text = "보스 100마리에 1마리 더 황금 보스",
				ranks = 3,
				big = false,
				give = { golden = 0.01 },
			},
			{
				name = "네 잎 클로버",
				text = "여러 단계를 뛰어넘을 확률이 1.5배",
				ranks = 1,
				big = true,
				give = { leap = 0.5 },
			},
			{ name = "별난 눈", text = "별난 화살 확률이 1.1배", ranks = 3, big = false, give = { rare = 0.1 } },
			{ name = "화살 부르기", text = "새 화살 확률이 1.05배", ranks = 3, big = false, give = { arrow = 0.05 } },
			{
				name = "보물 비",
				text = "새 화살마다 보물이 쏟아집니다: 보스 5마리의 골드와 재료 5개",
				ranks = 1,
				big = true,
				give = { chest = 5 },
			},
		},
	},
} :: { Types.SkillBranch }

return Config
