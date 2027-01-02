--!strict
-- 8번 성의 장치: 붉은 끈에 묶인 솜사탕 구름 여덟(양쪽에 넷씩).
--   끈이 끊기면 구름마다 벽 칸을 하나씩 물고 떠올라 둥실 매달렸다가, 하나씩 퐁퐁 터지며 칸과 솜뭉치를 마당에 쏟는다.
--   조짐: 구름이 부풀며 세 번 끌어당긴다 → 숨: 쪼그라들어 멈춘다 → 끈이 끊긴다 → 퐁퐁퐁 → 마지막 하나가 크게.
--   구름은 둥글고 터지는 모습은 뾰족하다. 터지는 순간 구름의 두 덩이가 별 모양 판으로 바뀌어 확 벌어진다.
--   볼 때마다: 맞은 구름부터 물결로 / 큰 바퀴로 돌면서 좌우 번갈아 / 한쪽은 다다닥, 건너편은 한 덩이로 뭉쳐 한 번에.

local Layout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Layout"))
local Kit = require(script.Parent:WaitForChild("ToyKit"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local WHITE, RED = Color3.new(1, 1, 1), rgb(206, 44, 36)
local TINTS = { rgb(255, 128, 176), rgb(255, 196, 96), rgb(112, 214, 190), rgb(176, 136, 250) }
local PLASTIC, FABRIC = Enum.Material.SmoothPlastic, Enum.Material.Fabric
local BALL, BLOCK, ROD = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder

local COUNT = 8 -- 구름 수. 1~4 는 왼쪽, 5~8 은 오른쪽
local SPOTS = { { 24, 14 }, { 34.2, 12.5 }, { 25, 26 }, { 35, 24.5 } } -- 성 가운데에서 옆으로, 땅에서 위로
local FRONT = 2.2 -- 구름 가운데가 벽 앞면에서 나온 정도

-- 터지는 때. 큰 한 방이면 짧은 쪽을 쓴다: 마지막 구름이 터지자마자 벽 줄과 탑이 무너진다(장치가 터지고 1.2초).
type Times = {
	tugs: { number }, -- 끌어당기는 때
	hush: number, -- 숨을 멈추는 때
	rip: number, -- 끈이 끊기는 때
	rise: number, -- 떠올라 제자리에 매달릴 때까지
	beats: { number }, -- 하나씩 터지는 때. 사이가 점점 짧아지다가 한 박자 쉬고 마지막
	rush: number, -- 세 번째 모습에서 한쪽이 다다닥 터지는 사이
	gather: number, -- 마지막 것이 부풀며 가운데로 모이는 시간
	swirl: number, -- 큰 바퀴가 도는 빠르기
}
local FULL: Times = {
	tugs = { 0.02, 0.24, 0.42 },
	hush = 0.56,
	rip = 0.7,
	rise = 0.34,
	beats = { 1.08, 1.25, 1.4, 1.53, 1.64, 1.73, 1.8, 2.02 },
	rush = 0.085,
	gather = 0.42,
	swirl = 2.6,
}
local QUICK: Times = {
	tugs = { 0.02, 0.18, 0.32 },
	hush = 0.42,
	rip = 0.52,
	rise = 0.22,
	beats = { 0.74, 0.81, 0.87, 0.92, 0.97, 1.01, 1.05, 1.16 },
	rush = 0.055,
	gather = 0.24,
	swirl = 8,
}
local FLARE = 0.17 -- 별 모양이 벌어졌다가 사라지는 시간
local STAR, STAR_LIGHT = rgb(255, 214, 64), rgb(255, 246, 196) -- 하늘빛 벽과 구름 앞에서 바로 눈에 띄는 색
-- 솜뭉치가 떨어질 자리: 성 가운데에서 옆으로, 벽에서 앞으로. 앞의 넷은 하나씩 터질 때, 뒤의 넷은 마지막에.
local BEDS = { { 29, 25 }, { 44, 22 }, { 36, 32 }, { 50, 29 }, { 37, 21 }, { 30, 33 }, { 45, 33 }, { 52, 21 } }
local STAY = Kit.rest - 6 -- 마당에 남아 있는 시간. 늦게 떨어진 것도 벽이 다시 서기 전에 비켜 준다
local SCALE = { 1, 1.12, 1.26, 1.5, 1.68, 1.88, 2 } -- 터질 때마다 올라가는 소리

local function tint(index: number): Color3
	return TINTS[(index - 1) % 4 + 1]
end

local function sideOf(index: number): number
	return if index <= COUNT / 2 then -1 else 1
end

-- 휴대전화처럼 파편의 한도가 작은가. 한도를 넘겨 튀기면 아직 떨어지는 중인 조각이 사라진다.
local function scarce(): boolean
	return DebrisPool.limits().debris < 100
end

-- 쏟아지는 벽돌의 색. 하늘빛 벽돌 사이에 금빛 띠와 짙은 속돌이 섞인다.
local function brick(slot: number, n: number): Color3
	local look = Kit.look(slot)
	return if n % 3 == 0 then look.trim elseif n % 3 == 1 then look.dark:Lerp(look.wall, 0.25) else look.wall:Lerp(WHITE, 0.35)
end

-- 구름 하나의 크기를 k 배로 한다. 옮기는 것은 부르는 쪽이 place 로 한다.
local function swell(body: Kit.Body, index: number, k: number)
	local flip = if index % 2 == 0 then -1 else 1
	local belly, bump, rope = body.pieces[1], body.pieces[2], body.pieces[3]
	belly.part.Size = Vector3.new(11, 6.6, 5.8) * k
	belly.offset = CFrame.new(0, -1.2 * k, 0)
	bump.part.Size = Vector3.new(6.8, 6.8, 5.4) * k
	bump.offset = CFrame.new(1.4 * flip * k, 1.9 * k, -0.2)
	if rope then
		rope.part.Size = Vector3.new(1.1, 7.2, 7.2) * k
		rope.offset = CFrame.new(-1.6 * flip * k, -1.1 * k, 0)
	end
end

local function make(toy: Kit.Toy, folder: Instance): { Kit.Body }
	local bodies: { Kit.Body } = {}
	for index = 1, COUNT do
		local spot, color = SPOTS[(index - 1) % 4 + 1], WHITE:Lerp(tint(index), 0.3)
		local body: Kit.Body = {
			home = CFrame.new(toy.x + sideOf(index) * spot[1], spot[2], Layout.WALL_Z + FRONT),
			pieces = {
				Kit.piece(folder, "Cloud", nil, Vector3.one, color, PLASTIC),
				Kit.piece(folder, "Cloud", nil, Vector3.one, color, PLASTIC),
				Kit.piece(folder, "Tie", ROD, Vector3.one, RED, FABRIC),
			},
		}
		swell(body, index, 0.92)
		table.insert(bodies, body)
	end
	return bodies
end

-- 찰수록 부풀고 색이 짙어진다.
local function fill(toy: Kit.Toy, share: number)
	for index = 1, COUNT do
		local body = toy.bodies[index]
		swell(body, index, 0.92 + share * 0.26)
		for n = 1, 2 do
			body.pieces[n].part.Color = WHITE:Lerp(tint(index), 0.3 + share * 0.5)
		end
		if Kit.calm() then
			Kit.place(body, body.home)
		end
	end
end

-- 놓아 달라는 듯 위로 콩콩 뜬다.
local function stand(toy: Kit.Toy, tease: number, jolt: number, full: number)
	for index, body in toy.bodies do
		local turn = math.clamp(tease * 1.5 - (index - 1) % 4 * 0.14, 0, 1)
		local up = math.sin(turn * math.pi) * (0.9 + full)
		local shiver = math.sin(jolt * 20 + index) * jolt
		Kit.place(body, body.home * CFrame.new(0, up + shiver * 0.3, 0) * CFrame.Angles(0, 0, shiver * 0.12 + up * 0.05 * sideOf(index)))
	end
end

local function hit(_toy: Kit.Toy, point: Vector3, full: number)
	Kit.sound("toyPop", 2.1 + full * 0.4, 0.3)
	Kit.shower(point, 2, 2, TINTS[1]:Lerp(WHITE, 0.4), PLASTIC, 16, BALL)
	Kit.shower(point, 1, 1.2, RED, FABRIC, 14)
end

----------------------------------------------------------------------------------------------------
-- 순간

local moments: { [string]: Kit.Moment } = {}

-- 구름이 끈을 끌어당긴다. power 는 몇 번째인가(1~3).
function moments.tug(_slot, at, _light, power)
	Kit.sound("toyKnock", 0.55 + power * 0.14, 0.45 + power * 0.1)
	Kit.sound("toyHiss", 1.1 + power * 0.25, 0.2)
	Kit.dust(at.Position, 4, 3)
end

-- 끈이 한꺼번에 끊기고 벽 칸이 뜯겨 나온다.
function moments.snap(_slot, at, light)
	Kit.sound("toyRocket", 0.7, 0.7)
	Kit.sound("toyThud", 1.1, 0.7)
	Kit.shake(0.6)
	Kit.dust(at.Position, 14, 8)
	if light then
		Kit.sparkle(at.Position, WHITE, 12)
	end
end

-- 하나가 터진다. power 는 몇 번째인가.
function moments.pop(_slot, at, _light, power)
	local note = SCALE[math.clamp(math.floor(power), 1, #SCALE)]
	Kit.sound("toyPop", 0.95 * note, 0.5)
	Kit.sound("toyRing", note, 0.4)
	Kit.shake(0.22)
	Kit.dust(at.Position, 5, 5)
end

-- 마지막이 터진다.
function moments.boom(_slot, at, light)
	Kit.sound("toyBoom", 0.72, 0.9)
	Kit.sound("toyRing", 2.4, 0.5)
	Kit.sound("toyRustle", 1.3, 0.5)
	Kit.shake(1.1)
	Kit.dust(at.Position, 18, 9)
	if light then
		Kit.sparkle(at.Position, rgb(255, 244, 214), 26)
	end
end

----------------------------------------------------------------------------------------------------
-- 터지는 모습

type Unit = {
	pop: number, -- 터지는 때
	turn: number, -- 몇 번째로 터지는가
	cell: number, -- 물고 온 벽 칸의 덩이 번호. 없으면 0
	taken: Kit.Taken?,
	gone: boolean,
	star: CFrame?, -- 터진 자리. 별 모양이 사라지면 nil
}
type Plan = {
	units: { Unit },
	times: Times,
	last: number,
	look: number,
	crowd: boolean, -- 큰 한 방이라 벽 줄과 탑이 이어서 무너진다. 파편을 아껴 그쪽에 내준다
	beat: number,
}

-- 터지는 차례를 정한다.
local function plan(toy: Kit.Toy): Plan
	local look = toy.round % 3
	local list: { number } = {}
	for index = 1, COUNT do
		table.insert(list, index)
	end
	local first = if toy.from > 0 and toy.from <= COUNT then toy.from elseif toy.side < 0 then 1 else 5
	local start = toy.bodies[first].home.Position
	local function rank(index: number): number
		local far = (toy.bodies[index].home.Position - start).Magnitude
		if look == 1 then
			-- 맞은 것부터 한 바퀴. 좌우를 오가며
			return ((index - first) % 4) * 2 + (if sideOf(index) == sideOf(first) then 0 else 1)
		end
		return far + (if sideOf(index) == sideOf(first) then 0 else 100)
	end
	table.sort(list, function(a, b): boolean
		return rank(a) < rank(b)
	end)
	local times = if toy.after then QUICK else FULL
	local beats = times.beats
	local units: { Unit } = table.create(COUNT)
	for turn, index in list do
		local at = beats[turn]
		if look == 2 then
			at = if turn <= 4 then beats[1] + (turn - 1) * times.rush else beats[COUNT]
		end
		units[index] = { pop = at, turn = turn, cell = 0, taken = nil, gone = false, star = nil }
	end
	return { units = units, times = times, last = list[COUNT], look = look, crowd = toy.after ~= nil, beat = 0 }
end

-- 떠올라 매달릴 자리. 성문 앞으로는 들어가지 않고 시작 화면을 넘지 않는다.
local function aloft(toy: Kit.Toy, now: Plan, index: number): Vector3
	local side, n, age = sideOf(index), (index - 1) % 4, toy.age
	local unit, times = now.units[index], now.times
	local past = age - times.rip
	local x, y, z
	if now.look == 1 then
		-- 큰 바퀴. 점점 빨리 돈다.
		local spun = past ^ 2 * times.swirl
		local angle = n * math.pi / 2 + 0.5 + spun * side
		x, y, z = 36 + math.cos(angle) * 12.5, 32 + math.sin(angle) * 12, 11
	else
		x = (if n % 2 == 0 then 25 else 43) + (if n > 1 then 2 else -1)
		y = (if n > 1 then 40 else 21) + (if n % 2 == 0 then 0 else 3) + past * 2
		z = 9 + n
	end
	y += math.sin(age * 5 + index * 1.7) * 0.9
	local home = Vector3.new(toy.x + side * x, y, Layout.WALL_Z + z)
	local centre = Vector3.new(toy.x + side * 34, 31, Layout.WALL_Z + 12)
	local last = times.beats[COUNT]
	if now.look == 2 and unit.turn > 4 then
		-- 건너편 넷은 한 덩이로 뭉친다.
		local along = math.clamp((age - last + times.gather * 1.6) / (times.gather * 1.2), 0, 1)
		home = home:Lerp(centre + (home - centre) * 0.4, along * along * (3 - 2 * along))
	elseif index == now.last then
		local along = math.clamp((age - last + times.gather) / (times.gather * 0.8), 0, 1)
		home = home:Lerp(centre, along * along * (3 - 2 * along))
	end
	return home
end

-- 솜뭉치 하나가 마당에 떨어져 통통 튄다. buds 가 2면 큰 봉오리에 작은 봉오리가 붙어 같은 길로 간다.
local function fluff(toy: Kit.Toy, from: Vector3, index: number, to: Vector3, wait: number, k: number, buds: number)
	local size = Kit.grown(Vector3.new(12 + math.random() * 4, 8.6, 10) * k)
	local flip = if index % 2 == 0 then -1 else 1
	local rise, stay = 14 + math.random() * 10, STAY + math.random()
	for n = 1, buds do
		local small = n == 2
		local off = if small then Vector3.new(size.X * 0.27 * flip, size.Y * 0.36, 1.5) else Vector3.zero
		Kit.throw(toy.slot, {
			size = if small then Vector3.new(size.X * 0.62, size.Y * 0.8, size.Z * 0.7) else size,
			color = tint(index):Lerp(WHITE, if small then 0.45 else 0.2),
			material = PLASTIC,
			from = from + off,
			to = Vector3.new(to.X, size.Y * 0.43, to.Z) + off,
			rest = CFrame.Angles(0, if small then 0 else 0.35 * flip, 0.08 * flip),
			rise = rise,
			spin = 0,
			hop = 0.3,
			stay = stay,
			wait = wait,
		})
	end
end

-- 작은 솜이 고리 모양으로 사방에 튄다. 성문 쪽으로 가는 것은 짧게 튄다.
local function ring(at: Vector3, color: Color3, side: number, count: number, size: number, speed: number)
	for n = 1, count do
		local angle = (n + Kit.spread(0.25)) / count * math.pi * 2 + 0.5
		local across, up = math.cos(angle), math.sin(angle)
		DebrisPool.spawn(
			CFrame.new(at + Vector3.new(across * 5, up * 5, 2)),
			Vector3.one * size,
			color,
			PLASTIC,
			Vector3.new(across * speed * (if across * side < 0 then 0.35 else 1), 14 + up * speed * 0.8, 8 + n % 3 * 5),
			BALL
		)
	end
end

-- 터진 구름의 두 덩이를 네모난 판 둘로 바꿔 엇갈린 별을 만든다. 파트를 새로 쓰지 않는다. 조각들은 그 앞에서 튄다.
local function flare(toy: Kit.Toy, now: Plan, index: number, at: Vector3, inner: boolean)
	for n, piece in toy.bodies[index].pieces do
		local mesh = piece.part:FindFirstChildOfClass("SpecialMesh")
		if mesh then
			mesh:Destroy()
		end
		piece.part.Name = "Star"
		piece.part.Color = if inner then STAR_LIGHT else STAR
		piece.offset = CFrame.new(0, 0, n * 0.2) * CFrame.Angles(0, 0, n * math.pi / 4)
	end
	now.units[index].star = CFrame.new(at + Vector3.new(0, 1, if inner then -2 else -3)) * CFrame.Angles(0, 0, Kit.spread(0.35))
end

-- 별이 확 벌어지며 옅어진다. 다 사라지면 치운다.
local function shine(toy: Kit.Toy, now: Plan, index: number)
	local unit, body = now.units[index], toy.bodies[index]
	local star = unit.star
	if not star then
		return
	end
	local along = (toy.age - unit.pop) / (if now.crowd then FLARE * 0.6 else FLARE)
	if along >= 1 then
		unit.star = nil
		Kit.park(toy, index)
		return
	end
	local wide = (0.5 + 0.5 * (1 - (1 - along) ^ 2)) * (if index ~= now.last then 24 elseif now.look == 2 then 34 else 38)
	for n = 1, 2 do
		local part = body.pieces[n].part
		part.Size = Vector3.new(wide, wide, 0.6)
		part.Transparency = along * along * 0.8
	end
	Kit.place(body, star)
end

-- 구름과 칸 하나가 터져 쏟아진다.
local function spill(toy: Kit.Toy, now: Plan, index: number, big: boolean)
	local slot, unit, side = toy.slot, now.units[index], sideOf(index)
	local at, few = aloft(toy, now, index), scarce()
	local crowd = now.crowd
	unit.gone = true
	if big and index ~= now.last and unit.turn > 5 then
		Kit.park(toy, index) -- 한 덩이로 뭉친 것은 큰 별 하나에 밝은 속별 하나다
	else
		flare(toy, now, index, at, big and index ~= now.last)
		shine(toy, now, index)
	end
	if not big then
		ring(at, tint(index):Lerp(WHITE, 0.3), side, if few then 2 elseif crowd then 3 else 5, if few then 4 else 3.2, 38)
	end
	local n = (index - 1) % 4 + 1
	local bed = Vector3.new(toy.x + side * (BEDS[n][1] + Kit.spread(2)), 0, Layout.WALL_Z + BEDS[n][2] + Kit.spread(2))
	local cell = unit.taken
	if cell then
		Kit.park(toy, unit.cell)
		local cf = CFrame.new(at - Vector3.new(0, 4, 0)) * Kit.tilt(0.4)
		local color = brick(slot, index + toy.round)
		Rubble.shatter(cf, cell.size, color, cell.material, at, Vector3.new(0, 0, -1), if few or crowd then 2 else 3, toy.x)
		-- 둘에 하나는 커다란 돌이 솜뭉치 위에 비스듬히 얹히고, 나머지는 그 앞에 눕는다.
		local heavy = n % 2 == 0
		Kit.throw(slot, {
			shape = BLOCK,
			size = Kit.grown(if heavy then Vector3.new(11, 7.6, 6) else Vector3.new(8.6, 6, 5)),
			color = brick(slot, index + toy.round + 1),
			material = cell.material,
			from = at - Vector3.new(0, 4, 0),
			to = bed + (if heavy then Vector3.new(-side * 3, 8, 2) else Vector3.new(side * 5, 2.4, 6)),
			rest = CFrame.Angles(Kit.spread(0.4), Kit.spread(0.8), side * (0.25 + math.random() * 0.3)),
			rise = 18 + math.random() * 10,
			spin = Kit.spread(9),
			stay = STAY + math.random(),
			wait = if heavy then 0.08 else 0,
		})
	end
	-- 별이 걷힐 때 작은 솜뭉치가 되어 나온다. 휴대전화의 큰 한 방에서는 벽 줄이 날아가는 순간을 비켜, 하나짜리로 나중에 내린다.
	local thin = few and crowd
	fluff(toy, at, index, bed, if thin then 0.45 else 0.1, 0.84, if thin then 1 else 2)
end

local function finale(toy: Kit.Toy, now: Plan)
	local side = sideOf(now.last)
	local centre = Vector3.new(toy.x + side * 34, 31, Layout.WALL_Z + 12)
	local few, crowd = scarce(), now.crowd
	toy.side = side -- 큰 한 방이면 마지막이 터진 쪽의 탑이 이어서 넘어간다
	for index, unit in now.units do
		if not unit.gone then
			spill(toy, now, index, true)
		end
	end
	-- 휴대전화에서는 한 번에 튀기는 수를 줄이고 크기를 키운다.
	local tiny = if now.look == 2 and few then 0 elseif few or crowd then 1 else 2
	for n = 1, 4 do
		local angle = n * math.pi / 2 + 0.6
		local way = Vector3.new(math.cos(angle), math.sin(angle), 0)
		if tiny > 0 then
			ring(centre + way * 4, TINTS[n], side, tiny, if few then 4.6 else 3.6, 46)
		end
		-- 먼저 떨어진 것이 누운 뒤에 솜뭉치가 더 내린다.
		local bed = BEDS[n + 4]
		local to = Vector3.new(toy.x + side * (bed[1] + Kit.spread(2)), 0, Layout.WALL_Z + bed[2] + Kit.spread(2))
		if not crowd or n % 2 == 0 then
			fluff(
				toy,
				centre + way * 8,
				n,
				to,
				(if crowd or now.look == 2 then 0.35 else 0.14) + n * 0.09,
				1.05,
				if few and crowd then 1 else 2
			)
		end
	end
	-- 벽돌이 사방으로 튄다. 성문 쪽으로 가는 것은 바깥으로 돌린다.
	local look = Kit.look(toy.slot)
	local count = if few then (if crowd then 3 else 4) elseif crowd then 7 else 12
	for n = 1, count do
		local angle = (n + Kit.spread(0.3)) / count * math.pi * 2
		local across = math.cos(angle)
		local push = if across * side < 0 then across * 12 else across * 42
		DebrisPool.spawn(
			CFrame.new(centre + Vector3.new(across * 7, math.sin(angle) * 6, 0)) * Kit.tilt(1),
			Kit.grown(if few then Vector3.new(7, 5, 4) else Vector3.new(5.4, 3.9, 3.2)),
			brick(toy.slot, n),
			look.wallMaterial,
			Vector3.new(push, 16 + math.sin(angle) * 26, 18 + n % 4 * 7)
		)
	end
	Kit.chip(toy, Vector3.new(centre.X, 30, Layout.WALL_Z), if few then 1 elseif crowd then 2 else 4)
	Kit.moment(toy, "boom", CFrame.new(centre), true)
end

local function step(toy: Kit.Toy): boolean
	local age = toy.age
	local now: Plan = toy.memo.plan or plan(toy)
	toy.memo.plan = now
	local times = now.times
	local rip, last = times.rip, times.beats[COUNT]
	for n, at in times.tugs do
		if Kit.due(toy, "tug" .. n, at) then
			Kit.moment(toy, "tug", CFrame.new(toy.x + toy.side * 29, 20, Layout.WALL_Z + 3), false, n)
		end
	end
	if age < rip then
		-- 당길 때마다 더 높이, 더 크게. 그러다 쪼그라들어 멈춘다.
		local up, size = 0, 1.18
		for n, at in times.tugs do
			if age >= at then
				up = math.exp(-(age - at) * 7) * math.sin(math.min(1, (age - at) / 0.1) * math.pi / 2) * (0.8 + n * 0.7)
				size = 1.18 + n * 0.1
			end
		end
		local hush = math.clamp((age - times.hush) / 0.06, 0, 1)
		for index = 1, COUNT do
			local body = toy.bodies[index]
			swell(body, index, size + up * 0.05 - hush * 0.6)
			local shake = math.sin(age * 60 + index * 2) * 0.05 * math.min(1, age / times.hush) * (1 - hush)
			Kit.place(body, body.home * CFrame.new(0, up * (1 - hush) - hush * 0.8, 0) * CFrame.Angles(0, 0, shake))
		end
		return false
	end

	if Kit.due(toy, "rip", rip) then
		for index = 1, COUNT do
			local body, side = toy.bodies[index], sideOf(index)
			local from = Kit.shed(body, "Tie")
			if from then
				Kit.shower(from.Position, 1, 2.4, RED, FABRIC, 30)
			end
			local cells = Kit.take(toy, toy.x + side * 16, toy.x + side * 41, 2, 50, body.home.Position, 1)
			local unit = now.units[index]
			if cells[1] then
				cells[1].color = cells[1].color:Lerp(WHITE, 0.35) -- 벽 앞에 떠도 묻히지 않게
				unit.taken = cells[1]
				unit.cell = Kit.lift(toy, cells[1])
				-- 뜯긴 구멍에서 벽돌이 먼저 쏟아진다.
				local hole = cells[1].cf.Position + Vector3.new(0, 0, 3)
				Kit.shower(hole, if scarce() or now.crowd then 1 else 2, 3.4, brick(toy.slot, index), cells[1].material, 18)
			end
		end
		for _, x in { -28, 28 } do
			Kit.puff(toy.slot, Vector3.new(toy.x + x, 18, Layout.WALL_Z + 1), 12, rgb(236, 242, 255), false)
		end
		Kit.moment(toy, "snap", CFrame.new(toy.x + toy.side * 29, 20, Layout.WALL_Z + 4), true)
		return false -- 칸을 빼낸 프레임에는 또 옮기지 않는다
	end

	now.beat += 1
	if age >= last then
		if Kit.due(toy, "last", last) then
			finale(toy, now)
			return false
		end
		local left = false
		for index = 1, COUNT do
			shine(toy, now, index)
			left = left or now.units[index].star ~= nil
		end
		return not left
	end
	for index = 1, COUNT do
		local unit = now.units[index]
		if unit.gone then
			shine(toy, now, index)
			continue
		elseif age >= unit.pop then
			Kit.moment(toy, "pop", CFrame.new(aloft(toy, now, index)), false, unit.turn)
			spill(toy, now, index, false)
			continue
		elseif now.crowd and (now.beat + index) % 2 == 0 then
			continue -- 탑까지 넘어가는 동안에는 번갈아 옮긴다
		end
		-- 확 떠올랐다가 조금 넘쳐서 둥실 매달린다.
		local along = math.min(1, (age - rip) / times.rise)
		local ease = 1 + 2.2 * (along - 1) ^ 3 + 1.2 * (along - 1) ^ 2
		local body, side = toy.bodies[index], sideOf(index)
		local spot = aloft(toy, now, index)
		local near = math.clamp(1 - (unit.pop - age) / 0.08, 0, 1) -- 터지기 바로 앞에 확 부푼다
		local size = 1.18 + near * near * 0.6
		if unit.pop == last then
			size += math.clamp((age - last + times.gather) / times.gather, 0, 1) * (if now.look == 2 then 1 else 1.6)
		end
		swell(body, index, size)
		Kit.place(
			body,
			CFrame.new(body.home.Position:Lerp(spot + Vector3.new(0, 3.5, 1.5), ease))
				* CFrame.Angles(0, 0, math.sin(age * 4 + index) * 0.12)
		)
		if unit.taken then
			local cell = toy.bodies[unit.cell]
			local lean = CFrame.Angles(
				0.25 * along,
				math.sin(age * 2 + index) * 0.5 * along,
				side * (0.2 + math.sin(age * 3 + index * 2) * 0.18) * along
			)
			Kit.place(cell, CFrame.new(cell.home.Position:Lerp(spot - Vector3.new(0, 4.5, 0), ease)) * lean)
		end
	end
	return false
end

local function wreck(toy: Kit.Toy)
	for index = 1, COUNT do
		Kit.chip(toy, toy.bodies[index].home.Position, 1)
	end
	Kit.chip(toy, toy.bodies[if toy.side < 0 then 3 else 7].home.Position, 3)
end

local Toy: Kit.Def = {
	omen = "tug",
	finish = "boom",
	both = function()
		return true
	end,
	hides = function(part)
		return part.Name == "TorchHolder" or part.Name == "TorchFlame"
	end,
	make = make,
	fill = fill,
	stand = stand,
	hit = hit,
	step = step,
	wreck = wreck,
	moments = moments,
}

return Toy
