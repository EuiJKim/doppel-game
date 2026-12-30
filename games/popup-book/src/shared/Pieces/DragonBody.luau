-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "DragonBody",
	units = "studs",
	boundsMin = { -6, 0, -6 },
	boundsMax = { 6, 12, 6 },
	parts = {
		{ name = "Block1", shape = "Block", size = { 11.4, 2.4, 11.4 }, cframe = { 0, 1.2, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block2", shape = "Block", size = { 7.068, 2.064, 0.3 }, cframe = { 0, 1.2, 5.75, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block3", shape = "Block", size = { 9.4, 2.4, 9.4 }, cframe = { 0, 3.6, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 181, 70, 55 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block4", shape = "Block", size = { 5.828, 2.064, 0.3 }, cframe = { 0, 3.6, 4.75, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 197, 152, 49 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block5", shape = "Block", size = { 11.4, 2.4, 11.4 }, cframe = { 0, 6, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block6", shape = "Block", size = { 7.068, 2.064, 0.3 }, cframe = { 0, 6, 5.75, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block7", shape = "Block", size = { 9.4, 2.4, 9.4 }, cframe = { 0, 8.4, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 181, 70, 55 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block8", shape = "Block", size = { 5.828, 2.064, 0.3 }, cframe = { 0, 8.4, 4.75, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 197, 152, 49 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block9", shape = "Block", size = { 11.4, 2.4, 11.4 }, cframe = { 0, 10.8, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block10", shape = "Block", size = { 7.068, 2.064, 0.3 }, cframe = { 0, 10.8, 5.75, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 240, 185, 60 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder11", shape = "Cylinder", size = { 0.6, 3, 3 }, cframe = { -5.7, 9.6, -2.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 139, 54, 42 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Cylinder12", shape = "Cylinder", size = { 0.6, 3, 3 }, cframe = { 5.7, 9.6, -2.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 139, 54, 42 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block13", shape = "Block", size = { 12, 0.5, 12 }, cframe = { 0, 0.25, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 220, 212, 194 }, material = "SmoothPlastic", canCollide = false },
	},
	attachments = {
		{ name = "Neck", cframe = { 0, 12, 1.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 } },
		{ name = "WingR", cframe = { 6, 9.6, -2.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 } },
		{ name = "WingL", cframe = { -6, 9.6, -2.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 } },
		{ name = "Tail", cframe = { 0, 3.2, -6, 1, 0, 0, 0, 1, 0, 0, 0, 1 } },
	},
}
