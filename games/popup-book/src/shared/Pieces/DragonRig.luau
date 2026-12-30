-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/popup-book/art/dragon.py)
-- stylua: ignore
return {
	format = "doppel-rig-rt",
	version = 1,
	name = "paper-dragon",
	forward = "+Z",
	joints = {
		{ name = "Body", part = "DragonBody", offset = { 0, 0, 0 }, size = { 11.4, 12, 11.4 }, center = { 0, 6, 0 }, side = "C", role = "hips", piece = "DragonBody", pieceCFrame = { 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, pieceScale = 1 },
		{ name = "Neck1", part = "DragonNeck1", parent = "Body", offset = { 0, 12, 1.5 }, rot = { 0.173648, 0, 0, 0.984808 }, size = { 7.6, 8, 7.6 }, center = { 0, 4, 0 }, side = "C", role = "neck", piece = "DragonNeck", pieceCFrame = { 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, pieceScale = 1 },
		{ name = "Neck2", part = "DragonNeck2", parent = "Neck1", offset = { 0, 8, 0 }, rot = { 0.173648, 0, 0, 0.984808 }, size = { 7.6, 8, 7.6 }, center = { 0, 4, 0 }, side = "C", role = "neck", piece = "DragonNeck", pieceCFrame = { 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, pieceScale = 1 },
		{ name = "Neck3", part = "DragonNeck3", parent = "Neck2", offset = { 0, 8, 0 }, rot = { 0.173648, 0, 0, 0.984808 }, size = { 7.6, 8, 7.6 }, center = { 0, 4, 0 }, side = "C", role = "neck", piece = "DragonNeck", pieceCFrame = { 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, pieceScale = 1 },
		{ name = "Head", part = "DragonHead", parent = "Neck3", offset = { 0, 8, 0 }, rot = { -0.382683, 0, 0, 0.92388 }, size = { 8, 8, 15 }, center = { 0, 3, 4 }, side = "C", role = "head", piece = "DragonHead", pieceCFrame = { 0, -1, 3.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, pieceScale = 1 },
		{ name = "WingR", part = "DragonWingR", parent = "Body", offset = { 6, 9.6, -2.5 }, size = { 33, 24, 0.8 }, center = { 16.5, 8.1, 0 }, side = "R", role = "upper_arm", piece = "DragonWing", pieceCFrame = { 0, -3.9, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, pieceScale = 1.5 },
		{ name = "WingL", part = "DragonWingL", parent = "Body", offset = { -6, 9.6, -2.5 }, rot = { 0, 1, 0, 0 }, size = { 33, 24, 0.8 }, center = { 16.5, 8.1, 0 }, side = "L", role = "upper_arm", piece = "DragonWing", pieceCFrame = { 0, -3.9, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, pieceScale = 1.5 },
		{ name = "Tail1", part = "DragonTail1", parent = "Body", offset = { 0, 3.2, -6 }, size = { 6.1, 6.1, 6.4 }, center = { 0, 0, -3.2 }, side = "C", role = "tail", piece = "DragonNeck", pieceCFrame = { 0, 0, 0, -1, 0, 0, 0, 0, -1, 0, -1, 0 }, pieceScale = 0.8 },
		{ name = "Tail2", part = "DragonTail2", parent = "Tail1", offset = { 0, 0, -6.4 }, size = { 6, 6, 14 }, center = { 0, 0, -7 }, side = "C", role = "tail", piece = "DragonTail", pieceCFrame = { 0, -3, -7, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, pieceScale = 1 },
	},
	fold = { order = { "Neck3", "Neck2", "Neck1" }, collapsed = 0.15, segmentLength = 8 },
	anims = { "Idle", "Slam", "Wind", "FoldSegment1", "FoldSegment2", "FoldSegment3", "FoldAway" },
}
