-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DemonLowerLeg",
	units = "studs",
	boundsMin = { -1.15, -2.4, -1.15 },
	boundsMax = { 1.15, 0.1, 1.15 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 2, 2.5, 2 }, cframe = { 0, -1.15, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 196, 38, 58 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 2.3, 0.6, 2.3 }, cframe = { 0, -0.4, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
	},
}
