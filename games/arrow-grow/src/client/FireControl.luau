--!strict
-- 발사 조작. 누르고 있는 동안 공격 속도에 맞춰 화살이 계속 나간다.
--   마우스: 왼쪽 버튼을 누르고 있으면 마우스가 가리키는 곳으로 쏜다.
--   터치: 화면의 발사 버튼을 누르고 있으면 지금 서 있는 성의 목표를 자동으로 겨눈다.
--   계속 쏘기: 켜 두면 누르지 않아도 터치와 같이 쏜다. 한동안 아무 조작이 없으면 멈춘다.
--   게임패드: 오른쪽 트리거(R2)를 누르고 있으면 터치와 같이 자동으로 겨눈다.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Signal"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ArrowRay = require(script.Parent:WaitForChild("ArrowRay"))
local BowPose = require(script.Parent:WaitForChild("BowPose"))
local CastleToy = require(script.Parent:WaitForChild("CastleToy"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FieldView = require(script.Parent:WaitForChild("FieldView"))
local GiantView = require(script.Parent:WaitForChild("GiantView"))
local Look = require(script.Parent:WaitForChild("Look"))
local Prize = require(script.Parent:WaitForChild("Prize"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local SkillFx = require(script.Parent:WaitForChild("SkillFx"))
local StageView = require(script.Parent:WaitForChild("StageView"))

local FireControl = {}

local EYE_HEIGHT = 1.5
local REMEMBER_SHOTS = 64 -- 맞은 자리를 기억해 두는 화살 수

-- 쏜 화살 하나: 닿을 자리와 닿을 때(os.clock).
export type Shot = { point: Vector3, at: number }

local holdingMouse = false
local holdingPad = false -- 게임패드 트리거(누름 신호로 알았거나, 매 프레임 물어봐서 알았거나)
local padEvent = false -- 누름 신호로 안 트리거 상태
local holdingTouch = false
local activeTouch: InputObject? = nil

local auto = false -- 계속 쏘기
local paused = false -- 환생 연출처럼 쏘면 안 되는 동안
local lastInput = 0 -- 마지막으로 조작한 때

-- 계속 쏘기가 켜지거나 꺼질 때 알린다. 값: 켜졌는지, 조작이 없어 저절로 꺼졌는지.
FireControl.autoChanged = Signal.new() :: Signal.Signal<boolean, boolean>

-- 거인의 섬에서 쏜 화살: 닿을 자리와 닿을 때.
FireControl.giantShot = Signal.new() :: Signal.Signal<Vector3, number>

-- 휴대전화에서 장치를 톡 두드리면 잠깐 그리로 쏜다.
--   화면을 돌리는 손가락과 섞이면 짜증이 된다. 그래서 짧고, 거의 안 움직였고, 다른 손가락이 화면에 없고,
--   쏘는 중이고, 장치 가까이를 눌렀을 때만 듣는다. 하나라도 아니면 아무 일도 하지 않는다.
local TAP_SECONDS = 0.22
local TAP_PIXELS = 10
type Tap = { at: number, x: number, y: number, clean: boolean }
local taps: { [InputObject]: Tap } = {}
local glance: { slot: number, point: Vector3, untilAt: number }? = nil

local nextShotAt = 0
local shotId = 0
local shots: { [number]: Shot } = {}
local lastLand = 0 -- 마지막으로 쏜 화살이 닿는 때
local turnedOffAutoRotate = false

local function aliveCharacter(): (Model?, BasePart?, Humanoid?)
	local character = Players.LocalPlayer.Character
	if not character then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

-- 게임패드의 오른쪽 트리거가 눌려 있는가.
-- 트리거는 로블록스 기본 조작이 "도구 쓰기"로 먼저 가져가서 누름 신호가 오지 않을 수 있다. 그래서 직접 물어본다.
local function padTriggerDown(): boolean
	if padEvent then
		return true
	end
	if not UserInputService.GamepadEnabled or GuiService.MenuIsOpen then
		return false -- 게임패드가 없거나, 로블록스 메뉴가 열려 있다
	end
	local ok, down = pcall(function()
		return UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2)
	end)
	return ok and down == true
end

local function releaseTouch()
	activeTouch = nil
	holdingTouch = false
end

-- 그 손가락이 이미 화면에서 떨어졌는가. 뗐다는 신호를 놓쳤더라도 입력의 상태를 보면 알 수 있다.
local function touchOver(input: InputObject): boolean
	local state = input.UserInputState
	return state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel
end

-- 마우스가 가리키는 곳.
local function mouseAim(character: Model, root: BasePart): Vector3
	local camera = Workspace.CurrentCamera
	if not camera then
		return root.Position + root.CFrame.LookVector * 200
	end
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local hung = Prize.pick(ray.Origin, ray.Direction)
	if hung then
		return StageView.aimPoint(hung, 1) -- 성벽에 매단 화살을 쏘면 보스에게 간다
	end
	return ArrowRay.cast(character, ray.Origin, ray.Direction * 700) or ray.Origin + ray.Direction * 400
end

-- 자동 조준: 서 있는 성 구역의 목표. 구역 밖이면 바라보는 쪽.
local function autoAim(root: BasePart): Vector3
	local position = root.Position
	local place: Types.Place = Layout.placeOf(position.X, position.Z)
	if place == "giant" then
		return GiantView.aimPoint(1)
	elseif place ~= "castle" then
		return FieldView.aimPoint(place, 1)
	end
	local stage = Layout.zoneOf(position.X, position.Z)
	if stage then
		local look = glance
		if look and look.slot == stage and os.clock() < look.untilAt and CastleToy.ready(stage) then
			return look.point
		end
		return StageView.aimPoint(stage, 1)
	end
	return position + Vector3.new(0, EYE_HEIGHT, 0) + root.CFrame.LookVector * 200
end

-- 화살이 실제로 닿는 곳(눈에 보이는 화살의 끝).
local function landPoint(character: Model, origin: Vector3, aim: Vector3): Vector3
	local offset = aim - origin
	if offset.Magnitude < 0.05 then
		return aim
	end
	local direction = offset.Unit
	return ArrowRay.cast(character, origin, direction * Config.Combat.range) or origin + direction * Config.Combat.range
end

local function bowPosition(character: Model, root: BasePart): Vector3
	local tool = character:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") then
		return handle.Position
	end
	return root.Position + Vector3.new(0, EYE_HEIGHT, 0)
end

-- 겨눈 곳이 어느 성(번호)의 목표인지(서버와 같은 계산). 빗나갔으면 서 있는 성(쏜 자리의 성벽이 부서진다).
-- 피해를 줄 수 없는 성이면 nil. 그림에만 쓴다.
local function targetStage(root: BasePart, aim: Vector3, gates: { boolean }, tier: number): number?
	local from = root.Position
	local slot = Layout.pickStage(
		from.X,
		from.Y + EYE_HEIGHT,
		from.Z,
		aim.X,
		aim.Y,
		aim.Z,
		gates,
		Config.Combat.range,
		Config.Combat.hitPadding
	) or Layout.zoneOf(from.X, from.Z)
	local stage = if slot then ClientState.stageAt(slot) else nil
	if stage and Formulas.canDamageStage(tier, stage) then
		return stage
	end
	return nil
end

local function restoreAutoRotate()
	if not turnedOffAutoRotate then
		return
	end
	turnedOffAutoRotate = false
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.AutoRotate = true
	end
end

local function step()
	local state = ClientState.get()
	holdingPad = padTriggerDown()
	if activeTouch and touchOver(activeTouch) then
		releaseTouch() -- 뗐다는 신호를 놓친 경우(계속 쏘거나, 버튼이 먹통이 되지 않게)
	end
	local pressing = holdingMouse or holdingPad or holdingTouch
	if auto then
		local _, _, body = aliveCharacter()
		if pressing or (body and body.MoveDirection.Magnitude > 0) then
			lastInput = os.clock()
		elseif os.clock() - lastInput >= Config.AUTO_IDLE_SECONDS then
			FireControl.setAuto(false, true)
		end
	end
	-- 성 앞이 아닌 곳(걸어가는 길)에서는 저절로 쏘지 않는다.
	local holding = pressing or (auto and FireControl.atTarget())
	if not state or paused or not holding then
		restoreAutoRotate()
		return
	end
	local character, root, humanoid = aliveCharacter()
	if not character or not root or not humanoid then
		restoreAutoRotate()
		return
	end

	-- 마우스로 쏠 때만 마우스가 가리키는 곳을 겨눈다. 트리거나 화면 버튼은 자동으로 겨눈다.
	local byMouse = holdingMouse and not holdingPad and not holdingTouch
	local aim = if byMouse then mouseAim(character, root) else autoAim(root)

	-- 쏘는 동안에는 겨눈 쪽을 바라본다.
	-- 1인칭이나 시프트 고정(마우스가 가운데에 묶인 상태)에서는 로블록스 카메라가 이미 캐릭터를
	-- 보는 쪽으로 돌려 주므로 건드리지 않는다(둘이 서로 다투지 않게).
	local position = root.Position
	local flat = Vector3.new(aim.X - position.X, 0, aim.Z - position.Z)
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		restoreAutoRotate() -- 쏘는 도중에 고정으로 바꿨다면 꺼 둔 자동 회전을 돌려준다
	elseif flat.Magnitude > 2 then
		humanoid.AutoRotate = false
		turnedOffAutoRotate = true
		root.CFrame = CFrame.lookAt(position, position + flat)
	end

	local now = os.clock()
	if now < nextShotAt then
		return
	end
	-- 마차와 마차 사이의 빈 틈에는 쏘지 않고 기다렸다가, 다음 마차가 오면 바로 쏜다.
	local there: Types.Place = Layout.placeOf(position.X, position.Z)
	local coming = ClientState.field(there)
	if coming and not Layout.fieldUp(there, coming, Workspace:GetServerTimeNow()) then
		return
	end
	local interval = 1 / Formulas.rate(state.profile)
	nextShotAt = if nextShotAt < now - interval then now + interval else nextShotAt + interval

	shotId += 1
	ClientState.addWear(interval)
	Net.Shoot:FireServer(shotId, aim)

	local origin = bowPosition(character, root)
	-- 장치를 겨눴으면 벽에 걸리지 않고 장치까지 날아간다(서버와 같은 셈. 성문이나 보스가 앞에 있으면 그쪽이 먼저다).
	local zone = if there == "castle" then Layout.zoneOf(position.X, position.Z) else nil
	local eye = position + Vector3.new(0, EYE_HEIGHT, 0)
	local atToy = zone ~= nil and CastleToy.aimed(zone, eye, aim, state.profile.gates[zone] == true)
	local land = if atToy then aim else landPoint(character, origin, aim)
	local _, stormLeft = ClientState.storm()
	local tier = state.profile.equipped
	local place: Types.Place = Layout.placeOf(position.X, position.Z)
	local giant = if place == "giant" then ClientState.giant() else nil
	local storm = stormLeft > 0 or (giant ~= nil and giant.storm and giant.result == "fight") -- 모두의 폭풍에서는 내 것도 폭풍이다
	local seconds = ArrowFx.volley(
		origin,
		land,
		tier,
		Look.tail(),
		Formulas.drawnForks(state.profile, storm),
		storm,
		if place == "castle" then targetStage(root, aim, state.profile.gates, tier) else nil,
		lastLand - now, -- 먼저 쏜 화살을 앞지르지 않는다
		place
	)
	lastLand = now + seconds
	SkillFx.shot(Players.LocalPlayer, land, tier, Look.tail(), seconds)
	shots[shotId] = { point = land, at = lastLand }
	shots[shotId - REMEMBER_SHOTS] = nil
	Sfx.shoot(tier)
	BowPose.shot(1 / interval)
	if place == "giant" then
		FireControl.giantShot:Fire(land, lastLand)
	end
end

-- 그 화살이 닿는 자리와 때(피해 숫자를 띄우고 조각을 떼어 낼 곳). 기억이 없으면 nil.
function FireControl.shot(id: number): Shot?
	return shots[id]
end

-- 지금 화살이 나가는 자리. 캐릭터가 없으면 nil.
function FireControl.muzzle(): Vector3?
	local character, root = aliveCharacter()
	if not character or not root then
		return nil
	end
	return bowPosition(character, root)
end

-- 지금 서 있는 성의 자리(1~10). 성 앞이 아니면 nil.
function FireControl.zone(): number?
	local _, root = aliveCharacter()
	return if root then Layout.zoneOf(root.Position.X, root.Position.Z) else nil
end

-- 쏠 것이 있는 곳에 서 있는가(성 앞, 마차 길, 채석장, 일어선 거인 앞).
function FireControl.atTarget(): boolean
	local _, root = aliveCharacter()
	if not root then
		return false
	end
	local x, z = root.Position.X, root.Position.Z
	local place = Layout.placeOf(x, z)
	if place == "giant" then
		return ClientState.giantFight()
	end
	return place ~= "castle" or Layout.zoneOf(x, z) ~= nil
end

function FireControl.isFiring(): boolean
	return not paused and (holdingMouse or holdingPad or holdingTouch or auto)
end

function FireControl.auto(): boolean
	return auto
end

-- 계속 쏘기를 켜고 끈다. idle 은 조작이 없어 저절로 꺼진 것인지.
function FireControl.setAuto(on: boolean, idle: boolean?)
	lastInput = os.clock()
	if on ~= auto then
		auto = on
		FireControl.autoChanged:Fire(on, idle == true)
	end
end

function FireControl.setPaused(value: boolean)
	paused = value
end

-- 톡 두드린 자리에 장치가 있으면 잠깐 그리로 겨눈다.
local function tapped(x: number, y: number)
	local _, root = aliveCharacter()
	local camera = Workspace.CurrentCamera
	if not root or not camera or not FireControl.isFiring() then
		return
	end
	local slot = Layout.zoneOf(root.Position.X, root.Position.Z)
	if not slot or Layout.placeOf(root.Position.X, root.Position.Z) ~= "castle" then
		return
	end
	local ray = camera:ScreenPointToRay(x, y)
	local point = CastleToy.pick(slot, ray.Origin, ray.Direction)
	if not point then
		return
	end
	-- 성문이나 보스가 앞에서 가리면 그것을 누른 것이다.
	local state = ClientState.get()
	local box = Layout.targetBox(slot, state ~= nil and state.profile.gates[slot] == true)
	local from, way = ray.Origin, ray.Direction.Unit
	if Layout.rayBox(from.X, from.Y, from.Z, way.X, way.Y, way.Z, box, 0) then
		return
	end
	glance = { slot = slot, point = point, untilAt = os.clock() + Config.Toy.look }
end

local function startTaps()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if input.UserInputType ~= Enum.UserInputType.Touch or processed then
			return -- 단추나 이동 막대를 누른 손가락은 세지 않는다
		end
		for other in taps do
			if touchOver(other) then
				taps[other] = nil -- 뗐다는 신호를 놓친 손가락
			end
		end
		local alone = next(taps) == nil
		for _, other in taps do
			other.clean = false -- 두 손가락을 댔다. 화면을 키우거나 돌리는 중이다
		end
		taps[input] = { at = os.clock(), x = input.Position.X, y = input.Position.Y, clean = alone }
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		local tap = taps[input]
		if tap and math.abs(input.Position.X - tap.x) + math.abs(input.Position.Y - tap.y) > TAP_PIXELS then
			tap.clean = false
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local tap = taps[input]
		taps[input] = nil
		if
			tap
			and tap.clean
			and input.UserInputState == Enum.UserInputState.End
			and os.clock() - tap.at <= TAP_SECONDS
			and math.abs(input.Position.X - tap.x) + math.abs(input.Position.Y - tap.y) <= TAP_PIXELS
		then
			tapped(tap.x, tap.y)
		end
	end)
	-- 뗐다는 신호를 놓친 손가락이 남으면 그 뒤의 두드림이 모두 막힌다.
	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(taps)
	end)
	GuiService.MenuOpened:Connect(function()
		table.clear(taps)
	end)
end

-- 화면의 발사 버튼(터치용)을 연결한다.
function FireControl.bindButton(button: GuiButton)
	button.InputBegan:Connect(function(input: InputObject)
		-- 다른 곳에서 시작한 손가락이 버튼 위로 미끄러져 들어와도 이 신호가 온다(예: 화면을 돌리던 손가락).
		-- 버튼 위에서 새로 누른 것만 받고, 이미 누르고 있는 손가락이 있으면 바꾸지 않는다.
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if input.UserInputState ~= Enum.UserInputState.Begin then
			return
		end
		if activeTouch and not touchOver(activeTouch) then
			return
		end
		activeTouch = input
		holdingTouch = true
	end)
end

function FireControl.start()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingMouse = true
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			padEvent = true
		end
	end)

	-- 누르기, 마우스나 손가락을 움직이기, 스틱을 미는 것이 모두 조작이다.
	local function touched(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Gyro and input.UserInputType ~= Enum.UserInputType.Accelerometer then
			lastInput = os.clock()
		end
	end
	UserInputService.InputBegan:Connect(touched)
	UserInputService.InputChanged:Connect(touched)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingMouse = false
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			padEvent = false
		end
		if input == activeTouch then
			releaseTouch()
		end
	end)

	UserInputService.TouchEnded:Connect(function(input: InputObject)
		if input == activeTouch then
			releaseTouch()
		end
	end)

	-- 창을 벗어나면 버튼을 뗀 것으로 본다(계속 쏘는 일이 없게).
	UserInputService.WindowFocusReleased:Connect(function()
		holdingMouse = false
		padEvent = false
		releaseTouch()
	end)

	-- 로블록스 메뉴가 열리면 손가락을 뗀 신호가 오지 않을 수 있으므로 뗀 것으로 본다.
	GuiService.MenuOpened:Connect(function()
		holdingMouse = false
		padEvent = false
		releaseTouch()
	end)

	startTaps()
	RunService.Heartbeat:Connect(step)
end

return FireControl
