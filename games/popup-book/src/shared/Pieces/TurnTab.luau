-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "TurnTab",
	units = "studs",
	boundsMin = { -8, 0, -6 },
	boundsMax = { 8, 1.004, 6 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 16, 12, 0.5 }, cframe = { 0, 0.25, 0, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 186, 72, 56 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 15, 11, 0.3 }, cframe = { 0, 0.654, 0, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block3", shape = "Block", size = { 0.6, 11, 0.06 }, cframe = { -6.2, 0.838, 0, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 186, 72, 56 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block1", shape = "Block", size = { 2.52, 3.5, 0.2 }, cframe = { -2.2, 0.9, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.2, 5.3666, 2.6833 }, cframe = { -0.45, 0.904, 0, 0, -0.447214, 0.894427, -1, 0, 0, 0, -0.894427, -0.447214 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 0.2, 5.3666, 4.0249 }, cframe = { 2.55, 0.904, -1.5, 0, -0.447214, -0.894427, 1, 0, 0, 0, -0.894427, 0.447214 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
	},
}
