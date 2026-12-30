-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)
-- stylua: ignore
return {
	format = "partkit",
	version = 1,
	name = "rock",
	units = "studs",
	boundsMin = { -2, 0, -1.9591 },
	boundsMax = { 2, 1.3399, 1.9591 },
	parts = {
		{ name = "Core", shape = "Block", size = { 1.6728, 1.1753, 1.3323 }, cframe = { 0, 0.5877, 0, 0.817039, 0, 0.576583, 0, 1, 0, -0.576583, 0, 0.817039 }, color = { 128, 126, 122 }, material = "Slate" },
		{ name = "Cap", shape = "Block", size = { 1.3383, 0.1881, 1.0658 }, cframe = { 0, 1.2458, 0, 0.836723, 0, 0.547627, 0, 1, 0, -0.547627, 0, 0.836723 }, color = { 96, 132, 72 }, material = "Grass" },
		{ name = "Slope1", shape = "Wedge", size = { 1.6728, 0.9304, 0.6691 }, cframe = { -0.577, 0.4652, -0.8176, 0.817039, 0, 0.576583, 0, 1, 0, -0.576583, 0, 0.817039 }, color = { 110, 108, 104 }, material = "Slate" },
		{ name = "Slope2", shape = "Wedge", size = { 1.3323, 0.7803, 0.6691 }, cframe = { -0.9567, 0.3901, 0.6752, -0.576583, 0, 0.817039, 0, 1, 0, -0.817039, 0, -0.576583 }, color = { 119, 117, 113 }, material = "Slate" },
		{ name = "Slope3", shape = "Wedge", size = { 1.6728, 1.0505, 0.6691 }, cframe = { 0.577, 0.5253, 0.8176, -0.817039, 0, -0.576583, 0, 1, 0, 0.576583, 0, -0.817039 }, color = { 128, 126, 122 }, material = "Slate" },
		{ name = "Slope4", shape = "Wedge", size = { 1.3323, 0.7586, 0.6691 }, cframe = { 0.9567, 0.3793, -0.6752, 0.576583, 0, -0.817039, 0, 1, 0, 0.817039, 0, 0.576583 }, color = { 136, 134, 130 }, material = "Slate" },
		{ name = "Corner1", shape = "CornerWedge", size = { 0.6691, 0.7023, 0.6691 }, cframe = { -0.3797, 0.3511, 1.4928, 0.817039, 0, 0.576583, 0, 1, 0, -0.576583, 0, 0.817039 }, color = { 102, 100, 97 }, material = "Slate" },
		{ name = "Corner2", shape = "CornerWedge", size = { 0.6691, 0.6828, 0.6691 }, cframe = { 1.5337, 0.3414, 0.1425, -0.576583, 0, 0.817039, 0, 1, 0, -0.817039, 0, -0.576583 }, color = { 102, 100, 97 }, material = "Slate" },
		{ name = "Corner3", shape = "CornerWedge", size = { 0.6691, 0.6828, 0.6691 }, cframe = { 0.3797, 0.3414, -1.4928, -0.817039, 0, -0.576583, 0, 1, 0, 0.576583, 0, -0.817039 }, color = { 102, 100, 97 }, material = "Slate" },
		{ name = "Corner4", shape = "CornerWedge", size = { 0.6691, 0.7023, 0.6691 }, cframe = { -1.5337, 0.3511, -0.1425, 0.576583, 0, -0.817039, 0, 1, 0, 0.817039, 0, 0.576583 }, color = { 102, 100, 97 }, material = "Slate" },
	},
}
