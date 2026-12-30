--!strict
-- 화면(GUI) 조각을 짧게 만들기 위한 도우미.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Theme = require(Shared:WaitForChild("Theme"))

local Ui = {}

export type Props = { [string]: any }

Ui.FONT = Enum.Font.GothamMedium
Ui.FONT_BOLD = Enum.Font.GothamBold
Ui.FONT_BLACK = Enum.Font.GothamBlack

-- 속성 표를 인스턴스에 적용한다. Parent는 다른 속성을 다 넣은 뒤 마지막에 넣는다.
function Ui.apply<T>(instance: T, props: Props?): T
	if props then
		local target = instance :: any
		for key, value in props do
			if key ~= "Parent" then
				target[key] = value
			end
		end
		if props.Parent then
			target.Parent = props.Parent
		end
	end
	return instance
end

function Ui.frame(props: Props?): Frame
	local frame = Instance.new("Frame")
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Theme.Ui.panel
	return Ui.apply(frame, props)
end

function Ui.label(props: Props?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Ui.FONT
	label.TextSize = 16
	label.TextColor3 = Theme.Ui.text
	label.Text = ""
	return Ui.apply(label, props)
end

function Ui.button(props: Props?): TextButton
	local button = Instance.new("TextButton")
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.BackgroundColor3 = Theme.Ui.accent
	button.Font = Ui.FONT_BOLD
	button.TextSize = 16
	button.TextColor3 = Theme.Ui.onAccent
	button.Text = ""
	return Ui.apply(button, props)
end

function Ui.corner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

function Ui.stroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function Ui.padding(parent: Instance, x: number, y: number): UIPadding
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, x)
	padding.PaddingRight = UDim.new(0, x)
	padding.PaddingTop = UDim.new(0, y)
	padding.PaddingBottom = UDim.new(0, y)
	padding.Parent = parent
	return padding
end

function Ui.list(parent: Instance, direction: Enum.FillDirection, gap: number): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
	return layout
end

-- 패널 모양(종이색 바탕, 둥근 모서리, 테두리).
function Ui.panel(props: Props?): Frame
	local frame = Ui.frame(props)
	Ui.corner(frame, 10)
	Ui.stroke(frame, Theme.Ui.stroke, 2)
	return frame
end

-- 버튼을 켜고 끈다(끄면 회색, 눌러도 반응 없음).
function Ui.setEnabled(button: TextButton, enabled: boolean, onColor: Color3?)
	button.Active = enabled
	button.AutoButtonColor = enabled
	button.BackgroundColor3 = if enabled then (onColor or Theme.Ui.accent) else Theme.Ui.buttonOff
	button.TextColor3 = if enabled then Theme.Ui.onAccent else Theme.Ui.textDim
end

-- 화면 크기에 맞춰 전체를 줄이거나 키우는 뿌리 프레임. 1280x720을 기준으로 그린다.
-- factorOf 를 주면 배율을 그 함수가 정한다(좁은 배치처럼 배치가 배율을 정할 때). 둘째 값은 "다시 맞추기" 함수다.
function Ui.scaledRoot(gui: ScreenGui, factorOf: ((size: Vector2) -> number?)?): (Frame, () -> ())
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Parent = root

	local function update()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		-- 기준은 1280x720. 작은 화면(휴대전화)에서는 글자가 너무 작아지지 않도록,
		-- 모든 창이 들어가는 한도(900x540) 안에서 0.8배까지는 키워 준다.
		local base = math.min(size.X / 1280, size.Y / 720)
		local fit = math.min(size.X / 900, size.Y / 540)
		local factor = math.clamp(math.max(base, math.min(0.8, fit)), 0.4, 1.4)
		local forced = if factorOf then factorOf(size) else nil
		if forced and forced > 0 then
			factor = forced
		end
		scale.Scale = factor
		root.Size = UDim2.fromScale(1 / factor, 1 / factor)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
	return root, update
end

return Ui
