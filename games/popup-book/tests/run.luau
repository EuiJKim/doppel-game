-- 시험 전체를 돌린다: lune run tests/run.luau [이름 일부]
-- 먼저 장소 파일을 빌드해야 한다(tools/test.sh 가 대신 해 준다).

local process = require("@lune/process")

local Check = require("./harness/Check")

require("./suites/logic")
require("./suites/puzzle")
require("./suites/play")
require("./suites/dragon")
require("./suites/save")
require("./suites/shop")
if process.env.POPUP_LONG == "1" then
	require("./suites/long")
end

Check.run()
