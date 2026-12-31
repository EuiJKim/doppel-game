-- 시험을 돌린다. 먼저 장소 파일을 빌드해야 한다(tools/test.sh 가 대신 해 준다).
--   lune run tests/run.luau                전체
--   lune run tests/run.luau @play          묶음 하나(tests/suites/play.luau)
--   lune run tests/run.luau [@묶음] "이름 일부"

local process = require("@lune/process")

local Check = require("./harness/Check")

local SUITES = { "rules", "traps", "bots", "screen", "play", "crowd" }

local only, filter = nil, nil
for _, arg in process.args do
	if string.sub(arg, 1, 1) == "@" then
		only = string.sub(arg, 2)
	else
		filter = arg
	end
end
for _, name in SUITES do
	if only == nil or only == name then
		require("./suites/" .. name)
	end
end
Check.run(filter)
