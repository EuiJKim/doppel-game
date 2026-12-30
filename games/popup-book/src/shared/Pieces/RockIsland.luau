-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "RockIsland",
	units = "studs",
	boundsMin = { -10, 0, -8 },
	boundsMax = { 10, 8, 8.352 },
	parts = {
		{ name = "SolidBase", shape = "Block", size = { 16, 3.8, 16 }, cframe = { 0, 1.9, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 150, 150, 160 }, material = "SmoothPlastic" },
		{ name = "SolidBaseTop", shape = "Block", size = { 16, 0.2, 16 }, cframe = { 0, 3.9, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 181, 179, 184 }, material = "SmoothPlastic" },
		{ name = "SolidRampR", shape = "Wedge", size = { 16, 4, 2 }, cframe = { 9, 2, 0.004, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 128, 128, 136 }, material = "SmoothPlastic" },
		{ name = "SolidRampL", shape = "Wedge", size = { 16, 4, 2 }, cframe = { -9, 2, 0.008, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 128, 128, 136 }, material = "SmoothPlastic" },
		{ name = "SolidUpper", shape = "Block", size = { 10, 3.8, 9 }, cframe = { -1, 5.9, -3.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 128, 128, 136 }, material = "SmoothPlastic" },
		{ name = "SolidUpperTop", shape = "Block", size = { 10, 0.2, 9 }, cframe = { -1, 7.9, -3.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 181, 179, 184 }, material = "SmoothPlastic" },
		{ name = "SolidRampU", shape = "Wedge", size = { 9, 4, 2.5 }, cframe = { 5.25, 6, -3.488, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 112, 112, 120 }, material = "SmoothPlastic" },
		{ name = "Wedge8", shape = "Wedge", size = { 0.3, 3.2, 5 }, cframe = { -4.5, 1.6, 8.166, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 170, 170, 176 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge9", shape = "Wedge", size = { 0.3, 2.4, 6 }, cframe = { 4, 1.2, 8.17, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 105, 105, 112 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge10", shape = "Wedge", size = { 0.3, 3, 4 }, cframe = { -3, 5.5, 1.174, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 165, 165, 172 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder11", shape = "Cylinder", size = { 0.3, 2.4, 2.4 }, cframe = { 5.5, 4, 8.178, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 46, 125, 90 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block12", shape = "Block", size = { 2.4, 1.2, 0.34 }, cframe = { 5.5, 3.4, 8.182, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 150, 150, 160 }, material = "SmoothPlastic", canCollide = false },
	},
}
