-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "CloudBridge",
	units = "studs",
	boundsMin = { -10, 0, -4 },
	boundsMax = { 10, 2, 4 },
	parts = {
		{ name = "SolidCore", shape = "Block", size = { 18, 1.2, 7.9 }, cframe = { 0, 1.3, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 252, 248, 240 }, material = "SmoothPlastic" },
		{ name = "SolidTop", shape = "Block", size = { 17, 0.1, 7 }, cframe = { 0, 1.95, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 246, 240, 223 }, material = "SmoothPlastic" },
		{ name = "Cylinder3", shape = "Cylinder", size = { 8, 2, 2 }, cframe = { -9, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 232, 224, 205 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder4", shape = "Cylinder", size = { 8, 2, 2 }, cframe = { -5.4, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder5", shape = "Cylinder", size = { 8, 2, 2 }, cframe = { -1.8, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 232, 224, 205 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder6", shape = "Cylinder", size = { 8, 2, 2 }, cframe = { 1.8, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder7", shape = "Cylinder", size = { 8, 2, 2 }, cframe = { 5.4, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 232, 224, 205 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder8", shape = "Cylinder", size = { 8, 2, 2 }, cframe = { 9, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
	},
}
