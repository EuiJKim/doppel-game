-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (asset-studio/rig 의 luau_export)
-- stylua: ignore
return {
	format = "doppel-rig-rt",
	version = 1,
	name = "r15",
	joints = {
		{ name = "Root", part = "LowerTorso", offset = {0,2,0}, size = {2,0.4,1}, center = {0,0.2,0}, side = "C", role = "hips" },
		{ name = "Waist", part = "UpperTorso", parent = "Root", offset = {0,0.4,0}, size = {2,1.6,1}, center = {0,0.8,0}, side = "C", role = "chest" },
		{ name = "Neck", part = "Head", parent = "Waist", offset = {0,1.6,0}, size = {1.2,1.2,1.2}, center = {0,0.6,0}, side = "C", role = "head" },
		{ name = "LeftShoulder", part = "LeftUpperArm", parent = "Waist", offset = {-1.35,1.4,0}, size = {0.7,1,0.7}, center = {0,-0.3,0}, side = "L", role = "upper_arm" },
		{ name = "LeftElbow", part = "LeftLowerArm", parent = "LeftShoulder", offset = {0,-0.7,0}, size = {0.65,0.9,0.65}, center = {0,-0.35,0}, side = "L", role = "lower_arm" },
		{ name = "LeftWrist", part = "LeftHand", parent = "LeftElbow", offset = {0,-0.7,0}, size = {0.6,0.35,0.6}, center = {0,-0.17,0}, side = "L", role = "hand" },
		{ name = "LeftHip", part = "LeftUpperLeg", parent = "Root", offset = {-0.5,0,0}, size = {0.8,1.05,0.8}, center = {0,-0.4,0}, side = "L", role = "upper_leg" },
		{ name = "LeftKnee", part = "LeftLowerLeg", parent = "LeftHip", offset = {0,-0.85,0}, size = {0.7,1,0.7}, center = {0,-0.4,0}, side = "L", role = "lower_leg" },
		{ name = "LeftAnkle", part = "LeftFoot", parent = "LeftKnee", offset = {0,-0.85,0}, size = {0.7,0.3,1}, center = {0,-0.15,-0.1}, side = "L", role = "foot" },
		{ name = "RightShoulder", part = "RightUpperArm", parent = "Waist", offset = {1.35,1.4,0}, size = {0.7,1,0.7}, center = {0,-0.3,0}, side = "R", role = "upper_arm" },
		{ name = "RightElbow", part = "RightLowerArm", parent = "RightShoulder", offset = {0,-0.7,0}, size = {0.65,0.9,0.65}, center = {0,-0.35,0}, side = "R", role = "lower_arm" },
		{ name = "RightWrist", part = "RightHand", parent = "RightElbow", offset = {0,-0.7,0}, size = {0.6,0.35,0.6}, center = {0,-0.17,0}, side = "R", role = "hand" },
		{ name = "RightHip", part = "RightUpperLeg", parent = "Root", offset = {0.5,0,0}, size = {0.8,1.05,0.8}, center = {0,-0.4,0}, side = "R", role = "upper_leg" },
		{ name = "RightKnee", part = "RightLowerLeg", parent = "RightHip", offset = {0,-0.85,0}, size = {0.7,1,0.7}, center = {0,-0.4,0}, side = "R", role = "lower_leg" },
		{ name = "RightAnkle", part = "RightFoot", parent = "RightKnee", offset = {0,-0.85,0}, size = {0.7,0.3,1}, center = {0,-0.15,-0.1}, side = "R", role = "foot" },
	},
}
