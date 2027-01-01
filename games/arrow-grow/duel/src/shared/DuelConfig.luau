--!strict
-- 결투장의 숫자. 기준은 docs/duel/numbers.md 5절이고, 거기에 없어서 여기서 정한 값에는 "정함"이라고 적었다.
-- 길이는 스터드, 시간은 초. 체력과 내구는 "쉬지 않고 맞힐 때 걸리는 초"로 센다.
-- 자리는 경기장 안쪽 좌표: x 는 -25~25(왼쪽~오른쪽), z 는 0(보스 쪽)~36(카메라 쪽).

local DuelConfig = {}

export type Kind = string -- "train" 열차, "boulder" 바위, "arm" 차단기 팔, "steam" 증기

DuelConfig.TICK = 0.02 -- 판정은 늘 이 걸음으로 나눠서 본다(기기가 느려도 같은 결과)

DuelConfig.Origin = Vector3.new(0, 0, 900) -- 경기장 안쪽 (0, 0)이 놓이는 세계 자리

DuelConfig.Arena = {
	width = 50,
	depth = 36,
	margin = 1, -- 몸 반지름만큼 벽에서 떨어진다
	laneWidth = 10,
	lanes = 5,
	startX = 0,
	startZ = 22,
}

DuelConfig.Camera = {
	fov = 50,
	follow = 0.3, -- 내 x 의 이만큼만 옆으로 따라간다
	height = 33,
	z = 66,
	pitch = 26, -- 도
	lag = 0.15,
	maxFov = 64, -- 정함: 4:3 처럼 좁은 화면에서 네 귀가 다 들어올 때까지 넓히는 한도
}

DuelConfig.Player = {
	radius = 1,
	aim = 0.85, -- 정함: 저절로 겨눠 모두 맞으므로, 모의에서 본 사람의 맞힘(85%)을 여기서 곱한다
	walk = 16,
	rollSeconds = 0.45,
	rollDistance = 14,
	rollSafe = 0.35,
	rollEvery = 1.0,
	rollBuffer = 0.15, -- 정함: 아직 못 구를 때 조금 일찍 누른 것은 기억했다가 구른다
	slipWindow = 0.3, -- 그대로 있었으면 이 안에 맞았을 때 "아슬"
	lives = 3,
	maxLives = 6,
	helpAfter = 3, -- 이만큼 진 뒤부터 질 때마다 목숨 하나 더
	hitSafe = 1.5,
	pushSeconds = 0.3,
	pushDistance = 4, -- 정함: 맞으면 이만큼 밀려난다
}

DuelConfig.Attack = {
	train = {
		warn = 1.1,
		halfWidth = 3.8,
		length = 24,
		speed = 120,
		startZ = -12,
		count = { 1, 2, 3 },
		mostWhenBusy = 2,
	},
	boulder = {
		warn = 1.3,
		radius = 6,
		last = 0.12,
		gap = 0.12,
		count = { 3, 4, 5 },
		mostWhenBusy = 3,
		reach = 26,
		apart = 16,
		hp = 0.35,
		shootAfter = 0.3, -- 알림 뒤 이만큼 지나야 쏠 수 있다
	},
	arm = {
		warn = 1.0,
		halfWidth = 2,
		speed = 45,
		overhang = 4, -- 경기장 밖 이만큼에서 들어와 반대쪽 이만큼 밖으로 나간다
		nextBefore = 0.4,
	},
	steam = {
		warn = 1.1,
		radius = 6,
		last = 0.3,
		gap = 0.7,
		count = { 2, 3, 3 },
	},
}

DuelConfig.Order = {
	first = { "train", "boulder", "steam", "arm" } :: { Kind },
	gap = { 2.5, 1.4, 1.1 },
	pairChance = { 0, 0.5, 0.7 },
	pairApart = 0.85,
	waves = 2, -- 아직 닿지 않은 물결은 둘까지
	retry = 0.1,
	slow = 1.5, -- 아직 낯선 공격은 알림이 이만큼 길다
	slowUntil = 2, -- 이만큼 볼 때까지
	opening = 2.0, -- 시작하고 첫 알림까지
	waitProof = 0.5, -- 이만큼 가만히 있다가 움직여도 피할 길이 있어야 알린다
}

DuelConfig.Boss = {
	x = 0,
	z = -9,
	height = 24,
	hp = 120,
	plates = 60,
	phase2 = 0.65,
	phase3 = 0.3,
	phaseRest = 1.8,
	arms = 2,
	armHp = 3.5,
	chimneys = 1,
	chimneyHp = 3,
	pieces = 3, -- 무기는 1/3마다 조각이 떨어진다
	bleed = 0.5, -- 무기에 준 피해의 절반은 몸에도
	stagger = 3,
	staggerMul = 2,
	afterStagger = 0.6,
}

DuelConfig.Storm = {
	charge = 20,
	start = 0.5,
	seconds = 5,
	mul = 2,
	finale = 3,
	perBoulder = 0.1,
	perSlip = 0.25,
}

DuelConfig.Flow = {
	restartDelay = 0.6, -- 진 화면에서 이만큼 지나야 다시 시작을 받는다
	winSeconds = 3.2, -- 정함: 기관차가 터지는 장면
}

-- 공격마다 답이 하나. 화면에 뜨는 말.
DuelConfig.Words = {
	train = { call = "비켜!", cause = "열차", lost = "열차에 치였다" },
	boulder = { call = "쏴!", cause = "바위", lost = "바위에 맞았다" },
	arm = { call = "굴러!", cause = "차단기 팔", lost = "차단기 팔에 맞았다" },
	steam = { call = "걸어!", cause = "증기", lost = "증기에 데었다" },
} :: { [Kind]: { call: string, cause: string, lost: string } }

DuelConfig.BossName = "폭주 기관장"
DuelConfig.KINDS = { "train", "boulder", "arm", "steam" } :: { Kind }

function DuelConfig.laneX(lane: number): number
	return (lane - 3) * DuelConfig.Arena.laneWidth
end

-- 지금까지 진 횟수로 정해지는 목숨.
function DuelConfig.livesFor(lost: number): number
	local player = DuelConfig.Player
	return math.min(player.maxLives, player.lives + math.max(0, lost - player.helpAfter + 1))
end

function DuelConfig.clamp(x: number, z: number): (number, number)
	local arena = DuelConfig.Arena
	local side = arena.width / 2 - arena.margin
	return math.clamp(x, -side, side), math.clamp(z, arena.margin, arena.depth - arena.margin)
end

-- 경기장 안쪽 자리 -> 세계 자리
function DuelConfig.world(x: number, y: number, z: number): Vector3
	return DuelConfig.Origin + Vector3.new(x, y, z)
end

return DuelConfig
