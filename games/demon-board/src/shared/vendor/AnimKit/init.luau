--!strict
-- AnimKit: 업로드 없이 재생하는 애니메이션 런타임.
-- 쓰는 법은 asset-studio/roblox-runtime-anim/README.md.

return {
	AnimPlayer = if script then require(script.AnimPlayer) else require("./AnimPlayer"),
	ClipEval = if script then require(script.ClipEval) else require("./ClipEval"),
	Easing = if script then require(script.Easing) else require("./Easing"),
	Quat = if script then require(script.Quat) else require("./Quat"),
	Spring = if script then require(script.Spring) else require("./Spring"),
	Signal = if script then require(script.Signal) else require("./Signal"),
	RigBuilder = if script then require(script.RigBuilder) else require("./RigBuilder"),
	RobloxAdapter = if script then require(script.RobloxAdapter) else require("./RobloxAdapter"),
}
