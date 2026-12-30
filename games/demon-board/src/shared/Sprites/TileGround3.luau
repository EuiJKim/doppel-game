-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/build_sprites.py)
-- 색 사각형 모자이크. frames 의 정수는 다섯 개씩 x, y, w, h, 색번호 (칸 단위, 왼쪽 위가 0,0, y 는 아래로)
-- stylua: ignore
return {
	format = "mosaic",
	version = 1,
	name = "TileGround3",
	w = 16,
	h = 16,
	palette = { { 18, 12, 28 }, { 42, 27, 61 } },
	frames = {
		{ 0,0,6,5,2, 6,0,10,16,2, 0,5,2,5,2, 2,5,1,2,1, 3,5,3,2,2, 2,7,1,3,2, 3,7,1,1,1, 4,7,2,1,2, 3,8,3,1,1, 3,9,2,1,2, 5,9,1,1,1, 0,10,6,6,2 },
	},
	tags = { "tile" },
}
