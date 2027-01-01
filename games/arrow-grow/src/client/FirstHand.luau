--!strict
-- 처음 온 사람에게 글 대신 보여 주는 그림: 첫 명중까지 성문 위의 과녁과 누르는 손. 한 번 맞히면 사라지고 다시 안 나온다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local FirstHand = {}

local SIZE = 84 -- 과녁의 지름(픽셀)
local HAND = 30
local WHITE = Color3.new(1, 1, 1)

local anchor: Part? = nil
local target: Frame? = nil
local hand: Frame? = nil
local connection: RBXScriptConnection? = nil

-- 둥근 고리 하나.
local function ring(parent: Instance, size: number, color: Color3)
	local frame = Ui.frame({
		Name = "Ring",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Ui.corner(frame, 999)
	Ui.stroke(frame, color, 5)
	return frame
end

-- 손: 손가락 하나와 손등. 글꼴에 없는 그림 글자를 쓰지 않는다.
local function makeHand(parent: Instance): Frame
	local box = Ui.frame({ Name = "Hand", Size = UDim2.fromOffset(HAND, HAND * 1.4), BackgroundTransparency = 1, Parent = parent })
	local finger =
		Ui.frame({ Position = UDim2.fromScale(0.34, 0), Size = UDim2.fromScale(0.32, 0.7), BackgroundColor3 = WHITE, Parent = box })
	Ui.corner(finger, 6)
	local palm =
		Ui.frame({ Position = UDim2.fromScale(0.1, 0.5), Size = UDim2.fromScale(0.8, 0.5), BackgroundColor3 = WHITE, Parent = box })
	Ui.corner(palm, 8)
	return box
end

function FirstHand.clear()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if anchor then
		anchor:Destroy()
	end
	if hand then
		hand:Destroy()
	end
	anchor, target, hand = nil, nil, nil
end

-- 아직 한 번도 맞히지 못했는가.
local function waiting(): boolean
	local state = ClientState.get()
	if not state or not Rules.isFirst(state.profile) or state.profile.gates[1] then
		return false
	end
	local hp, maxHp = ClientState.target(1)
	return hp >= maxHp
end

local function build()
	local box = Layout.gateBox(1)
	local part = DebrisPool.newPart("FirstTarget")
	part.Size = Vector3.one
	part.Transparency = 1
	part.Position = Vector3.new((box.minX + box.maxX) / 2, box.maxY * 0.5, box.maxZ + 0.5)
	part.Parent = ArrowFx.folder()
	anchor = part
	local gui = Instance.new("BillboardGui")
	gui.Name = "FirstTarget"
	gui.Size = UDim2.fromOffset(SIZE, SIZE)
	gui.AlwaysOnTop = true
	gui.Parent = part
	local frame = Ui.frame({
		Name = "Rings",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.9),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	ring(frame, 1, Theme.Ui.crit)
	ring(frame, 0.55, WHITE)
	ring(frame, 0.15, Theme.Ui.crit)
	target = frame
	hand = makeHand(Hud.gui())
end

local function step()
	if not waiting() then
		if ClientState.get() then
			FirstHand.clear()
		end
		return
	end
	if not target then
		build()
	end
	local now = os.clock()
	local push = if ClientState.reduced() then 0 else 0.5 + 0.5 * math.sin(now * 6);
	(target :: Frame).Size = UDim2.fromScale(0.9 - 0.18 * push, 0.9 - 0.18 * push)
	local finger = hand :: Frame
	local mode = InputMode.get()
	local root = Hud.root()
	finger.Visible = root.Visible and not Hud.panelOpen() and mode ~= "pad" -- 게임패드는 누를 단추를 글로 알려 준다
	if mode == "touch" then
		-- 발사 단추를 위에서 누르는 손. 손가락이 아래를 본다.
		local button = Hud.fireButton()
		finger.Rotation = 180
		finger.Position = UDim2.fromOffset(
			button.Position.X.Offset + button.Size.X.Offset / 2 - HAND / 2,
			button.Position.Y.Offset - HAND * 1.4 - 10 + 8 * push
		)
	else
		finger.Rotation = 0
		finger.Position = UDim2.new(0.5, 34, 0.5, 20 - 8 * push)
	end
end

function FirstHand.start()
	connection = RunService.Heartbeat:Connect(step)
end

return FirstHand
