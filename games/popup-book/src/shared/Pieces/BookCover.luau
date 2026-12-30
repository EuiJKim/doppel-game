-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "BookCover",
	units = "studs",
	boundsMin = { -87, -3, -62 },
	boundsMax = { 87, -0.924, 62 },
	parts = {
		{ name = "SolidCover", shape = "Block", size = { 174, 2, 124 }, cframe = { 0, -2, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 232, 90, 70 }, material = "SmoothPlastic" },
		{ name = "Block2", shape = "Block", size = { 6, 0.06, 124 }, cframe = { 0, -0.97, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 174, 68, 52 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge1", shape = "Wedge", size = { 0.06, 6, 6 }, cframe = { -84, -0.966, -59, 0, 0, -1, -1, 0, 0, 0, 1, 0 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.06, 6, 6 }, cframe = { -84, -0.962, 59, 0, 0, -1, 1, 0, 0, 0, -1, 0 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 0.06, 6, 6 }, cframe = { 84, -0.958, -59, 0, 0, 1, 1, 0, 0, 0, 1, 0 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge4", shape = "Wedge", size = { 0.06, 6, 6 }, cframe = { 84, -0.954, 59, 0, 0, 1, -1, 0, 0, 0, -1, 0 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
	},
}
