-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "axe",
	units = "studs",
	boundsMin = { -0.741, 0, -0.21 },
	boundsMax = { 1.56, 6.03, 0.21 },
	parts = {
		{ name = "Handle", shape = "Cylinder", size = { 6, 0.3, 0.3 }, cframe = { 0, 3, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 84, 56, 40 }, material = "Wood" },
		{ name = "Butt", shape = "Cylinder", size = { 0.18, 0.39, 0.39 }, cframe = { 0, 0.09, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 58, 39, 28 }, material = "Wood" },
		{ name = "Head", shape = "Block", size = { 0.78, 1.02, 0.36 }, cframe = { 0, 4.92, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 137, 141, 148 }, material = "Metal" },
		{ name = "Poll", shape = "Block", size = { 0.39, 0.612, 0.324 }, cframe = { -0.546, 4.92, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 137, 141, 148 }, material = "Metal" },
		{ name = "EdgeA", shape = "Wedge", size = { 1.938, 0.18, 1.17 }, cframe = { 0.975, 4.665, 0.09, 0, 0, -1, -1, 0, 0, 0, 1, 0 }, color = { 196, 202, 212 }, material = "Metal" },
		{ name = "EdgeB", shape = "Wedge", size = { 1.938, 0.18, 1.17 }, cframe = { 0.975, 4.665, -0.09, 0, 0, -1, 1, 0, 0, 0, -1, 0 }, color = { 196, 202, 212 }, material = "Metal" },
		{ name = "Cap", shape = "Cylinder", size = { 0.12, 0.42, 0.42 }, cframe = { 0, 5.97, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 137, 141, 148 }, material = "Metal" },
	},
	attachments = {
		{ name = "Grip", cframe = { 0, 1.5, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 } },
	},
}
