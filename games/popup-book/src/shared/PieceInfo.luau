--!strict
-- 조각 이름과 목표 크기(스터드). 두 작업자 사이의 약속 문서에 적힌 목록과 같다.
-- Pieces 폴더에 그 이름의 자료가 없으면 이 크기의 상자("대역")로 대신 그린다.
-- 접힘·솟음의 빠르기도 여기 높이로 정한다(큰 종이는 느리게).

export type Info = {
	size: { number }, -- {너비 X, 높이 Y, 깊이 Z}
	color: { number }, -- 대역 상자의 색(0~255)
	flat: boolean, -- 쪽에 누워 있는 조각
	center: boolean, -- 원점이 조각의 가운데(풍차 날개)
}

local PieceInfo = {}

local CREAM = { 244, 236, 216 }
local FOREST = { 46, 125, 90 }
local DARK_GREEN = { 30, 90, 70 }
local TEAL = { 38, 150, 160 }
local CORAL = { 232, 90, 70 }
local MUSTARD = { 240, 185, 60 }
local NAVY = { 34, 48, 92 }
local WHITE = { 252, 248, 240 }
local WOOD = { 150, 100, 60 }
local STONE = { 150, 150, 160 }

PieceInfo.Palette = {
	cream = CREAM,
	forest = FOREST,
	darkGreen = DARK_GREEN,
	teal = TEAL,
	coral = CORAL,
	mustard = MUSTARD,
	navy = NAVY,
	white = WHITE,
	wood = WOOD,
	stone = STONE,
}

local THIN = 1 -- 서 있는 종이의 깊이(겹친 판 전체)

local list: { [string]: Info } = {}

local function stand(name: string, x: number, y: number, color: { number }, z: number?)
	list[name] = { size = { x, y, z or THIN }, color = color, flat = false, center = false }
end

local function flat(name: string, x: number, y: number, z: number, color: { number })
	list[name] = { size = { x, y, z }, color = color, flat = true, center = false }
end

-- 공통
flat("PullTab", 6, 1, 8, CORAL)
stand("FlapLid", 6, 7, MUSTARD)
stand("StringHandle", 3, 8, WHITE)
flat("TurnTab", 16, 1, 12, CORAL)
stand("StickerStar", 3, 3, MUSTARD)
flat("PaperPlane", 10, 3, 12, WHITE)
stand("Signpost", 4, 7, WOOD)
-- 숲
stand("PineS", 8, 14, FOREST)
stand("PineL", 12, 22, DARK_GREEN)
stand("RoundTree", 12, 16, FOREST)
stand("Bush", 8, 5, FOREST)
stand("Rock", 8, 6, STONE)
stand("Flower", 3, 4, CORAL)
flat("LogBridge", 8, 1, 22, WOOD)
stand("Gate", 20, 18, STONE)
stand("GateDoor", 8, 12, WOOD)
stand("Key", 2, 4, MUSTARD)
-- 풍차
stand("Hill", 44, 12, FOREST, 24)
stand("WindmillBody", 14, 30, WHITE)
list.WindmillBlades = { size = { 26, 26, THIN }, color = CORAL, flat = false, center = true }
stand("Cloud", 16, 7, WHITE)
stand("CloudBridge", 20, 2, WHITE, 8)
stand("Sheep", 5, 4, WHITE)
stand("Fence", 12, 4, WOOD)
flat("DayNightWheel", 18, 1, 18, MUSTARD)
stand("Sun", 8, 8, MUSTARD)
stand("Moon", 8, 8, WHITE)
-- 바다
stand("WaveStrip", 44, 5, TEAL)
stand("Lighthouse", 12, 38, WHITE)
stand("Boat", 12, 9, WOOD, 8)
stand("Seagull", 4, 3, WHITE)
stand("RockIsland", 20, 8, STONE, 16)
stand("Pier", 18, 3, WOOD, 8)
-- 성
stand("CastleWall", 32, 18, NAVY)
stand("CastleTower", 10, 30, NAVY)
stand("CastleGate", 16, 18, NAVY)
flat("Drawbridge", 8, 1, 20, WOOD)
stand("Lantern", 3, 5, MUSTARD)
stand("HangingStar", 3, 3, MUSTARD)
stand("WindowFlap", 5, 6, NAVY)
stand("Banner", 4, 10, CORAL)
stand("CrenelStep", 16, 8, STONE, 8)
-- 용
stand("DragonHead", 14, 12, CORAL, 16)
stand("DragonNeck", 8, 8, CORAL, 8)
stand("DragonBody", 12, 12, CORAL, 12)
stand("DragonWing", 22, 16, MUSTARD)
stand("DragonTail", 6, 6, CORAL, 14)
flat("DragonTab", 6, 1, 8, MUSTARD)
flat("SlamShadow", 14, 0.2, 14, NAVY)
-- 배경막
stand("HillBack", 40, 14, FOREST)
stand("Volcano", 44, 30, CORAL)
stand("Flame", 6, 10, CORAL)
stand("PalmTree", 12, 18, FOREST)
stand("Starfish", 3, 3, CORAL)
-- 환경
flat("BookCover", 174, 2, 124, CORAL)
flat("PageSheet", 160, 1, 110, CREAM)
flat("Desk", 400, 4, 300, WOOD)
stand("DeskLamp", 30, 60, NAVY, 30)

PieceInfo.list = list

function PieceInfo.get(name: string): Info
	local info = list[name]
	if not info then
		error("모르는 조각 이름: " .. tostring(name))
	end
	return info
end

function PieceInfo.has(name: string): boolean
	return list[name] ~= nil
end

function PieceInfo.height(name: string, scale: number?): number
	return PieceInfo.get(name).size[2] * (scale or 1)
end

return PieceInfo
