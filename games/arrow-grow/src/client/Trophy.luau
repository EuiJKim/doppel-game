--!strict
-- 새 화살을 얻은 순간, 그 화살이 보스 자리에서 날아와 머리 위에서 한 바퀴 반 돌고 활로 들어간다.
-- 별난 화살은 다른 색을 입고 떠서 도감 단추로 간다(Special). 쏘기는 멈추지 않는다. 몸 위에만 떠서 겨눈 곳을 가리지 않는다.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Trophy = {}

local COME, STAY, GO = 0.35, 1.1, 0.25
Trophy.COME = COME
Trophy.SECONDS = COME + STAY + GO
local LONG = 5.5 -- 가장 긴 쪽의 길이(스터드)
local WIDE = 4 -- 둥근 것의 지름
local ABOVE = 7

-- 활로 들어가지 않는 것: 입히는 법, 머무는 시간, 가는 곳, 끝났을 때(중간에 치워져도 한 번 부른다).
export type Special = {
	dress: (Part, Bodies.Piece, number, number) -> (),
	stay: number,
	go: number,
	to: () -> Vector3,
	done: () -> (),
}

type Show = {
	parts: { Part },
	shape: Bodies.Shape,
	scale: number,
	first: number, -- 날아오기 시작할 때의 크기(다 온 크기의 배)
	hung: boolean,
	from: Vector3,
	age: number,
	color: Color3,
	special: Special?,
}

local show: Show? = nil
local connection: RBXScriptConnection? = nil

local function clear()
	local current = show
	if current then
		for _, part in current.parts do
			part:Destroy()
		end
	end
	show = nil
	if connection then
		connection:Disconnect()
		connection = nil
	end
	local special = current and current.special
	if special then
		special.done()
	end
end

function Trophy.busy(): boolean
	return show ~= nil
end

local function step(dt: number)
	local current = show
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not current or not root or not root:IsA("BasePart") then
		clear()
		return
	end
	current.age += dt
	local age = current.age
	local special = current.special
	local stay, go = if special then special.stay else STAY, if special then special.go else GO
	if age >= COME + stay + go then
		if not special then
			ArrowFx.burst(root.Position + Vector3.new(0, 1, 0), current.color, 30)
			Sfx.note(2, 0.45)
		end
		clear()
		return
	end
	local calm = ClientState.reduced()
	local over = root.Position + Vector3.new(0, ABOVE, 0)
	local position, size, turn = over, 1, 0
	if age < COME then
		local t = age / COME
		t = 1 - (1 - t) ^ 2
		position = current.from:Lerp(over, t) + Vector3.new(0, math.sin(t * math.pi) * 4, 0)
		size = current.first + (1 - current.first) * t
		-- 매달려 있던 것은 보던 쪽에서 돌며 온다(첫 프레임에 홱 뒤집히지 않게)
		turn = if current.hung and not calm then math.pi * (1 - t) else 0
	elseif age > COME + stay then
		local t = (age - COME - stay) / go
		position = over:Lerp(if special then special.to() else root.Position + Vector3.new(0, 1, 0), t * t)
		size = 1 - 0.85 * t
	end
	local angle = if calm then 0.5 else math.clamp((age - COME) / stay, 0, 1) * math.pi * 3
	-- 긴 것은 옆으로 눕혀 몸통이 다 보이게, 서는 것은 세운 채로 돌린다.
	local base = CFrame.new(position)
		* CFrame.Angles(0, angle + turn + (if current.shape.upright then math.pi else math.pi / 2), 0)
		* CFrame.Angles(if current.shape.upright then 0 else 0.25, 0, 0)
	local scale = current.scale * size
	local frames: { CFrame } = {}
	for index, piece in current.shape.pieces do
		current.parts[index].Size = piece.size * scale
		local anchor = if piece.lag then base * CFrame.new(0, 0, piece.lag * scale) else base
		frames[index] = Bodies.place(anchor, piece, scale, age)
	end
	Workspace:BulkMoveTo(current.parts :: any, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- n번 화살을 들어 보인다. from 은 보스가 쓰러진 자리. big 은 날아오기 시작할 때의 지름(성벽에 매달려 있던 크기).
function Trophy.show(n: number, from: Vector3, color: Color3, special: Special?, big: number?)
	clear()
	local shape = Bodies.shape(n)
	local scale = math.min(WIDE, LONG / math.max(0.1, shape.length))
	local first = if big then big / scale else 0.4
	local made: Show = {
		parts = {},
		shape = shape,
		scale = scale,
		first = first,
		hung = big ~= nil,
		from = from,
		age = 0,
		color = color,
		special = special,
	}
	for index, piece in shape.pieces do
		local part = DebrisPool.newPart("Trophy")
		if special then
			special.dress(part, piece, scale * first, index)
		else
			Bodies.paint(part, piece, scale * first, index)
		end
		part.CFrame = CFrame.new(from)
		part.Parent = ArrowFx.folder()
		made.parts[index] = part
	end
	show = made
	connection = RunService.RenderStepped:Connect(step)
end

Trophy.clear = clear

return Trophy
