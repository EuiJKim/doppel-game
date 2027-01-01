-- 시험에서 쓰는 순수 규칙 묶음.
local Pure = require("./Pure")
return {
	Config = Pure.load("DuelConfig"),
	Hazard = Pure.load("DuelHazard"),
	Path = Pure.load("DuelPath"),
	Rules = Pure.load("DuelRules"),
}
