--!strict
-- 게임의 숫자 가운데 규칙이 아닌 것(저장, 통신, 방의 배치, 꾸미기). 판의 규칙 숫자는 Sim/Data 에 있다.

local Config = {}

Config.STORE_NAME = "DemonBoard_v1"
Config.SAVE_VERSION = 1
Config.AUTOSAVE_SECONDS = 60

-- 참이면 조각·그림 자료가 있어도 대역(색 상자)으로 그린다(시험용).
Config.FORCE_STAND_IN = false

Config.MODE = "quick" -- 1단계에서는 빠른 판만 연다

-- 통신.
Config.Net = {
	requestsPerSecond = 10, -- 한 사람의 요청 허용량(짓기·강화·판매·카드·준비)
	burst = 15,
	cursorPerSecond = 5, -- 손가락 자리 알림은 따로 센다(넘으면 조용히 버린다)
	keyEvery = 1.0, -- 습격 중 적의 자리를 다시 맞춰 주는 간격(초)
	readyWait = 15, -- 새 판은 누군가의 화면이 준비될 때까지 멈춰 기다린다. 이 초가 지나면 그냥 시작한다
	maxStepsPerFrame = 5, -- 서버가 밀렸을 때 한 프레임에 따라잡는 틱 수
}

-- 회귀 기억: 사람마다 최근 몇 판의 첫 탑과 주력 탑을 적어 둔다.
Config.MEMORY = 10

-- 왕좌의 방(스터드). 배치는 art/scenes_draft/throne_room.json 을 따른다.
Config.Room = {
	items = {
		{ "ThroneRoomFloor", 0, 0, 0 },
		{ "Throne", 0, 1, 21 },
		{ "ThronePillar", -30, 1, -18 },
		{ "Banner", -30, 9, -21.4 },
		{ "ThronePillar", 30, 1, -18 },
		{ "Banner", 30, 9, -21.4 },
		{ "ThronePillar", -30, 1, 2 },
		{ "Banner", -30, 9, -1.4 },
		{ "ThronePillar", 30, 1, 2 },
		{ "Banner", 30, 9, -1.4 },
		{ "ThronePillar", -30, 1, 22 },
		{ "Banner", -30, 9, 18.6 },
		{ "ThronePillar", 30, 1, 22 },
		{ "Banner", 30, 9, 18.6 },
		{ "Brazier", -12, 1, 12 },
		{ "Brazier", -18, 1, -8 },
		{ "Brazier", 12, 1, 12 },
		{ "Brazier", 18, 1, -8 },
		{ "Balcony", 0, -4, -44 },
	} :: { { any } },
	demon = { 0, 1, 9 }, -- 마왕이 서는 자리(-Z, 곧 발코니 쪽을 본다)
	balcony = { 0, -4, -44 },
	deckTop = 2, -- 발코니 원점에서 딛는 면까지의 높이
	deckSize = { 38, 12 }, -- 딛는 면의 너비와 깊이
	seats = { -9, -3, 3, 9 }, -- 자리마다 서는 곳(발코니 가운데에서 X 로)
	camera = { pos = { 0, 15, -66 }, look = { 0, 13, 6 }, fov = 44 }, -- 카메라를 돌리는 각도는 화면비에서 계산한다(Layout.cameraYaw): 마왕이 왼쪽 기둥(판 옆)에 선다
	fallY = -30,
}

-- 꾸미기(판의 테두리 색). passId 가 0 인 것은 아직 팔지 않는 것이고, 화면에 내지 않는다.
export type CosmeticDef = { id: string, name: string, source: string, passId: number, color: { number } }
Config.DEFAULT_FRAME = "iron"
Config.Cosmetics = {
	{ id = "iron", name = "무쇠 테두리", source = "free", passId = 0, color = { 93, 90, 110 } },
	{ id = "ember", name = "불씨 테두리", source = "pass", passId = 0, color = { 196, 38, 58 } },
	{ id = "gold", name = "금빛 테두리", source = "pass", passId = 0, color = { 242, 179, 61 } },
} :: { CosmeticDef }

return Config
