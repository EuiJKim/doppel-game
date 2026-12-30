--!strict
-- 화면 쪽 시작점. 각 모듈을 켜고, 서버가 보낸 소식을 나눠 준다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local Client = script.Parent
local BoardView = require(Client:WaitForChild("BoardView"))
local ClientState = require(Client:WaitForChild("ClientState"))
local DemonView = require(Client:WaitForChild("DemonView"))
local Hud = require(Client:WaitForChild("Hud"))
local Input = require(Client:WaitForChild("Input"))
local InputMode = require(Client:WaitForChild("InputMode"))
local Layout = require(Client:WaitForChild("Layout"))
local Sfx = require(Client:WaitForChild("Sfx"))

local Main = {}

local started = false

-- 사건에 맞는 소리.
local function onEvent(event: { any })
	local name = event[1]
	if name == "kill" then
		Sfx.play(if event[6] == true then "counter" else "kill")
	elseif name == "boom" then
		Sfx.play("boom")
	elseif name == "leak" then
		Sfx.play("leak")
	elseif name == "combo" then
		Sfx.combo(event[2])
	elseif name == "phase" then
		if event[2] == "declare" then
			Sfx.play("declare")
		end
	elseif name == "cards" then
		if event[2] == ClientState.get().you then
			Sfx.play("card")
		end
	elseif name == "perfect" or name == "clear" then
		Sfx.play("counter", 1.2)
	end
end

-- 카메라는 왕좌의 방을 보는 한 자리에 붙박는다(캐릭터를 따라가지 않는다).
local function cameraCFrame(): CFrame
	local c = Config.Room.camera
	local at = CFrame.lookAt(Vector3.new(c.pos[1], c.pos[2], c.pos[3]), Vector3.new(c.look[1], c.look[2], c.look[3]))
	-- 마왕이 왼쪽 기둥(판 옆)의 가운데에 서도록, 화면비에 맞춰 카메라를 돌린다.
	local camera = Workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local l = BoardView.layout()
	local x = if l then Layout.demonX(l, view.X) else -0.8
	return at * CFrame.Angles(0, math.rad(Layout.cameraYaw(view.X, view.Y, c.fov, x)), 0)
end

local function holdCamera()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local target = cameraCFrame()
	if camera.CFrame ~= target then
		camera.CFrame = target
	end
	if camera.FieldOfView ~= Config.Room.camera.fov then
		camera.FieldOfView = Config.Room.camera.fov
	end
end

-- 오른쪽 위의 접속자 목록은 끈다(그 자리에 같은 판의 사람들을 색 띠로 보여 준다). 채팅은 그대로 둔다.
local function hidePlayerList()
	task.spawn(function()
		for _ = 1, 10 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
			end)
			if ok then
				return
			end
			task.wait(0.5) -- 기본 화면이 아직 준비되지 않았으면 조금 뒤에 다시 한다
		end
	end)
end

function Main.start()
	if started then
		return
	end
	started = true

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	InputMode.start()
	BoardView.start(playerGui)
	Hud.start(playerGui)
	Input.start()
	DemonView.start()
	hidePlayerList()
	holdCamera()

	ClientState.event:Connect(onEvent)
	Net.Sync.OnClientEvent:Connect(ClientState.applySync)
	Net.Snapshot.OnClientEvent:Connect(ClientState.applySnapshot)
	Net.Tick.OnClientEvent:Connect(ClientState.applyTick)
	Net.Notice.OnClientEvent:Connect(function(text: any)
		if type(text) == "string" then
			Hud.notice(text, 3)
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		holdCamera()
		ClientState.step(dt)
		BoardView.update(dt)
		DemonView.update(dt)
		Hud.update(dt)
		Input.update()
	end)

	Net.Ready:FireServer()
end

return Main
