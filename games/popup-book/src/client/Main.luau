--!strict
-- 화면 쪽 시작점. 각 모듈을 켜고, 서버가 보낸 소식을 나눠 준다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Body = require(Shared:WaitForChild("Body"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local StickerBook = require(Shared:WaitForChild("StickerBook"))
local Types = require(Shared:WaitForChild("Types"))

local Client = script.Parent
local ClientState = require(Client:WaitForChild("ClientState"))
local DragonView = require(Client:WaitForChild("DragonView"))
local Flight = require(Client:WaitForChild("Flight"))
local Fx = require(Client:WaitForChild("Fx"))
local Hud = require(Client:WaitForChild("Hud"))
local InputMode = require(Client:WaitForChild("InputMode"))
local Interact = require(Client:WaitForChild("Interact"))
local PageView = require(Client:WaitForChild("PageView"))
local Panels = require(Client:WaitForChild("Panels"))
local Rider = require(Client:WaitForChild("Rider"))
local Sfx = require(Client:WaitForChild("Sfx"))

local Main = {}

local started = false
local lastPhase = ""
local lastFlip = 0
local lastDragon = ""

local function characterPosition(userId: number): Vector3?
	local player = Players:GetPlayerByUserId(userId)
	local x, feet, z = Body.feet(if player then player.Character else nil)
	if x then
		return Vector3.new(x, feet + 3, z)
	end
	return nil
end

local CRUMPLE_TEXT: { [string]: string } = {
	water = "물에 젖어 구겨졌어요!",
	gap = "골짜기에 빠져 구겨졌어요!",
	fall = "쪽 밖으로 떨어졌어요!",
	slam = "용에게 눌려 구겨졌어요!",
	wind = "종이 바람에 날아갔어요!",
}

local function onEvent(name: any, a: any, b: any)
	local me = Players.LocalPlayer
	if name == "crumple" and type(a) == "number" then
		local at = characterPosition(a)
		if at then
			Fx.scraps(at, 8)
		end
		if a == me.UserId then
			Sfx.play("crumple")
			Fx.shake(0.3)
			local text = CRUMPLE_TEXT[b]
			if text then
				Hud.notice(text .. " 시작점에서 다시 펴집니다.", 2.5)
			end
		end
	elseif name == "sticker" and type(a) == "number" then
		Sfx.fanfare()
		Hud.notice("스티커를 찾았어요: " .. StickerBook.title(a), 3)
		local at = if type(b) == "number" then characterPosition(b) else nil
		if at then
			Fx.scraps(at, 6)
		end
	elseif name == "pickup" then
		Sfx.play("click", 1.4)
		Hud.notice("열쇠를 주웠어요!", 2.5)
	elseif name == "dragon" and a == "tab" then
		Sfx.play("fold")
		Fx.shake(0.4)
		Fx.scraps(Vector3.new(Config.Dragon.at[1], 14, Config.Dragon.at[3]), 14)
	end
end

-- 책 상태가 바뀔 때 소리와 효과를 낸다.
local function onBook(book: Types.BookState)
	if book.phase == "flip" and book.flipAt ~= lastFlip then
		lastFlip = book.flipAt
		Sfx.play("fold")
		local wait = book.riseAt - ClientState.now()
		if book.page ~= 0 and wait > 0 then
			task.delay(wait, function()
				local current = ClientState.book()
				if current and current.flipAt == book.flipAt then
					Sfx.play("rise")
				end
			end)
		end
	end
	lastPhase = book.phase
	local dragon = book.dragon
	local key = dragon.phase .. dragon.count
	if key ~= lastDragon then
		lastDragon = key
		if dragon.phase == "strike" then
			if dragon.attack == "slam" then
				Sfx.play("slam")
				Fx.shake(0.5)
				Fx.scraps(Vector3.new(dragon.tx, 1, dragon.tz), 12)
			else
				Sfx.play("wind")
				Fx.shake(0.25)
				local side = if dragon.attack == "windL" then -1 else 1
				Fx.scraps(Vector3.new(side * 30, 4, -10), 14, Vector3.new(0, 0, 1))
			end
		elseif dragon.phase == "warn" then
			Sfx.play("tick", 0.6)
		end
	end
end

function Main.phase(): string
	return lastPhase
end

local function setupCamera()
	local player = Players.LocalPlayer
	-- 책 전체가 보일 만큼 멀리 뺄 수 있게 한다. 기본 3인칭 카메라는 그대로 쓴다.
	player.CameraMaxZoomDistance = Config.Camera.maxZoom
	player.CameraMinZoomDistance = Config.Camera.minZoom
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = Config.Camera.fov
	end
end

function Main.start()
	if started then
		return
	end
	started = true

	InputMode.start()
	PageView.start()
	Flight.start()
	Fx.start()
	DragonView.start()
	Interact.start()
	Hud.start()
	Panels.start()
	setupCamera()

	Hud.openBook:Connect(function()
		Sfx.play("click")
		Panels.open("book")
	end)
	Hud.openShop:Connect(function()
		Sfx.play("click")
		Panels.open("shop")
	end)
	Interact.pressed:Connect(function(def: Types.MechDef)
		Sfx.play(if def.kind == "wheel" then "wheel" elseif def.kind == "flap" or def.kind == "lamp" then "flap" else "pull")
	end)

	Net.Sync.OnClientEvent:Connect(function(state: Types.PublicState)
		ClientState.set(state)
	end)
	Net.Book.OnClientEvent:Connect(function(book: Types.BookState)
		ClientState.setBook(book)
		onBook(book)
	end)
	Net.Event.OnClientEvent:Connect(onEvent)
	Net.Notice.OnClientEvent:Connect(function(text: any)
		if type(text) == "string" then
			Hud.notice(text, 3.5)
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		PageView.update(dt)
		Rider.update()
		Flight.update()
		DragonView.update(dt)
		Interact.update()
		Fx.update(dt)
		Hud.update()
	end)

	Net.Ready:FireServer()
end

return Main
