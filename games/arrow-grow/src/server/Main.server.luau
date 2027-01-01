--!strict
-- 서버 시작점. 맵을 만들고 각 서비스를 켠다.

local Server = script.Parent

local WorldBuilder = require(Server:WaitForChild("WorldBuilder"))
local ShopService = require(Server:WaitForChild("ShopService"))
local BowTool = require(Server:WaitForChild("BowTool"))
local PlayerService = require(Server:WaitForChild("PlayerService"))
local GiantService = require(Server:WaitForChild("GiantService"))
local CombatService = require(Server:WaitForChild("CombatService"))
local ActionService = require(Server:WaitForChild("ActionService"))

WorldBuilder.build()
ShopService.start() -- 플레이어 자료를 불러올 때 게임패스도 확인하도록 먼저 켠다
BowTool.start()
PlayerService.start()
GiantService.start()
CombatService.start()
ActionService.start()
