-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "PageSheet",
	units = "studs",
	boundsMin = { -80, -1, -55 },
	boundsMax = { 80, 0, 55 },
	parts = {
		{ name = "SolidPage", shape = "Block", size = { 79.85, 0.4, 110 }, cframe = { -40.075, -0.2, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 244, 236, 216 }, material = "SmoothPlastic" },
		{ name = "SolidPage", shape = "Block", size = { 79.85, 0.4, 110 }, cframe = { 40.075, -0.2, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 244, 236, 216 }, material = "SmoothPlastic" },
		{ name = "Block3", shape = "Block", size = { 159.6, 0.3, 109.7 }, cframe = { 0, -0.55, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 210, 203, 186 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block4", shape = "Block", size = { 160, 0.3, 110 }, cframe = { 0, -0.85, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 229, 222, 203 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block5", shape = "Block", size = { 0.3, 0.3, 110 }, cframe = { 0, -0.3, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 171, 165, 151 }, material = "SmoothPlastic", canCollide = false },
	},
}
