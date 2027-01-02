--!strict
-- 부서진 조각(파편). 미리 만든 파트를 돌려 쓰고, 물리 없이 포물선을 계산해 한꺼번에 옮긴다.
-- 조각은 1.2초 안에 날아가 한 번 튕긴 뒤 땅에 남고, 모두 4초가 되면 땅속으로 가라앉아 사라진다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))

local DebrisPool = {}

DebrisPool.FLY = 1.2
DebrisPool.LIFE = 4
DebrisPool.PARK = CFrame.new(0, -60, 0) -- 쉬는 파트를 섬 아래 보이지 않는 곳에 둔다

local SINK = 0.5 -- 마지막에 가라앉는 시간
local GRAVITY = 120
local FIRST_LANDING = 0.8 -- 아무리 높은 곳이라도 이 안에 땅에 닿게 중력을 맞춘다
local GROUND = 0.2

-- 휴대전화에서 작은 조각은 튀어 나간 뒤부터 번갈아 옮긴다. 큰 조각은 매 프레임 옮긴다.
local SMALL = 4.5 -- 가장 긴 변이 이보다 짧으면 작은 조각
local BRISK = 0.15 -- 막 튀어 나가는 동안은 작은 것도 매 프레임(초)
local MIDDLE = 8 -- 탑이나 성이 무너지는 동안에는 이보다 짧은 것까지 번갈아 옮긴다
local beat = 0

type Piece = {
	part: Part,
	busy: boolean,
	resting: boolean,
	long: number, -- 가장 긴 변
	age: number,
	-- 처음 자리와 속도
	x: number,
	y: number,
	z: number,
	vx: number,
	vy: number,
	vz: number,
	gravity: number,
	floor: number,
	land: number, -- 처음 땅에 닿는 때
	hop: number, -- 튕겨서 떠 있는 시간
	turn: CFrame,
	axis: Vector3,
	spin: number,
}

local pieces: { Piece } = {}
local cursor = 0
local folder: Folder? = nil
local parts: { BasePart } = {}
local frames: { CFrame } = {}

function DebrisPool.limits()
	return if InputMode.get() == "touch" then Config.Draw.touch else Config.Draw.desktop
end

-- 돌려 쓰는 파트를 모아 두는 곳.
function DebrisPool.folder(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "ArrowDebris"
	made.Parent = Workspace
	folder = made
	table.clear(pieces)
	cursor = 0
	return made
end

DebrisPool.crowded = false -- 지금 큰 덩이가 많이 떨어지고 있는가(Rubble 이 매 프레임 적는다)

DebrisPool.sparkling = false -- 지금 불꽃이 둘 넘게 겹쳐 터지고 있는가(RareFx 가 매 프레임 적는다)

-- 지금 옮길 것이 많은가.
function DebrisPool.busy(): boolean
	return DebrisPool.crowded or DebrisPool.sparkling
end

-- 지금 옮겨도 되는 차례인가. 휴대전화에서 성이 무너지거나 불꽃이 겹치는 동안에는 곁가지(불티, 분신, 구름)를 두 프레임에 나누어 옮긴다.
function DebrisPool.turn(index: number): boolean
	return not DebrisPool.busy() or (beat + index) % 2 == 0 or InputMode.get() ~= "touch"
end

-- 보이기만 하는 파트. 부딪히지 않고 조준선에도 걸리지 않는다.
function DebrisPool.newPart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = DebrisPool.PARK
	return part
end

-- 포물선 하나의 값을 정한다: 중력, 처음 닿는 때, 튕기는 시간.
function DebrisPool.arc(y: number, vy: number, floor: number): (number, number, number)
	local drop = math.max(0, y - floor)
	local gravity = math.max(GRAVITY, 2 * (drop + math.max(0, vy) * FIRST_LANDING) / (FIRST_LANDING * FIRST_LANDING))
	local land = (vy + math.sqrt(vy * vy + 2 * gravity * drop)) / gravity
	return gravity, land, math.min(DebrisPool.FLY - FIRST_LANDING, land * 0.45)
end

-- 시각 t 에서의 높이와, 옆으로 간 거리를 셈하는 시간(튕긴 뒤에는 느려진다).
function DebrisPool.at(y: number, vy: number, gravity: number, floor: number, land: number, hop: number, t: number): (number, number)
	if t < land then
		return y + vy * t - gravity * t * t / 2, t
	end
	local after = math.min(t - land, hop)
	return floor + gravity * after * (hop - after) / 2 * 0.8, land + after * 0.45
end

-- 조각 하나를 튀긴다. 한도를 넘으면 가장 오래된 조각을 다시 쓴다.
function DebrisPool.spawn(cf: CFrame, size: Vector3, color: Color3, material: Enum.Material, velocity: Vector3, shape: Enum.PartType?)
	local home = DebrisPool.folder()
	local limit = DebrisPool.limits().debris
	cursor = cursor % limit + 1
	local piece = pieces[cursor]
	if not piece then
		local part = DebrisPool.newPart("Chip")
		part.Parent = home
		piece = {
			part = part,
			busy = false,
			resting = false,
			long = 0,
			age = 0,
			x = 0,
			y = 0,
			z = 0,
			vx = 0,
			vy = 0,
			vz = 0,
			gravity = GRAVITY,
			floor = 0,
			land = 0,
			hop = 0,
			turn = CFrame.identity,
			axis = Vector3.xAxis,
			spin = 0,
		}
		pieces[cursor] = piece
	end
	local part = piece.part
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = material

	local position = cf.Position
	piece.busy = true
	piece.resting = false
	piece.age = 0
	piece.long = math.max(size.X, size.Y, size.Z)
	piece.x, piece.y, piece.z = position.X, position.Y, position.Z
	piece.vx, piece.vy, piece.vz = velocity.X, velocity.Y, velocity.Z
	piece.floor = GROUND + math.min(size.X, size.Y, size.Z) / 2
	piece.y = math.max(piece.y, piece.floor)
	piece.gravity, piece.land, piece.hop = DebrisPool.arc(piece.y, piece.vy, piece.floor)
	piece.turn = cf.Rotation
	piece.axis = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5 + 0.01).Unit
	piece.spin = math.random(40, 130) / 10
end

-- 한곳에서 사방으로 여러 개를 튀긴다(동전, 큰 몸통이 깨질 때).
function DebrisPool.shower(
	point: Vector3,
	count: number,
	size: number,
	color: Color3,
	material: Enum.Material,
	speed: number,
	shape: Enum.PartType?
)
	for _ = 1, count do
		local s = size * (0.7 + math.random() * 0.6)
		local dims = if shape == Enum.PartType.Cylinder
			then Vector3.new(s * 0.25, s, s)
			elseif shape then Vector3.new(s, s, s)
			else Vector3.new(s, s * 0.7, s * (0.8 + math.random() * 0.6))
		DebrisPool.spawn(
			CFrame.new(point),
			dims,
			color,
			material,
			Vector3.new((math.random() * 2 - 1) * speed, (0.4 + math.random()) * speed, (math.random() * 1.3 - 0.2) * speed),
			shape
		)
	end
end

-- 지금 보이는 조각 수.
function DebrisPool.active(): number
	local count = 0
	for _, piece in pieces do
		if piece.busy then
			count += 1
		end
	end
	return count
end

function DebrisPool.step(dt: number)
	beat += 1
	local touch = InputMode.get() == "touch"
	local crush = DebrisPool.busy()
	local small = if crush then MIDDLE else SMALL
	table.clear(parts)
	table.clear(frames)
	local life, fly = DebrisPool.LIFE, DebrisPool.FLY
	local limit = DebrisPool.limits().debris
	for index, piece in pieces do
		if not piece.busy then
			continue
		end
		piece.age += dt
		local age = piece.age
		if age >= life or index > limit then
			piece.busy = false
			table.insert(parts, piece.part)
			table.insert(frames, DebrisPool.PARK)
		elseif not piece.resting or age > life - SINK then
			if
				touch
				and (piece.long < small or crush)
				and age > (if crush then 0.05 else BRISK)
				and age < fly
				and (beat + index) % 2 == 0
			then
				continue
			end
			local y, along = DebrisPool.at(piece.y, piece.vy, piece.gravity, piece.floor, piece.land, piece.hop, age)
			piece.resting = age >= fly
			if age > life - SINK then
				y -= (age - life + SINK) / SINK * 3
			end
			table.insert(parts, piece.part)
			table.insert(
				frames,
				CFrame.new(piece.x + piece.vx * along, y, piece.z + piece.vz * along)
					* CFrame.fromAxisAngle(piece.axis, piece.spin * along)
					* piece.turn
			)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return DebrisPool
