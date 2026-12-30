--!strict
-- 지금 주로 쓰는 조작 장치를 알려 준다: 마우스·키보드("mouse"), 터치("touch"), 게임패드("pad").
-- 화면의 발사 버튼을 보일지, 안내 글에 어떤 조작을 적을지 정하는 데 쓴다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Signal"))

export type Mode = "mouse" | "touch" | "pad"

local InputMode = {}

-- 조작 장치가 바뀌면 알린다(예: 터치 노트북에서 마우스를 쓰기 시작했을 때).
InputMode.changed = Signal.new() :: Signal.Signal<Mode>

local function read(): Mode
	-- 로블록스가 기기와 최근 입력을 보고 골라 주는 값을 쓴다.
	local mode: Mode = "mouse"
	local known = pcall(function()
		local preferred = UserInputService.PreferredInput
		if preferred == Enum.PreferredInput.Touch then
			mode = "touch"
		elseif preferred == Enum.PreferredInput.Gamepad or preferred == Enum.PreferredInput.MicroGamepad then
			mode = "pad"
		end
	end)
	if known then
		return mode
	end
	-- 그 값을 읽지 못하면 달린 장치로 어림한다.
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return "touch"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return "pad"
	end
	return "mouse"
end

local current: Mode = read()

function InputMode.get(): Mode
	return current
end

local function update()
	local mode: Mode = read()
	if mode == current then
		return
	end
	current = mode
	InputMode.changed:Fire(mode)
end

function InputMode.start()
	update()
	pcall(function()
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(update)
	end)
end

return InputMode
