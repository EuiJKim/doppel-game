--!strict
-- 서버 시작점. 길을 만들고 판을 돌린다.

local Server = script.Parent

local WorldBuilder = require(Server:WaitForChild("WorldBuilder"))
local Collide = require(Server:WaitForChild("Collide"))
local MatchService = require(Server:WaitForChild("MatchService"))

WorldBuilder.build()
Collide.start()
MatchService.start()
