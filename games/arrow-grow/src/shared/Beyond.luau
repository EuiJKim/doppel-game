--!strict
-- 달 너머의 화살과 성(11~20번)의 이름과 크기, 그리고 21번부터 몸통과 재질이 도는 차례.
-- 힘, 체력, 골드, 확률은 여기서 정하지 않는다(Formulas 의 식 그대로). 색은 BeyondLook, 모양은 BeyondBodies 와 BeyondBoss.

local Config = require(script.Parent:WaitForChild("Config"))

local Beyond = {}

Beyond.FIRST = Config.TIERS + 1
Beyond.LAST = 20 -- 저마다 모양이 있는 마지막 번호
Beyond.BLOCK = 8 -- 21번부터는 이만큼마다 재질이 바뀐다

export type Def = {
	name: string,
	short: string,
	matName: string,
	body: number, -- 날아가는 큰 몸통의 지름(스터드)
	gateName: string,
	bossName: string,
}

local function def(name: string, short: string, matName: string, body: number, gateName: string, bossName: string): Def
	return { name = name, short = short, matName = matName, body = body, gateName = gateName, bossName = bossName }
end

local DEFS: { [number]: Def } = {
	[11] = def("그랜드 피아노", "피아노", "건반", 11, "건반 성문", "똑딱 대장"),
	[12] = def("거대 케이크", "케이크", "딸기 크림", 12, "과자 성문", "푸딩 대왕"),
	[13] = def("관람차", "관람차", "색색 전구", 14, "놀이동산 성문", "회전목마 쌍둥이"),
	[14] = def("빙산", "빙산", "빙하 조각", 14, "빙하 성문", "서리 매머드"),
	[15] = def("피라미드", "피라미드", "금 벽돌", 14, "모래 성문", "황금 풍뎅이"),
	[16] = def("유성 떼", "유성 떼", "별똥 조각", 11, "운석 성문", "왕눈이 운석"),
	[17] = def("토성", "토성", "고리 조각", 13, "고리 성문", "팽이 대왕"),
	[18] = def("태양", "태양", "햇살 조각", 14, "태양 성문", "해바라기 여왕"),
	[19] = def("블랙홀", "블랙홀", "어둠 조각", 13, "그림자 성문", "거미 백작"),
	[20] = def("별 소용돌이", "별 소용돌이", "별가루", 16, "별빛 성문", "별자리 용"),
}

-- 몸통 번호(11~20)의 이름과 크기. 그 밖이면 nil.
function Beyond.def(body: number): Def?
	return DEFS[body]
end

local FIRST_BODY = Config.Deep.firstBody
local BODIES = Beyond.LAST - FIRST_BODY + 1 -- 통나무부터 별 소용돌이까지 열여섯
local FINISHES = #Config.Deep.finishes

-- 같은 몸통과 재질의 짝이 다시 나오기까지의 번호 수.
Beyond.LAP = BODIES * FINISHES

-- n번의 몸통(1~20)과 재질(0은 본래 모습, 1~6은 Config.Deep.finishes).
function Beyond.look(n: number): (number, number)
	if n <= Beyond.LAST then
		return math.max(1, n), 0
	end
	local index = n - Beyond.LAST - 1
	-- 재질 여섯을 한 바퀴 돌 때마다(48번) 하나씩 밀어, 같은 몸통이 늘 새 재질을 입게 한다.
	local finish = (index // Beyond.BLOCK + index // (Beyond.BLOCK * FINISHES)) % FINISHES + 1
	return FIRST_BODY + index % BODIES, finish
end

-- 깊은 성에 서는 장치의 번호(6~10). 1~5번의 것은 작은 성에 맞춘 크기라 10번 자리에서는 눈에 안 띈다.
--   다섯을 차례로 돌리고, 쉰 번마다 하나씩 밀어 같은 몸통, 재질, 장치의 짝이 끝 번호까지 되풀이되지 않게 한다.
function Beyond.toy(n: number): number
	local index = n - Beyond.FIRST
	return 6 + (index + index // 50) % 5
end

-- 그 번호가 몇 바퀴째인가(0부터).
function Beyond.lap(n: number): number
	return math.max(0, n - Beyond.LAST - 1) // Beyond.LAP
end

return Beyond
