-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DemonFoot",
	units = "studs",
	boundsMin = { -1.2, -0.65, -3 },
	boundsMax = { 1.2, 0.05, 1.2 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 2.4, 0.7, 3.4 }, cframe = { 0, -0.3, -0.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 18, 12, 28 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.5, 0.48, 0.36 }, cframe = { -0.7, -0.3, -2.2, 1, 0, 0, 0, -0.8, -0.6, 0, 0.6, -0.8 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 0.5, 0.48, 0.64 }, cframe = { -0.7, -0.6, -2.6, -1, 0, 0, 0, -0.8, 0.6, 0, 0.6, 0.8 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge4", shape = "Wedge", size = { 0.5, 0.48, 0.36 }, cframe = { 0.7, -0.3, -2.2, 1, 0, 0, 0, -0.8, -0.6, 0, 0.6, -0.8 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge5", shape = "Wedge", size = { 0.5, 0.48, 0.64 }, cframe = { 0.7, -0.6, -2.6, -1, 0, 0, 0, -0.8, 0.6, 0, 0.6, 0.8 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
	},
}
