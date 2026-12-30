-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "crate",
	units = "studs",
	boundsMin = { -2, 0, -2 },
	boundsMax = { 2, 4, 2 },
	parts = {
		{ name = "Core", shape = "Block", size = { 3.56, 3.56, 3.56 }, cframe = { 0, 2, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 117, 84, 48 }, material = "WoodPlanks" },
		{ name = "BeamX", shape = "Block", size = { 4, 0.44, 0.44 }, cframe = { 0, 0.22, -1.78, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamY", shape = "Block", size = { 0.44, 4, 0.44 }, cframe = { -1.78, 2, -1.78, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamZ", shape = "Block", size = { 0.44, 0.44, 4 }, cframe = { -1.78, 0.22, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamX", shape = "Block", size = { 4, 0.44, 0.44 }, cframe = { 0, 0.22, 1.78, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamY", shape = "Block", size = { 0.44, 4, 0.44 }, cframe = { -1.78, 2, 1.78, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamZ", shape = "Block", size = { 0.44, 0.44, 4 }, cframe = { -1.78, 3.78, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamX", shape = "Block", size = { 4, 0.44, 0.44 }, cframe = { 0, 3.78, -1.78, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamY", shape = "Block", size = { 0.44, 4, 0.44 }, cframe = { 1.78, 2, -1.78, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamZ", shape = "Block", size = { 0.44, 0.44, 4 }, cframe = { 1.78, 0.22, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamX", shape = "Block", size = { 4, 0.44, 0.44 }, cframe = { 0, 3.78, 1.78, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamY", shape = "Block", size = { 0.44, 4, 0.44 }, cframe = { 1.78, 2, 1.78, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BeamZ", shape = "Block", size = { 0.44, 0.44, 4 }, cframe = { 1.78, 3.78, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 168, 120, 69 }, material = "Wood" },
		{ name = "BraceZ", shape = "Block", size = { 0.352, 4.6992, 0.22 }, cframe = { 0, 2, -1.846, 0.707107, -0.707107, 0, 0.707107, 0.707107, 0, 0, 0, 1 }, color = { 150, 108, 62 }, material = "Wood" },
		{ name = "BraceX", shape = "Block", size = { 0.22, 4.6992, 0.352 }, cframe = { -1.846, 2, 0, 1, 0, 0, 0, 0.707107, -0.707107, 0, 0.707107, 0.707107 }, color = { 150, 108, 62 }, material = "Wood" },
		{ name = "BraceZ", shape = "Block", size = { 0.352, 4.6992, 0.22 }, cframe = { 0, 2, 1.846, 0.707107, 0.707107, 0, -0.707107, 0.707107, 0, 0, 0, 1 }, color = { 150, 108, 62 }, material = "Wood" },
		{ name = "BraceX", shape = "Block", size = { 0.22, 4.6992, 0.352 }, cframe = { 1.846, 2, 0, 1, 0, 0, 0, 0.707107, 0.707107, 0, -0.707107, 0.707107 }, color = { 150, 108, 62 }, material = "Wood" },
	},
}
