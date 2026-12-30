-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "Brazier",
	units = "studs",
	boundsMin = { -2, 0, -2 },
	boundsMax = { 2, 8, 2 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 3.2, 0.5, 3.2 }, cframe = { 0, 0.25, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 18, 12, 28 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder2", shape = "Cylinder", size = { 4.4, 0.9, 0.9 }, cframe = { 0, 2.7, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 93, 90, 110 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder3", shape = "Cylinder", size = { 0.4, 1.6, 1.6 }, cframe = { 0, 2.6, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block4", shape = "Block", size = { 3, 0.7, 3 }, cframe = { 0, 5.2, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 93, 90, 110 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block5", shape = "Block", size = { 4, 1, 4 }, cframe = { 0, 6, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 18, 12, 28 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Glow", shape = "Block", size = { 3.4, 0.5, 3.4 }, cframe = { 0, 6.35, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 240, 86, 63 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge7", shape = "Wedge", size = { 2, 1.4, 1 }, cframe = { -0.5, 7.3, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge8", shape = "Wedge", size = { 2, 1.4, 1 }, cframe = { 0.5, 7.3, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge9", shape = "Wedge", size = { 0.9, 0.8969, 0.7972 }, cframe = { -0.9, 6.6, 0.5, 0, -0.747409, -0.664364, 0, -0.664364, 0.747409, -1, 0, 0 }, color = { 240, 86, 63 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge10", shape = "Wedge", size = { 0.9, 0.8969, 0.4069 }, cframe = { -1.3, 7.05, 0.5, 0, -0.747409, 0.664364, 0, -0.664364, -0.747409, 1, 0, 0 }, color = { 240, 86, 63 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge11", shape = "Wedge", size = { 0.9, 0.937, 0.531 }, cframe = { 1.3, 7.1, -0.5, 0, 0.780869, -0.624695, 0, -0.624695, -0.780869, -1, 0, 0 }, color = { 240, 86, 63 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge12", shape = "Wedge", size = { 0.9, 0.937, 0.7496 }, cframe = { 0.9, 6.6, -0.5, 0, 0.780869, 0.624695, 0, -0.624695, 0.780869, 1, 0, 0 }, color = { 240, 86, 63 }, material = "SmoothPlastic", canCollide = false },
	},
}
