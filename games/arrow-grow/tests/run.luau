-- 시험 전체를 돌린다: lune run tests/run.luau [이름 일부]
-- 먼저 장소 파일을 빌드해야 한다(tools/test.sh 가 대신 해 준다).

local process = require("@lune/process")

local Check = require("./harness/Check")

require("./suites/logic")
require("./suites/play")
require("./suites/save")
require("./suites/progress")
require("./suites/rebirth")
require("./suites/field")
require("./suites/codex")
require("./suites/shop")
require("./suites/fx")
require("./suites/giant")
require("./suites/giant_fx")
require("./suites/review")
require("./suites/detail")
require("./suites/review31")
require("./suites/polish")
require("./suites/yards")
require("./suites/review32")
require("./suites/audit2")
require("./suites/costume")
require("./suites/grow")
require("./suites/shop_fx")
require("./suites/review5")
require("./suites/beyond")
require("./suites/toy")
require("./suites/toy_fx")
require("./suites/toy_view")
require("./suites/beyond_toy")
require("./suites/skills")
require("./suites/together5")
require("./suites/leap_fx")
if process.env.ARROW_LONG == "1" then
	require("./suites/long")
end

Check.run()
