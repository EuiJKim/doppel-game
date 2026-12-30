--!strict
-- 3D 조각 이름과 목표 크기(스터드). 두 작업자 사이의 약속 문서에 적힌 목록과 같다.
-- Pieces 폴더에 그 이름의 자료가 없으면 이 크기의 상자("대역")로 대신 그린다. 원점은 바닥 가운데.

export type Info = { size: { number }, color: { number }, flat: boolean, center: boolean }

local PieceInfo = {}

local STONE = { 93, 90, 110 }
local DARK = { 40, 34, 56 }
local RED = { 150, 30, 50 }
local GOLD = { 242, 179, 61 }

local list: { [string]: Info } = {
	ThroneRoomFloor = { size = { 80, 1, 60 }, color = DARK, flat = true, center = false },
	ThronePillar = { size = { 6, 30, 6 }, color = STONE, flat = false, center = false },
	Throne = { size = { 16, 22, 12 }, color = STONE, flat = false, center = false },
	Brazier = { size = { 4, 8, 4 }, color = GOLD, flat = false, center = false },
	Banner = { size = { 6, 18, 0.8 }, color = RED, flat = false, center = false },
	Balcony = { size = { 40, 2, 14 }, color = STONE, flat = false, center = false },
	BoardFrame = { size = { 52, 35, 2 }, color = DARK, flat = false, center = false },
}

local FALLBACK: Info = { size = { 4, 4, 4 }, color = STONE, flat = false, center = false }

function PieceInfo.get(name: string): Info
	return list[name] or FALLBACK
end

function PieceInfo.names(): { string }
	local names = {}
	for name in list do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

return PieceInfo
