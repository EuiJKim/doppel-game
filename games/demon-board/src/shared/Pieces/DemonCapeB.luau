-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DemonCapeB",
	units = "studs",
	boundsMin = { -4.1, -4.1, -0.31 },
	boundsMax = { 4.1, 0, 0.2 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 8.2, 4.1, 0.4 }, cframe = { 0, -2.05, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 68, 48, 94 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 7.7, 4, 0.1 }, cframe = { 0, -2.05, -0.26, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 122, 22, 38 }, material = "SmoothPlastic", canCollide = false },
	},
}
