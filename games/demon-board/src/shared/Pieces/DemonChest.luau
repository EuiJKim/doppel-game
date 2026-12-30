-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DemonChest",
	units = "studs",
	boundsMin = { -5.8, -0.1, -2.65 },
	boundsMax = { 5.8, 6.6, 2.3 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 7, 3.6, 4 }, cframe = { 0, 1.7, -0.2, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 196, 38, 58 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 7.3, 1.1, 4.3 }, cframe = { 0, 3.2, -0.2, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 42, 27, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block3", shape = "Block", size = { 1.5, 1.2, 0.4 }, cframe = { 0, 3, -2.45, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block4", shape = "Block", size = { 7.6, 3.4, 0.5 }, cframe = { 0, 4.9, 2.05, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 68, 48, 94 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block5", shape = "Block", size = { 7, 3, 0.1 }, cframe = { 0, 4.9, 1.74, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 122, 22, 38 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block6", shape = "Block", size = { 0.5, 3, 2.2 }, cframe = { -3.5, 4.65, 0.8, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 68, 48, 94 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge7", shape = "Wedge", size = { 0.5, 1.4118, 2.6471 }, cframe = { -3.5, 4.65, -0.3, 1, 0, 0, 0, -0.470588, -0.882353, 0, 0.882353, -0.470588 }, color = { 68, 48, 94 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge8", shape = "Wedge", size = { 0.5, 1.4118, 0.7529 }, cframe = { -3.5, 3.15, -1.1, -1, 0, 0, 0, -0.470588, 0.882353, 0, 0.882353, 0.470588 }, color = { 68, 48, 94 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block9", shape = "Block", size = { 3, 1.3, 3.4 }, cframe = { -4.3, 3.75, -0.1, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge10", shape = "Wedge", size = { 1.6, 1.263, 0.9823 }, cframe = { -4.6, 4.4, -0.1, 0, -0.789352, -0.613941, 0, -0.613941, 0.789352, -1, 0, 0 }, color = { 253, 230, 138 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge11", shape = "Wedge", size = { 1.6, 1.263, 1.298 }, cframe = { -5.3, 5.3, -0.1, 0, -0.789352, 0.613941, 0, -0.613941, -0.789352, 1, 0, 0 }, color = { 253, 230, 138 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block12", shape = "Block", size = { 0.5, 3, 2.2 }, cframe = { 3.5, 4.65, 0.8, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 68, 48, 94 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge13", shape = "Wedge", size = { 0.5, 1.4118, 2.6471 }, cframe = { 3.5, 4.65, -0.3, 1, 0, 0, 0, -0.470588, -0.882353, 0, 0.882353, -0.470588 }, color = { 68, 48, 94 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge14", shape = "Wedge", size = { 0.5, 1.4118, 0.7529 }, cframe = { 3.5, 3.15, -1.1, -1, 0, 0, 0, -0.470588, 0.882353, 0, 0.882353, 0.470588 }, color = { 68, 48, 94 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block15", shape = "Block", size = { 3, 1.3, 3.4 }, cframe = { 4.3, 3.75, -0.1, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 242, 179, 61 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge16", shape = "Wedge", size = { 1.6, 1.263, 1.298 }, cframe = { 5.3, 5.3, -0.1, 0, 0.789352, -0.613941, 0, -0.613941, -0.789352, -1, 0, 0 }, color = { 253, 230, 138 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge17", shape = "Wedge", size = { 1.6, 1.263, 0.9823 }, cframe = { 4.6, 4.4, -0.1, 0, 0.789352, 0.613941, 0, -0.613941, 0.789352, 1, 0, 0 }, color = { 253, 230, 138 }, material = "SmoothPlastic", canCollide = false },
	},
}
