--!strict
-- 6번 성의 장치: 증기관. 벽에 박힌 붉은 기관차가 김을 참다가, 벽 칸을 객차로 끌고 마당으로 튀어나와 달리다 탈선한다.
--   조짐(김이 새고 벽이 쿵, 쿵, 쿵 배처럼 부푼다) → 숨(다시 빨려 들어가 멎는다) → 튀어나와 칙칙폭폭 →
--   탈선하면 위에 걸려 있던 벽까지 쏟아지고 → 보일러가 터진다.
--   볼 때마다 길이 다르다: 탑을 타고 기울어 달리다 눈앞에 코를 박거나, 껑충 뛰어 곤두박질치거나, 하늘로 커다란 고리를 그리며 돈다.
--   높은 곳을 맞히면 더 높은 벽까지 무너진다. 성문 앞과 마당의 장식(기관차, 시계)으로는 가지 않는다.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))

local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Kit = require(script.Parent:WaitForChild("ToyKit"))

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local WHITE = Color3.new(1, 1, 1)
local RED, HOT = rgb(206, 44, 36), rgb(255, 92, 40)
local BRASS, BLACK, CAB = rgb(240, 190, 76), rgb(38, 42, 48), rgb(150, 34, 32)
local COPPER, GLOW = rgb(190, 104, 62), rgb(255, 150, 60)
local DIM, LAMP, PANE = rgb(150, 138, 96), rgb(255, 240, 160), rgb(255, 226, 140)
local STEAM, SMOKE, FIRE = rgb(246, 246, 242), rgb(112, 106, 104), rgb(255, 150, 60)
local METAL, NEON, PLASTIC = Enum.Material.Metal, Enum.Material.Neon, Enum.Material.SmoothPlastic
local ROD, WEDGE, BLOCK = Enum.PartType.Cylinder, Enum.PartType.Wedge, Enum.PartType.Block
local UP, AHEAD = CFrame.Angles(0, 0, math.pi / 2), CFrame.Angles(0, math.pi / 2, 0) -- 원기둥을 세운다 / 앞뒤로 눕힌다

local K = 1.25 -- 기관차의 크기
local NOSE_X = 24.5 -- 성 가운데에서 기관차까지
local WALL_Z = Layout.WALL_Z
local GATE = Config.Stages[6].gateW / 2 -- 길은 6번 성의 성문을 비켜 그렸다
local CARS = 5
local LONG, TALL, DEEP = 7.6, 8.4, 6.6 -- 객차가 된 벽 칸의 길이, 높이, 폭

local SWELL = 0.31 -- 벽 칸이 부풀기 시작하는 때
local HUSH = 0.84 -- 모두 멎는 때
local OUT = 1 -- 튀어나오는 때

-- 달리는 길. 점은 { 성 가운데에서 바깥쪽으로, 높이, 벽 앞면에서 앞으로 }. ride 는 달리는 시간, hang 은 탈선하고 터질 때까지.
--   hub 는 지붕이 향하는 곳. 그쪽으로 기울어 돈다. 없으면 공중에서 몸을 비틀며 넘어간다. dig 는 코를 박고 꼬리가 들리는 정도.
-- 마당의 장식은 x 35~50, z 26~40 에 선다. 기관차의 반폭(6)을 더해도 그 안과 그 뒤로는 가지 않는다.
-- 카메라가 낮아 땅에서만 돌면 뒤의 객차가 안 보인다. 그래서 줄이 위로 늘어서게 한다.
type Way = { ride: number, hang: number, points: { Vector3 }, beats: number, hub: Vector3?, dig: number }
local WAYS: { Way } = {
	-- 탑에 기대 기울어 오르다, 홱 돌아 눈앞까지 내리꽂혀 코를 박는다.
	{
		ride = 1,
		hang = 0.36,
		beats = 5,
		dig = 0.75,
		hub = Vector3.new(36, 30, 17),
		points = {
			Vector3.new(24.5, 0, 0),
			Vector3.new(23, 0, 7),
			Vector3.new(28, 3, 11),
			Vector3.new(36, 11, 11),
			Vector3.new(39, 18, 14),
			Vector3.new(36.5, 19, 18.5),
			Vector3.new(31.5, 10, 21.5),
			Vector3.new(28.7, 1, 25),
			Vector3.new(26, 0, 31),
		},
	},
	-- 껑충 뛰어올라 마당에 곤두박질친다.
	{
		ride = 0.84,
		hang = 0.32,
		beats = 4,
		dig = 0.4,
		points = {
			Vector3.new(24.5, 0, 0),
			Vector3.new(22.5, 3, 8),
			Vector3.new(22.3, 15, 13.5),
			Vector3.new(25.2, 25, 16.5),
			Vector3.new(28, 26, 18.5),
			Vector3.new(31.5, 18, 19.5),
			Vector3.new(33, 8, 20),
		},
	},
	-- 벽 앞에 커다란 고리를 그리며 거꾸로 돈다. 다 돌면 위에 걸린 객차가 쏟아진다.
	{
		ride = 1.14,
		hang = 0.24,
		beats = 6,
		dig = 0.85,
		hub = Vector3.new(31.5, 18, 13),
		points = {
			Vector3.new(24.5, 0, 0),
			Vector3.new(24.5, 0, 6),
			Vector3.new(30, 0, 10),
			Vector3.new(38.5, 4, 11),
			Vector3.new(44, 17, 11.5),
			Vector3.new(40.5, 30.5, 12),
			Vector3.new(31.5, 36, 13),
			Vector3.new(22.5, 30.5, 14),
			Vector3.new(19, 17, 15),
			Vector3.new(22.5, 3.5, 16),
			Vector3.new(30, 0, 17),
		},
	},
}

-- 점들을 지나는 매끈한 길. 간 거리로 자리를 찾는다.
type Track = { spots: { Vector3 }, far: { number }, long: number }
local function track(points: { Vector3 }): Track
	local spots, far, long = { points[1] }, { 0 }, 0
	for index = 1, #points - 1 do
		local b, c = points[index], points[index + 1]
		local a, d = points[index - 1] or b * 2 - c, points[index + 2] or c * 2 - b
		for n = 1, 10 do
			local t = n / 10
			local spot = (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * (t * t) + (b * 3 - a - c * 3 + d) * (t * t * t)) / 2
			long += (spot - spots[#spots]).Magnitude
			table.insert(spots, spot)
			table.insert(far, long)
		end
	end
	return { spots = spots, far = far, long = long }
end

local function on(line: Track, s: number): Vector3
	if s <= 0 then
		return line.spots[1] + Vector3.new(0, 0, s) -- 아직 구멍 속이다
	end
	for index = 2, #line.far do
		if s <= line.far[index] then
			local from, to = line.far[index - 1], line.far[index]
			return line.spots[index - 1]:Lerp(line.spots[index], (s - from) / math.max(1e-6, to - from))
		end
	end
	local last = #line.spots
	return line.spots[last] + (line.spots[last] - line.spots[last - 1]).Unit * (s - line.long)
end

-- 길 위의 자리를 마당의 자리로. 앞(-Z)이 가는 쪽이다.
local function ride(toy: Kit.Toy, line: Track, s: number, half: number, way: Way): CFrame
	-- 성문이 더 넓은 깊은 성에서는 그만큼 바깥으로 돈다.
	local wider = math.max(0, Config.Stages[toy.slot].gateW / 2 - GATE) * 1.5
	local function spot(at: number): Vector3
		local p = on(line, at)
		return Vector3.new(toy.x + toy.side * (p.X + wider * math.clamp(at / 8, 0, 1)), p.Y, WALL_Z + p.Z)
	end
	local front, back = spot(s + half), spot(s - half)
	local middle = (front + back) / 2
	local up: Vector3
	local hub = way.hub
	if hub then
		up = (Vector3.new(toy.x + toy.side * hub.X, hub.Y, WALL_Z + hub.Z) - middle).Unit
	else
		local over = math.clamp(math.abs(s / line.long - 0.58) * 5, 0, 1)
		up = Vector3.new(toy.side * over, 0.3, 1 - over)
	end
	up = Vector3.yAxis:Lerp(up, math.clamp(s / 14, 0, 1)) -- 구멍을 나설 때는 바로 서 있다
	return CFrame.lookAt(middle, front, up)
end

-- 떨어질 자리. 성문과 보스 앞, 마당의 장식 뒤를 비켜 둔다. x 는 성 가운데에서 바깥쪽으로, z 는 벽에서 앞으로.
local function yard(slot: number, out: number, x: number, high: number, z: number, half: number): Vector3
	local ahead = math.clamp(z, 6, 26)
	local most = math.max(18 + half, 0.68 * (75 - ahead) - half) -- 시작 자리에서 보아 장식에 안 가리는 끝
	return Vector3.new(Layout.stageX(slot) + out * math.clamp(x, 18 + half, most), high, WALL_Z + ahead)
end

-- 한 프레임에 옮기는 것이 한도를 넘지 않게, 아직 떠 있는 것을 센다. 자리가 없으면 김은 건너뛴다.
local now = 0 -- 터지기 시작한 뒤 지난 시간
local carried = 0 -- 지금 끌고 다니는 파트 수
local air: { number } = {} -- 떠 있는 것마다 내려앉는 때
local few = false -- 휴대전화에서는 김과 파편을 줄인다. 객차는 그대로 다섯이다. 큰 한 방과 겹쳐도 화면 전체가 200을 안 넘게
local function fly(seconds: number, must: boolean?): boolean
	for index = #air, 1, -1 do
		if air[index] <= now then
			table.remove(air, index)
		end
	end
	if not must and carried + #air >= Config.Toy.moving - (if few then 8 else 5) then
		return false
	end
	table.insert(air, now + seconds)
	return true
end
local function throw(slot: number, def: Kit.Throw)
	local drop = math.max(0, def.from.Y - def.to.Y)
	fly((def.rise + math.sqrt(def.rise * def.rise + 230 * drop)) / 115 + (def.hop or 0.16) + 0.05, true)
	Kit.throw(slot, def)
end
local function steam(slot: number, at: Vector3, wide: number, color: Color3, wait: number?)
	if fly(0.67 + (wait or 0)) then
		Kit.puff(slot, at, wide, color, false, wait)
	end
end

----------------------------------------------------------------------------------------------------
-- 순간

local moments: { [string]: Kit.Moment } = {}

-- 기적이 울리고 김이 새기 시작한다.
function moments.whistle(slot, at)
	Kit.sound("toyHiss", 2.3, 0.6)
	Kit.sound("toyRing", 1.7, 0.4)
	steam(slot, (at * CFrame.new(0, 19, -4)).Position, 9, STEAM)
end

-- 이음매 하나에서 김이 샌다. power 는 얼마나 찼는가.
function moments.leak(slot, at, _light, power)
	Kit.sound("toyHiss", 1.5 + power * 0.9, 0.3)
	steam(slot, at.Position, 8 + power * 6, STEAM)
end

-- 벽이 한 번 불룩 나온다. power 는 몇 번째인가(0~1). 갈수록 세다.
function moments.heave(slot, at, _light, power)
	Kit.sound("toyThud", 0.5 + power * 0.25, 0.45 + power * 0.3)
	Kit.sound("toyCreak", 0.8 + power * 0.4, 0.3)
	Kit.shake(0.12 + power * 0.25)
	Kit.dust(at.Position, 5, 7)
	Kit.shower(at.Position, 2, 1.8, Kit.look(slot).wall, Kit.look(slot).wallMaterial, 14)
end

-- 모두 멎는다.
function moments.hush(_slot, _at)
	Kit.sound("toyCreak", 0.45, 0.6)
end

-- 벽을 뚫고 튀어나온다.
function moments.out(slot, at, light)
	local p = at.Position
	Kit.sound("toyBoom", 0.8, 0.9)
	Kit.sound("toyHiss", 2.6, 0.7)
	Kit.shake(0.9)
	Kit.dust(p + Vector3.new(0, 5, 2), 16, 9)
	if light then
		Kit.sparkle(p + Vector3.new(0, 7, 4), LAMP, 16)
		fly(0.2, true)
		Kit.puff(slot, p + Vector3.new(0, 14, -1), 15, FIRE, true)
	end
	Kit.shower(p + Vector3.new(0, 10, 2), 8, 4, Kit.look(slot).wall, Kit.look(slot).wallMaterial, 38)
	for n = -1, if few then -1 else 1, 2 do
		steam(slot, p + Vector3.new(n * 8, 17 + n * 2, -1), 11, STEAM) -- 기차보다 위와 뒤에서 피어오른다
	end
end

-- 벽 칸 하나가 뜯겨 줄에 붙는다. power 는 몇 번째 객차인가(0~1).
function moments.link(slot, at, _light, power)
	local p = at.Position
	Kit.sound("toyThud", 0.8 + power * 0.6, 0.55)
	Kit.sound("toyClang", 1.2 + power * 0.5, 0.25)
	Kit.shake(0.2)
	Kit.dust(p, 4, 6)
	Kit.shower(p + Vector3.new(0, 0, 2), if few then 1 else 3, 3, Kit.look(slot).wall, Kit.look(slot).wallMaterial, 24)
end

-- 칙칙폭폭 한 박자. power 는 몇 번째인가(0~1). 갈수록 높아진다.
function moments.chug(slot, at, _light, power)
	Kit.sound("toyPop", 0.9 + power * 0.6, 0.35)
	Kit.sound("toyHiss", 1.9 + power * 0.5, 0.25)
	if not few or power > 0.3 then
		steam(slot, (at * CFrame.new(0, 19, -3)).Position, 9 + power * 3, if power < 0.5 then STEAM else SMOKE:Lerp(WHITE, 0.5))
	end
	Kit.dust(at.Position, 4, 5)
end

-- 코를 박았다.
function moments.crash(slot, at)
	local p = at.Position
	Kit.sound("toyClang", 0.5, 0.9)
	Kit.sound("toyCrash", 0.7, 0.7)
	Kit.shake(0.8)
	Kit.dust(p, 14, 9)
	steam(slot, p + Vector3.new(0, 2, -5), 9, rgb(206, 188, 170))
end

-- 객차 하나가 튀어 오른다.
function moments.bump(_slot, at, _light, power)
	Kit.sound("toyThud", 0.9 + power * 0.4, 0.5)
	Kit.dust(at.Position, 5, 6)
end

-- 보일러가 터진다. 가장 크다.
function moments.boom(slot, at, light)
	local p = at.Position
	local middle = Layout.stageX(slot)
	local out = if p.X < middle then -1 else 1
	Kit.sound("toyBoom", 0.55, 1)
	Kit.sound("toyCrash", 0.5, 0.8)
	Kit.shake(1.1)
	Kit.dust(p, 20, 10)
	-- 김과 불덩이는 조각보다 뒤에서 피어오른다. 튀어 오르는 것을 가리지 않는다.
	steam(slot, p + Vector3.new(-out * 7, 9, -7), 9, STEAM, 0.04)
	steam(slot, p + Vector3.new(out * 7, 11, -8), 9, STEAM, 0.08)
	steam(slot, p + Vector3.new(0, 17, -8), 8, SMOKE:Lerp(WHITE, 0.55), 0.14)
	if light then
		Kit.sparkle(p + Vector3.new(0, 7, 3), LAMP, 26)
		fly(0.2, true)
		Kit.puff(slot, p + Vector3.new(0, 7, -4), 12, FIRE, true)
	end
	local function toss(
		shape: Enum.PartType?,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		x: number,
		z: number,
		rise: number,
		rest: CFrame
	)
		local grown = Kit.grown(size)
		local low = math.min(grown.X, grown.Y, grown.Z)
		throw(slot, {
			shape = shape,
			size = grown,
			color = color,
			material = material,
			from = p + Vector3.new(Kit.spread(3), 7, 2),
			to = yard(slot, out, (p.X - middle) * out + x, low * 0.5, z, grown.X / 2),
			rest = rest,
			rise = rise,
			spin = 9 + math.random() * 8,
		})
	end
	local near = p.Z - WALL_Z
	-- 보일러(무더기의 맨 앞에 눕는다), 놋쇠 테, 굴뚝, 운전실, 등, 바퀴 둘
	toss(ROD, Vector3.new(9, 9.5, 9.5), RED, METAL, 3, 26, 40, CFrame.Angles(0, 0.45, 0.12))
	toss(ROD, Vector3.new(1.4, 11, 11), BRASS, METAL, -3, near - 7, 56, CFrame.Angles(0.2, 0.9, 1.15))
	toss(ROD, Vector3.new(6, 3.4, 3.4), BLACK, METAL, 2, near - 1, 64, CFrame.Angles(0, -0.7, 0.1))
	toss(BLOCK, Vector3.new(9, 9, 6), CAB, METAL, 8, math.max(near - 13, 15), 46, CFrame.Angles(0.5, 0.7, 0.3))
	toss(nil, Vector3.new(4.4, 4.4, 4.4), LAMP, NEON, -4, near, 48, CFrame.identity)
	toss(ROD, Vector3.new(1.6, 6, 6), BLACK, METAL, 5, near + 1, 42, CFrame.Angles(0, 0.4, 1.35))
	toss(ROD, Vector3.new(1.6, 6, 6), BRASS, METAL, 12, near - 9, 52, CFrame.Angles(0.3, 1.2, 0.2))
	Kit.shower(p + Vector3.new(0, 8, -6), 6, 2.2, RED, METAL, 24)
	Kit.shower(p + Vector3.new(0, 8, -7), 4, 1.8, COPPER, METAL, 22)
	Kit.shower(p + Vector3.new(0, 9, -7), 6, 3.4, Kit.look(slot).wall, Kit.look(slot).wallMaterial, 25)
	-- 건너편 벽도 놀라 무너진다.
	for n = 0, 1 do
		fly(0.9, true)
		Kit.stone(slot, Vector3.new(middle - out * (21 + n * 9), 12 + n * 4, WALL_Z + 1), -out * 3, 0.05 + n * 0.07)
	end
end

----------------------------------------------------------------------------------------------------
-- 세우기

-- 벽 밖으로 얼굴을 내민 기관차. home 은 바퀴가 닿는 땅, 앞(-Z)이 마당 쪽이다.
local function engine(folder: Instance, home: CFrame): Kit.Body
	return {
		home = home,
		pieces = {
			Kit.piece(folder, "Boiler", ROD, Vector3.new(9.5, 7.6, 7.6) * K, RED, METAL, CFrame.new(0, 5.6 * K, -1 * K) * AHEAD),
			Kit.piece(folder, "Rim", ROD, Vector3.new(1, 8, 8) * K, BRASS, METAL, CFrame.new(0, 5.6 * K, -5.5 * K) * AHEAD),
			Kit.piece(folder, "Face", ROD, Vector3.new(1, 6.8, 6.8) * K, BLACK, METAL, CFrame.new(0, 5.6 * K, -6 * K) * AHEAD),
			Kit.piece(folder, "Lamp", ROD, Vector3.new(1.4, 3.6, 3.6) * K, DIM, PLASTIC, CFrame.new(0, 6.2 * K, -6.6 * K) * AHEAD),
			Kit.piece(folder, "Stack", ROD, Vector3.new(4.5, 2.7, 2.7) * K, BLACK, METAL, CFrame.new(0, 11 * K, -3.4 * K) * UP),
			Kit.piece(folder, "StackTop", ROD, Vector3.new(1.3, 4.2, 4.2) * K, BRASS, METAL, CFrame.new(0, 13.4 * K, -3.4 * K) * UP),
			Kit.piece(folder, "Guard", WEDGE, Vector3.new(8, 2.8, 2.6) * K, CAB, METAL, CFrame.new(0, 1.7 * K, -6.6 * K)),
		},
	}
end

-- 벽 칸 밑의 바퀴 셋과 그 위를 지나는 구리 관. 벽에 기차가 박혀 있는 것으로 보인다.
local function rail(folder: Instance, x: number, side: number): Kit.Body
	local pieces = {
		Kit.piece(folder, "Pipe", ROD, Vector3.new(11, 1.8, 1.8), COPPER, METAL, CFrame.new(side * 10.2, 10.8, 0.6)),
	}
	for n = 0, 1 do
		table.insert(
			pieces,
			Kit.piece(folder, "Wheel", ROD, Vector3.new(1.4, 5, 5), BLACK, METAL, CFrame.new(side * (8.4 + n * 5.6), 2.7, 0.8) * AHEAD)
		)
	end
	return { home = CFrame.new(x + side * NOSE_X, 0, WALL_Z), pieces = pieces }
end

-- 김을 뿜는 이음매. 관 위와 기관차 옆.
local SEAMS = {
	Vector3.new(16, 11, 2),
	Vector3.new(7, 9, 3),
	Vector3.new(11.5, 3, 3),
	Vector3.new(19, 6, 3),
	Vector3.new(13, 13, 2),
	Vector3.new(5, 15, 3),
}
local function seam(toy: Kit.Toy, side: number, turn: number): CFrame
	local at = SEAMS[turn % #SEAMS + 1]
	return CFrame.new(toy.x + side * (NOSE_X + at.X), at.Y, WALL_Z + at.Z)
end

-- 부푼 벽 칸. 기차에 가까운 것은 객차가 되고, 나머지(loose)는 위에 걸려 있다가 탈선할 때 쏟아진다.
type Car = { index: number, home: CFrame, size: Vector3, color: Color3, thrown: boolean, loose: boolean }

local BELLY = Vector3.new(28, 16, 0) -- 부푸는 배의 가운데

local function couple(toy: Kit.Toy): { Car }
	local cars: { Car } = {}
	local point = toy.point
	local high = point ~= nil and point.Y > 17
	local near = Vector3.new(toy.x + toy.side * NOSE_X, if high then 12 else 4, WALL_Z)
	local most = CARS + (if high then 3 else 2)
	for order, cell in Kit.take(toy, toy.x + toy.side * 16, toy.x + toy.side * 40, 0, if high then 42 else 32, near, most) do
		local index = Kit.lift(toy, cell)
		table.insert(cars, { index = index, home = cell.cf, size = cell.size, color = cell.color, thrown = false, loose = order > CARS })
	end
	return cars
end

-- 튀어나올 때 기관차에 운전실과 바퀴를 단다.
local function fit(train: Kit.Body)
	local folder = train.pieces[1].part.Parent :: Instance
	table.insert(train.pieces, Kit.piece(folder, "Cab", BLOCK, Vector3.new(8.6, 8.8, 5.4) * K, CAB, METAL, CFrame.new(0, 6.8 * K, 6 * K)))
	for n = 0, 1 do
		local at = CFrame.new(0, 2.4 * K, (n * 6.6 - 1.6) * K)
		table.insert(train.pieces, Kit.piece(folder, "Axle", ROD, Vector3.new(9.4, 4.8, 4.8) * K, BLACK, METAL, at))
	end
end

-- 벽 칸이 길에 오르면 창과 바퀴가 달려 객차가 된다.
local function dress(body: Kit.Body, order: number)
	local folder = body.pieces[1].part.Parent :: Instance
	local pane = Vector3.new(LONG * 0.74, 2.6, DEEP + 0.4)
	table.insert(body.pieces, Kit.piece(folder, "Pane", BLOCK, pane, PANE, NEON, CFrame.new(0, 1.4, 0)))
	if order == CARS then
		return
	end
	local axle = Vector3.new(DEEP + 1.4, 4.6, 4.6)
	table.insert(body.pieces, Kit.piece(folder, "Axle", ROD, axle, BLACK, METAL, CFrame.new(0, -TALL / 2, 0) * AHEAD))
end

----------------------------------------------------------------------------------------------------

-- 객차 하나가 튀어 올라 벽돌 덩이로 떨어진다. 자리는 { 부딪힌 곳에서 바깥쪽으로, 포개진 층, 벽에서 앞으로 }.
local PILE = {
	Vector3.new(-6, 0, 21),
	Vector3.new(8, 0, 20),
	Vector3.new(0, 0, 14),
	Vector3.new(4, 1, 17),
	Vector3.new(11, 0, 15),
}
local function spill(toy: Kit.Toy, car: Car, order: number, hit: Vector3, crowded: boolean)
	car.thrown = true
	local part = toy.bodies[car.index].pieces[1].part
	local at = part.CFrame
	local pile = PILE[(order - 1) % #PILE + 1]
	local halves = if order % 2 == 0 or order == 3 and not few or order == 1 and not crowded then 2 else 1 -- 두 동강 난다
	local size = Kit.grown(Vector3.new(part.Size.X / halves, part.Size.Y, part.Size.Z) * 1.3)
	for half = 1, halves do
		local away = (half - 1) * 7
		local x = (hit.X - toy.x) * toy.side + pile.X + away
		throw(toy.slot, {
			shape = BLOCK,
			size = size,
			color = car.color,
			material = part.Material,
			from = at.Position + Vector3.new(0, half * 2, 0),
			to = yard(toy.slot, toy.side, x, size.Z * (0.45 + pile.Y * 0.8), pile.Z - away * 0.7, size.X / 2),
			rest = CFrame.Angles((if order % 2 == 0 then 0.5 else 1.57) + Kit.spread(0.25), Kit.spread(0.9), Kit.spread(0.35)),
			rise = 46 + math.random() * 16,
			spin = 6 + math.random() * 5,
			hop = 0.24,
		})
	end
	Kit.moment(toy, "bump", CFrame.new(at.Position), false, order / CARS)
	Kit.park(toy, car.index)
end

-- 위에 걸려 있던 벽 한 장이 앞으로 넘어와 통째로 떨어진다.
local function topple(toy: Kit.Toy, car: Car, turn: number)
	car.thrown = true
	local part = toy.bodies[car.index].pieces[1].part
	local at = part.Position
	throw(toy.slot, {
		shape = BLOCK,
		size = car.size,
		color = car.color,
		material = part.Material,
		from = at,
		to = yard(toy.slot, toy.side, (at.X - toy.x) * toy.side, car.size.Z * 0.5, 9 + turn * 4, car.size.X / 2),
		rest = CFrame.Angles(1.57 + Kit.spread(0.2), Kit.spread(0.4), 0),
		rise = 8 + turn * 5,
		spin = 3,
		hop = 0.2,
	})
	Kit.shower(at, if few then 1 else 3, 3, car.color, part.Material, 20)
	Kit.park(toy, car.index)
end

-- 관과 바퀴가 튕겨 나간다.
local function scatter(toy: Kit.Toy, index: number, most: number)
	local body = toy.bodies[index]
	for turn, piece in body.pieces do
		if turn > most then
			break
		end
		local part = piece.part
		local at = part.Position
		throw(toy.slot, {
			shape = ROD,
			size = part.Size,
			color = part.Color,
			material = METAL,
			from = at,
			to = yard(
				toy.slot,
				if at.X < toy.x then -1 else 1,
				math.abs(at.X - toy.x) + Kit.spread(4),
				0.9,
				6 + math.random() * 5,
				part.Size.X / 2
			),
			rest = if turn == 1 then CFrame.Angles(0, Kit.spread(0.5), 0) else CFrame.Angles(0, Kit.spread(1), 1.4),
			rise = 26 + math.random() * 14,
			spin = 12,
		})
	end
end

local LEAP = 20 -- 튀어나오는 순간에 단숨에 가는 거리
local BACK = CFrame.new(0, 0, 10) -- 건너편 기관차가 벽 속으로 숨는 거리
local FIRST, GAP = 7.6 * K + LONG / 2 + 0.6, LONG + 0.6 -- 기관차에서 첫 객차까지, 객차와 객차 사이

-- 조짐: 점점 세게 떨며 부풀다가, 훅 빨려 들어가 멎는다.
local function strain(toy: Kit.Toy, train: Kit.Body, rig: Kit.Body, cars: { Car })
	local age = toy.age
	local grow = math.min(1, age / HUSH) ^ 2
	local hold = Kit.share(toy, HUSH, HUSH + 0.06)
	local shake = grow * (1 - hold)
	local beat = age * 60
	local push = grow * 3.4 * (1 - hold) - hold * 1.2
	Kit.place(train, train.home * CFrame.new(math.sin(beat) * 0.25 * shake, math.abs(math.sin(beat * 0.7)) * 0.7 * shake, -push))
	Kit.place(rig, rig.home * CFrame.new(0, math.sin(beat * 1.3) * 0.3 * shake, push * 0.8))
	-- 보일러가 눈에 띄게 부풀었다가 홀쭉해진다.
	local wide = (8.7 + 2 * grow * (1 - hold) + math.sin(beat * 0.5) * 0.4 * shake - 1 * hold) * K
	train.pieces[1].part.Size = Vector3.new(9.5 * K, wide, wide)
	-- 벽 칸은 쿵, 쿵, 쿵 세 번에 나누어 배처럼 불룩 나오며 벌어진다. 그 틈으로 달아오른 속이 비친다.
	local part = Kit.share(toy, SWELL, HUSH - 0.06) * 3
	local beats = math.min(2, math.floor(part))
	local swell = (beats + 1 - (1 - math.min(1, (part - beats) * 1.8)) ^ 2) / 3 * (1 - hold)
	local glow: Kit.Body? = toy.memo.glow
	if glow then
		Kit.place(glow, glow.home * CFrame.new(0, 0, swell * 3.5))
	end
	for order, car in cars do
		local from = car.home.Position - Vector3.new(toy.x + toy.side * BELLY.X, BELLY.Y, 0)
		local wave = math.sin(beat * 0.8 + order * 2) * shake
		local body = toy.bodies[car.index]
		local cell = body.pieces[1].part
		cell.Size = car.size * (1 - 0.06 * swell)
		cell.Color = car.color:Lerp(HOT, 0.3 * swell)
		local near = 1 - math.min(1, (from.X * from.X + from.Y * from.Y) / 400)
		Kit.place(
			body,
			car.home
				* CFrame.new(from.X * 0.25 * swell, math.max(0, from.Y * 0.25 * swell), swell * (4.5 + 4 * near) + hold * 0.8 + wave * 0.3)
				* CFrame.Angles(-from.Y * 0.018 * swell + wave * 0.04, from.X * 0.022 * swell + wave * 0.06, wave * 0.03)
		)
	end
end

local function step(toy: Kit.Toy): boolean
	local memo, age, side = toy.memo, toy.age, toy.side
	local mine = if side < 0 then 1 else 2
	local other = 3 - mine
	now, carried = age, 0
	for index, body in toy.bodies do
		carried += if toy.gone[index] or index == other + 2 then 0 else #body.pieces
	end
	local train, rig = toy.bodies[mine], toy.bodies[mine + 2]
	local way = WAYS[toy.round % #WAYS + 1]
	local hit = OUT + way.ride
	local blow = hit + way.hang
	if Kit.due(toy, "start", 0) then
		table.clear(air)
		few = InputMode.get() == "touch"
		memo.track = track(way.points)
		Kit.moment(toy, "whistle", train.home)
	end
	local line: Track = memo.track
	for n = 0, if few then 2 else 4 do
		if Kit.due(toy, "leak" .. n, 0.1 + n * 0.13) then
			Kit.moment(toy, "leak", seam(toy, side, n + toy.round), false, n / 4)
		end
	end
	if not toy.gone[other] then
		-- 건너편 기관차는 깜짝 놀라 벽 속으로 숨는다.
		local away = Kit.share(toy, 0.02, 0.24)
		if away >= 1 then
			Kit.park(toy, other)
		else
			Kit.place(toy.bodies[other], toy.bodies[other].home * CFrame.identity:Lerp(BACK, away * away))
		end
	end
	if Kit.due(toy, "swell", SWELL) then
		memo.cars = couple(toy)
		local plate = Kit.piece(train.pieces[1].part.Parent :: Instance, "Glow", BLOCK, Vector3.new(25, 30, 0.6), GLOW, NEON)
		memo.glow = { home = CFrame.new(toy.x + side * BELLY.X, 15.4, WALL_Z - 0.9), pieces = { plate } }
		table.insert(toy.bodies, memo.glow)
		carried += 30 -- 떼어 낸 프레임에는 그것만으로 꽉 찬다. 김은 쉰다
	end
	local cars: { Car } = memo.cars or {}
	for n = 0, 2 do
		if Kit.due(toy, "heave" .. n, SWELL + n * (HUSH - 0.06 - SWELL) / 3) then
			Kit.moment(toy, "heave", CFrame.new(toy.x + side * (19 + n * 8), 20 - n * 5, WALL_Z + 3), false, n / 2)
		end
	end
	if age < OUT then
		if Kit.due(toy, "hush", HUSH) then
			Kit.moment(toy, "hush", train.home)
			memo.glow.pieces[1].part.Material, memo.glow.pieces[1].part.Color = METAL, BLACK -- 불빛도 함께 꺼진다
		end
		strain(toy, train, rig, if carried > 30 then {} else cars)
		return false
	end
	if Kit.due(toy, "out", OUT) then
		Kit.moment(toy, "out", CFrame.new(train.home.Position), true)
		if not few then
			scatter(toy, mine + 2, 1)
		end
		Kit.park(toy, mine + 2)
		fit(train)
		Kit.park(toy, table.find(toy.bodies, memo.glow) :: number)
	end

	-- 칙칙폭폭: 한 박자마다 울컥 나아간다.
	local along = math.min(1, (age - OUT) / way.ride)
	local pull = 2 * math.pi * way.beats
	local leap = LEAP * (1 - math.exp(-along * 14)) -- 튀어나오는 순간이 가장 빠르다
	local far = leap + (line.long - LEAP) * (along ^ 1.2 - math.sin(along * pull) / pull * 0.7)
	for n = 1, way.beats - 1 do
		if Kit.due(toy, "chug" .. n, OUT + way.ride * n / way.beats) then
			Kit.moment(toy, "chug", ride(toy, line, far, 4, way), false, n / way.beats)
		end
	end
	local nose = ride(toy, line, far, 4, way)
	if age >= hit then
		if Kit.due(toy, "crash", hit) then
			Kit.moment(toy, "crash", nose)
			Kit.chip(toy, Vector3.new(toy.x + side * 36, 30, WALL_Z), 2)
		end
		-- 코를 박고 꼬리가 들린 채 잠깐 버틴다.
		local tip = Kit.share(toy, hit, hit + 0.16)
		local up = tip * (2 - tip)
		local lift = math.sin((age - hit) * 50) * 0.05 * up
		nose = nose * CFrame.new(0, 0, -7 * K) * CFrame.Angles(-way.dig * up + lift, 0, side * 0.3 * up) * CFrame.new(0, 0, 7 * K)
		far += (age - hit) * 90
	end
	if age < blow then
		Kit.place(train, nose)
	end
	for order, car in cars do
		if car.thrown then
			continue
		end
		local body = toy.bodies[car.index]
		local part = body.pieces[1].part
		if car.loose then
			-- 받칠 것이 없어진 벽이 흔들흔들 걸려 있다가, 탈선하는 충격에 쏟아진다.
			local turn = order - #cars + 2
			if age >= hit + 0.04 + turn * 0.06 then
				topple(toy, car, turn)
				continue
			end
			local lean = Kit.share(toy, OUT, hit)
			part.Size, part.Color = car.size, car.color
			Kit.place(
				body,
				car.home
					* CFrame.new(0, -lean * 1.5, 1 + lean * 2)
					* CFrame.Angles(lean * 0.16 + math.sin(age * 40 + order) * 0.02, 0, math.sin(age * 31 + order * 2) * 0.03)
			)
			continue
		end
		if age >= hit + 0.1 + (order - 1) * 0.05 or age >= blow then
			spill(toy, car, order, nose.Position, few or #cars > CARS + 2)
			continue
		end
		-- 제자리에서 떨다가 차례가 오면 뜯겨 나와 구멍 앞에서 줄에 붙는다.
		local s = math.min(far - FIRST - (order - 1) * GAP, line.long - 5)
		local ease = math.clamp((s + GAP) / GAP, 0, 1)
		ease = ease * ease * (3 - 2 * ease)
		if s > -GAP and Kit.due(toy, "link" .. order, OUT) then
			Kit.moment(toy, "link", CFrame.new(car.home.Position), false, order / CARS)
			dress(body, order)
		end
		part.Size = car.size:Lerp(Vector3.new(LONG, TALL, DEEP), ease)
		part.Color = car.color:Lerp(RED, 0.45 * ease)
		local wave = math.sin(age * 50 + order * 2) * (1 - ease)
		local from = car.home * CFrame.new(0, 0, 1.5 + wave * 0.3) * CFrame.Angles(wave * 0.04, 0, wave * 0.03)
		local spot = ride(toy, line, s, 3.5, way) * CFrame.new(0, TALL / 2 + 2.2, 0) * CFrame.Angles(0, -side * math.pi / 2, 0)
		Kit.place(body, CFrame.new(0, 0, math.sin(ease * math.pi) * 5) * from:Lerp(spot, ease))
	end
	if age < blow then
		return false
	end
	carried = 8 -- 이어서 튈 기관차 조각
	scatter(toy, other + 2, 2)
	Kit.chip(toy, Vector3.new(toy.x + side * 30, 40, WALL_Z), 1) -- 몇 칸은 남긴다. 다 없어지면 벽 속도 함께 사라진다
	Kit.chip(toy, Vector3.new(toy.x - side * NOSE_X, 8, WALL_Z), if few then 2 else 4)
	Kit.moment(toy, "boom", CFrame.new(nose.Position.X, 0, nose.Position.Z), true)
	return true
end

local Toy: Kit.Def = {
	omen = "whistle",
	finish = "boom",
	needs = 6,
	after = 2.5, -- 보일러가 터지는 것을 다 보고 나서
	hides = function(part)
		return part.Name == "SignalPost" or part.Name == "SignalLamp" or part.Name == "SignalArm"
	end,
	make = function(toy, folder)
		local function home(side: number): CFrame
			local at = Vector3.new(toy.x + side * NOSE_X, 0, WALL_Z - 1.5)
			return CFrame.lookAt(at, at + Vector3.zAxis)
		end
		return { engine(folder, home(-1)), engine(folder, home(1)), rail(folder, toy.x, -1), rail(folder, toy.x, 1) }
	end,
	-- 찰수록 보일러와 관이 달아오르고 굵어지고, 등이 켜지고, 이음매에서 김이 샌다.
	fill = function(toy, share)
		for index = 1, 2 do
			for _, piece in toy.bodies[index].pieces do
				local part = piece.part
				if part.Name == "Boiler" then
					local wide = (7.6 + share * 1.1) * K
					part.Size = Vector3.new(9.5 * K, wide, wide)
					part.Color = RED:Lerp(HOT, share * 0.6)
				elseif part.Name == "Lamp" then
					part.Color = DIM:Lerp(LAMP, share)
					part.Material = if share > 0.3 then NEON else PLASTIC
				end
			end
			local pipe = toy.bodies[index + 2].pieces[1].part
			pipe.Color = COPPER:Lerp(GLOW, share)
			pipe.Material = if share > 0.8 then NEON else METAL
			pipe.Size = Vector3.new(11, 1.8 + share * 0.9, 1.8 + share * 0.9)
		end
		if share > 0 and share < 1 and not Kit.calm() then
			local turn = math.floor(share * 8 + 0.5)
			Kit.sound("toyHiss", 1.5 + share * 0.5, 0.2)
			Kit.puff(toy.slot, seam(toy, if turn % 2 == 0 then 1 else -1, turn).Position, 5 + share * 3, STEAM, false)
		end
	end,
	-- 들썩일 때는 콧김을 뿜듯 두 번 앞으로 내민다.
	stand = function(toy, tease, jolt, fill)
		local out = math.abs(math.sin(tease * math.pi * 2)) * 1.6 + jolt * math.abs(math.sin(jolt * 18)) * 1.2
		for index, body in toy.bodies do
			if index <= 2 then
				Kit.place(body, body.home * CFrame.new(0, out * 0.25, -out - fill * 0.8))
			else
				Kit.place(body, body.home * CFrame.new(0, out * 0.2, out * 0.2 + fill * 0.4))
			end
		end
	end,
	hit = function(toy, point, fill)
		Kit.sound("toyClang", 1.1 + fill * 0.5, 0.35)
		Kit.sound("toyHiss", 1.8 + fill * 0.6, 0.3)
		Kit.shower(point, 2, 1.2, BRASS, METAL, 14)
		Kit.puff(toy.slot, point + Vector3.new(0, 1, 2), 4 + fill * 2, STEAM, false)
	end,
	step = step,
	wreck = function(toy)
		for side = -1, 1, 2 do
			Kit.chip(toy, Vector3.new(toy.x + side * NOSE_X, 8, WALL_Z), 7)
		end
	end,
	moments = moments,
}

return Toy
