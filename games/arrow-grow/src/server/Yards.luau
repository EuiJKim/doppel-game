--!strict
-- 6~10번 성의 앞마당: 성마다 눈에 띄는 것 둘과 그 나라의 땅 색, 길 남쪽 풀밭의 볼거리 셋.
-- WorldBuilder 가 섬을 다 세운 뒤에 한 번 부른다. 세계의 파트가 많으므로 큰 것 몇 개로만 만든다.
--   모두 부딪히지 않고 화살도 지나간다. 성문 앞 가운데는 비우고, 앞쪽(플레이어 가까이)일수록 낮게 둔다.
--   파트를 더하지 않고 나무와 풀 얼룩과 구름의 색만 갈아입히는 곳도 있다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))

local Yards = {}

Yards.MAX_PARTS = 148 -- 시험이 지키는 한도

local PLASTIC, NEON, WOOD = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Wood
local METAL, GRASS, SLATE = Enum.Material.Metal, Enum.Material.Grass, Enum.Material.Slate
local BASALT, FOIL = Enum.Material.Basalt, Enum.Material.Foil
local PI = math.pi

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function size(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

-- 볼거리 하나의 자리. 그 안에서는 (0, 0, 0)이 땅 위 가운데이고 +Z 가 플레이어 쪽이다.
--   왼쪽 위에는 다음 화살이 매달린다(client/Prize). 왼쪽 볼거리는 그 아래에 들게 낮춘다(grow).
type Spot = { parent: Instance, cf: CFrame, grow: number }

local function spot(parent: Instance, x: number, z: number, turn: number, grow: number?): Spot
	return { parent = parent, cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn), 0), grow = grow or 1 }
end

local function put(
	at: Spot,
	name: string,
	x: number,
	y: number,
	z: number,
	box: Vector3,
	color: Color3,
	material: Enum.Material,
	turn: CFrame?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Size = box * at.grow
	part.CFrame = at.cf * CFrame.new(Vector3.new(x, y, z) * at.grow) * (turn or CFrame.identity)
	part.Color = color
	part.Material = material
	part.CastShadow = material ~= NEON and math.max(box.X, box.Y, box.Z) > 5
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = at.parent
	return part
end

local function egg(
	at: Spot,
	name: string,
	x: number,
	y: number,
	z: number,
	box: Vector3,
	color: Color3,
	material: Enum.Material,
	turn: CFrame?
): Part
	local part = put(at, name, x, y, z, box, color, material, turn)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- 원기둥. 축은 turn 의 X 방향이다.
local function tube(
	at: Spot,
	name: string,
	x: number,
	y: number,
	z: number,
	wide: number,
	long: number,
	color: Color3,
	material: Enum.Material,
	turn: CFrame?
): Part
	local part = put(at, name, x, y, z, size(long, wide, wide), color, material, turn)
	part.Shape = Enum.PartType.Cylinder
	return part
end

local UP = CFrame.Angles(0, 0, PI / 2) -- 원기둥을 세운다
local FRONT = CFrame.Angles(0, PI / 2, 0) -- 원기둥의 둥근 면이 플레이어를 본다

local function roll(degrees: number): CFrame
	return CFrame.Angles(0, 0, math.rad(degrees))
end

----------------------------------------------------------------------------------------------------
-- 6. 기차역: 승강장에 선 증기 기관차, 역 시계와 짐

local function station(parent: Instance, x: number)
	local black, red, brass = rgb(44, 50, 58), rgb(196, 52, 44), rgb(240, 190, 76)
	local train = spot(parent, x - 42, -17, 38)
	put(train, "TrainFrame", 0, 2.6, -1, size(6.4, 1.6, 19), red, METAL)
	tube(train, "TrainBoiler", 0, 6.4, 2, 6.4, 12, rgb(52, 92, 84), METAL, FRONT)
	tube(train, "TrainNose", 0, 6.4, 8.3, 5.4, 0.9, black, METAL, FRONT)
	egg(train, "TrainLamp", 0, 8.4, 9, size(2.4, 2.4, 1.6), rgb(255, 236, 160), NEON)
	put(train, "TrainCab", 0, 7.4, -7, size(7.4, 8.6, 6), rgb(52, 92, 84), METAL)
	put(train, "TrainRoof", 0, 12.1, -7, size(9, 1, 8), red, METAL)
	tube(train, "TrainStack", 0, 11, 5.4, 2, 4.4, black, METAL, UP)
	tube(train, "TrainStack", 0, 13, 5.4, 3.2, 1.2, brass, METAL, UP)
	put(train, "TrainGuard", 0, 1.4, 9, size(6.8, 2.2, 1), brass, METAL, CFrame.Angles(0.5, 0, 0))
	for n = 0, 2 do
		tube(train, "TrainWheel", 3.5, 2.2, 5.6 - n * 5.6, 4.2, 0.8, black, METAL)
	end

	local clock = spot(parent, x + 41, -16, -14)
	tube(clock, "ClockPost", 0, 4.4, 0, 1, 8.8, black, METAL, UP)
	tube(clock, "ClockRim", 0, 10.4, 0, 6.6, 1.2, brass, METAL, FRONT)
	tube(clock, "ClockFace", 0, 10.4, 0, 5.4, 1.5, rgb(255, 250, 232), PLASTIC, FRONT)
	put(clock, "ClockHand", 0, 11.3, 0.9, size(0.5, 2.2, 0.2), black, PLASTIC)
	put(clock, "ClockHand", 0.8, 10.2, 0.9, size(1.8, 0.5, 0.2), black, PLASTIC)
	put(clock, "Luggage", 5, 1.9, 3, size(5, 3.8, 4), rgb(168, 112, 62), WOOD)
	put(clock, "Luggage", 5.6, 4.9, 3, size(3.6, 2.2, 3), rgb(70, 124, 160), Enum.Material.Fabric, CFrame.Angles(0, 0.4, 0))
	put(clock, "Luggage", -4.6, 1.3, 4, size(4, 2.6, 2.4), rgb(190, 66, 54), Enum.Material.Fabric, CFrame.Angles(0, -0.3, 0))
end

----------------------------------------------------------------------------------------------------
-- 7. 바닷속: 모래에 묻힌 난파선, 보물 상자와 큰 조개와 닻

local function seabed(parent: Instance, x: number)
	-- 옆모습이 보이게 눕힌다. 뱃머리는 모래에 박히고 고물이 들렸다.
	local plank, dark = rgb(176, 112, 66), rgb(104, 64, 46)
	local ship = spot(parent, x - 43, -18, 14)
	ship.cf *= CFrame.Angles(0, 0, -0.2)
	put(ship, "WreckHull", -1, 2.4, 0, size(17, 5.4, 7), plank, WOOD)
	put(ship, "WreckStripe", -1, 4.8, 0, size(17.6, 1, 7.6), rgb(238, 196, 96), WOOD)
	put(ship, "WreckStern", -8, 7.4, 0, size(5.6, 5.4, 7.4), dark, WOOD)
	local bow = put(ship, "WreckBow", 9.9, 2.9, 0, size(7, 6.4, 5), plank, WOOD, CFrame.Angles(PI, -PI / 2, 0))
	bow.Shape = Enum.PartType.Wedge
	for n = 0, 1 do
		tube(ship, "WreckPort", -4 + n * 6, 2.4, 3.6, 2, 0.5, rgb(255, 226, 130), NEON, FRONT)
	end
	tube(ship, "WreckMast", 1, 9.6, 0, 1, 11, dark, WOOD, UP)
	put(ship, "WreckSail", 1.4, 11, 0.8, size(9.6, 6.6, 0.3), rgb(250, 240, 216), Enum.Material.Fabric, roll(7))

	local chest = spot(parent, x + 40, -9, -22)
	put(chest, "ChestBox", 0, 1.9, 0, size(7.6, 3.8, 5), rgb(150, 84, 46), WOOD)
	put(chest, "ChestBand", 0, 2, 0, size(1.4, 4, 5.3), rgb(250, 200, 80), METAL)
	put(chest, "ChestLid", 0, 5.6, -3, size(7.8, 4.4, 1.2), rgb(150, 84, 46), WOOD, CFrame.Angles(-0.3, 0, 0))
	egg(chest, "ChestGold", 0, 3.9, 0, size(6.6, 3, 4.2), rgb(255, 208, 64), FOIL)
	put(chest, "ChestGem", -1.6, 5.4, 0.6, size(1.5, 1.5, 1.5), rgb(255, 84, 130), NEON, CFrame.Angles(0.6, 0.5, 0.7))

	local shell = spot(parent, x + 46, -29, -18)
	egg(shell, "ClamLow", 0, 1.6, 0, size(12, 4, 9), rgb(206, 120, 190), PLASTIC)
	egg(shell, "ClamTop", 0, 6.6, -3, size(12, 9.6, 3.4), rgb(236, 150, 206), PLASTIC, CFrame.Angles(-0.35, 0, 0))
	egg(shell, "ClamPearl", 0, 4.4, 1, size(4, 4, 4), rgb(255, 250, 252), NEON)

	local anchor = spot(parent, x + 31, -25, -20)
	anchor.cf *= CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, -0.3)
	local iron = rgb(70, 92, 104)
	tube(anchor, "AnchorShaft", 0, 5, 0, 1.2, 10, iron, METAL, UP)
	put(anchor, "AnchorBar", 0, 8.4, 0, size(5.4, 1, 1), iron, METAL)
	put(anchor, "AnchorArm", -2.4, 1.6, 0, size(5.8, 1.3, 1.3), iron, METAL, roll(-34))
	put(anchor, "AnchorArm", 2.4, 1.6, 0, size(5.8, 1.3, 1.3), iron, METAL, roll(34))
end

----------------------------------------------------------------------------------------------------
-- 8. 구름: 묶어 둔 줄무늬 열기구, 바람개비 밭, 금 항아리

local function cloudland(parent: Instance, x: number)
	local balloon = spot(parent, x + 45, -31, -12)
	egg(balloon, "BalloonSkin", 0, 15, 0, size(13, 14.6, 13), rgb(255, 96, 84), PLASTIC)
	for n, color in { rgb(255, 250, 240), rgb(255, 196, 70), rgb(255, 250, 240) } do
		-- 얇은 알을 돌려 겹치면 세로 줄무늬가 된다
		egg(balloon, "BalloonStripe", 0, 15, 0, size(5.2, 14.9, 13.9), color, PLASTIC, CFrame.Angles(0, n * PI / 3, 0))
	end
	for _, side in { -1, 1 } do
		put(balloon, "BalloonRope", side * 1.9, 6.4, 0, size(0.3, 4.6, 0.3), rgb(120, 90, 60), WOOD, roll(side * -8))
	end
	put(balloon, "BalloonBasket", 0, 2.8, 0, size(4.6, 3.4, 4.6), rgb(176, 118, 64), WOOD)
	egg(balloon, "BalloonFire", 0, 6.4, 0, size(1.4, 2.6, 1.4), rgb(255, 180, 70), NEON)

	for n, place in { { 31, -24, 9.4, 1 }, { 53, -18, 7.4, 2 }, { 37, -8, 4.2, 3 } } do
		local wheel = spot(parent, x + place[1], place[2], -10)
		local high = place[3]
		local wide = math.min(9, high * 1.1)
		local color = ({ rgb(255, 104, 92), rgb(70, 130, 236), rgb(255, 176, 52) })[n]
		put(wheel, "PinwheelPole", 0, high / 2, -0.4, size(0.7, high, 0.7), rgb(250, 250, 255), PLASTIC)
		put(wheel, "PinwheelBlade", 0, high, 0.2, size(wide, wide * 0.3, 0.4), color, PLASTIC, roll(20 + n * 25))
		put(
			wheel,
			"PinwheelBlade",
			0,
			high,
			0.4,
			size(wide, wide * 0.3, 0.4),
			color:Lerp(Color3.new(1, 1, 1), 0.55),
			PLASTIC,
			roll(110 + n * 25)
		)
		egg(wheel, "PinwheelHub", 0, high, 0.8, size(1.6, 1.6, 1), rgb(255, 226, 110), PLASTIC)
	end

	local pot = spot(parent, x - 33, -7, 0)
	egg(pot, "GoldPot", 0, 1.8, 0, size(5.2, 4.4, 5.2), rgb(70, 78, 120), METAL)
	egg(pot, "PotGold", 0, 3.7, 0, size(4.4, 2.2, 4.4), rgb(255, 210, 66), FOIL)
end

----------------------------------------------------------------------------------------------------
-- 9. 불의 산: 대장간, 용의 머리뼈와 갈비, 금 간 현무암 기둥

local function forgeland(parent: Instance, x: number)
	local stone, hot, yellow = rgb(168, 140, 128), rgb(255, 110, 30), rgb(255, 206, 84)
	local forge = spot(parent, x - 37, -20, 22, 0.8)
	put(forge, "ForgeBase", 0, 2, 0, size(11, 4, 7), stone, BASALT)
	put(forge, "ForgeCoals", 0, 4.2, 0.6, size(8.4, 0.8, 4.8), hot, NEON)
	egg(forge, "ForgeFire", -1, 6, 0.8, size(5, 5.4, 3), yellow, NEON)
	put(forge, "ForgeHood", 0, 8.4, -2, size(10, 2.6, 5), rgb(206, 120, 72), BASALT, CFrame.Angles(0.25, 0, 0))
	put(forge, "ForgeStack", 0, 10.4, -2.6, size(3.6, 3, 3.6), rgb(150, 122, 112), BASALT)
	put(forge, "AnvilFoot", 2, 1.3, 9, size(2.6, 2.6, 2.2), rgb(70, 64, 70), METAL)
	put(forge, "AnvilTop", 2.4, 3.3, 9, size(6.4, 1.6, 2.8), rgb(150, 156, 172), METAL)
	put(forge, "HotBlade", 2.6, 4.4, 9, size(7.6, 0.4, 1.1), yellow, NEON, CFrame.Angles(0, 0.25, 0))

	local bone, hollow = rgb(255, 244, 218), rgb(40, 24, 24)
	local skull = spot(parent, x + 37, -13, -24)
	egg(skull, "SkullHead", 0, 4.6, 0, size(9.6, 7, 9), bone, PLASTIC)
	put(skull, "SkullSnout", 0, 3.6, 6, size(4.4, 2.6, 9), bone, PLASTIC, CFrame.Angles(0.2, 0, 0))
	put(skull, "SkullTeeth", 0, 1.6, 6.4, size(3.8, 1.4, 7), rgb(255, 252, 240), PLASTIC, CFrame.Angles(0.2, 0, 0))
	for _, side in { -1, 1 } do
		egg(skull, "SkullEye", side * 2.7, 5.2, 2.9, size(3, 3.2, 3), hollow, PLASTIC)
		egg(skull, "SkullGlow", side * 2.9, 5.2, 4.2, size(1.2, 1.5, 1), hot, NEON)
		-- 뒤로 길게 뻗은 뿔
		put(skull, "SkullHorn", side * 5.4, 9, -3.4, size(1.8, 9.4, 1.8), rgb(120, 96, 88), PLASTIC, CFrame.Angles(-0.7, 0, side * -0.55))
	end
	for n = 0, 2 do
		for _, side in { -1, 1 } do
			local tall = 9.4 - n * 1.6
			put(skull, "DragonRib", side * 3.6, tall / 2 - 0.6, -9 - n * 4, size(1.1, tall, 1.1), bone, PLASTIC, roll(side * 16))
		end
	end

	for _, side in { -1, 1 } do
		local rocks = spot(parent, x + side * 49, 5, side * 20)
		tube(rocks, "BasaltColumn", 0, 2.9, 0, 4.4, 5.8, rgb(66, 54, 58), BASALT, UP)
		tube(rocks, "BasaltColumn", -side * 3.8, 1.8, 1, 3.8, 3.6, rgb(82, 66, 68), BASALT, UP)
		tube(rocks, "BasaltGlow", -side * 2, 0.5, 0.6, 9, 0.8, hot, NEON, UP)
	end
end

----------------------------------------------------------------------------------------------------
-- 10. 밤하늘: 천문대, 땅에 박힌 별, 행성 모형

local function nightland(parent: Instance, x: number)
	local brass, star = rgb(232, 196, 110), rgb(255, 240, 170)
	local dome = spot(parent, x - 42, -22, 24, 0.8)
	tube(dome, "DomeDrum", 0, 3, 0, 13, 6, rgb(112, 106, 176), SLATE, UP)
	tube(dome, "DomeBand", 0, 6.2, 0, 14, 0.9, brass, METAL, UP)
	egg(dome, "DomeTop", 0, 6.4, 0, size(13, 13, 13), rgb(150, 150, 222), PLASTIC)
	put(dome, "DomeSlit", 0, 8.4, 2.6, size(2.8, 8, 8), rgb(40, 38, 92), PLASTIC, CFrame.Angles(0.5, 0, 0))
	tube(dome, "Telescope", 0, 10, 6.2, 2.4, 9, brass, METAL, FRONT * roll(28))
	egg(dome, "TelescopeLens", 0, 12.2, 10.3, size(2.2, 2.2, 1.4), rgb(160, 230, 255), NEON)
	put(dome, "DomeDoor", 0, 2, 6.5, size(2.8, 4, 0.6), star, NEON)

	local fallen = spot(parent, x + 36, -7, -12)
	egg(fallen, "Crater", 0, 0, 0, size(15, 1, 11), rgb(34, 32, 74), SLATE)
	for n = 0, 2 do
		egg(fallen, "CraterRock", -6.4 + n * 6.2, 0.7, -3.8 + n % 2 * -1.6, size(4, 2.8, 3), rgb(96, 92, 150), SLATE)
	end
	for n = 0, 1 do
		-- 네모 둘을 엇갈려 여덟 뿔 별을 만든다
		put(fallen, "FallenStar", 0, 2.9, 0.4, size(4.4, 4.4, 1.8), star, NEON, roll(14 + n * 45))
	end

	local model = spot(parent, x + 46, -28, -14)
	tube(model, "OrreryPost", 0, 3.6, 0, 1.2, 7.2, brass, METAL, UP)
	egg(model, "OrrerySun", 0, 8.4, 0, size(4.6, 4.6, 4.6), rgb(255, 204, 84), NEON)
	put(model, "OrreryArm", 0, 7.4, 0, size(15, 0.5, 0.5), brass, METAL, CFrame.Angles(0, 0.35, 0))
	egg(model, "OrreryPlanet", -7, 8.4, 2.6, size(3.4, 3.4, 3.4), rgb(110, 200, 255), PLASTIC)
	egg(model, "OrreryPlanet", 7, 8.6, -2.6, size(3, 3, 3), rgb(255, 130, 130), PLASTIC)
	tube(model, "OrreryRing", -7, 8.4, 2.6, 6, 0.3, rgb(236, 226, 190), PLASTIC, CFrame.Angles(0, 0.3, 1.2))

	for _, side in { -1, 1 } do
		local lamp = spot(parent, x + side * 30, -33, 0)
		tube(lamp, "StarPost", 0, 3.6, 0, 0.8, 7.2, rgb(150, 146, 214), METAL, UP)
		put(lamp, "StarLamp", 0, 8.4, 0, size(2.6, 2.6, 1.2), star, NEON, roll(45))
	end
end

----------------------------------------------------------------------------------------------------
-- 길 남쪽 풀밭: 오리 연못, 커다란 민들레, 빛나는 버섯

local function meadows(parent: Instance)
	local pond = spot(parent, 769, 47, 0)
	egg(pond, "PondBank", 0, 0, 0, size(30, 0.9, 19), rgb(226, 206, 150), Enum.Material.Sand)
	egg(pond, "Pond", 0, 0.14, 0, size(26, 0.9, 16), rgb(84, 186, 226), PLASTIC)
	for n = 0, 1 do
		egg(pond, "Duck", -4 + n * 8, 1.6, n * 3 - 2, size(4, 2.6, 2.6), rgb(255, 222, 92), PLASTIC)
		egg(pond, "DuckHead", -2.6 + n * 8, 3.4, n * 3 - 2, size(1.9, 1.9, 1.9), rgb(255, 222, 92), PLASTIC)
	end
	for n, place in { { 904, 50, 11 }, { 913, 44, 7.6 }, { 921, 52, 9.4 } } do
		local puff = spot(parent, place[1], place[2], 0)
		put(puff, "PuffStem", 0, place[3] / 2, 0, size(0.7, place[3], 0.7), rgb(96, 168, 96), GRASS, roll(n * 5 - 10))
		egg(puff, "PuffBall", 0, place[3] + 1, 0, size(6, 6, 6), rgb(255, 255, 255), Enum.Material.Fabric).Transparency = 0.15
	end
	for _, place in { { 1199, 46, 7 }, { 1207, 51, 10 }, { 1214, 45, 5.4 } } do
		local cap = spot(parent, place[1], place[2], 0)
		local tall = place[3]
		tube(cap, "GlowStem", 0, tall * 0.4, 0, tall * 0.26, tall * 0.8, rgb(226, 220, 250), PLASTIC, UP)
		egg(cap, "GlowCap", 0, tall * 0.8, 0, size(tall * 1.1, tall * 0.62, tall * 1.1), rgb(120, 220, 255), NEON)
	end
end

----------------------------------------------------------------------------------------------------
-- 색 갈아입히기(파트를 더하지 않는다)

type Land = { soil: Color3, material: Enum.Material, leaves: { Color3 }, patch: Color3 }
local LANDS: { [number]: Land } = {
	[6] = {
		soil = rgb(150, 142, 92),
		material = GRASS,
		leaves = { rgb(214, 120, 52), rgb(226, 166, 64), rgb(176, 84, 48) },
		patch = rgb(176, 156, 92),
	},
	[7] = {
		soil = rgb(222, 204, 150),
		material = Enum.Material.Sand,
		leaves = { rgb(255, 126, 146), rgb(70, 196, 172), rgb(190, 120, 220) },
		patch = rgb(190, 214, 176),
	},
	[8] = {
		soil = rgb(136, 190, 206),
		material = GRASS,
		leaves = { rgb(255, 176, 196), rgb(255, 250, 255), rgb(176, 160, 240) },
		patch = rgb(222, 238, 250),
	},
	[9] = {
		soil = rgb(82, 66, 64),
		material = BASALT,
		leaves = { rgb(255, 120, 40), rgb(70, 52, 52), rgb(196, 62, 36) },
		patch = rgb(120, 62, 46),
	},
	[10] = {
		soil = rgb(58, 66, 112),
		material = GRASS,
		leaves = { rgb(96, 110, 220), rgb(150, 120, 236), rgb(70, 190, 210) },
		patch = rgb(84, 84, 156),
	},
}

-- 그 x 가 몇 번 성의 나라인가. 5번까지는 본래의 풀밭이다.
local function landOf(x: number): number?
	for index = 10, 6, -1 do
		if x > (Layout.stageX(index - 1) + Layout.stageX(index)) / 2 then
			return index
		end
	end
	return nil
end

local function soils(parent: Instance)
	local minZ, maxZ = Layout.ISLAND_MIN_Z, Layout.ISLAND_MAX_Z
	for index = 6, 10 do
		local land = LANDS[index]
		local from = (Layout.stageX(index - 1) + Layout.stageX(index)) / 2
		local to = if index == 10 then Layout.ISLAND_MAX_X else (Layout.stageX(index) + Layout.stageX(index + 1)) / 2
		local at = spot(parent, (from + to) / 2, (minZ + maxZ) / 2, 0)
		put(at, "Soil", 0, -0.02, 0, size(to - from, 0.24, maxZ - minZ), land.soil, land.material).CastShadow = false
	end
end

local function dye(world: Instance)
	for _, name in { "Decor", "Sights" } do
		local folder = world:FindFirstChild(name)
		if not folder then
			continue
		end
		local seen = 0
		for _, item in folder:GetChildren() do
			if not item:IsA("BasePart") then
				continue
			end
			local index = landOf(item.Position.X)
			if not index then
				continue
			end
			local land = LANDS[index]
			if item.Name == "Trunk" then
				seen += 1 -- 나무 한 그루마다 잎의 색 하나
			elseif item.Name == "Leaves" then
				item.Color = land.leaves[seen % #land.leaves + 1]
			elseif item.Name == "Meadow" then
				item.Color = land.patch
				item.Material = land.material
			end
		end
	end
	-- 하얀 8번 성: 구름의 밑동은 보랏빛으로 눌러 벽과 나뉘게 한다
	for _, place in { "Castle8", "Scene8" } do
		local folder = world:FindFirstChild(place)
		if folder then
			local n = 0
			for _, item in folder:GetChildren() do
				if item:IsA("BasePart") and (item.Name == "CloudSea" or item.Name == "CloudFoot") then
					n += 1
					item.Color = if n % 2 == 0 then rgb(255, 255, 255) else rgb(204, 204, 242)
				end
			end
		end
	end
end

-- 새 볼거리를 놓을 만큼 잘 안 보이는 것을 덜어 낸다: 6번 뒤 남쪽의 돌, 길가의 조약돌, 남쪽 끝 나무의 작은 윗잎.
local function thin(world: Instance)
	local decor, sights = world:FindFirstChild("Decor"), world:FindFirstChild("Sights")
	if not decor or not sights then
		return
	end
	local drop: { Instance } = {}
	local leaves = 0
	for _, item in decor:GetChildren() do
		if not item:IsA("BasePart") then
			continue
		end
		if item.Name == "Trunk" then
			leaves = 0
		elseif item.Name == "Leaves" then
			leaves += 1
			if leaves == 2 and item.Position.Z > 50 then
				table.insert(drop, item)
			end
		elseif item.Name == "Rock" and landOf(item.Position.X) then
			table.insert(drop, item)
		end
	end
	for _, item in sights:GetChildren() do
		if item.Name == "Pebble" then
			table.insert(drop, item)
		end
	end
	for _, item in drop do
		item:Destroy()
	end
end

function Yards.build(world: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Yards"
	soils(folder)
	for index, build in { [6] = station, [7] = seabed, [8] = cloudland, [9] = forgeland, [10] = nightland } do
		local yard = Instance.new("Folder")
		yard.Name = "Yard" .. index
		build(yard, Layout.stageX(index))
		yard.Parent = folder
	end
	local meadow = Instance.new("Folder")
	meadow.Name = "Meadows"
	meadows(meadow)
	meadow.Parent = folder
	dye(world)
	thin(world)
	folder.Parent = world
end

return Yards
