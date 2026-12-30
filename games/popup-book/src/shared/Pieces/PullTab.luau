-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "PullTab",
	units = "studs",
	boundsMin = { -3, 0, -4 },
	boundsMax = { 3, 1.004, 4 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 6, 8, 0.5 }, cframe = { 0, 0.25, 0, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 244, 236, 216 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 5, 7, 0.3 }, cframe = { 0, 0.654, 0, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block3", shape = "Block", size = { 4.9, 0.5, 0.06 }, cframe = { 0, 0.828, -3, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 186, 72, 56 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block1", shape = "Block", size = { 1.26, 1.6, 0.2 }, cframe = { 0, 0.9, -1.1, -1, 0, 0, 0, 0, 1, 0, 1, 0 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.2, 2.6833, 1.3416 }, cframe = { 0, 0.904, -0.3, 0, 0.894427, 0.447214, -1, 0, 0, 0, -0.447214, 0.894427 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 0.2, 2.6833, 2.0125 }, cframe = { 0.75, 0.904, 1.2, 0, 0.894427, -0.447214, 1, 0, 0, 0, -0.447214, -0.894427 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
	},
}
