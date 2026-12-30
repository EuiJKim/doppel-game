--!strict
-- 판의 숫자: 판의 크기, 탑, 적, 상성, 마왕의 예산, 보상. 균형은 여기서만 고친다.
-- 출발점은 웹 게임(game/td/data.js)의 표와 docs/design-review.md 3절의 시작값이다.
-- 달라진 곳과 까닭은 README "수치를 고친 까닭"에 있다. 거리의 단위는 칸, 시간의 단위는 초다.
-- 규칙 코드는 이 표를 바로 읽지 않는다. Mods.resolve 가 수정자를 입혀 만든 "규칙표"를 읽는다.

local Data = {}

Data.TICK = 0.1 -- 규칙은 이 간격으로만 나아간다
Data.MAX_PLAYERS = 4

-- 사람 수에 따른 마왕의 예산 배수와, 보상 골드에서 한 사람이 받는 몫(백분율).
-- 몫 × 사람 수 ≒ 배수 × 100 이 되게 맞췄다(모두 합친 벌이가 예산과 같은 비율로 는다).
Data.PLAYER_MUL = { 1, 1.7, 2.3, 2.8 }
Data.SHARE100 = { 100, 85, 77, 70 }
-- 사람 수에 따른 적 체력 배수. 여럿이면 손이 많고 범위 공격이 더 잘 먹혀, 마릿수만 늘려서는 훨씬 쉬워진다(로봇으로 맞춘 값).
Data.PLAYER_HP = { 1, 1.42, 1.62, 1.52 }
-- 사람이 늘면 탑 한도도 는다(적이 느는 만큼 지을 자리가 있어야 한다).
Data.TOWER_CAP_ADD = { 0, 6, 12, 18 }

-- 수정자로 바꿀 수 있는 판의 숫자.
Data.Econ = {
	startGold = 30,
	sellRate = 0.7,
	bountyMul = 1,
	clearBase = 40, -- 습격을 막았을 때 받는 골드 = clearBase + clearStep × 습격 번호(정찰대는 0번)
	clearStep = 20,
	perfectStep = 20, -- 하나도 안 샜을 때 더 받는 골드 = perfectStep × 습격 번호
	counterMul = 2, -- 받아침: 선언된 유닛을 상성 탑으로 잡았을 때의 처치 골드 배수
	earlyCall = 3, -- 준비를 일찍 끝내면 남은 1초마다 받는 골드
	comboWindow = 1.5, -- 이 시간 안에 이어 잡으면 연속 처치로 센다
	multiBonus = 1, -- 한 방에 셋 이상 잡으면 마리마다 더 받는 골드
	crackGold = 1, -- 튼튼한 적(철갑병·방패병·파괴병)의 갑옷이 깨질 때(체력 절반) 받는 골드
	staggerGold = 2, -- 우두머리가 휘청일 때마다(체력 25분의 1) 받는 골드
	lateGold = 60, -- 늦게 들어온 사람의 골드 = lateGold × 습격 번호
}

-- 연속 처치의 단계: 이 수에 닿을 때마다 골드를 더 준다.
Data.COMBO_TIERS = { { 5, 5 }, { 10, 12 }, { 25, 30 }, { 50, 80 } }
Data.MULTI_MIN = 3
Data.STUN_REST = 1.5 -- 멈춤(지진포)이 풀린 뒤 다시 멈출 수 없는 시간(초)
Data.STAGGER_PARTS = 25 -- 잘게 나눈 까닭: 화력이 모자란 판에서 우두머리만 남았을 때 보상 사이가 8초를 넘지 않게
-- 상성 배수가 이 값 이상인 탑이 그 유닛의 "상성 탑"이다(받아침의 기준).
Data.COUNTER_AT = 1.2

Data.Board = {
	castleHp = 20, -- 새는 것이 곧 죽음이 아니라 "덜 버는 것"이 되게 넉넉히 둔다
	maxWalls = 60, -- 화면에 그리는 사각형 수와 마왕이 읽는 양을 묶어 두려고 둔 한도
	maxTowers = 30,
	maxAlive = 60, -- 판 위에 동시에 살아 있는 적의 한도. 넘으면 문 뒤에서 기다린다
}

export type TowerDef = {
	name: string,
	cost: number,
	range: number,
	cooldown: number,
	dmg: number,
	splash: number?, -- 범위 피해의 반지름
	shell: number?, -- 포탄이 날아가는 시간. 쏠 때 표적이 있던 자리에 떨어진다
	slow: number?, -- 느려진 뒤의 빠르기 배수(1단계)
	slowMax: number?, -- 가장 높은 단계일 때
	slowTime: number?,
	strongest: boolean?, -- 사거리 안에서 체력이 가장 많은 적을 고른다
	hp: number?, -- 벽의 내구도
	key: string, -- 단축키 글자
}

Data.TOWER_ORDER = { "wall", "arrow", "cannon", "magic", "sniper" }
Data.ATTACKERS = { "arrow", "cannon", "magic", "sniper" }

Data.Towers = {
	wall = { name = "벽", cost = 5, range = 0, cooldown = 0, dmg = 0, hp = 60, key = "1" },
	arrow = { name = "화살탑", cost = 30, range = 2.6, cooldown = 0.5, dmg = 4.4, key = "2" },
	cannon = { name = "대포", cost = 45, range = 2.4, cooldown = 1.6, dmg = 14, splash = 1.1, shell = 0.5, key = "3" },
	magic = { name = "마법탑", cost = 40, range = 2.2, cooldown = 0.8, dmg = 9, slow = 0.55, slowMax = 0.4, slowTime = 1.4, key = "4" },
	sniper = { name = "저격탑", cost = 60, range = 4.6, cooldown = 2.3, dmg = 40, strongest = true, key = "5" },
} :: { [string]: TowerDef }

-- 강화: 단계별 피해 배수, 다음 단계로 올리는 값(기본 값의 배수), 단계마다 느는 사거리.
-- 판의 방식(Mode.maxLevel)이 몇 단계까지 쓰는지 정한다.
Data.LEVEL_DMG = { 1, 1.6, 2.4, 3.2, 4.2 }
Data.LEVEL_COST = { 0.7, 1.1, 1.5, 2.0 }
Data.LEVEL_RANGE = 0.06

export type UnitDef = {
	name: string,
	cost: number, -- 마왕이 치르는 값
	hp: number,
	speed: number,
	bounty: number,
	leak: number, -- 성에 닿았을 때 깎는 체력
	slowImmune: boolean?,
	slowResist: number?, -- 느려짐을 이만큼 덜 받는다(0~1)
	wallDps: number?, -- 벽을 부수는 빠르기
	wallCost: number?, -- 길을 고를 때 벽 한 칸을 걷는 칸 몇 개로 치는가
	boss: boolean?,
	tough: boolean?, -- 체력이 절반이 되면 갑옷이 깨진다(골드를 조금 흘린다)
}

Data.UNIT_ORDER = { "grunt", "armor", "runner", "shield", "breaker", "lieutenant", "king" }

Data.Units = {
	grunt = { name = "잡졸", cost = 5, hp = 16, speed = 1.5, bounty = 2, leak = 1 },
	armor = { name = "철갑병", cost = 9, hp = 30, speed = 1.15, bounty = 3, leak = 1, tough = true },
	runner = { name = "질주병", cost = 8, hp = 18, speed = 2.7, bounty = 3, leak = 1 },
	shield = { name = "방패병", cost = 12, hp = 44, speed = 1.35, bounty = 4, leak = 1, slowImmune = true, tough = true },
	breaker = { name = "파괴병", cost = 14, hp = 50, speed = 1.05, bounty = 4, leak = 1, wallDps = 12, wallCost = 6, tough = true },
	lieutenant = { name = "부관", cost = 110, hp = 670, speed = 1.0, bounty = 30, leak = 10, slowResist = 0.5, boss = true },
	king = { name = "마왕", cost = 120, hp = 800, speed = 0.75, bounty = 50, leak = 40, slowResist = 0.5, boss = true },
} :: { [string]: UnitDef }

-- 가장 안 맞는 짝도 0.35배는 듣는다(처음 값은 0.2, 0.3). 더 무르게 하면 읽기의 값이 사라진다(README "수치를 고친 까닭").
-- 상성: 적이 탑 종류별로 받는 피해의 배수. 강화해도 상성은 그대로다. COUNTER_AT 이상이 "상성 탑".
Data.RESIST = {
	-- 맞는 짝은 1.6배 안팎으로 세게 듣는다(1.4 였다). 선발대와 느슨해진 습격 간격 뒤에도 "읽고 받아치는 값"이 남게 올렸다.
	grunt = { arrow = 1.35, cannon = 1.6, magic = 0.8, sniper = 0.55 },
	armor = { arrow = 0.4, cannon = 1.6, magic = 1.6, sniper = 0.6 },
	runner = { arrow = 1.6, cannon = 0.5, magic = 1.6, sniper = 0.55 },
	shield = { arrow = 0.7, cannon = 0.5, magic = 0.35, sniper = 2.05 },
	breaker = { arrow = 0.8, cannon = 0.8, magic = 0.8, sniper = 1.5 },
	lieutenant = { arrow = 0.6, cannon = 0.7, magic = 0.7, sniper = 1.6 },
	king = { arrow = 0.6, cannon = 0.7, magic = 0.7, sniper = 1.6 },
} :: { [string]: { [string]: number } }

-- 마왕의 머리: 가장 투자가 많은 탑 → 보낼 유닛(첫째, 둘째).
Data.COUNTER = {
	arrow = { "armor", "shield" },
	cannon = { "runner", "shield" },
	magic = { "shield", "armor" },
	sniper = { "grunt", "runner" },
} :: { [string]: { string } }

-- 판의 방식. 판의 크기, 습격 수, 예산 곡선, 시작할 때 놓여 있는 것.
--   예산(습격 n) = base + step × n (n ≤ knee), 그 뒤로는 late 씩.  mercy: 첫 습격들의 예산 배수.
export type Mode = {
	name: string,
	cols: number,
	rows: number,
	gate: { { number } }, -- 마왕의 문 {열, 행}
	castle: { { number } }, -- 우리 성
	posts: { { number } }, -- 문과 성의 그림이 차지하는 칸(지을 수도 지나갈 수도 없다)
	waves: number,
	boss: string, -- 마지막 습격에 직접 오는 것
	maxLevel: number,
	base: number,
	step: number,
	knee: number,
	late: number,
	mercy: { number },
	firstRun: { number }, -- 봐주기: 예산 배수. 자리의 사람들 가운데 가장 적게 해 본 사람의 판 수로 고른다(첫 판, 둘째 판, …)
	firstRunHp: { number }, -- 봐주기: 적 체력 배수
	unitBase: number, -- 살 수 있는 가장 비싼 유닛 = unitBase + unitStep × 습격 번호
	unitStep: number,
	window: number, -- 적이 다 나올 때까지의 시간(초) = window + windowStep × 습격 번호. 간격은 여기서 나온다
	windowStep: number,
	hp: { number }, -- 습격마다의 적 체력 배수. 표가 끝난 뒤로는 hpStep 씩 는다
	hpStep: number,
	ramp: number, -- 한 습격 안에서 맨 앞 적의 체력 배수. 맨 뒤는 2 - ramp (평균은 1). 첫 처치가 빨리 나오고 끝이 묵직해진다
	startWalls: { { number } }, -- 시작할 때 놓여 있는 벽 {열, 행}
	startTowers: { { any } }, -- 시작할 때 놓여 있는 탑 {종류, 열, 행}
	-- 정찰대: 들어오자마자 걷고 있는 것(문에서 몇 걸음 왔는가)과, 뒤이어 나오는 무리({쉬는 초, 마릿수}).
	scoutAhead: { number },
	scoutGroups: { { number } },
	scoutGap: number,
	scoutHp: number, -- 정찰대의 체력 배수
	startDelay: number, -- 시작 탑이 첫 발을 쏠 때까지(카메라가 판으로 내려오는 시간)
	freeSpots: { { number } }, -- 처음 하는 사람에게 권하는 공짜 대포 자리
}

Data.DEFAULT_MODE = "quick"
Data.Modes = {
	quick = {
		name = "빠른 판",
		cols = 16,
		rows = 9,
		gate = { { 1, 5 } },
		castle = { { 16, 5 } },
		posts = { { 1, 4 }, { 16, 4 } },
		waves = 5,
		boss = "lieutenant",
		maxLevel = 3,
		base = 96,
		step = 144,
		knee = 5,
		late = 40,
		mercy = { 0.85 },
		firstRun = { 0.8, 0.95, 0.98 },
		firstRunHp = { 0.65, 0.9, 0.97 },
		unitBase = 6,
		unitStep = 3,
		window = 22,
		windowStep = 4,
		hp = { 1.65, 3.3, 6.4, 11.6, 16.3 },
		hpStep = 1,
		ramp = 0.5,
		-- ㄹ자 길 하나: 위에서 내려온 벽과 아래에서 올라온 벽.
		startWalls = {
			{ 5, 1 },
			{ 5, 2 },
			{ 5, 3 },
			{ 5, 4 },
			{ 5, 5 },
			{ 5, 6 },
			{ 10, 9 },
			{ 10, 8 },
			{ 10, 7 },
			{ 10, 6 },
			{ 10, 5 },
			{ 10, 4 },
		},
		startTowers = { { "arrow", 3, 6 }, { "arrow", 6, 6 } },
		scoutAhead = { 6, 4.5, 3 },
		scoutGroups = { { 2, 6 }, { 2.4, 5 } },
		scoutGap = 0.3,
		scoutHp = 0.6,
		startDelay = 1.5,
		freeSpots = { { 2, 7 }, { 2, 3 } },
	},
	king = {
		name = "마왕전",
		cols = 20,
		rows = 11,
		gate = { { 1, 6 } },
		castle = { { 20, 6 } },
		posts = { { 1, 5 }, { 20, 5 } },
		waves = 10,
		boss = "king",
		maxLevel = 5,
		base = 62,
		step = 50,
		knee = 6,
		late = 44,
		mercy = { 0.85 },
		firstRun = {},
		firstRunHp = {},
		unitBase = 6,
		unitStep = 3,
		window = 14,
		windowStep = 3,
		hp = { 1.2, 1.8, 2.5, 3.3, 4.2, 5.2, 6.3, 7.5, 8.8, 10 },
		hpStep = 1,
		ramp = 0.5,
		startWalls = {
			{ 6, 1 },
			{ 6, 2 },
			{ 6, 3 },
			{ 6, 4 },
			{ 6, 5 },
			{ 6, 6 },
			{ 6, 7 },
			{ 13, 11 },
			{ 13, 10 },
			{ 13, 9 },
			{ 13, 8 },
			{ 13, 7 },
			{ 13, 6 },
			{ 13, 5 },
		},
		startTowers = { { "arrow", 3, 7 }, { "arrow", 7, 7 } },
		scoutAhead = { 7, 5.5, 4 },
		scoutGroups = { { 2, 6 }, { 2.4, 5 } },
		scoutGap = 0.3,
		scoutHp = 0.6,
		startDelay = 1.5,
		freeSpots = { { 2, 8 }, { 2, 4 } },
	},
} :: { [string]: Mode }

-- 단계의 길이(초).
Data.Flow = {
	declare = 4, -- 눈이 판을 훑고 선언이 나오는 시간. 이 동안에도 지을 수 있고 선발대가 걸어 나온다("덤벼"는 아직 못 누른다)
	prep = 10, -- 준비. 앞부분에 지으면 선언이 바뀐다
	freeze = 4, -- 준비가 이만큼 남으면 선언이 굳는다(그 뒤에 지어도 바뀌지 않는다). 굳은 선언을 보고 받아칠 시간이다
	cardAt = 0.8, -- 습격의 적이 이만큼 나오면 카드 석 장이 뜬다(판은 멈추지 않는다). 다음 습격이 시작할 때까지 안 고르면 가장 왼쪽
	vanGap = 2.4, -- 선발대: 선언이 나온 순간부터 준비가 끝날 때까지 이 간격으로 한 마리씩 걸어 나온다
	vanMax = 5, -- 선발대의 가장 많은 수
	vanHp = 1, -- 선발대의 체력 배수(습격의 평균과 같다. 상성 탑이 없으면 준비 중에 샌다)
	vanShare = 0.2, -- 선발대에 쓰는 몫(습격 예산 가운데). 미리 나올 뿐 습격 예산 안이다
	result = 15,
	restart = 2, -- 모두가 "다시"를 누른 뒤 새 판까지
}

return Data
