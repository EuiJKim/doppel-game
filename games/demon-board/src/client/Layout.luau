--!strict
-- 화면 크기에 맞는 판의 자리와 크기. 엔진을 부르지 않는다(시험이 여러 화면 크기로 잰다).
--   - 넣는 크기는 화면 GUI 의 크기다. 로블록스 위쪽 단추 줄과 기기의 홈(노치)은 이미 빠져 있다.
--   - 판의 한 칸은 16픽셀 그림의 정수 배(그림이 뭉개지지 않는다).
--   - 넓은 화면: 판은 왼쪽 기둥(채팅 창·3D 마왕의 자리)과 오른쪽 기둥(마왕 창) 사이에 놓인다.
--   - 손가락 화면에서 그렇게 놓으면 한 칸이 MIN_TOUCH 보다 작아질 때는 "좁은 배치"로 바꾼다:
--     위쪽 줄을 없애고(마왕의 말은 로블록스 단추 줄의 빈 곳으로 간다) 양쪽 기둥을 좁혀, 판 전체가 한 화면에 들어오게 한다.
--   - 그래도 안 들어가는 아주 작은 화면에서만 판을 밀어서(스크롤) 본다.

local Layout = {}

Layout.SPRITE = 16
Layout.MIN_TOUCH = 32
Layout.TOP = 58 -- 위쪽 표시줄의 높이(기준 화면 1280×720 에서)
Layout.BOTTOM = 96 -- 아래쪽 탑 고르기 줄의 높이
Layout.MARGIN = 8
Layout.SIDE = 244 -- 왼쪽(채팅·탑 창)·오른쪽(마왕 창) 기둥의 너비. 판은 두 기둥 사이에 놓여 가려지지 않는다
-- 좁은 배치: 왼쪽 기둥(골드·성·습격·덤벼 단추)과 오른쪽 기둥(탑 단추 다섯)의 너비(배율을 곱하기 전)
Layout.COMPACT_LEFT = 124
Layout.COMPACT_RIGHT = 96
Layout.COMPACT_MARGIN = 4
Layout.COMPACT_MIN = 0.5 -- 좁은 배치에서 기둥의 배율은 이 아래로 내려가지 않는다(글자가 안 읽힌다)

export type Result = {
	hud: number, -- 표시(HUD)의 배율
	k: number, -- 그림 한 칸의 화면 픽셀 수
	cell: number, -- 판의 한 칸의 화면 픽셀 수
	areaX: number, -- 판이 보이는 창(화면 픽셀)
	areaY: number,
	areaW: number,
	areaH: number,
	boardW: number, -- 판 전체의 크기
	boardH: number,
	scroll: boolean, -- 판이 창보다 커서 밀어 봐야 하는가
	compact: boolean, -- 좁은 배치인가
	left: number, -- 왼쪽 기둥의 너비(화면 픽셀)
	right: number, -- 오른쪽 기둥의 너비
}

-- 넓은 배치에서 쓰는 배율. 기준은 1280×720. 작은 화면에서는 글자가 너무 작아지지 않도록,
-- 모든 창이 들어가는 한도(900×540) 안에서 0.8배까지는 키워 준다.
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
	local minK = math.ceil(Layout.MIN_TOUCH / Layout.SPRITE)
	if touch and k < minK then
		-- 좁은 배치. 한 칸은 손가락으로 누를 만한 가장 작은 크기로 두고, 남는 너비를 두 기둥이 나눠 쓴다.
		local m = Layout.COMPACT_MARGIN
		local cell = minK * Layout.SPRITE
		local boardW, boardH = cols * cell, rows * cell
		local units = Layout.COMPACT_LEFT + Layout.COMPACT_RIGHT
		local scale = math.clamp((width - boardW - m * 4) / units, Layout.COMPACT_MIN, math.max(Layout.COMPACT_MIN, hud))
		local left = math.floor(Layout.COMPACT_LEFT * scale) + m * 2
		local right = math.floor(Layout.COMPACT_RIGHT * scale) + m * 2
		local roomW = math.max(Layout.SPRITE, width - left - right)
		local roomH = math.max(Layout.SPRITE, height - m * 2)
		local areaW, areaH = math.min(boardW, roomW), math.min(boardH, roomH)
		return {
			hud = scale,
			k = minK,
			cell = cell,
			areaX = left + math.floor((roomW - areaW) / 2),
			areaY = m + math.floor((roomH - areaH) / 2),
			areaW = areaW,
			areaH = areaH,
			boardW = boardW,
			boardH = boardH,
			scroll = boardW > areaW or boardH > areaH,
			compact = true,
			left = left,
			right = right,
		}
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
		compact = false,
		left = side,
		right = side,
	}
end

-- 3D 마왕이 화면의 가로 x 자리(-1 왼쪽 끝 … 0 가운데 … 1 오른쪽 끝)에 서도록 카메라를 돌릴 각도(도).
-- 마왕은 카메라 정면에 있다. 화면비가 좁으면(4:3) 가로 시야도 좁으므로 각도를 화면비에서 계산한다.
-- 돌려주는 값이 양수면 카메라를 왼쪽으로 돌린다(마왕이 오른쪽에 선다).
function Layout.cameraYaw(width: number, height: number, fov: number, x: number): number
	local halfV = math.rad(fov) / 2
	local tanH = math.tan(halfV) * (width / math.max(1, height))
	return math.deg(math.atan(math.clamp(x, -0.95, 0.95) * tanH))
end

-- 넓은 배치에서 3D 마왕이 설 가로 자리: 왼쪽 기둥의 가운데.
function Layout.demonX(result: Result, width: number): number
	if result.compact then
		return -0.6 -- 좁은 배치에서는 판에 가려진다. 화면 안에만 둔다
	end
	return -(1 - result.left / math.max(1, width))
end

return Layout
