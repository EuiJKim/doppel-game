-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/build_sprites.py)
-- 색 사각형 모자이크. frames 의 정수는 다섯 개씩 x, y, w, h, 색번호 (칸 단위, 왼쪽 위가 0,0, y 는 아래로)
-- stylua: ignore
return {
	format = "mosaic",
	version = 1,
	name = "TileGround1",
	w = 16,
	h = 16,
	palette = { { 42, 27, 61 }, { 68, 48, 94 } },
	frames = {
		{ 0,0,4,3,1, 4,0,12,11,1, 0,3,2,1,1, 2,3,2,1,2, 0,4,4,8,1, 4,11,7,1,1, 11,11,1,1,2, 12,11,4,1,1, 0,12,16,4,1 },
	},
	tags = { "tile" },
}
