-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/build_sprites.py)
-- 색 사각형 모자이크. frames 의 정수는 다섯 개씩 x, y, w, h, 색번호 (칸 단위, 왼쪽 위가 0,0, y 는 아래로)
-- stylua: ignore
return {
	format = "mosaic",
	version = 1,
	name = "ShotArrow",
	w = 8,
	h = 8,
	palette = { { 18, 12, 28 }, { 243, 233, 207 } },
	frames = {
		{ 0,2,2,3,1, 5,2,2,3,1, 2,3,3,1,1, 7,3,1,1,2, 2,4,1,1,2 },
	},
	tags = { "shot" },
}
