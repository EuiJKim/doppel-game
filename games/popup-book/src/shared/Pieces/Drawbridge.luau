-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "Drawbridge",
	units = "studs",
	boundsMin = { -4, 0, -10 },
	boundsMax = { 4, 1.03, 10 },
	parts = {
		{ name = "SolidDeck", shape = "Block", size = { 8, 0.7, 20 }, cframe = { 0, 0.35, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 90, 60, 36 }, material = "SmoothPlastic" },
		{ name = "Block2", shape = "Block", size = { 7.4, 0.3, 3.8 }, cframe = { 0, 0.85, -8, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 135, 90, 54 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block3", shape = "Block", size = { 7.4, 0.3, 3.8 }, cframe = { 0, 0.85, -4, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 150, 100, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block4", shape = "Block", size = { 7.4, 0.3, 3.8 }, cframe = { 0, 0.85, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 135, 90, 54 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block5", shape = "Block", size = { 7.4, 0.3, 3.8 }, cframe = { 0, 0.85, 4, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 150, 100, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block6", shape = "Block", size = { 7.4, 0.3, 3.8 }, cframe = { 0, 0.85, 8, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 135, 90, 54 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder7", shape = "Cylinder", size = { 0.3, 1.2, 1.2 }, cframe = { -3.2, 0.88, 8.6, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder8", shape = "Cylinder", size = { 0.3, 1.2, 1.2 }, cframe = { 3.2, 0.88, 8.6, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
	},
}
