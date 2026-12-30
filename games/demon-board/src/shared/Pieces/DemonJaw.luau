-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DemonJaw",
	units = "studs",
	boundsMin = { -1.35, -1.3, -2.3 },
	boundsMax = { 1.35, 0.63, 0.45 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 2.7, 0.7, 2.5 }, cframe = { 0, -0.32, -0.8, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 122, 22, 38 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.5, 0.63, 0.5 }, cframe = { -0.25, -0.985, -2.05, 0, 0, 1, 0, -1, 0, 1, 0, 0 }, color = { 122, 22, 38 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 0.5, 0.63, 0.5 }, cframe = { 0.25, -0.985, -2.05, 0, 0, -1, 0, -1, 0, -1, 0, 0 }, color = { 122, 22, 38 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge4", shape = "Wedge", size = { 0.3, 0.4213, 0.158 }, cframe = { -0.85, 0.03, -1.9, 0, -0.936329, -0.351123, 0, -0.351123, 0.936329, -1, 0, 0 }, color = { 243, 233, 207 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge5", shape = "Wedge", size = { 0.3, 0.4213, 0.4828 }, cframe = { -0.9625, 0.33, -1.9, 0, -0.936329, 0.351123, 0, -0.351123, -0.936329, 1, 0, 0 }, color = { 243, 233, 207 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge6", shape = "Wedge", size = { 0.3, 0.4213, 0.158 }, cframe = { 0.85, 0.03, -1.9, 0, -0.936329, -0.351123, 0, -0.351123, 0.936329, -1, 0, 0 }, color = { 243, 233, 207 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge7", shape = "Wedge", size = { 0.3, 0.4213, 0.4828 }, cframe = { 0.7375, 0.33, -1.9, 0, -0.936329, 0.351123, 0, -0.351123, -0.936329, 1, 0, 0 }, color = { 243, 233, 207 }, material = "SmoothPlastic", canCollide = false },
	},
}
