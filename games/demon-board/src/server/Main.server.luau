--!strict
-- 서버 시작점. 왕좌의 방을 만들고 각 서비스를 켠다.

local Server = script.Parent

local WorldBuilder = require(Server:WaitForChild("WorldBuilder"))
local ShopService = require(Server:WaitForChild("ShopService"))
local PlayerService = require(Server:WaitForChild("PlayerService"))
local MatchService = require(Server:WaitForChild("MatchService"))

WorldBuilder.build()
WorldBuilder.start()
ShopService.start() -- 저장 자료를 불러올 때 게임 패스도 확인하도록 먼저 켠다
MatchService.start() -- 불러오기가 끝났다는 알림에 자리를 주도록 먼저 건다
PlayerService.start()
