-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "barrel",
	units = "studs",
	boundsMin = { -1.664, 0, -1.664 },
	boundsMax = { 1.664, 4.5225, 1.664 },
	parts = {
		{ name = "Body", shape = "Cylinder", size = { 4.5, 2.816, 2.816 }, cframe = { 0, 2.25, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 126, 86, 48 }, material = "WoodPlanks" },
		{ name = "Belly", shape = "Cylinder", size = { 2.52, 3.2, 3.2 }, cframe = { 0, 2.25, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 140, 96, 54 }, material = "WoodPlanks" },
		{ name = "Hoop1", shape = "Cylinder", size = { 0.27, 2.976, 2.976 }, cframe = { 0, 0.81, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 70, 72, 78 }, material = "Metal" },
		{ name = "Hoop2", shape = "Cylinder", size = { 0.27, 3.328, 3.328 }, cframe = { 0, 2.25, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 70, 72, 78 }, material = "Metal" },
		{ name = "Hoop3", shape = "Cylinder", size = { 0.27, 2.976, 2.976 }, cframe = { 0, 3.69, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 70, 72, 78 }, material = "Metal" },
		{ name = "Lid", shape = "Cylinder", size = { 0.18, 2.368, 2.368 }, cframe = { 0, 4.4325, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 98, 67, 37 }, material = "Wood" },
	},
}
