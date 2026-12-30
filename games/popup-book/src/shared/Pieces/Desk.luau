-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "Desk",
	units = "studs",
	boundsMin = { -200, -7, -150 },
	boundsMax = { 200, -2.955, 150 },
	parts = {
		{ name = "SolidDesk", shape = "Block", size = { 400, 4, 300 }, cframe = { 0, -5, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 120, 80, 48 }, material = "SmoothPlastic" },
		{ name = "Block2", shape = "Block", size = { 399.6, 0.05, 0.8 }, cframe = { 0, -2.98, -120, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 90, 60, 36 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block3", shape = "Block", size = { 399.6, 0.05, 0.8 }, cframe = { 0, -2.98, -60, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 90, 60, 36 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block4", shape = "Block", size = { 399.6, 0.05, 0.8 }, cframe = { 0, -2.98, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 90, 60, 36 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block5", shape = "Block", size = { 399.6, 0.05, 0.8 }, cframe = { 0, -2.98, 60, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 90, 60, 36 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block6", shape = "Block", size = { 399.6, 0.05, 0.8 }, cframe = { 0, -2.98, 120, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 90, 60, 36 }, material = "SmoothPlastic", canCollide = false },
	},
}
