--!strict
-- 화면 크기에 맞는 판의 자리와 크기. 엔진을 부르지 않는다(시험이 여러 화면 크기로 잰다).
--   - 판의 한 칸은 16픽셀 그림의 정수 배(그림이 뭉개지지 않는다).
--   - 손가락으로 누르는 화면에서는 한 칸이 MIN_TOUCH 픽셀 아래로 내려가지 않는다.
--     그러면 판이 화면보다 커질 수 있는데, 그때는 판을 밀어서(스크롤) 본다.

local Layout = {}

Layout.SPRITE = 16
Layout.MIN_TOUCH = 32
Layout.TOP = 58 -- 위쪽 표시줄의 높이(기준 화면 1280×720 에서)
Layout.BOTTOM = 96 -- 아래쪽 탑 고르기 줄의 높이
Layout.MARGIN = 8
Layout.SIDE = 244 -- 왼쪽(마왕)·오른쪽(탑 창) 기둥의 너비. 판은 두 기둥 사이에 놓여 가려지지 않는다

export type Result = {
	hud: number, -- 위쪽·아래쪽 표시의 배율(Ui.scaledRoot 와 같은 식)
	k: number, -- 그림 한 칸의 화면 픽셀 수
	cell: number, -- 판의 한 칸의 화면 픽셀 수
	areaX: number, -- 판이 보이는 창(화면 픽셀)
	areaY: number,
	areaW: number,
	areaH: number,
	boardW: number, -- 판 전체의 크기
	boardH: number,
	scroll: boolean, -- 판이 창보다 커서 밀어 봐야 하는가
}

-- Ui.scaledRoot 가 쓰는 배율과 같은 식.
function Layout.hudScale(width: number, height: number): number
	local base = math.min(width / 1280, height / 720)
	local fit = math.min(width / 900, height / 540)
	return math.clamp(math.max(base, math.min(0.8, fit)), 0.4, 1.4)
end

function Layout.compute(width: number, height: number, cols: number, rows: number, touch: boolean): Result
	local hud = Layout.hudScale(width, height)
	local top = math.floor(Layout.TOP * hud + 0.5)
	local bottom = math.floor(Layout.BOTTOM * hud + 0.5)
	local side = math.floor(Layout.SIDE * hud + 0.5)
	local availW = math.max(Layout.SPRITE, width - side * 2 - Layout.MARGIN * 2)
	local availH = math.max(Layout.SPRITE, height - top - bottom - Layout.MARGIN * 2)
	local k = math.max(1, math.floor(math.min(availW / (cols * Layout.SPRITE), availH / (rows * Layout.SPRITE))))
	if touch then
		k = math.max(k, math.ceil(Layout.MIN_TOUCH / Layout.SPRITE))
	end
	local cell = k * Layout.SPRITE
	local boardW, boardH = cols * cell, rows * cell
	local areaW, areaH = math.min(boardW, availW), math.min(boardH, availH)
	return {
		hud = hud,
		k = k,
		cell = cell,
		areaX = math.floor((width - areaW) / 2),
		areaY = top + Layout.MARGIN + math.floor((availH - areaH) / 2),
		areaW = areaW,
		areaH = areaH,
		boardW = boardW,
		boardH = boardH,
		scroll = boardW > areaW or boardH > areaH,
	}
end

return Layout
