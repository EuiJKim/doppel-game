-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (asset-studio/rig 의 luau_export)
-- stylua: ignore
return {
	format = "doppel-rig-rt",
	version = 1,
	name = "prop-door",
	joints = {
		{ name = "Frame", part = "Frame", offset = {0,0,0}, size = {4.6,7.4,0.5}, center = {0,3.7,0}, side = "C", role = "prop_base" },
		{ name = "Hinge", part = "Door", parent = "Frame", offset = {-2,0,0}, size = {4,7,0.3}, center = {2,3.5,0}, side = "C", role = "prop" },
	},
}
