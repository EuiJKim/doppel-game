-- 시험 전체를 돌린다: lune run tests/run.luau [이름 일부]
-- 먼저 장소 파일을 빌드해야 한다(tools/test.sh 가 대신 해 준다).
--   DEMON_LONG=1 이면 오래 걸리는 시험(재미 지표 씨앗 30개, 긴 실행)도 돈다.

local Check = require("./harness/Check")

require("./suites/rules")
require("./suites/director")
require("./suites/play")
require("./suites/cheat")
require("./suites/save")
require("./suites/screen")

Check.run()
