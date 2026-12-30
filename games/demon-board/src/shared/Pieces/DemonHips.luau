-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DemonHips",
	units = "studs",
	boundsMin = { -2.45, -3.2, -1.95 },
	boundsMax = { 2.45, 1.75, 1.9 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 4.6, 2, 3.1 }, cframe = { 0, 0.5, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 122, 22, 38 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 4.9, 0.7, 3.4 }, cframe = { 0, 1.2, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block3", shape = "Block", size = { 1.3, 1.3, 0.3 }, cframe = { 0, 1.1, -1.8, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 253, 230, 138 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block4", shape = "Block", size = { 2.4, 2.8, 0.3 }, cframe = { 0, -0.7, -1.75, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 42, 27, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge5", shape = "Wedge", size = { 0.3, 1.1, 1.2 }, cframe = { -0.6, -2.65, -1.75, 0, 0, 1, 0, -1, 0, 1, 0, 0 }, color = { 42, 27, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge6", shape = "Wedge", size = { 0.3, 1.1, 1.2 }, cframe = { 0.6, -2.65, -1.75, 0, 0, -1, 0, -1, 0, -1, 0, 0 }, color = { 42, 27, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block7", shape = "Block", size = { 2.4, 2.4, 0.3 }, cframe = { 0, -0.5, 1.75, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 42, 27, 61 }, material = "SmoothPlastic", canCollide = false },
	},
}
