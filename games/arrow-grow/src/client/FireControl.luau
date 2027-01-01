--!strict
-- 발사 조작. 누르고 있는 동안 공격 속도에 맞춰 화살이 계속 나간다.
--   마우스: 왼쪽 버튼을 누르고 있으면 마우스가 가리키는 곳으로 쏜다.
--   터치: 화면의 발사 버튼을 누르고 있으면 지금 서 있는 성의 목표를 자동으로 겨눈다.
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

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))

local FireControl = {}

local EYE_HEIGHT = 1.5
local REMEMBER_SHOTS = 64 -- 맞은 자리를 기억해 두는 화살 수
local PARAMS_REFRESH = 0.5 -- 조준할 때 건너뛸 캐릭터 목록을 다시 만드는 간격(초)

-- 쏜 화살 하나: 닿을 자리와 닿을 때(os.clock).
export type Shot = { point: Vector3, at: number }

local holdingMouse = false
local holdingPad = false -- 게임패드 트리거(누름 신호로 알았거나, 매 프레임 물어봐서 알았거나)
local padEvent = false -- 누름 신호로 안 트리거 상태
local holdingTouch = false
local activeTouch: InputObject? = nil

local cachedParams: RaycastParams? = nil
local cachedFor: Model? = nil
local cachedAt = 0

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

-- 조준과 화살이 닿는 곳을 찾을 때 캐릭터들(나와 다른 사람)과 날아가는 화살은 건너뛴다.
-- 누르고 있는 동안 매 프레임 쓰이므로 목록은 잠깐씩 다시 쓴다.
local function rayParams(character: Model): RaycastParams
	local now = os.clock()
	local cached = cachedParams
	if cached and cachedFor == character and now - cachedAt < PARAMS_REFRESH then
		return cached
	end
	local ignore: { Instance } = { character, ArrowFx.folder() }
	for _, player in Players:GetPlayers() do
		local other = player.Character
		if other and other ~= character then
			table.insert(ignore, other)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	cachedParams = params
	cachedFor = character
	cachedAt = now
	return params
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
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 700, rayParams(character))
	if result then
		return result.Position
	end
	return ray.Origin + ray.Direction * 400
end

-- 자동 조준: 서 있는 성 구역의 목표. 구역 밖이면 바라보는 쪽.
local function autoAim(root: BasePart): Vector3
	local position = root.Position
	local stage = Layout.zoneOf(position.X, position.Z)
	if stage then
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
	local result = Workspace:Raycast(origin, direction * Config.Combat.range, rayParams(character))
	if result then
		return result.Position
	end
	return origin + direction * Config.Combat.range
end

local function bowPosition(character: Model, root: BasePart): Vector3
	local tool = character:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") then
		return handle.Position
	end
	return root.Position + Vector3.new(0, EYE_HEIGHT, 0)
end

-- 겨눈 곳이 어느 성의 목표인지(서버와 같은 계산). 빗나갔으면 서 있는 성(쏜 자리의 성벽이 부서진다).
-- 피해를 줄 수 없는 성이면 nil. 그림에만 쓴다.
local function targetStage(root: BasePart, aim: Vector3, gates: { boolean }, tier: number): number?
	local from = root.Position
	local stage = Layout.pickStage(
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
	local holding = holdingMouse or holdingPad or holdingTouch
	if not state or not holding then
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
	local interval = 1 / Formulas.attackSpeed(state.profile.speedLv)
	nextShotAt = if nextShotAt < now - interval then now + interval else nextShotAt + interval

	shotId += 1
	Net.Shoot:FireServer(shotId, aim)

	local origin = bowPosition(character, root)
	local land = landPoint(character, origin, aim)
	local _, stormLeft = ClientState.storm()
	local storm = stormLeft > 0
	local tier = state.profile.equipped
	local seconds = ArrowFx.volley(
		origin,
		land,
		tier,
		state.profile.skin,
		Formulas.forks(tier, storm),
		storm,
		targetStage(root, aim, state.profile.gates, tier),
		lastLand - now -- 먼저 쏜 화살을 앞지르지 않는다
	)
	lastLand = now + seconds
	shots[shotId] = { point = land, at = lastLand }
	shots[shotId - REMEMBER_SHOTS] = nil
	Sfx.play("shoot")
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

function FireControl.isFiring(): boolean
	return holdingMouse or holdingPad or holdingTouch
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

	RunService.Heartbeat:Connect(step)
end

return FireControl
