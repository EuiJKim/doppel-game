-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "Lantern",
	units = "studs",
	boundsMin = { -1.5, 0, -0.638 },
	boundsMax = { 1.5, 5, 0.974 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 0.5, 0.8, 0.4 }, cframe = { 0, 4.6, 0.004, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 48, 92 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.4, 0.9, 1.5 }, cframe = { -0.75, 4.05, 0.008, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 34, 48, 92 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 0.4, 0.9, 1.5 }, cframe = { 0.75, 4.05, 0.008, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 34, 48, 92 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block4", shape = "Block", size = { 2.2, 2.9, 0.4 }, cframe = { 0, 2.15, -0.438, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 48, 92 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Glow", shape = "Block", size = { 1.7, 2.5, 0.4 }, cframe = { 0, 2.15, 0.016, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Glow", shape = "Block", size = { 0.9, 1.7, 0.3 }, cframe = { 0, 2.15, 0.47, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 245, 213, 141 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block7", shape = "Block", size = { 0.2, 2.5, 0.2 }, cframe = { 0, 2.15, 0.874, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 48, 92 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block8", shape = "Block", size = { 3, 0.5, 0.4 }, cframe = { 0, 0.55, 0.028, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 48, 92 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block9", shape = "Block", size = { 1, 0.3, 0.4 }, cframe = { 0, 0.15, 0.032, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 48, 92 }, material = "SmoothPlastic", canCollide = false },
	},
}
