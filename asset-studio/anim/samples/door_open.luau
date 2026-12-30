-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (asset-studio/anim 의 bake)
-- stylua: ignore
return{
	format = "doppel-anim",
	version = 1,
	name = "door_open",
	rig = "prop-door",
	fps = 30,
	frames = 25,
	length = 0.8,
	loop = false,
	additive = false,
	priority = "Action",
	hipHeight = 0,
	rotScale = 32767,
	posScale = 1000,
	sizeScale = 1000,
	holdLast = true,
	tracks = {
		{
			joint = "Hinge",
			part = "Door",
			rot = { v = {0,0,0,32767,0,-543,0,32762,0,-941,0,32753,0,-1086,0,32749,0,5718,0,32264,0,11306,0,30755,0,15706,0,28758,0,19054,0,26657,0,21527,0,24703,0,23297,0,23042,0,24516,0,21740,0,25306,0,20816,0,25762,0,20249,0,25957,0,19998,0,25948,0,20009,0,25784,0,20220,0,25510,0,20565,0,25169,0,20980,0,24811,0,21403,0,24486,0,21774,0,24250,0,22037,0,24158,0,22137,0,24158,0,22137,0,24158,0,22137,0,24158,0,22137} },
		},
	},
	markers = {
		{ t = 0.1, name = "Open", value = "" },
		{ t = 0.58, name = "Opened", value = "" },
	},
	phases = {},
}
