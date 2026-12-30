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
		{ name = "Wedge2", shape = "Wedge", size = { 8, 1.5852, 1.2194 }, cframe = { 5, 2.6, 0.004, 0, -0.792624, -0.609711, 0, 0.609711, -0.792624, 1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge3", shape = "Wedge", size = { 8, 1.5852, 2.0608 }, cframe = { 4, 1.3, 0.004, 0, -0.792624, 0.609711, 0, 0.609711, 0.792624, -1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge4", shape = "Wedge", size = { 8, 1.5852, 1.2194 }, cframe = { -5, 2.6, 0.008, 0, 0.792624, 0.609711, 0, 0.609711, -0.792624, -1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge5", shape = "Wedge", size = { 8, 1.5852, 2.0608 }, cframe = { -4, 1.3, 0.008, 0, 0.792624, -0.609711, 0, 0.609711, 0.792624, 1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "SolidDeck", shape = "Block", size = { 12, 0.3, 8 }, cframe = { 0, 2.75, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 240, 185, 60 }, material = "SmoothPlastic" },
		{ name = "Block7", shape = "Block", size = { 9, 0.6, 0.2 }, cframe = { 0, 1.9, 4.112, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block8", shape = "Block", size = { 0.5, 6.1, 0.4 }, cframe = { 0, 5.95, 0.016, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 150, 100, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge9", shape = "Wedge", size = { 0.4, 3.0184, 2.6247 }, cframe = { 2.45, 3.6, 0.02, 0, -0.754606, -0.656179, 0, -0.656179, 0.754606, -1, 0, 0 }, color = { 244, 236, 216 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge10", shape = "Wedge", size = { 0.4, 3.0184, 3.4712 }, cframe = { 0.45, 5.9, 0.02, 0, -0.754606, 0.656179, 0, -0.656179, -0.754606, 1, 0, 0 }, color = { 244, 236, 216 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge11", shape = "Wedge", size = { 0.4, 2.16, 1.62 }, cframe = { -1.65, 3.6, 0.474, 0, 0.8, 0.6, 0, -0.6, 0.8, 1, 0, 0 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge12", shape = "Wedge", size = { 0.4, 2.16, 2.88 }, cframe = { -0.3, 5.4, 0.474, 0, 0.8, -0.6, 0, -0.6, -0.8, -1, 0, 0 }, color = { 252, 248, 240 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge13", shape = "Wedge", size = { 0.3, 0.7717, 1.2862 }, cframe = { 1, 8.1, 0.478, 0, -0.514496, -0.857493, 0, -0.857493, 0.514496, -1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge14", shape = "Wedge", size = { 0.3, 0.7717, 0.463 }, cframe = { 0.25, 8.55, 0.478, 0, -0.514496, 0.857493, 0, -0.857493, -0.514496, 1, 0, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
	},
}
