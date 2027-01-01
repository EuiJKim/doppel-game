--!strict
-- 폭주 기관장의 모습: 기관차 보일러 몸통에 철판 60장, 쇠바퀴 다리, 기관사 모자, 굴뚝 하나, 차단기 팔 둘.
-- 몸 좌표: 발 가운데가 (0, 0, 0), 앞은 +Z(플레이어 쪽), 키 24. 모두 물리 없이 계산한 자리로 옮긴다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DuelConfig = require(Shared:WaitForChild("DuelConfig"))
local Theme = require(Shared:WaitForChild("Theme"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))

local BossModel = {}

local C = Theme.Duel
local BLOCK, BALL, CYLINDER = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local METAL, NEON, PLATE = Enum.Material.Metal, Enum.Material.Neon, Enum.Material.DiamondPlate
local ALONG_Z = CFrame.Angles(0, math.pi / 2, 0)
local ALONG_Y = CFrame.Angles(0, 0, math.pi / 2)

export type Piece = { part: Part, cf: CFrame }
export type Plate = { part: Part, cf: CFrame, on: boolean }
export type Arm = {
	side: number, -- -1 왼쪽, 1 오른쪽(화면에서)
	alive: boolean,
	rod: Part,
	hand: Part,
	pole: { Part },
	-- 지금 막대의 자세: 밑동, 방향, 길이(세계 좌표)
	base: Vector3,
	way: Vector3,
	length: number,
}

export type Model = {
	folder: Folder,
	body: { Piece },
	plates: { Plate },
	chimney: { Piece },
	chimneyAlive: boolean,
	arms: { Arm },
	eyes: { Part },
}

BossModel.POLE_PARTS = 6
BossModel.CHIMNEY = Vector3.new(-3.9, 22.5, -0.6) -- 굴뚝 가운데
BossModel.CHEST = Vector3.new(0, 14, 5)

local function part(home: Instance, name: string, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material): Part
	local made = DebrisPool.newPart(name)
	made.Shape = shape
	made.Size = size
	made.Color = color
	made.Material = material
	made.Parent = home
	return made
end

-- 철판이 붙는 자리 60곳. 얼굴(보일러 앞면)을 덮고, 어깨와 허리와 다리와 보일러 등을 두른다.
local function plateSpots(): { CFrame }
	local spots: { CFrame } = {}
	-- 앞면: 둥근 판 안에 네모 칸. 눈과 입 자리는 비운다.
	for row = -2, 2 do
		for column = -2, 2 do
			local x, y = column * 2.35, 14.5 + row * 2.35
			local eye = row == 1 and math.abs(column) == 1
			local mouth = row == -1 and math.abs(column) <= 1
			if x * x + (y - 14.5) ^ 2 < 40 and not eye and not mouth then
				table.insert(spots, CFrame.new(x, y, 5.55) * CFrame.Angles(0, 0, (row * 7 + column * 3) % 5 * 0.03 - 0.06))
			end
		end
	end
	-- 보일러 등: 위쪽 반을 세 줄로
	for ring, count in { 8, 8, 6 } do
		for step = 0, count - 1 do
			local angle = math.rad(-10 + step * (200 / (count - 1)))
			local out = CFrame.new(math.cos(angle) * 6.75, 14.5 + math.sin(angle) * 6.75, 5.3 - ring * 2.7)
			table.insert(spots, out * CFrame.Angles(0, 0, angle - math.pi / 2) * CFrame.Angles(-math.pi / 2, 0, 0))
		end
	end
	for index = 0, 5 do -- 허리
		table.insert(spots, CFrame.new(-5.75 + index * 2.3, 7.6, 3.45))
	end
	for side = -1, 1, 2 do
		for index = 0, 3 do -- 어깨
			local angle = index / 4 * math.pi * 2 + 0.4
			table.insert(spots, CFrame.new(side * 8.4 + math.cos(angle) * 1.25, 17.5 + math.sin(angle) * 1.25, 2.35))
		end
		for index = 0, 3 do -- 다리
			table.insert(spots, CFrame.new(side * 5.05, 1.5 + index * 1.75, 3.0) * CFrame.Angles(0, 0, index * 0.05 - 0.08))
		end
	end
	return spots
end

function BossModel.build(parent: Instance): Model
	local folder = Instance.new("Folder")
	folder.Name = "Boss"
	folder.Parent = parent

	local body: { Piece } = {}
	local eyes: { Part } = {}
	local function add(
		name: string,
		shape: Enum.PartType,
		x: number,
		y: number,
		z: number,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		turn: CFrame?
	): Part
		local made = part(folder, name, shape, size, color, material)
		made.CastShadow = true
		table.insert(body, { part = made, cf = CFrame.new(x, y, z) * (turn or CFrame.identity) })
		return made
	end

	-- 다리: 커다란 쇠바퀴와 그 앞의 정강이. 가운데 선로로 열차가 지나갈 만큼 벌어져 있다.
	for side = -1, 1, 2 do
		add("Wheel", CYLINDER, side * 5, 3.5, -0.4, Vector3.new(1.5, 7, 7), C.red, METAL)
		add("Hub", CYLINDER, side * 5, 3.5, -0.4, Vector3.new(1.8, 2.2, 2.2), C.brass, METAL)
		add("Shin", BLOCK, side * 5.05, 4, 1.7, Vector3.new(2.2, 7.6, 2.2), C.iron, METAL)
		add("Shoulder", BALL, side * 8.4, 17.5, 0, Vector3.one * 4.6, C.red, METAL)
		add("Bolt", CYLINDER, side * 8.4, 17.5, 2.1, Vector3.new(0.6, 1.5, 1.5), C.brass, METAL, ALONG_Z)
	end
	add("Frame", BLOCK, 0, 7.6, 0, Vector3.new(14, 2.6, 6.4), C.red, METAL)
	add("Boiler", CYLINDER, 0, 14.5, 0, Vector3.new(9, 13, 13), C.iron, METAL, ALONG_Z)
	add("Ring", CYLINDER, 0, 14.5, 4.4, Vector3.new(1, 13.8, 13.8), C.brass, METAL, ALONG_Z)
	add("Door", CYLINDER, 0, 14.5, 4.9, Vector3.new(0.8, 12, 12), C.coal, METAL, ALONG_Z)
	add("Band", CYLINDER, 0, 14.5, -2.2, Vector3.new(0.8, 13.5, 13.5), C.brass, METAL, ALONG_Z)
	-- 얼굴: 불붙은 눈 둘과 화실 입
	for side = -1, 1, 2 do
		table.insert(eyes, add("Eye", BALL, side * 2.35, 16.9, 5.2, Vector3.one * 2, C.fire, NEON))
		add("Brow", BLOCK, side * 2.4, 18.4, 5.7, Vector3.new(3.2, 0.7, 0.8), C.dark, METAL, CFrame.Angles(0, 0, side * 0.38))
	end
	add("Mouth", BLOCK, 0, 12.1, 5.2, Vector3.new(6.2, 2, 0.7), C.fire, NEON)
	for index = -2, 2 do
		add("Grill", BLOCK, index * 1.2, 12.1, 5.6, Vector3.new(0.35, 2.3, 0.4), C.dark, METAL)
	end
	-- 기관사 모자
	add("CapBand", CYLINDER, 1.2, 21.2, 0.6, Vector3.new(1.1, 7.4, 7.4), C.brass, METAL, ALONG_Y)
	add("CapTop", CYLINDER, 1.2, 22.6, 0.4, Vector3.new(1.9, 8.6, 8.6), C.red, Enum.Material.Fabric, ALONG_Y)
	add("CapBrim", BLOCK, 1.2, 20.8, 4.4, Vector3.new(6, 0.4, 2.6), C.dark, METAL, CFrame.Angles(0.22, 0, 0))

	local chimney: { Piece } = {}
	local at = BossModel.CHIMNEY
	for index, spec in { { -2.2, 2.6, 2.6, C.iron }, { 0.1, 2.4, 2.2, C.iron }, { 2.1, 3.9, 1.6, C.brass } } :: { { any } } do
		local made = part(folder, "Chimney" .. index, CYLINDER, Vector3.new(spec[3], spec[2], spec[2]), spec[4], METAL)
		made.CastShadow = true
		table.insert(chimney, { part = made, cf = CFrame.new(at.X, at.Y + spec[1], at.Z) * ALONG_Y })
	end

	local plates: { Plate } = {}
	local tones = { C.steel, C.steel:Lerp(C.dark, 0.3), C.steel:Lerp(Color3.new(1, 1, 1), 0.25), C.red:Lerp(C.steel, 0.45) }
	for index, cf in plateSpots() do
		local made = part(folder, "Plate", BLOCK, Vector3.new(2.15, 2.15, 0.4), tones[index * 7 % #tones + 1], PLATE)
		made.CastShadow = true
		table.insert(plates, { part = made, cf = cf, on = true })
	end

	local arms: { Arm } = {}
	for side = -1, 1, 2 do
		local pole: { Part } = {}
		for index = 1, BossModel.POLE_PARTS do
			pole[index] = part(
				folder,
				"Pole",
				BLOCK,
				Vector3.one,
				if index % 2 == 0 then Color3.fromRGB(244, 240, 232) else C.red,
				Enum.Material.SmoothPlastic
			)
			pole[index].CastShadow = true
		end
		table.insert(arms, {
			side = side,
			alive = true,
			rod = part(folder, "Rod", CYLINDER, Vector3.one, C.steel, METAL),
			hand = part(folder, "Hand", BALL, Vector3.one * 3.2, C.iron, METAL),
			pole = pole,
			base = Vector3.zero,
			way = Vector3.yAxis,
			length = 14,
		})
	end
	return {
		folder = folder,
		body = body,
		plates = plates,
		chimney = chimney,
		chimneyAlive = true,
		arms = arms,
		eyes = eyes,
	}
end

-- 평소 팔을 들고 있는 자세(세계 좌표).
function BossModel.rest(frame: CFrame, side: number): (Vector3, Vector3, number)
	return frame:PointToWorldSpace(Vector3.new(side * 11.6, 8.5, 2.4)), frame:VectorToWorldSpace(Vector3.new(side * 0.16, 1, 0.1).Unit), 13
end

-- 팔 하나를 지금 자세로 놓는다.
function BossModel.poseArm(arm: Arm, frame: CFrame, push: (BasePart, CFrame) -> ())
	local count = BossModel.POLE_PARTS
	local each = arm.length / count
	local thick = 1.5
	local turn = CFrame.lookAt(Vector3.zero, arm.way, if math.abs(arm.way.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis)
	for index, piece in arm.pole do
		if math.abs(piece.Size.Z - each) > 0.02 then
			piece.Size = Vector3.new(thick, thick, each)
		end
		push(piece, CFrame.new(arm.base + arm.way * ((index - 0.5) * each)) * turn)
	end
	push(arm.hand, CFrame.new(arm.base))
	local shoulder = frame:PointToWorldSpace(Vector3.new(arm.side * 8.4, 17.5, 0))
	local gap = arm.base - shoulder
	local far = math.max(0.5, gap.Magnitude)
	if math.abs(arm.rod.Size.X - far) > 0.05 then
		arm.rod.Size = Vector3.new(far, 1.4, 1.4)
	end
	push(arm.rod, CFrame.lookAt(shoulder + gap / 2, arm.base + Vector3.new(0.001, 0, 0)) * ALONG_Z)
end

function BossModel.hideArm(arm: Arm, push: (BasePart, CFrame) -> ())
	for _, piece in arm.pole do
		push(piece, DebrisPool.PARK)
	end
	push(arm.hand, DebrisPool.PARK)
	push(arm.rod, DebrisPool.PARK)
end

-- 무기가 빛난다(지금 부술 수 있다).
function BossModel.glowArm(arm: Arm, on: boolean)
	for index, piece in arm.pole do
		piece.Material = if on then NEON else Enum.Material.SmoothPlastic
		piece.Color = if index % 2 == 0 then (if on then C.arm else Color3.fromRGB(244, 240, 232)) else (if on then C.fire else C.red)
	end
end

function BossModel.glowChimney(model: Model, on: boolean)
	for index, piece in model.chimney do
		piece.part.Material = if on then NEON else METAL
		piece.part.Color = if on then C.fire elseif index == 3 then C.brass else C.iron
	end
end

-- 맞은 자리에서 가장 가까운, 아직 붙어 있는 철판.
function BossModel.nearestPlate(model: Model, frame: CFrame, point: Vector3): Plate?
	local best: Plate? = nil
	local bestFar = math.huge
	for _, plate in model.plates do
		if plate.on then
			local far = (frame:PointToWorldSpace(plate.cf.Position) - point).Magnitude
			if far < bestFar then
				best = plate
				bestFar = far
			end
		end
	end
	return best
end

-- 처음 모습으로.
function BossModel.restore(model: Model)
	for _, plate in model.plates do
		plate.on = true
	end
	model.chimneyAlive = true
	BossModel.glowChimney(model, false)
	for _, arm in model.arms do
		arm.alive = true
		BossModel.glowArm(arm, false)
	end
end

BossModel.FOOT = DuelConfig.world(DuelConfig.Boss.x, 0, DuelConfig.Boss.z)

return BossModel
