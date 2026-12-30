-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DragonTab",
	units = "studs",
	boundsMin = { -3, 0, -3.5 },
	boundsMax = { 3, 1.008, 3.5 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 6, 7, 0.5 }, cframe = { 0, 0.25, 0, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 192, 148, 48 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 5, 6, 0.3 }, cframe = { 0, 0.654, 0, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block1", shape = "Block", size = { 1.176, 1, 0.2 }, cframe = { 0, 0.9, -0.9, -1, 0, 0, 0, 0, 1, 0, 1, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.2, 2.5044, 1.2522 }, cframe = { 0, 0.904, -0.4, 0, 0.894427, 0.447214, -1, 0, 0, 0, -0.447214, 0.894427 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 0.2, 2.5044, 1.8783 }, cframe = { 0.7, 0.904, 1, 0, 0.894427, -0.447214, 1, 0, 0, 0, -0.447214, -0.894427 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder6", shape = "Cylinder", size = { 0.2, 0.9, 0.9 }, cframe = { 0, 0.908, -2.5, 0, 0, 1, -1, 0, 0, 0, -1, 0 }, color = { 34, 48, 92 }, material = "SmoothPlastic", canCollide = false },
	},
}
