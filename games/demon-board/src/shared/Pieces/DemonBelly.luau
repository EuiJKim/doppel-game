-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DemonBelly",
	units = "studs",
	boundsMin = { -2.5, -0.1, -1.76 },
	boundsMax = { 2.5, 2.6, 1.6 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 5, 2.7, 3.2 }, cframe = { 0, 1.25, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 196, 38, 58 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 2.6, 1.8, 0.2 }, cframe = { 0, 1.2, -1.66, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 122, 22, 38 }, material = "SmoothPlastic", canCollide = false },
	},
}
