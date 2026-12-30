--!strict
-- 장치 다루기: 가까운 장치를 찾고, 조작 장치에 맞는 입력을 받아 서버에 알린다.
--   마우스·키보드: E 키 / 터치: 화면의 버튼 / 게임패드: X 버튼
--   당김 탭·줄은 누르고 있는 동안만 당겨진다. 덮개·등불·돌림판은 한 번 누른다.
-- 화면은 "잡았다/놓았다/눌렀다"만 보낸다. 되는지 안 되는지는 서버가 정한다.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Body = require(Shared:WaitForChild("Body"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Interact = {}

export type Target = { def: Types.MechDef, x: number, y: number, z: number, hold: boolean }

local KEY = Enum.KeyCode.E
local PAD = Enum.KeyCode.ButtonX

local target: Target? = nil
local holdingId: string? = nil
local blocked = false -- 창이 열려 있으면 장치를 다루지 않는다

Interact.targetChanged = Signal.new() :: Signal.Signal<Target?>
Interact.pressed = Signal.new() :: Signal.Signal<Types.MechDef>

function Interact.target(): Target?
	return target
end

function Interact.holding(): string?
	return holdingId
end

function Interact.setBlocked(value: boolean)
	blocked = value
	if value then
		Interact.release()
	end
end

-- 지금 다룰 수 있는 가장 가까운 장치.
local function find(): Target?
	local book = ClientState.book()
	local snap, page = ClientState.snap()
	if blocked or not book or not snap or not page or book.phase ~= "play" then
		return nil
	end
	local x, feet, z = Body.feet(Players.LocalPlayer.Character)
	if not x then
		return nil
	end
	local best: Target? = nil
	local bestDistance = Config.Interact.reach * Config.Interact.reach
	for _, def in page.mechs do
		if def.kind == "pickup" or not Rules.holds(def.when, snap) then
			continue
		end
		local state = book.mechs[def.id]
		if not Rules.isHoldKind(def.kind) and def.kind ~= "wheel" and state and state.on then
			continue -- 이미 열린 덮개, 켜진 등불
		end
		local mx, my, mz = Rules.mechPos(page, def, snap)
		local dx, dz = x - mx, z - mz
		local distance = dx * dx + dz * dz
		if distance <= bestDistance and math.abs(feet - my) <= Config.Interact.reachY then
			bestDistance = distance
			best = { def = def, x = mx, y = my, z = mz, hold = Rules.isHoldKind(def.kind) }
		end
	end
	return best
end

function Interact.release()
	local id = holdingId
	if id then
		holdingId = nil
		Net.Hold:FireServer(id, false)
	end
end

-- 누르기 시작.
function Interact.begin()
	local current = target
	if not current or blocked then
		return
	end
	if current.hold then
		if holdingId ~= current.def.id then
			Interact.release()
			holdingId = current.def.id
			Net.Hold:FireServer(current.def.id, true)
			Interact.pressed:Fire(current.def)
		end
	else
		Net.Press:FireServer(current.def.id)
		Interact.pressed:Fire(current.def)
	end
end

-- 손을 뗌.
function Interact.finish()
	Interact.release()
end

function Interact.update()
	local found = find()
	local before = target
	local same = (found == nil and before == nil) or (found ~= nil and before ~= nil and found.def.id == before.def.id)
	target = found
	if not same then
		Interact.targetChanged:Fire(found)
	end
	-- 잡고 있던 장치에서 멀어지면 놓는다.
	if holdingId and (not found or found.def.id ~= holdingId) then
		Interact.release()
	end
end

function Interact.start()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == KEY or input.KeyCode == PAD then
			Interact.begin()
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == KEY or input.KeyCode == PAD then
			Interact.finish()
		end
	end)
	-- 창이 초점을 잃거나 로블록스 메뉴가 열리면 "뗐다"는 신호가 오지 않을 수 있다. 그때는 놓는다.
	UserInputService.WindowFocusReleased:Connect(Interact.release)
	GuiService.MenuOpened:Connect(Interact.release)
	Players.LocalPlayer.CharacterAdded:Connect(Interact.release)
end

return Interact
