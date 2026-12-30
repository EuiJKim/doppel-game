--!strict
-- 서버 시작점. 책상과 책을 만들고 각 서비스를 켠다.

local Server = script.Parent

local WorldBuilder = require(Server:WaitForChild("WorldBuilder"))
local ShopService = require(Server:WaitForChild("ShopService"))
local PlayerService = require(Server:WaitForChild("PlayerService"))
local Wardrobe = require(Server:WaitForChild("Wardrobe"))
local BookService = require(Server:WaitForChild("BookService"))
local ActionService = require(Server:WaitForChild("ActionService"))

WorldBuilder.build()
ShopService.start() -- 저장 자료를 불러올 때 게임 패스도 확인하도록 먼저 켠다
BookService.start() -- 준비됐다는 알림에 책 상태를 보내도록 먼저 건다
PlayerService.start()
Wardrobe.start()
ActionService.start()
