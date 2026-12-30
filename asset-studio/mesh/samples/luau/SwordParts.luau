-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "sword",
	units = "studs",
	boundsMin = { -1.1735, 0, -0.2112 },
	boundsMax = { 1.1735, 6.225, 0.3312 },
	parts = {
		{ name = "Pommel", shape = "Ball", size = { 0.42, 0.42, 0.42 }, cframe = { 0, 0.21, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 212, 168, 62 }, material = "Metal" },
		{ name = "Grip", shape = "Cylinder", size = { 1.2, 0.27, 0.27 }, cframe = { 0, 0.96, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 84, 56, 40 }, material = "Leather" },
		{ name = "Guard", shape = "Block", size = { 1.7603, 0.21, 0.4224 }, cframe = { 0, 1.56, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 212, 168, 62 }, material = "Metal" },
		{ name = "GuardTip", shape = "Wedge", size = { 0.4224, 0.3, 0.2934 }, cframe = { -1.0269, 1.608, 0, 0, 0, -1, 0, -1, 0, -1, 0, 0 }, color = { 212, 168, 62 }, material = "Metal" },
		{ name = "GuardTip", shape = "Wedge", size = { 0.4224, 0.3, 0.2934 }, cframe = { 1.0269, 1.608, 0, 0, 0, 1, 0, -1, 0, 1, 0, 0 }, color = { 212, 168, 62 }, material = "Metal" },
		{ name = "Gem", shape = "Ball", size = { 0.24, 0.24, 0.24 }, cframe = { 0, 1.56, 0.2112, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 220, 50, 60 }, material = "Neon" },
		{ name = "Blade", shape = "Block", size = { 0.5868, 3.96, 0.132 }, cframe = { 0, 3.645, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 196, 202, 212 }, material = "Metal" },
		{ name = "Fuller", shape = "Block", size = { 0.1643, 3.4056, 0.198 }, cframe = { 0, 3.447, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 156, 161, 169 }, material = "Metal" },
		{ name = "TipL", shape = "Wedge", size = { 0.132, 0.6, 0.2934 }, cframe = { -0.1467, 5.925, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 196, 202, 212 }, material = "Metal" },
		{ name = "TipR", shape = "Wedge", size = { 0.132, 0.6, 0.2934 }, cframe = { 0.1467, 5.925, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 196, 202, 212 }, material = "Metal" },
	},
	attachments = {
		{ name = "Grip", cframe = { 0, 0.96, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 } },
	},
}
