--!strict
-- 게임의 숫자와 이름을 한곳에 모은다. 쪽의 배치는 Pages 폴더에, 조각 크기는 PieceInfo 에 있다.

local Config = {}

Config.STORE_NAME = "PopupBook_v1"
Config.SAVE_VERSION = 1
Config.AUTOSAVE_SECONDS = 60

Config.PAGES = 5
Config.STICKERS_PER_PAGE = 3

-- 쪽의 크기(스터드). 윗면이 y = 0, 가운데가 원점, 책등이 x = 0.
Config.Page = {
	width = 160,
	depth = 110,
	coverMargin = 7, -- 표지가 쪽보다 바깥으로 나온 폭
}

-- 캐릭터의 움직임. 로블록스 기본값(걷기 16, 점프 높이 7.2, 중력 196.2)을 그대로 쓴다고 본다.
Config.Body = {
	walkSpeed = 16,
	jumpHeight = 7.2,
	gravity = 196.2,
	feet = 3, -- 몸 가운데(HumanoidRootPart)에서 발바닥까지(R6 기준. R15 는 HipHeight 로 계산한다)
	width = 2,
}

-- "갈 수 있는가"를 따질 때 쓰는 두 가지 눈금.
-- careful: 누구나 쉽게 넘는 거리(풀이가 되는지 볼 때). generous: 아주 잘 뛰는 사람의 한도(막혀 있는지 볼 때, 서버 판정).
Config.Jump = {
	careful = { reach = 0.8, up = 6.0, overlap = 2, diagonal = false },
	generous = { reach = 1.2, up = 7.5, overlap = 0.5, diagonal = true },
}

Config.Interact = {
	reach = 10, -- 장치를 만질 수 있는 거리(수평)
	reachY = 9,
	slack = 3, -- 잡고 있는 동안 이만큼 더 멀어지면 놓친다
	latchTime = 0.5, -- 들춤·등불이 열리는 데 걸리는 시간
	pickup = 5, -- 스티커·열쇠를 줍는 거리
	requestsPerSecond = 8, -- 한 사람의 요청 허용량
	nightTime = 0.8, -- 낮밤이 바뀌는 데 걸리는 시간
	wheelCooldown = 1.0,
}

Config.Server = {
	tick = 0.1,
	fallY = -0.8, -- 발바닥이 이보다 낮으면(두 번 이어서) 책에서 떨어진 것으로 본다. 쪽 밖의 표지는 y=-1, 책상은 y=-3
	strayGrace = 3, -- 길이 아닌 곳에 이만큼 머물면 시작점으로 보낸다(초)
	crumpleCooldown = 1.0,
}

Config.Vote = {
	seconds = 5,
}

-- 책장 넘기기의 구간 길이(초). 접힘과 솟음의 길이는 Fold 가 쪽의 조각으로 계산한다.
Config.Flip = {
	board = 1.2, -- 종이비행기에 타는 시간
	turn = 1.0, -- 쪽이 넘어가는 시간
	land = 0.9, -- 내려 주는 시간
	seatY = 30,
	seatZ = 30,
	seatGap = 14,
}

Config.Result = {
	seconds = 14, -- 결과 화면을 보여 주는 시간
}

-- 접힘·솟음 곡선의 수치. 근거는 knowledge/character/animation-principles.md (README 의 표 참고).
Config.Fold = {
	antiAmp = 0.12, -- 예비 동작의 크기(본 동작 90도에 대한 비율). 권장 0.1~0.4
	antiBase = 0.12, -- 예비 동작 길이 = antiBase + antiPerWeight * 무게등급(0~3)
	antiPerWeight = 0.10,
	refHeight = 10, -- 이 높이의 조각이 기준 빠르기로 움직인다. 시간은 높이 비의 제곱근에 비례
	fallBase = 0.34, -- 기준 조각이 눕는 시간(초)
	fallMin = 0.2,
	fallMax = 0.8,
	fallStagger = 0.6, -- 가장 바깥 조각과 가장 안쪽 조각이 눕기 시작하는 시각의 차이
	riseStagger = 0.7,
	zeta = 0.5, -- 솟을 때의 감쇠비. 지나침 약 16%
	omega = 13, -- 기준 조각의 고유 진동수(rad/s)
	settle = 0.02, -- 흔들림이 이 비율 아래로 줄면 멈춘 것으로 본다
	maxFall = 2.2, -- 한 쪽이 다 눕는 데 걸리는 시간의 한도
	maxRise = 2.6,
}

Config.Dragon = {
	idle = 2.0, -- 공격 사이에 숨 고르는 시간
	slamWarn = 1.2, -- 그림자가 생긴 뒤 떨어질 때까지
	windWarn = 1.5,
	windLead = 0.6, -- 바람은 넓은 띠를 쓸기 때문에, 숨을 들이쉬기 전에 바닥 표시를 이만큼 먼저 보여 준다
	windSpan = 45, -- 바람이 쓰는 띠의 너비(책등에서 한쪽으로). 띠 밖이나 반대쪽이 안전하다
	strike = 0.35, -- 판정 뒤 다음 구간까지
	rest = 4.0, -- 쉬는 시간(한 사람일 때)
	restPerPlayer = 0.4, -- 한 사람 늘 때마다 줄어드는 쉬는 시간
	restMin = 2.8,
	hurt = 1.2, -- 탭이 당겨진 뒤 몸이 접히는 시간
	slamRadius = 8,
	mercy = 1.5, -- 판정은 그림보다 이만큼 안쪽에서 한다. 서버가 보는 자리가 화면보다 조금 늦기 때문이다
	slamReach = 28, -- 몸에서 내려찍는 자리까지의 거리(동작 자료의 Hit 표시가 있으면 그 값을 쓴다)
	slamYaw = 75, -- 몸을 좌우로 돌릴 수 있는 한도(도)
	at = { 0, 0, -26 }, -- 용의 몸이 놓인 자리
	tabs = 3,
}

Config.Camera = {
	maxZoom = 110, -- 쪽 전체가 들어오는 거리
	minZoom = 4,
	fov = 55,
}

-- 꾸미기. source: "free" 기본 지급, "pass" 게임 패스. passId 가 0 이면 "준비 중"으로 나온다.
Config.Cosmetics = {
	{ id = "scarf_red", slot = "scarf", name = "산호 목도리", source = "free", passId = 0, price = 0, color = { 232, 90, 70 } },
	{ id = "scarf_teal", slot = "scarf", name = "청록 목도리", source = "pass", passId = 0, price = 49, color = { 38, 150, 160 } },
	{ id = "scarf_gold", slot = "scarf", name = "겨자 목도리", source = "pass", passId = 0, price = 49, color = { 240, 185, 60 } },
	{ id = "hat_none", slot = "hat", name = "모자 없음", source = "free", passId = 0, price = 0, color = { 252, 248, 240 } },
	{ id = "hat_boat", slot = "hat", name = "종이배 모자", source = "pass", passId = 0, price = 79, color = { 252, 248, 240 } },
	{ id = "hat_crown", slot = "hat", name = "종이 왕관", source = "pass", passId = 0, price = 99, color = { 240, 185, 60 } },
}

Config.DEFAULT_SCARF = "scarf_red"
Config.DEFAULT_HAT = "hat_none"

-- 조각 자료(Pieces 폴더)가 있어도 상자 대역으로만 그릴지. 시험을 빨리 돌릴 때 쓴다.
Config.FORCE_STAND_IN = false
-- 발판의 충돌 상자를 눈에 보이게 할지(스튜디오에서 배치를 볼 때).
Config.SHOW_PLATFORMS = false

return Config
