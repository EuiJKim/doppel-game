-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "PaperPlane",
	units = "studs",
	boundsMin = { -5, 0, -6 },
	boundsMax = { 5, 3.092, 6 },
	parts = {
		{ name = "SolidWing", shape = "Wedge", size = { 0.4, 9.2308, 3.8462 }, cframe = { 0, 2.784, 6, 0, -0.923077, -0.384615, -1, 0, 0, 0, 0.384615, -0.923077 }, color = { 252, 248, 240 }, material = "SmoothPlastic" },
		{ name = "SolidWing", shape = "Wedge", size = { 0.4, 9.2308, 9.1538 }, cframe = { -2.5, 2.784, 0, 0, -0.923077, 0.384615, 1, 0, 0, 0, 0.384615, 0.923077 }, color = { 252, 248, 240 }, material = "SmoothPlastic" },
		{ name = "Wedge3", shape = "Wedge", size = { 0.08, 2.387, 0.2491 }, cframe = { 0, 3.018, 6, 0, -0.9946, -0.103784, -1, 0, 0, 0, 0.103784, -0.9946 }, color = { 220, 212, 194 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge4", shape = "Wedge", size = { 0.08, 2.387, 11.3134 }, cframe = { -0.6, 3.018, 0.25, 0, -0.9946, 0.103784, 1, 0, 0, 0, 0.103784, 0.9946 }, color = { 220, 212, 194 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Block5", shape = "Block", size = { 0.4, 9, 0.08 }, cframe = { 0, 3.052, 1.5, 1, 0, 0, 0, 0, 1, 0, -1, 0 }, color = { 232, 90, 70 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge1", shape = "Wedge", size = { 0.2, 6.524, 2.5371 }, cframe = { 0, 2.484, 6, 0, -0.932005, -0.362446, -1, 0, 0, 0, 0.362446, -0.932005 }, color = { 207, 201, 184 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.2, 6.524, 7.1195 }, cframe = { -1.75, 2.484, 1.5, 0, -0.932005, 0.362446, 1, 0, 0, 0, 0.362446, 0.932005 }, color = { 207, 201, 184 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge1", shape = "Wedge", size = { 0.6, 2.4, 10.5 }, cframe = { -0.004, 1.2, -0.75, -1, 0, 0, 0, -1, 0, 0, 0, 1 }, color = { 244, 236, 216 }, material = "SmoothPlastic", canCollide = false },
		{ name = "Wedge2", shape = "Wedge", size = { 0.6, 2.4, 1.5 }, cframe = { -0.004, 1.2, 5.25, 1, 0, 0, 0, -1, 0, 0, 0, -1 }, color = { 244, 236, 216 }, material = "SmoothPlastic", canCollide = false },
	},
}
