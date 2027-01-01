-- 시험 전체: bash tools/test.sh (장소 파일을 먼저 빌드하고 이 파일을 나눠 돌린다)

local Check = require("./harness/Check")

require("./suites/rules")
require("./suites/people")
require("./suites/play")
require("./suites/screen")

Check.run()
