--!strict
-- 화면 쪽의 뼈대. 서버 소식을 받아 적고, 매 프레임 함정·로봇·내 캐릭터·글자를 갱신한다.

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Track = require(Shared:WaitForChild("Track"))

local BotView = require(script.Parent:WaitForChild("BotView"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Decor = require(script.Parent:WaitForChild("Decor"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Juice = require(script.Parent:WaitForChild("Juice"))
local Runner = require(script.Parent:WaitForChild("Runner"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local TrapView = require(script.Parent:WaitForChild("TrapView"))

local Main = {}

function Main.start()
	Hud.build()

	ClientState.listen(function(event)
		TrapView.onEvent(event)
		BotView.onEvent(event)
		Decor.onEvent(event)
		Runner.onEvent(event)
		Hud.onEvent(event)
	end)
	Runner.listen(function(what, info)
		Hud.onRunner(what, info)
		if what == "enter" then
			Decor.takeCoin((info.cell - 1) % 10)
		end
	end)
	-- 로봇이 날아가는 순간의 소리(가까울수록 크다)
	BotView.listen(function(_seat, state, position)
		if state == "tumble" then
			local cell = Runner.cell()
			local near = 0.25
			if cell ~= nil then
				local wx, wz = Track.toWorld(cell, 24, 0)
				local distance = math.sqrt((position.X - wx) ^ 2 + (position.Z - wz) ^ 2)
				near = math.clamp(1 - distance / 160, 0.2, 1)
			end
			Sfx.play("thud", 1, near)
		end
	end)

	Net.State.OnClientEvent:Connect(function(message)
		ClientState.applyState(message)
	end)
	Net.Event.OnClientEvent:Connect(function(batch)
		ClientState.applyEvents(batch)
	end)

	RunService.RenderStepped:Connect(function()
		local now = ClientState.now()
		Runner.update(now)
		TrapView.update(now)
		BotView.update(now)
		Decor.update(now)
		Juice.update(now)
		Hud.update(now)
	end)

	-- 화면이 준비됐다. 서버는 이 알림을 받고 판을 시작한다(또는 지금 판을 보내 준다).
	Net.Ready:FireServer()
end

return Main
