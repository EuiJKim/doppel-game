-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "Boat",
	units = "studs",
	boundsMin = { -6, 0, -4 },
	boundsMax = { 6, 9, 4.212 },
	parts = {
		{ name = "SolidHull", shape = "Block", size = { 8, 2.6, 8 }, cframe = { 0, 1.3, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 232, 90, 70 }, material = "SmoothPlastic" },
		{ name = "Wedge2", shape = "Wedge", size = { 8, 2.6, 2 }, cframe = { 5, 1.3, 0.004, 0, 0, -1, 0, -1, 0, -1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 8, 2.6, 2 }, cframe = { -5, 1.3, 0.008, 0, 0, 1, 0, -1, 0, 1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "SolidDeck", shape = "Block", size = { 12, 0.3, 8 }, cframe = { 0, 2.75, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 240, 185, 60 }, material = "SmoothPlastic" },
		{ name = "Block5", shape = "Block", size = { 9, 0.6, 0.2 }, cframe = { 0, 1.9, 4.112, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block6", shape = "Block", size = { 0.5, 6.1, 0.4 }, cframe = { 0, 5.95, 0.016, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 150, 100, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge7", shape = "Wedge", size = { 0.4, 4.6, 4 }, cframe = { 2.45, 5.9, 0.02, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 244, 236, 216 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge8", shape = "Wedge", size = { 0.4, 3.6, 2.7 }, cframe = { -1.65, 5.4, 0.474, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge9", shape = "Wedge", size = { 0.3, 0.9, 1.5 }, cframe = { 1, 8.55, 0.478, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
	},
}
