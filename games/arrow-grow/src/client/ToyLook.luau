--!strict
-- 성의 장치의 모습. 무엇으로 만들고, 맞을 때와 터질 때 무엇이 튀고 쌓이고 어떤 소리가 나는지를 여기서 정한다.
-- 언제 어디로 움직이고 벽이 몇 칸 떨어지는지는 CastleToy 가 정한다.
--   **붉은 것은 쏘아 보라는 표시다.** 붉은 통, 지붕을 괸 붉은 쐐기, 줄기를 묶은 붉은 끈. 세 성이 같은 약속을 쓴다.
--   튀어 나간 큰 덩이는 바닥에 꽂혀 무더기로 남았다가 벽이 다시 서기 전에 가라앉는다. 부순 자리가 눈에 남는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Might = require(script.Parent:WaitForChild("Might"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local SlotSkin = require(script.Parent:WaitForChild("SlotSkin"))

local ToyLook = {}

-- 한 덩이로 움직이는 것. 파트마다 덩이의 home 에서 어긋난 만큼(offset)을 적는다.
export type Piece = { part: Part, offset: CFrame }
export type Body = { home: CFrame, pieces: { Piece } }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local RED = rgb(206, 44, 36)
local IRON, SOOT = rgb(58, 60, 68), rgb(58, 52, 50)
local SPARK, FIRE = rgb(255, 226, 120), rgb(255, 138, 44)
local GOLD, GOLD_DEEP, CRACK = rgb(250, 196, 52), rgb(176, 112, 30), rgb(92, 50, 20)
local LEAF, LEAF_LIGHT, LEAF_DARK = rgb(62, 128, 60), rgb(104, 168, 74), rgb(80, 148, 66)
local BARK, BARK_DARK, CUT = rgb(118, 82, 56), rgb(70, 46, 32), rgb(240, 204, 146)
local STAVE = rgb(168, 92, 58)

local PLASTIC, NEON, WOOD = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Wood
local PLANKS, FABRIC = Enum.Material.WoodPlanks, Enum.Material.Fabric
local METAL, FOIL, GRASS = Enum.Material.Metal, Enum.Material.Foil, Enum.Material.Grass
local BLOCK, BALL, ROD, WEDGE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local UP = CFrame.Angles(0, 0, math.pi / 2) -- 원기둥을 세운다

----------------------------------------------------------------------------------------------------
-- 세우기

local function newPart(parent: Instance, name: string): Part
	local part = DebrisPool.newPart(name)
	part.CanQuery = true -- 마우스로 겨눌 수 있어야 한다
	part.Parent = parent
	return part
end

function ToyLook.piece(
	parent: Instance,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	offset: CFrame
): Piece
	local part = newPart(parent, name)
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	return { part = part, offset = offset }
end

function ToyLook.rounded(part: Part)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
end

local piece, rounded = ToyLook.piece, ToyLook.rounded

-- 1번: 화약통 하나. home 은 통이 선 바닥의 가운데. 심지 끝의 불씨는 터질 때가 가까워야 켜진다.
function ToyLook.barrel(parent: Instance, home: CFrame): Body
	return {
		home = home,
		pieces = {
			piece(parent, "Barrel", ROD, Vector3.new(3.8, 2.9, 2.9), RED, PLANKS, CFrame.new(0, 1.9, 0) * UP),
			piece(parent, "BarrelHoop", ROD, Vector3.new(0.7, 3.15, 3.15), IRON, METAL, CFrame.new(0, 1.9, 0) * UP),
			piece(parent, "Fuse", ROD, Vector3.new(1.5, 0.35, 0.35), CUT, PLASTIC, CFrame.new(0.25, 4.3, 0) * CFrame.Angles(0, 0, 1.2)),
			piece(parent, "Spark", BALL, Vector3.new(0.4, 0.4, 0.4), IRON, PLASTIC, CFrame.new(0.5, 5, 0)),
		},
	}
end

-- 금 지붕의 앞면에 난 금. 밑에서 위로 이어지는 네 토막 { 옆으로 각, 높이각 }.
local CRACKS = { { -0.1, -0.75 }, { 0.16, -0.42 }, { -0.14, -0.1 }, { 0.2, 0.22 }, { -0.02, 0.62 } }

-- 지붕 겉면의 한 점(가운데에서).
local function onDome(across: number, up: number): Vector3
	return Vector3.new(math.sin(across) * math.cos(up) * 16.5, math.sin(up) * 14, math.cos(across) * math.cos(up) * 15)
end

local function dressDome(parent: Instance, pieces: { Piece }, middle: CFrame)
	for _, side in { -1, 1 } do
		local offset = middle * CFrame.new(side * 8.5, -9.4, 13) * CFrame.Angles(0, math.pi, 0)
		table.insert(pieces, piece(parent, "Chock", WEDGE, Vector3.new(3.4, 4.4, 5), RED, PLANKS, offset))
	end
	for index = 1, #CRACKS - 1 do
		local a, b = CRACKS[index], CRACKS[index + 1]
		local from, to = onDome(a[1], a[2]), onDome(b[1], b[2])
		local size = Vector3.new(1, 0.9, (to - from).Magnitude + 0.5)
		local crack = piece(parent, "Crack" .. index, BLOCK, size, CRACK, PLASTIC, middle * CFrame.lookAt((from + to) / 2, to))
		crack.part.Transparency = 1
		table.insert(pieces, crack)
	end
end

local function dressTree(parent: Instance, pieces: { Piece }, middle: CFrame, wide: number)
	local band = Vector3.new(1.8, wide + 0.9, wide + 0.9)
	table.insert(pieces, piece(parent, "Rope", ROD, band, RED, FABRIC, middle * CFrame.new(0, 1.5, 0) * UP))
	for _, side in { -1, 1 } do
		local offset = middle * CFrame.new(side * 1.3, -1, wide / 2 + 0.5) * CFrame.Angles(0, 0, side * 0.35)
		table.insert(pieces, piece(parent, "Rope", BLOCK, Vector3.new(1.4, 5, 0.5), RED, FABRIC, offset))
	end
	for _, name in { "Notch", "NotchGap" } do
		local pale = name == "Notch"
		local offset = middle * CFrame.new(0, -5.5, wide / 2 - (if pale then 1.2 else 0.9))
		local cut = piece(parent, name, BLOCK, Vector3.one, if pale then CUT else BARK_DARK, WOOD, offset)
		cut.part.Transparency = 1
		rounded(cut.part)
		table.insert(pieces, cut)
	end
end

-- 3번과 5번: 서버가 세운 것(sources)과 똑같은 것을 한 덩이로 만들고, 붉은 표시와 금 간 자리를 덧붙인다. 원래 것은 CastleToy 가 감춘다.
function ToyLook.copy(parent: Instance, home: CFrame, sources: { BasePart }): Body
	local body: Body = { home = home, pieces = {} }
	for _, source in sources do
		local part = newPart(parent, source.Name)
		if source:IsA("Part") then
			part.Shape = source.Shape
		end
		part.Size = source.Size
		part.Color = source.Color
		part.Material = source.Material
		if source:FindFirstChildOfClass("SpecialMesh") then
			rounded(part)
		end
		table.insert(body.pieces, { part = part, offset = home:ToObjectSpace(source.CFrame) })
		local middle = home:ToObjectSpace(CFrame.new(source.CFrame.Position))
		if source.Name == "Onion" then
			dressDome(parent, body.pieces, middle)
		elseif source.Name == "GiantTrunk" then
			dressTree(parent, body.pieces, middle, source.Size.Y)
		end
	end
	return body
end

-- 찬 만큼 겉모습을 바꾼다. 통은 심지에 불이 붙고, 지붕은 금이 길어지고, 줄기는 팬 자리가 깊어진다.
local shown: { [number]: number } = {}
local crumbled: { [number]: number } = {} -- 부스러기를 흘린 것이 몇 번째인가(1/3, 2/3)
local LIT = 0.55
function ToyLook.fill(slot: number, bodies: { Body }, fill: number)
	local step = math.ceil(math.clamp(fill, 0, 1) * 8)
	if shown[slot] == step then
		return
	end
	shown[slot] = step
	local third = math.floor(math.clamp(fill, 0, 1) * 3 + 1e-6)
	if slot ~= 1 and third > (crumbled[slot] or 0) and third < 3 then
		ToyLook.moment(slot, "crumb", bodies[1].home, false, third)
	end
	crumbled[slot] = third
	local share = step / 8
	for _, body in bodies do
		for _, item in body.pieces do
			local part, name = item.part, item.part.Name
			if name == "Spark" then
				local lit = share >= LIT
				part.Color = if lit then SPARK else IRON
				part.Material = if lit then NEON else PLASTIC
				local wide = if lit then 0.6 + share * 0.7 else 0.4
				part.Size = Vector3.new(wide, wide, wide)
			elseif string.sub(name, 1, 5) == "Crack" then
				local index = tonumber(string.sub(name, 6)) or 1
				part.Transparency = if share > (index - 1) / 4 then 0 else 1
			elseif name == "Notch" then
				part.Transparency = if share > 0 then 0 else 1
				part.Size = Vector3.new(8 + 10 * share, 2 + 6 * share, 4)
			elseif name == "NotchGap" then
				part.Transparency = if share > 0 then 0 else 1
				part.Size = Vector3.new(6 + 9 * share, 0.7 + 2.4 * share, 4)
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 튀어 나가 쌓이는 큰 덩이. 떨어질 자리와 누울 모습을 먼저 정하고 그리로 던진다. 그래서 성문 앞으로는 가지 않는다.

type Flying = {
	slot: number,
	part: Part,
	egg: boolean,
	puff: number, -- 연기면 다 커졌을 때의 크기, 아니면 0
	age: number, -- 아직 안 튀어 나갔으면 0보다 작다
	from: Vector3,
	to: Vector3,
	rest: CFrame, -- 누운 모습(돌린 것만)
	rise: number, -- 처음 위로 가는 빠르기
	land: number, -- 처음 닿는 때
	hop: number, -- 튕겨서 떠 있는 시간
	axis: Vector3,
	spin: number,
	lies: boolean, -- 바닥에 누워 있어 옮길 것이 없다
	gone: number, -- 가라앉기 시작하는 때
	sinks: boolean?, -- 가라앉기 시작했다
	hurry: boolean?, -- 기다리지 않고 가라앉는다
}

local GRAVITY = 115
local STAY = Config.Toy.rest - 5 -- 무더기가 남아 있는 시간. 벽과 장치가 다시 서기 전에 비켜 준다
local SINK = 0.7
local flying: { Flying } = {}
local plain: { Part } = {}
local eggs: { Part } = {}

local function holder(name: string): Folder
	local ready = Workspace:FindFirstChild(name)
	if ready and ready:IsA("Folder") then
		return ready
	end
	local made = Instance.new("Folder")
	made.Name = name
	made.Parent = Workspace
	return made
end

function ToyLook.folder(): Folder
	return holder("ArrowToys")
end

local function borrow(egg: boolean): Part
	local home = holder("ArrowHeap")
	local ready: Part? = table.remove(if egg then eggs else plain)
	if ready and ready:IsDescendantOf(home) then
		ready.Transparency = 0
		return ready
	end
	local made = DebrisPool.newPart(if egg then "HeapRound" else "Heap")
	if egg then
		rounded(made)
	end
	made.Parent = home
	return made
end

export type Throw = {
	shape: Enum.PartType?, -- 없으면 둥글넓적한 덩이
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	from: Vector3,
	to: Vector3,
	rest: CFrame,
	rise: number,
	spin: number?,
	wait: number?,
	stay: number?,
	hop: number?,
	held: boolean?, -- 기다리는 동안에도 그 자리에 보인다
}

function ToyLook.throw(slot: number, def: Throw)
	local egg = def.shape == nil
	local part = borrow(egg)
	part.Shape = def.shape or BLOCK
	part.Size = def.size
	part.Color = def.color
	part.Material = def.material
	local drop = def.from.Y - def.to.Y
	if def.held then
		part.CFrame = CFrame.new(def.from) * def.rest
	end
	local land = (def.rise + math.sqrt(math.max(0, def.rise * def.rise + 2 * GRAVITY * drop))) / GRAVITY
	table.insert(flying, {
		slot = slot,
		part = part,
		egg = egg,
		puff = 0,
		age = -(def.wait or 0),
		from = def.from,
		to = def.to,
		rest = def.rest,
		rise = def.rise,
		land = land,
		hop = def.hop or 0.16,
		axis = Vector3.new(math.random() - 0.5, (math.random() - 0.5) * 0.5, math.random() - 0.5 + 0.01).Unit,
		spin = def.spin or 7,
		lies = false,
		gone = def.stay or (STAY + math.random() * 1.6),
	})
end

-- 뭉게뭉게 커졌다가 사라지는 연기 한 덩이. glow 면 짧게 타오르는 불덩이다.
function ToyLook.puff(slot: number, at: Vector3, wide: number, color: Color3, glow: boolean, wait: number?)
	local part = borrow(true)
	part.Shape = BLOCK
	part.Color = color
	part.Material = if glow then NEON else PLASTIC
	part.Size = Vector3.one
	table.insert(flying, {
		slot = slot,
		part = part,
		egg = true,
		puff = wide * math.min(1.4, Might.look().chip),
		age = -(wait or 0),
		from = at,
		to = at + Vector3.new((math.random() - 0.5) * 3, wide * 0.7, 1.5),
		rest = CFrame.Angles(0, math.random() * 6, 0),
		rise = 0,
		land = if glow then 0.2 else 0.65,
		hop = 0,
		axis = Vector3.yAxis,
		spin = 0,
		lies = false,
		gone = 0,
	})
end

-- 떨어질 자리의 그림자. 떨어지는 것이 화면 위로 들어오기 전에 땅에서 먼저 보인다. share 는 커진 정도(0~1).
local shades: { [number]: Part } = {}
function ToyLook.shade(slot: number, at: Vector3?, wide: number?, deep: number?, share: number?)
	local part = shades[slot]
	if not at then
		if part then
			shades[slot] = nil
			part.Name = "HeapRound"
			part.CFrame = DebrisPool.PARK
			table.insert(eggs, part)
		end
		return
	end
	local shade: Part = part or borrow(true)
	if not part then
		shade.Name = "Shade"
		shade.Shape = BLOCK
		shade.Color = BLACK
		shade.Material = PLASTIC
		shade.CFrame = CFrame.new(at.X, 0.3, at.Z)
		shades[slot] = shade
	end
	local along = math.clamp(share or 1, 0, 1)
	local grow = 0.35 + 0.65 * math.min(1, along * 1.4)
	shade.Size = Vector3.new((wide or 20) * grow, 0.5, (deep or 20) * grow)
	shade.Transparency = 0.7 - 0.35 * along
end

local CROWD = 20 -- 누운 무더기가 한꺼번에 가라앉는 한도
local sinking, lively = 0, 0 -- 앞 프레임에 가라앉던 것과, 날고 있거나 곧 날아오를 것

-- 큰 덩이들을 한 프레임만큼 옮긴다. 옮길 것을 parts, frames 에 더한다(CastleToy 가 한꺼번에 옮긴다).
-- busy 면 어느 성의 장치가 터지는 중이다. 그때와 조각이 나는 동안에는 옆 성의 무더기가 가라앉기를 멈추고 기다린다.
function ToyLook.step(dt: number, parts: { BasePart }, frames: { CFrame }, busy: boolean)
	local room = CROWD - sinking
	local hold = busy or lively > CROWD / 3
	sinking, lively = 0, 0
	local index = 1
	while index <= #flying do
		local item = flying[index]
		item.age += dt
		local age = item.age
		if age < 0 or (item.lies and age < item.gone) then
			lively += if age < 0 then 1 else 0
			index += 1
			continue
		end
		if item.lies and not item.hurry then
			if not item.sinks and room > 0 and not hold then
				item.sinks = true
				room -= 1
			end
			sinking += if item.sinks then 1 else 0
			if hold or not item.sinks then
				item.gone += dt
				index += 1
				continue
			end
		else
			lively += 1
		end
		local done = false
		local frame: CFrame
		if item.puff > 0 then
			local along = math.min(1, age / item.land)
			local wide = item.puff * (0.35 + 0.65 * (1 - (1 - along) * (1 - along)))
			item.part.Size = Vector3.new(wide, wide * 0.86, wide)
			item.part.Transparency = math.clamp(0.1 + along * along * 0.9, 0, 1)
			frame = CFrame.new(item.from:Lerp(item.to, along)) * item.rest
			done = along >= 1
		elseif age < item.land then
			local along = age / item.land
			local spot = item.from:Lerp(item.to, along)
			local y = item.from.Y + item.rise * age - GRAVITY * age * age / 2
			frame = CFrame.new(spot.X, y, spot.Z) * CFrame.fromAxisAngle(item.axis, item.spin * (1 - along)) * item.rest
		elseif age < item.land + item.hop then
			-- 한 번 들썩하고 눕는다.
			local along = (age - item.land) / item.hop
			frame = CFrame.new(item.to + Vector3.new(0, item.hop * 36 * along * (1 - along), 0)) * item.rest
		elseif age < item.gone then
			item.lies = true
			frame = CFrame.new(item.to) * item.rest
		else
			local along = math.min(1, (age - item.gone) / SINK)
			frame = CFrame.new(item.to - Vector3.new(0, along * along * (math.max(0, item.to.Y) + 12), 0)) * item.rest
			done = along >= 1
		end
		table.insert(parts, item.part)
		if done then
			table.insert(frames, DebrisPool.PARK)
			table.insert(if item.egg then eggs else plain, item.part)
			flying[index] = flying[#flying]
			table.remove(flying)
		else
			table.insert(frames, frame)
			index += 1
		end
	end
end

-- 그 성의 무더기를 바로 가라앉힌다(성이 무너지거나 환생할 때). far 면 멀어져 거두는 것이라 차례를 기다린다.
function ToyLook.sink(slot: number, far: boolean?)
	for _, item in flying do
		if item.slot == slot and item.puff == 0 then
			item.gone = math.min(item.gone, math.max(item.age, item.land + item.hop))
			item.hurry = not far
		end
	end
end

-- 지금 남아 있는 큰 덩이 수(시험이 본다).
function ToyLook.heap(slot: number): number
	local count = 0
	for _, item in flying do
		count += if item.slot == slot then 1 else 0
	end
	return count
end

-- 그 성에서 side 쪽(-1, 1)을 지나는 덩이가 아직 나는 중인가. 연기는 세지 않는다.
function ToyLook.airborne(slot: number, side: number): boolean
	local middle = Layout.stageX(slot)
	for _, item in flying do
		if
			item.slot == slot
			and item.puff == 0
			and not item.lies
			and ((item.from.X - middle) * side > 0 or (item.to.X - middle) * side > 0)
		then
			return true
		end
	end
	return false
end

-- 그 성에 누워 있는 덩이들. egg 면 둥근 것이다.
function ToyLook.lying(slot: number): { { part: Part, egg: boolean } }
	local found: { { part: Part, egg: boolean } } = {}
	for _, item in flying do
		if item.slot == slot and item.lies then
			table.insert(found, { part = item.part, egg = item.egg })
		end
	end
	return found
end

----------------------------------------------------------------------------------------------------
-- 순간마다 튀는 것

function ToyLook.spread(most: number): number
	return (math.random() * 2 - 1) * most
end

-- 아무렇게나 기운 모습.
function ToyLook.tilt(most: number): CFrame
	return CFrame.Angles(ToyLook.spread(most), math.random() * 6, ToyLook.spread(most))
end

-- 환생할수록 덩이도 커진다. 너무 커져 성문을 가리지 않게 한도를 둔다.
function ToyLook.grown(size: Vector3): Vector3
	return size * math.min(1.45, 1 + (Might.look().chip - 1) * 0.5)
end

-- 성 가운데에서 바깥쪽(-1, 1)
local function outward(slot: number, x: number): number
	return if x < Layout.stageX(slot) then -1 else 1
end

local throw, puff, spread, tilt, grown = ToyLook.throw, ToyLook.puff, ToyLook.spread, ToyLook.tilt, ToyLook.grown

-- 벽에서 빠져 나온 큰 돌.
function ToyLook.stone(slot: number, from: Vector3, out: number, wait: number?)
	local look = Theme.stageLook(SlotSkin.stage(slot))
	local size = grown(Vector3.new(4.6 + math.random() * 1.6, 3.4 + math.random(), 3.2))
	throw(slot, {
		shape = BLOCK,
		size = size,
		color = look.wall:Lerp(BLACK, math.random() * 0.2),
		material = look.wallMaterial,
		from = from,
		to = Vector3.new(from.X + out, size.Y * 0.32, Layout.WALL_Z + 5 + math.random() * (if slot == 1 then 4 else 10)),
		rest = tilt(0.6),
		rise = 16 + math.random() * 14,
		spin = spread(9),
		wait = wait,
	})
end

local stone = ToyLook.stone

-- 장치가 직접 맞았다. fill 은 찬 정도(0~1).
local struck: { [number]: number } = {}
function ToyLook.flinch(slot: number)
	struck[slot] = 1
end

function ToyLook.hit(slot: number, point: Vector3, fill: number)
	ToyLook.flinch(slot)
	if slot == 5 then
		DebrisPool.shower(point, 2, 1.5, CUT, WOOD, 20)
		DebrisPool.shower(point, 1, 1.6, BARK, WOOD, 16)
	elseif slot == 3 then
		DebrisPool.shower(point, 2, 1.6, GOLD_DEEP, METAL, 16)
	else
		DebrisPool.shower(point, 2, 1.2, STAVE, PLANKS, 14)
	end
	Sfx.play(if slot == 3 then "toyClang" else "toyCreak", (if slot == 5 then 0.8 else 1.5) * (1 + fill * 0.3), 0.3)
end

-- 맞은 뒤의 움찔함(1에서 0으로 준다).
function ToyLook.jolt(slot: number, dt: number): number
	local left = math.max(0, (struck[slot] or 0) - dt / 0.35)
	struck[slot] = left
	return left
end

type Moment = (slot: number, at: CFrame, light: boolean, power: number) -> ()
local moments: { [string]: Moment } = {}
local own: { [number]: { [string]: Moment } } = {} -- 파일로 만든 장치의 순간들

-- 그 자리의 순간들을 맡긴다(ToyKit.Def.moments).
function ToyLook.teach(slot: number, list: { [string]: Moment })
	own[slot] = list
end

-- 3번과 5번: 터질 때가 가까워지면 벽 앞으로 부스러기가 흘러내린다. 금과 팬 자리는 벽 꼭대기 뒤라 시작 자리에서 안 보인다.
function moments.crumb(slot, _at, _light, power)
	local middle, def = Layout.stageX(slot), Config.Stages[slot]
	for side = -1, 1, 2 do
		local front = Vector3.new(middle + side * (def.gateW / 2 + 7), def.wallH - 3, Layout.WALL_Z + 2)
		if slot == 3 then
			DebrisPool.shower(front, 2 + power, 1.5, GOLD, METAL, 5)
		else
			DebrisPool.shower(front, 2 + power, 1.9, LEAF_LIGHT, GRASS, 5)
		end
	end
	Sfx.play("toyCreak", 1.3, 0.25)
end

-- 1번: 심지가 탄다. 통마다 부르므로 소리는 power 가 있는 통 하나만 낸다.
function moments.fuse(_slot, at, _light, power)
	if power > 0 then
		Sfx.play("toyFuse")
	end
	ArrowFx.dust(at.Position + Vector3.new(0, 5, 0), 2, 1.5)
end

-- 1번: 통 하나가 터졌다. power 는 몇 번째인가(0~1). 이어질수록 소리가 높아진다.
function moments.pop(slot, at, light, power)
	local point = at.Position
	local out = outward(slot, point.X)
	Sfx.play("toyPop", 1.15 + power * 0.75, 0.5)
	if light then
		ArrowFx.burst(point, SPARK, 14)
		puff(slot, point + Vector3.new(0, 1, 2), 8, FIRE, true)
	end
	puff(slot, point + Vector3.new(0, 2, 0.5), 8.5, if light then SOOT:Lerp(WHITE, 0.25) else FIRE:Lerp(SOOT, 0.35), false)
	ArrowFx.dust(point, 6, 5)
	DebrisPool.shower(point, 2, 2, STAVE, PLANKS, 24)
	-- 쇠테는 빙글빙글 높이 솟았다가 떨어진다. 널빤지와 벽돌은 그 자리에 쌓인다.
	throw(slot, {
		shape = ROD,
		size = Vector3.new(0.6, 3.1, 3.1),
		color = IRON,
		material = METAL,
		from = point,
		to = Vector3.new(point.X + out * (1 + math.random() * 4), 0.5, Layout.WALL_Z + 5 + math.random() * 5),
		rest = tilt(0.25) * UP,
		rise = 46 + power * 22,
		spin = 24,
		hop = 0.24,
	})
	if math.floor(power * 6 + 0.5) % 2 == 0 then
		throw(slot, {
			shape = BLOCK,
			size = grown(Vector3.new(1.5, 4.4, 0.5)),
			color = RED,
			material = PLANKS,
			from = point,
			to = Vector3.new(point.X + out + spread(2), 0.9, Layout.WALL_Z + 4 + math.random() * 4),
			rest = CFrame.Angles(spread(0.7), math.random() * 6, 1.2 + spread(0.3)),
			rise = 26 + math.random() * 12,
			spin = spread(14),
		})
	end
	stone(slot, Vector3.new(point.X + out, 7, Layout.WALL_Z + 1), spread(1))
end

-- 1번: 마지막 통. 가장 크게 터진다.
function moments.boom(slot, at, light, power)
	moments.pop(slot, at, light, power)
	local point = at.Position
	local out = outward(slot, point.X)
	Sfx.play("toyBoom")
	ArrowFx.shake(0.9)
	ArrowFx.dust(point, 16, 8)
	puff(slot, point + Vector3.new(out * 2, 5, 1), 13, FIRE:Lerp(SOOT, 0.55), false)
	puff(slot, point + Vector3.new(-out, 9, -1), 12, SOOT:Lerp(WHITE, 0.35), false, 0.1)
	stone(slot, Vector3.new(point.X, 12, Layout.WALL_Z + 1), out * 2)
end

-- 1번: 마지막 통이 터지지 않고 하늘로 솟는다.
function moments.rocket(slot, at)
	Sfx.play("toyRocket")
	ArrowFx.dust(at.Position, 8, 5)
	puff(slot, at.Position, 7, rgb(217, 212, 204), false)
end

-- 3번: 지붕이 삐걱인다. 벽 앞으로 부스러기가 쏟아져 고개를 들게 한다.
function moments.tip(slot, at)
	Sfx.play("toyCreak", 0.55, 0.7)
	local front = Vector3.new(at.Position.X, Config.Stages[slot].wallH + 2, Layout.WALL_Z + 1)
	for n = -1, 1, 2 do
		ArrowFx.dust(front + Vector3.new(n * 7, -3, 0), 5, 4)
		DebrisPool.shower(front + Vector3.new(n * 7, -3, 0), 2, 1.6, GOLD_DEEP, METAL, 5)
	end
end

-- 3번: 괴어 둔 붉은 쐐기가 튕겨 나온다.
function moments.chock(slot, at)
	Sfx.play("toyPop", 1.9, 0.35)
	local point = at.Position
	throw(slot, {
		shape = WEDGE,
		size = Vector3.new(3.4, 4.4, 5),
		color = RED,
		material = PLANKS,
		from = point,
		to = Vector3.new(point.X + outward(slot, point.X) * 11, 1.6, Layout.WALL_Z + 12),
		rest = tilt(0.5),
		rise = 24,
		spin = 16,
	})
end

-- 3번: 마당에 쿵 떨어진다. 처음에는 뾰족탑과 보석이 부러져 나간다(power 가 1).
function moments.thud(slot, at, _light, power)
	local point, middle = at.Position, Layout.stageX(slot)
	local out = outward(slot, point.X)
	Sfx.play("toyThud", 1.05 - power * 0.25, 0.6)
	ArrowFx.shake(0.45)
	local edge = Vector3.new(point.X + out * 8, Config.Stages[slot].wallH + 1, Layout.WALL_Z)
	local ground = Vector3.new(point.X, 1.5, point.Z)
	ArrowFx.dust(ground, 10 + power * 8, 9)
	for n = -1, 1, 2 do
		puff(slot, ground + Vector3.new(n * 10, 1, 1), 7 + power * 2, rgb(226, 212, 180), false)
	end
	-- 요철이 볼링핀처럼 앞으로 튀어 나간다.
	for n = 1, 2 do
		stone(slot, edge + Vector3.new(spread(3), 2, 0), out * n * 3)
	end
	if power >= 1 then
		throw(slot, {
			shape = ROD,
			size = Vector3.new(14, 1.5, 1.5),
			color = GOLD,
			material = METAL,
			from = point + Vector3.new(0, 14, 0),
			to = Vector3.new(middle + out * 27, 5, Layout.WALL_Z + 9),
			rest = CFrame.Angles(0, 0.5, math.pi / 2 - 0.32), -- 창처럼 땅에 꽂힌다
			rise = 30,
			spin = 9,
			hop = 0.1,
		})
		throw(slot, {
			size = Vector3.new(4.4, 4.4, 4.4),
			color = RED,
			material = PLASTIC,
			from = point + Vector3.new(0, 17, 0),
			to = Vector3.new(middle + out * 14, 2, Layout.WALL_Z + 20),
			rest = CFrame.identity,
			rise = 44,
			hop = 0.5,
		})
	end
end

-- 3번: 벽과 탑에 부딪혔다. 쇠북처럼 울린다.
function moments.clang(slot, at, light)
	Sfx.play("toyClang", 0.6, 0.9)
	Sfx.play("toyThud", 0.75, 0.7)
	ArrowFx.shake(0.7)
	ArrowFx.dust(at.Position, 12, 7)
	DebrisPool.shower(at.Position, 4, 2.4, Theme.Stages[slot].wall, Theme.Stages[slot].wallMaterial, 22)
	if light then
		ArrowFx.burst(at.Position, SPARK, 16)
	end
end

-- 3번: 땅에 떨어져 꽃잎 같은 금빛 껍데기로 쪼개진다. 금화로 보이지 않게 크고 길쭉하다.
function moments.crash(slot, at, light)
	local point = Vector3.new(at.Position.X, 3, at.Position.Z)
	local middle = Layout.stageX(slot)
	local out = outward(slot, point.X)
	Sfx.play("toyCrash")
	ArrowFx.shake(1.1)
	for n = -1, 1 do
		ArrowFx.dust(point + Vector3.new(n * 8, 0, 0), 12, 9)
		puff(slot, point + Vector3.new(n * 9, 2, n * n * -2), 13, rgb(232, 216, 180), false, math.abs(n) * 0.05)
	end
	if light then
		ArrowFx.burst(point, SPARK, 20)
	end
	for n = 1, 8 do
		-- 깨진 알껍데기처럼 크기와 기운 정도가 저마다 다르다. 셋 가운데 하나는 거의 곧추선다.
		local angle = (n + spread(0.35)) / 8 * math.pi * 2
		local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local reach = 4 + math.random() * 7
		local x = point.X + way.X * reach
		if (x - middle) * out < 16 then
			x = middle + out * (16 + math.random() * 3) -- 성문 앞은 비운다
		end
		local steep = n % 3 == 0
		local size = grown(Vector3.new(6 + math.random() * 5, 8 + math.random() * 8, 1.8))
		throw(slot, {
			size = size,
			color = if n % 2 == 0 then GOLD_DEEP else GOLD,
			material = FOIL,
			from = point + way * 3 + Vector3.new(0, 7, 0),
			to = Vector3.new(x, size.Y * (if steep then 0.3 else 0.16), point.Z + way.Z * reach * 0.6),
			rest = CFrame.Angles(0, math.pi / 2 - angle + spread(0.8), 0)
				* CFrame.Angles(if steep then 0.25 + math.random() * 0.3 else 0.95 + math.random() * 0.5, 0, spread(0.7)),
			rise = 20 + math.random() * 22,
			spin = spread(6),
		})
	end
	DebrisPool.shower(point + Vector3.new(0, 5, 0), 6, 2.6, GOLD_DEEP, FOIL, 26)
end

-- 5번: 삐걱이며 잎이 떨어진다. 처음에는(power 가 0) 나무에 앉아 있던 새들이 날아간다.
function moments.creak(slot, at, _light, power)
	Sfx.play("toyCreak", 0.75 - power * 0.3, 0.75)
	local wall = Config.Stages[slot].wallH
	local x = at.Position.X
	for n = -1, 1 do
		DebrisPool.shower(Vector3.new(x + n * 20, wall + 12, Layout.WALL_Z - 4), 1, 2.6, LEAF_LIGHT, GRASS, 7)
	end
	ArrowFx.dust(Vector3.new(x, wall + 4, Layout.WALL_Z - 12), 4, 4)
	for n = 1, if power == 0 then 4 else 0 do
		throw(slot, {
			shape = WEDGE,
			size = Vector3.new(3.4, 0.5, 1.6),
			color = rgb(250, 248, 240),
			material = PLASTIC,
			from = Vector3.new(x + spread(22), wall + 30, Layout.WALL_Z - 6),
			to = Vector3.new(x + (if n % 2 == 0 then 1 else -1) * (60 + n * 10), -14, Layout.WALL_Z + 10), -- 포물선의 끝은 땅속이라 안 보인다
			rest = CFrame.Angles(0.3, n, 0),
			rise = 84 + n * 7,
			spin = 2,
			wait = n * 0.05,
			stay = 0,
			hop = 0,
		})
	end
end

-- 5번: 줄기가 부러져 넘어가기 시작한다. 그루터기가 남는다.
function moments.snap(slot, at)
	Sfx.play("toyPop", 0.9, 0.7)
	Sfx.play("toyRocket", 0.5, 0.4)
	local wall, x = Config.Stages[slot].wallH, at.Position.X
	DebrisPool.shower(Vector3.new(x, wall + 6, Layout.WALL_Z - 13), 6, 3, CUT, WOOD, 24)
	for _, top in { false, true } do
		local spot = Vector3.new(x, if top then wall + 5.6 else wall - 3, Layout.WALL_Z - 24)
		throw(slot, {
			shape = ROD,
			size = if top then Vector3.new(1.2, 18, 18) else Vector3.new(16, 20, 20),
			color = if top then CUT else BARK,
			material = WOOD,
			from = spot,
			to = spot,
			rest = CFrame.Angles(0, 0, if top then 0.1 else 0) * UP,
			rise = 0,
			spin = 0,
			hop = 0,
			stay = Config.Toy.rest - 1.6,
		})
	end
end

-- 5번: 마당에 쓰러졌다. 잎은 덤불째 쏟아지고 줄기는 통나무로 토막 나 구른다.
-- at 은 잘린 자리에서 줄기가 누운 쪽(오른쪽이 줄기의 길이 방향)이다. 누운 나무가 있던 바로 그 자리에서 쪼개진다.
function moments.land(slot, at, light)
	local def = Config.Stages[slot]
	local middle = Layout.stageX(slot)
	local out = if at.RightVector.X < 0 then -1 else 1
	Sfx.play("toyCrash", 0.55, 0.9)
	Sfx.play("toyRustle")
	ArrowFx.shake(1.1)
	local near, far = def.gateW / 2 + 8, def.castleW / 2 - 14
	local crown = (at * CFrame.new(28, 4, 0)).Position
	if light then
		ArrowFx.burst(crown, LEAF_LIGHT, 24)
	end
	for n = 0, 2 do
		local over = middle + out * (near + (far - near) * n / 2)
		ArrowFx.dust(Vector3.new(over, def.wallH, Layout.WALL_Z), 12, 9)
		puff(slot, Vector3.new(over, 4, Layout.WALL_Z + 14), 15, rgb(206, 198, 170), false, n * 0.05)
		local size = grown(Vector3.new(13, 12.5, 12.5))
		local x = middle + out * (def.gateW / 2 + size.X / 2 + 3 + n * 11.5)
		throw(slot, {
			shape = ROD,
			size = size,
			color = if n == 1 then BARK:Lerp(BARK_DARK, 0.3) else BARK,
			material = WOOD,
			from = (at * CFrame.new(4 + n * 9, 2, 0)).Position,
			to = Vector3.new(x, size.Y * 0.45, Layout.WALL_Z + 15 + (n % 2) * 6),
			rest = CFrame.Angles(0, -out * 0.2 + spread(0.2), spread(0.1)),
			rise = 8 + n * 5,
			spin = spread(3),
			wait = n * 0.1,
			hop = 0.26,
			held = true,
		})
	end
	-- 잎은 누운 나무갓이 차지하던 만큼 넓게 터져 오른다. 낮은 것은 곧바로 쏟아지고 높은 것은 늦게 떨어진다.
	for n = 1, 9 do
		local size = grown(Vector3.new(13 + math.random() * 6, 9 + math.random() * 3, 11 + math.random() * 4))
		local x = middle + out * (near + 3 + (far - near) * ((n * 4) % 9) / 9)
		throw(slot, {
			size = size,
			color = if n % 3 == 0 then LEAF elseif n % 3 == 1 then LEAF_LIGHT else LEAF_DARK,
			material = GRASS,
			from = Vector3.new(middle + out * (20 + n % 3 * 15), 7 + (n - 1) // 3 * 9, Layout.WALL_Z + 15 + spread(4)),
			to = Vector3.new(x, size.Y * 0.3, Layout.WALL_Z + (if n % 3 == 1 then 17 else 5) + math.random() * 6),
			rest = tilt(0.25),
			rise = 8 + (n - 1) // 3 * 15 + math.random() * 10,
			spin = spread(3),
			held = true,
		})
	end
	for n = 1, 3 do
		stone(slot, Vector3.new(middle + out * (near + n * 7), def.wallH - 3, Layout.WALL_Z + 1), out * 2, n * 0.05)
	end
	DebrisPool.shower(crown, 8, 3, LEAF_LIGHT, GRASS, 34)
end

-- 움직임 줄이기, 또는 성이 먼저 무너졌다: 먼지만 난다.
function moments.calm(_slot, at)
	Sfx.play("toyThud", 0.8, 0.4)
	ArrowFx.dust(at.Position, 8, 7)
end

-- 터지는 동안의 한 순간. light 가 true 일 때만 밝은 빛을 낸다(1초에 두 번까지로 묶여 있다). power 는 순간마다 뜻이 다르다.
--   파일로 만든 장치의 순간은 그 파일에 있다. 여기 있는 것은
--   1번 "fuse" "pop" "rocket" "boom" / 3번 "tip" "chock" "thud" "clang" "crash" / 5번 "creak" "snap" "land" / 모두 "calm"
function ToyLook.moment(slot: number, kind: string, at: CFrame, light: boolean, power: number?)
	local mine = own[slot]
	local act = if mine and mine[kind] then mine[kind] else moments[kind]
	if act and (kind == "calm" or not ClientState.reduced()) then
		act(slot, at, light, power or 0)
	end
end

-- 장치의 덩이를 지운 바로 뒤. 무더기는 남는다.
function ToyLook.clear(slot: number)
	ToyLook.shade(slot, nil)
	shown[slot] = nil
	crumbled[slot] = nil
	struck[slot] = 0
end

return ToyLook
