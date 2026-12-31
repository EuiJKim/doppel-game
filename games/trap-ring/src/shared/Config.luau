--!strict
-- 숫자 모음. 모두 시작값이다(사람이 달려 보고 고친다).

local Config = {}

-- 길
Config.CELL_LEN = 48 -- 한 칸의 길이(스터드). 걷는 속도 16 으로 3초
Config.SIDE_CELLS = 5 -- 곧은 길 하나의 칸 수
Config.CELLS = 10
Config.LANE_Z = 16 -- 곧은 길의 가운데(두 길의 간격 32)
Config.LANE_HALF = 6 -- 길 폭의 절반
Config.PAD = 6 -- 칸 양 끝의 안전 발판 길이
Config.TURN_DEPTH = 8 -- 끝에서 돌아 나오는 길의 깊이
Config.TOP_Y = 40 -- 길 윗면의 높이
Config.ROOT_H = 3 -- 발바닥에서 몸 가운데(HumanoidRootPart)까지
Config.SIDE_Z = 14 -- 옆길의 가운데(칸의 오른쪽, 칸 좌표). 망치가 닿지 않게 길에서 떨어뜨렸다
Config.SIDE_HALF = 2.5
Config.SIDE_RAMP = 12 -- 옆길로 갈라지고 다시 합치는 발판의 길이
Config.RUNWAY = 48 -- 문 앞 들어오는 길의 길이
Config.WAIT_Y = 50 -- 기다리는 발판의 높이(길 윗면에서). 맞은편 항아리를 가리지 않게 높이 둔다
Config.DOOR_W = 6 -- 문 하나의 폭(셋이 나란히)

-- 몸
Config.WALK = 16
Config.JUMP_HEIGHT = 7.2
Config.GRAVITY = 196.2
Config.BODY_R = 0.8 -- 맞음 판정에 쓰는 몸의 반지름
Config.BODY_H = 5

-- 판
Config.ROUND = 150
Config.POT_SEED = 2
Config.POT_HIT = 2
Config.POT_REPEAT = 1 -- 같은 사람이 이어서 걸렸을 때
Config.BOOM_KEEP = 0.25
Config.END_KEEP = 0.5
Config.MAX_RIDES = 2
Config.STEP = 0.25 -- 칸 하나를 지날 때마다(동전)
Config.RISE = 2 -- 함정이 솟는 시간. 이 동안과, 그 전에 칸에 들어온 사람에게는 해가 없다
Config.IDLE_LEAK = 10 -- 이만큼 칸을 넘지 않으면 항아리가 샌다
Config.LEAK_PER_SEC = 1
Config.LATE_JOIN = 40 -- 이보다 적게 남았으면 구경한다
Config.TUMBLE = 0.8 -- 구르는 시간
Config.FALL_COST = 1.5 -- 떨어지면 그 칸에서 이만큼 늦는다
Config.GLIDE_MIN = 0.4 -- 구른 뒤 발판까지 실려 가는 가장 짧은 시간
Config.SPEED_SLACK = 0.8 -- 서버가 받아 주는 가장 빠른 걸음(걷는 시간의 이 배)
Config.AGAIN_DELAY = 3
Config.REPORT_HOLD = 1.5 -- 조금 이른 소식(통신이 몰려 온 것)을 이만큼까지 들고 기다린다
Config.READY_WAIT = 15 -- 화면이 준비됐다는 알림을 기다리는 상한

-- 로봇
Config.BOT_SKILL = { 0.4, 0.7, 0.7, 1.0, 1.0, 1.0, 1.5, 2.0 } -- 모의(ring_sim.py)와 같다
Config.BOT_RIDE = { 2, 1, 2, 1, 0, 1, 0, 0 } -- 참는 성격(옆길을 몇 번 타려 하는가)
Config.BOT_NAMES = { "번개", "차돌", "욕심이", "꼼꼼이", "덜렁이", "뺀질이", "겁쟁이", "느림보" }
Config.Q = { 0.22, 0.42, 0.62 } -- 단계마다 보통 실력이 떨어질 확률(모의의 가정)
Config.Q_MAX = 0.9

-- 사람마다의 색(자리 번호 순). 위험한 것은 빨강, 안전 발판은 풀색으로 따로 둔다.
Config.SEAT_COLORS = {
	{ 66, 135, 245 },
	{ 245, 197, 66 },
	{ 171, 99, 250 },
	{ 255, 138, 61 },
	{ 64, 224, 208 },
	{ 255, 110, 180 },
	{ 150, 200, 60 },
	{ 240, 240, 240 },
}
Config.COLOR_DANGER = { 230, 50, 50 }
Config.COLOR_SAFE = { 90, 200, 120 }
Config.COLOR_LANE = { 96, 100, 112 }
Config.COLOR_SIDE = { 70, 180, 230 }
Config.COLOR_WARN = { 255, 170, 40 }

Config.KINDS = { "bar", "hammer", "bridge", "stones" }
Config.KIND_NAMES = { bar = "도는 막대", hammer = "흔들 망치", bridge = "깜박 다리", stones = "징검돌" }

return Config
