-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "SlamShadow",
	units = "studs",
	boundsMin = { -7, 0, -7 },
	boundsMax = { 7, 0.21, 7 },
	parts = {
		{ name = "Shadow", shape = "Cylinder", size = { 0.2, 14, 14 }, cframe = { 0, 0.1, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 34, 48, 92 }, material = "SmoothPlastic", transparency = 0.55, canCollide = false },
		{ name = "Core", shape = "Cylinder", size = { 0.21, 9, 9 }, cframe = { 0, 0.105, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 20, 29, 55 }, material = "SmoothPlastic", transparency = 0.45, canCollide = false },
	},
}
