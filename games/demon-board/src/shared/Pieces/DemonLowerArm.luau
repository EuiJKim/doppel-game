-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DemonLowerArm",
	units = "studs",
	boundsMin = { -1.45, -4.2, -1.45 },
	boundsMax = { 1.45, 0.2, 1.45 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 2.6, 4.4, 2.6 }, cframe = { 0, -2, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 196, 38, 58 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 2.9, 1.5, 2.9 }, cframe = { 0, -3, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
	},
}
