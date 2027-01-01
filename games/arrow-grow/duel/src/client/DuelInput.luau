--!strict
-- 조작: 쏘기(PC 왼쪽 버튼, 게임패드 R2, 터치는 저절로)와 구르기(Space/Q, B/A, 화면의 구르기 버튼), 다시 시작하기.
-- 걷기는 로블록스 기본 조작(WASD, 왼쪽 막대)을 그대로 쓴다.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DuelRules = require(Shared:WaitForChild("DuelRules"))
local Signal = require(Shared:WaitForChild("Signal"))

local DuelView = require(script.Parent:WaitForChild("DuelView"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))

local DuelInput = {}

-- 구르기를 눌렀다.
DuelInput.rolled = Signal.new() :: Signal.Signal<>
-- 아무 데나 새로 눌렀다(진 화면에서 다시 시작).
-- 손가락이면 누른 자리(화면 좌표)도 준다.
DuelInput.tapped = Signal.new() :: Signal.Signal<Vector3?>
-- 창을 벗어나거나 메뉴를 열었다(true), 돌아왔다(false).
DuelInput.away = Signal.new() :: Signal.Signal<boolean>

local ACTION = "DuelRoll"
local PICK_PIXELS = 46 -- 마우스가 이 안에 있으면 그것을 일부러 겨눈 것으로 본다(세로 720 기준)

local mouseHeld = false
local padHeld = false
local started = false

local function release()
	mouseHeld = false
	padHeld = false
end

-- 지금 쏘고 있는가.
function DuelInput.firing(): boolean
	local mode = InputMode.get()
	if mode == "touch" then
		return true -- 휴대전화는 저절로 쏜다. 오른손 엄지는 구르기만
	end
	-- 누름 신호를 놓쳐도(창 전환 뒤 등) 게임패드는 직접 물어본다.
	return mouseHeld or padHeld or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2)
end

-- 마우스가 바위나 무기 위에 있으면 그것을 겨눈다. 아니면 nil(저절로 겨누기).
-- 둘째 값은 보스 몸에서 마우스가 가리키는 자리.
function DuelInput.aim(state: DuelRules.State): (DuelRules.Target?, Vector3?)
	local camera = Workspace.CurrentCamera
	if InputMode.get() ~= "mouse" or not camera then
		return nil, nil
	end
	local mouse = UserInputService:GetMouseLocation()
	local best: DuelRules.Target? = nil
	local bestFar = PICK_PIXELS * camera.ViewportSize.Y / 720
	local function consider(target: DuelRules.Target)
		local seen = camera:WorldToViewportPoint(DuelView.pointOf(target, state))
		local far = (Vector2.new(seen.X, seen.Y) - mouse).Magnitude
		if seen.Z > 0 and far < bestFar then
			best = target
			bestFar = far
		end
	end
	for _, hazard in state.hazards do
		if hazard.gone then
			continue
		elseif hazard.kind == "boulder" then
			consider({ kind = "boulder", id = hazard.id })
		elseif hazard.kind == "arm" then
			consider({ kind = "arm", id = hazard.id })
		elseif hazard.kind == "steam" then
			consider({ kind = "chimney", id = hazard.id })
		end
	end
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local chest = DuelView.pointOf({ kind = "body", id = 0 })
	local spot: Vector3? = nil
	if math.abs(ray.Direction.Z) > 0.01 then
		local along = (chest.Z - ray.Origin.Z) / ray.Direction.Z
		if along > 0 then
			spot = ray.Origin + ray.Direction * along
		end
	end
	return best, spot
end

-- 화면의 구르기 버튼이 부른다.
function DuelInput.pressRoll()
	DuelInput.rolled:Fire()
end

function DuelInput.start()
	if started then
		return
	end
	started = true
	InputMode.start()

	-- 구르기는 기본 점프보다 먼저 받고 삼킨다. (점프 자체도 높이 0으로 막아 둔다.)
	ContextActionService:BindActionAtPriority(ACTION, function(_name: string, state: Enum.UserInputState, _input: InputObject)
		if state == Enum.UserInputState.Begin then
			DuelInput.rolled:Fire()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 100, Enum.KeyCode.Space, Enum.KeyCode.Q, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonA)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if input.KeyCode == Enum.KeyCode.ButtonR2 then
			padHeld = true
			DuelInput.tapped:Fire(nil)
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			-- 왼쪽 절반은 기본 막대 조작이 먼저 받아서 processed 가 true 다. 그래도 "아무 데나"로 친다.
			-- 시험용 단추를 누른 것인지는 받는 쪽이 자리로 가린다.
			DuelInput.tapped:Fire(input.Position)
			return
		end
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			mouseHeld = true
			DuelInput.tapped:Fire(nil)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			mouseHeld = false
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			padHeld = false
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		release()
		DuelInput.away:Fire(true)
	end)
	UserInputService.WindowFocused:Connect(function()
		DuelInput.away:Fire(false)
	end)
	GuiService.MenuOpened:Connect(function()
		release()
		DuelInput.away:Fire(true)
	end)
	GuiService.MenuClosed:Connect(function()
		DuelInput.away:Fire(false)
	end)
	InputMode.changed:Connect(release)
end

return DuelInput
