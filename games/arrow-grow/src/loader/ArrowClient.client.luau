--!strict
-- 클라이언트 시작점. 실제 코드는 ReplicatedStorage.Client 폴더에 있다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Main = require(Client:WaitForChild("Main"))

Main.start()
