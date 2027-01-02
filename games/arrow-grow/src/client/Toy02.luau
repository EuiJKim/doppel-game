--!strict
-- 2번 성의 장치: 쇠사슬 두 줄에 걸린 무겁고 검은 철판 여섯.
--   한쪽 사슬이 끊긴 철판이 비스듬히 매달려 크게 물러났다가 옆 판을 친다. 맞은 판도 사슬이 끊기며 밀려 다음 판을 치고,
--   그 기세로 모두 앞으로 높이 들린다. 다 같이 반 박자 멎고, 벽을 차례로 들이받는다.
--   1번 화약통은 튀어 오르며 터지고, 이것은 매달린 무게가 되돌아와 부순다. 연기는 적게, 쇳소리와 큰 돌과 쇳불은 많이.
--   **들이받는 아래 끝이 주황으로 달아 있다.** 푸른 잿빛 돌 사이에서 무엇이 부쉈는지가 보인다.
--   볼 때마다 들이받는 차례가 다르다: 한쪽씩 도미노, 양쪽이 마주 보고, 왼쪽 오른쪽을 오가며.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Kit = require(script.Parent:WaitForChild("ToyKit"))

local SLOT = 2
local IRON, EMBER = Color3.fromRGB(46, 48, 56), Color3.fromRGB(124, 46, 30)
local CHAIN = Color3.fromRGB(196, 202, 214)
local RED, HOT, SPARK = Color3.fromRGB(206, 44, 36), Color3.fromRGB(255, 128, 32), Color3.fromRGB(255, 226, 120)
local SMOKE = Color3.fromRGB(104, 100, 102)
local METAL, NEON, PLASTIC = Enum.Material.Metal, Enum.Material.Neon, Enum.Material.SmoothPlastic
local BLOCK, ROD = Enum.PartType.Block, Enum.PartType.Cylinder
local FACE = CFrame.Angles(0, math.pi / 2, 0) -- 원기둥의 둥근 면이 앞을 본다

local PIVOT = 19.5 -- 사슬이 걸린 높이. 철판은 여기를 가운데로 흔들린다
local REACH = 10 -- 걸린 자리에서 철판 가운데까지
local PLATE = Vector3.new(3.5, 10, 1.3)
local CORNER = Vector3.new(1.3, -5.2, 0) -- 사슬이 철판에 걸린 곳
local HOOK = 0.3 -- 두 사슬이 위에서 만나는 폭
local OUT = 0.92 -- 먼저 맞은 판이 앞으로 들리는 각. 뒤로 갈수록 조금씩 낮아 부채처럼 펼쳐진다. 더 들면 눈높이라 납작하게 보인다
local RISE = 0.3 -- 밀린 판이 그 기세로 꼭대기까지 들리는 시간
local FALL = 0.15 -- 들렸던 판이 벽까지 되돌아오는 시간
local SLANT = 0.4 -- 한쪽 사슬만 남은 판이 기운 각
local FLY, ROLL = 0.4, 0.55 -- 마지막 판이 마당까지 나는 시간과, 동전처럼 와랑와랑 도는 시간

-- 들이받는 차례. 번호는 먼저 흔들리는 쪽의 바깥이 1, 안쪽이 3, 건너편의 안쪽이 4, 바깥이 6(바깥을 맞혔거나 저절로일 때).
--   knock 은 옆 판에 맞아 사슬이 끊기는 때, slam 은 벽을 들이받는 때. hush 는 모두 꼭대기에 닿아 멎은 때다.
--   멎은 뒤 첫 판이 떨어질 때까지 0.2초 넘게 아무것도 안 움직인다.
type Look = { first: { number }, knock: { number }, slam: { number }, hush: number, last: number }
local LOOKS: { Look } = {
	-- 한쪽이 도미노로 무너지고, 그 울림에 건너편이 따라 무너진다.
	{
		first = { 1 },
		knock = { 0.34, 0.42, 0.5, 1.4, 1.46, 1.52 },
		slam = { 1.18, 1.29, 1.4, 1.98, 2.08, 2.3 },
		hush = 0.8,
		last = 6,
	},
	-- 양쪽이 마주 보고 함께 들렸다가 바깥부터 한 쌍씩.
	{
		first = { 1, 6 },
		knock = { 0.34, 0.42, 0.5, 0.5, 0.42, 0.34 },
		slam = { 1.18, 1.44, 2.06, 1.84, 1.47, 1.2 },
		hush = 0.8,
		last = 3,
	},
	-- 왼쪽 오른쪽을 오가며 점점 빠르게. 마지막 하나는 혼자 오래 매달려 있다.
	{
		first = { 1, 6 },
		knock = { 0.34, 0.42, 0.5, 0.54, 0.46, 0.38 },
		slam = { 1.22, 1.58, 1.84, 2.2, 1.72, 1.42 },
		hush = 0.84,
		last = 4,
	},
}

local moments: { [string]: Kit.Moment } = {}

local function outward(x: number): number
	return if x < Layout.stageX(SLOT) then -1 else 1
end

-- 벽 앞 마당의 자리. 성문과 보스 앞으로는 가지 않는다. 벽에 가까우면 탑 앞까지, 앞으로 나올수록 시작 화면의 폭 안으로.
local function yard(x: number, out: number, z: number, y: number): Vector3
	local middle = Layout.stageX(SLOT)
	local most = math.clamp(27 - math.max(0, z - 9) * 0.8, 17, 27)
	return Vector3.new(middle + outward(x) * math.clamp(math.abs(x - middle) + out, 12, most), y, Layout.WALL_Z + z)
end

-- 그 자리에서 바깥으로 조금 밀어낸다. 환생할수록 커지는 연기가 보스를 가리지 않게.
local function aside(at: Vector3, out: number, y: number, z: number): Vector3
	return Vector3.new(at.X + outward(at.X) * out, y, Layout.WALL_Z + z)
end

-- 튀는 사슬 고리. 달군 것은 금화로 보이지 않게 네모난 토막이다.
local function links(at: Vector3, count: number, speed: number, hot: boolean?)
	if hot then
		Kit.shower(at, count, 0.9, HOT, NEON, speed, BLOCK)
	else
		Kit.shower(at, count, 1.3, CHAIN:Lerp(Color3.new(), 0.35), METAL, speed, ROD)
	end
end

-- 달군 쇠에서 튀는 쇳불.
local function embers(at: Vector3, count: number, speed: number)
	Kit.shower(at, count, 0.55, HOT, NEON, speed, BLOCK)
end

-- 첫 사슬이 팅 끊어진다.
function moments.snap(_slot, at)
	Kit.sound("toyRing", 1.9, 0.6)
	Kit.sound("toyCreak", 0.45, 0.7)
	links(at.Position, 3, 20, true)
	Kit.dust(at.Position, 4, 3)
end

-- 판이 판을 치고, 맞은 판의 사슬도 끊긴다. power 는 몇 번째인가(0~1).
function moments.clang(_slot, at, _light, power)
	Kit.sound("toyClang", 0.5 + power * 0.35, 0.85)
	Kit.sound("toyKnock", 0.6 + power * 0.2, 0.5)
	Kit.shake(0.22)
	links(at.Position, 2, 18, true)
end

-- 모두 꼭대기에서 멎었다. 남은 사슬이 낮게 삐걱일 뿐이다.
function moments.hush()
	Kit.sound("toyCreak", 0.3, 0.6)
end

-- 들렸던 판이 벽을 들이받는다. 큰 돌이 통째로 빠져 마당으로 쏟아진다.
function moments.slam(slot, at, light, power)
	local p = at.Position
	Kit.sound("toyThud", 1 - power * 0.3, 0.6)
	Kit.sound("toyClang", 0.42 + power * 0.2, 0.85)
	Kit.shake(0.42 + power * 0.3)
	Kit.dust(p + Vector3.new(0, -4, 2), 6, 6)
	embers(p + Vector3.new(0, -3, 2), 4, 20)
	if math.floor(power * 6 + 0.5) % 2 == 1 then
		Kit.puff(slot, aside(p, 3, 1, 5), 5, SMOKE, false)
	end
	if light then
		Kit.sparkle(p + Vector3.new(0, -2, 2), SPARK, 14)
	end
end

-- 마지막 판. 벽의 윗줄까지 와르르 내려앉는다.
function moments.last(slot, at, light, _power)
	local p = at.Position
	Kit.sound("toyCrash", 0.55, 1)
	Kit.sound("toyBoom", 0.5, 0.8)
	Kit.sound("toyRing", 0.4, 0.7)
	Kit.shake(1.1)
	Kit.dust(p + Vector3.new(0, -2, 3), 16, 9)
	embers(p + Vector3.new(0, -2, 2), 9, 25)
	for _, out in { 1, 8 } do
		Kit.puff(slot, aside(p, out, 1, 6), 6, SMOKE, false, 0.05)
	end
	if light then
		Kit.sparkle(p + Vector3.new(0, 0, 2), SPARK, 24)
	end
end

-- 한쪽 판 셋이 흔들리는 차례. 바깥, 가운데, 안쪽 가운데 내가 맞힌 판의 사슬이 먼저 끊긴다. 가운데 것은 바깥으로 물러났다가 안쪽을 친다.
local ORDERS = { { 1, 2, 3 }, { 2, 3, 1 }, { 3, 2, 1 } }

-- 차례의 번호를 덩이의 번호로(덩이는 왼쪽부터 1~6).
local function bodyOf(toy: Kit.Toy, turn: number): number
	local near = turn <= 3
	local struck = if toy.side < 0 then toy.from else 7 - toy.from
	local order = ORDERS[struck] or ORDERS[1]
	local spot = order[if near then turn else 7 - turn]
	return if near == (toy.side < 0) then spot else 7 - spot
end

local function pose(body: Kit.Body, side: number, out: number)
	Kit.place(body, body.home * CFrame.Angles(-out, 0, 0) * CFrame.Angles(0, 0, side))
end

-- 쇠가 달아오른다. 가득 차면 사슬이 금방 끊어질 듯 밝다.
local function heat(toy: Kit.Toy, share: number)
	for _, body in toy.bodies do
		for _, piece in body.pieces do
			local part = piece.part
			if part.Name == "Chain" then
				part.Color = CHAIN:Lerp(HOT, share)
				part.Material = if share >= 0.75 then NEON else METAL
			elseif part.Name == "Plate" then
				part.Color = IRON:Lerp(EMBER, share * share * 0.25)
			elseif part.Name == "Boss" then
				local wide = 2.3 + share * 0.5
				part.Size = Vector3.new(0.7, wide, wide)
			end
		end
	end
end

-- 사슬 한 줄이 끊긴다. 끊긴 사슬의 파트는 달아오른 아래 끝으로 바꿔 쓴다. side 는 끊기는 쪽(-1 왼쪽, 1 오른쪽).
local function cut(body: Kit.Body, side: number): CFrame
	local piece = body.pieces[if side < 0 then 1 else 2]
	local part = piece.part
	local where = part.CFrame
	part.Name = "Edge"
	part.Size = Vector3.new(PLATE.X + 0.5, 1.7, PLATE.Z + 0.5)
	part.Color = HOT
	part.Material = NEON
	return where
end

-- 철판, 원판, 달아오른 끝을 남은 사슬(side 쪽)의 고리를 가운데로 turn 만큼 기울인다.
local function slant(body: Kit.Body, side: number, turn: number)
	local corner = CFrame.new(CORNER.X * side, CORNER.Y, 0)
	local hung = corner * CFrame.Angles(0, 0, side * turn) * corner:Inverse()
	for _, piece in body.pieces do
		local name = piece.part.Name
		if name == "Plate" then
			piece.offset = hung * CFrame.new(0, -REACH, 0)
		elseif name == "Boss" then
			piece.offset = hung * CFrame.new(0, -REACH + 0.6, 0.8) * FACE
		elseif name == "Edge" then
			piece.offset = hung * CFrame.new(0, -REACH - PLATE.Y / 2 + 0.5, 0)
		end
	end
end

-- 옆으로 흔들린 각과 기운 각. 성문 쪽으로는 달군 끝이 보스 앞으로 나오지 않을 만큼만.
local CLEAR = Config.Stages[SLOT].gateW / 2 + 0.9
local LONG = REACH + PLATE.Y / 2 -- 걸린 자리에서 아래 끝까지
local function roomy(toy: Kit.Toy, index: number, away: number): (number, number)
	local x = toy.bodies[index].home.Position.X
	if away == outward(x) then
		return SLANT, math.huge
	end
	local tilt = if index == 3 or index == 4 then SLANT / 2 else SLANT
	return tilt, math.max(0, math.abs(x - toy.x) - CLEAR - (LONG + CORNER.Y) * math.sin(tilt)) / LONG
end

-- 돌이 누울 높이. 먼저 떨어진 것 위에 얹힌다.
local function pile(toy: Kit.Toy, at: Vector3, size: Vector3): Vector3
	local heap: { Vector3 } = toy.memo.heap or {} -- x 와 z, Y 에는 그 꼭대기
	toy.memo.heap = heap
	local low = 0
	for _, one in heap do
		if math.abs(one.X - at.X) < size.X * 0.7 and math.abs(one.Z - at.Z) < size.X * 0.7 then
			low = math.max(low, one.Y)
		end
	end
	low = math.min(low, 6)
	table.insert(heap, Vector3.new(at.X, low + size.Y * 0.72, at.Z))
	return Vector3.new(at.X, low + size.Y * 0.36, at.Z)
end

-- 벽 칸을 빼내 큰 돌로 던진다. 칸마다 큰 돌 하나와 부스러기. deep 은 돌이 퍼지는 앞뒤 폭이다.
local function burst(toy: Kit.Toy, at: Vector3, most: number, deep: number)
	local cells = Kit.take(toy, at.X - 5, at.X + 5, 0, Config.Stages[SLOT].wallH, at, most)
	for index, cell in cells do
		local size = Vector3.new(math.min(6.4, cell.size.X), cell.size.Y, cell.size.Z) * (0.88 + math.random() * 0.16)
		local from = cell.cf.Position + Vector3.new(0, 0, 2)
		local far = 6 + ((index - 1) * 5 + math.random() * 7) % deep
		Kit.throw(toy.slot, {
			shape = BLOCK,
			size = size,
			color = cell.color,
			material = cell.material,
			from = from,
			to = pile(toy, yard(from.X, -2 + math.random() * 8, far, 0), size),
			rest = Kit.tilt(0.45),
			rise = 11 + math.random() * 12,
			spin = Kit.spread(8),
			hop = 0.12,
		})
		Kit.shower(from, 2, 2.2, cell.color, cell.material, 15, BLOCK)
	end
end

-- 들이받은 판이 튕겨 나와 마당에 떨어진다. 번갈아 꽂히고 눕는다.
local function drop(toy: Kit.Toy, index: number, turn: number, disc: boolean)
	local home = toy.bodies[index].home
	local stuck = turn % 2 == 1
	local from = home.Position + Vector3.new(0, -REACH, 2)
	local to = yard(from.X, 1 + Kit.spread(2), if stuck then 7 + math.random() * 4 else 13 + math.random() * 4, 3.6)
	Kit.throw(toy.slot, {
		shape = BLOCK,
		size = PLATE,
		color = IRON:Lerp(EMBER, 0.2),
		material = METAL,
		from = from,
		to = if stuck then to else pile(toy, to, Vector3.new(PLATE.X, 2, PLATE.X)),
		rest = if stuck
			then CFrame.Angles(-0.35, Kit.spread(0.5), Kit.spread(0.4))
			else CFrame.Angles(0, math.random() * 3, 0) * CFrame.Angles(-math.pi / 2 + Kit.spread(0.15), 0, 0),
		rise = 20 + math.random() * 8,
		spin = if stuck then 6.3 else -9,
		hop = if stuck then 0.06 else 0.2,
	})
	Kit.park(toy, index)
	-- 달군 끝이 부러져 튄다. 마당에서도 붉게 빛나 어느 것이 부쉈는지 남는다.
	Kit.throw(toy.slot, {
		shape = BLOCK,
		size = Vector3.new(2.6, 1.5, 1.6),
		color = HOT,
		material = NEON,
		from = from + Vector3.new(0, -4, 1),
		to = yard(from.X, Kit.spread(3), 9 + math.random() * 8, 0.6),
		rest = Kit.tilt(0.25),
		rise = 22 + math.random() * 10,
		spin = 12,
		hop = 0.2,
	})
	if not disc then
		Kit.shower(from + Vector3.new(0, 0, 1), 2, 1.8, RED, PLASTIC, 24, ROD)
		return
	end
	Kit.throw(toy.slot, {
		shape = ROD,
		size = Vector3.new(0.8, 2.9, 2.9),
		color = RED,
		material = PLASTIC,
		from = from + Vector3.new(0, 0, 1),
		to = yard(from.X, Kit.spread(3), 15 + math.random() * 4, 0.5),
		rest = CFrame.Angles(0, 0, math.pi / 2),
		rise = 26 + math.random() * 6,
		spin = 20,
		hop = 0.24,
	})
end

-- 마지막 판: 마당으로 날아가 동전처럼 와랑와랑 돌다가 눕는다. 다 누우면 true.
local LEAN = 0.55 -- 땅에 닿을 때 기운 각
local function coin(toy: Kit.Toy, index: number, age: number): boolean
	local body = toy.bodies[index]
	local from = body.home.Position + Vector3.new(0, -REACH, 0)
	local flat = yard(from.X, 1.5, 15, 0.7)
	local middle = CFrame.new(0, REACH, 0) -- 덩이의 home 은 걸린 자리다. 판의 가운데로 옮긴다
	local lie = CFrame.Angles(-math.pi / 2, 0, 0)
	local function up(lean: number): Vector3
		return flat + Vector3.new(0, math.sin(lean) * 4.6, 0)
	end
	if age < FLY then
		-- 한 바퀴 남짓 돌아, 구르기 시작하는 모습 그대로 땅에 닿는다.
		local along = age / FLY
		local spot = from:Lerp(up(LEAN), along) + Vector3.new(0, along * (1 - along) * 20, 0)
		Kit.place(body, CFrame.new(spot) * CFrame.Angles(-along * (math.pi * 2.5 - LEAN), 0, 0) * middle)
		return false
	end
	local along = math.min(1, (age - FLY) / ROLL)
	for beat, at in { 0, 0.28, 0.5, 0.67, 0.8, 0.9 } do
		if along >= at and not toy.memo["roll" .. beat] then
			toy.memo["roll" .. beat] = true
			Kit.sound("toyClang", 0.5 + beat * 0.14, 0.62 - beat * 0.07)
			if beat == 1 then
				Kit.shake(0.4)
				Kit.dust(flat, 10, 7)
				embers(flat, 3, 15)
			end
		end
	end
	local lean = LEAN * (1 - along)
	local round = along * (1 + along) * 9
	local tip = CFrame.Angles(0, round, 0) * CFrame.Angles(lean, 0, 0) * CFrame.Angles(0, -round * 0.9, 0)
	if along >= 1 then
		Kit.park(toy, index)
		Kit.throw(toy.slot, {
			shape = BLOCK,
			size = PLATE,
			color = IRON:Lerp(EMBER, 0.2),
			material = METAL,
			from = flat,
			to = flat,
			rest = tip * lie,
			rise = 0,
			spin = 0,
			hop = 0,
			stay = 13,
		})
		return true
	end
	for _, piece in body.pieces do
		if piece.part.Name == "Edge" then
			piece.part.Color = HOT:Lerp(EMBER, along) -- 식어 간다
		end
	end
	Kit.place(body, CFrame.new(up(lean)) * tip * lie * middle)
	return false
end

-- 벽을 들이받았다.
local function slam(toy: Kit.Toy, look: Look, turn: number, index: number)
	local body, last = toy.bodies[index], turn == look.last
	local at = body.home * CFrame.new(0, -REACH + 2, 0)
	-- 벽 속을 꾸미는 구멍에는 한도가 있다. 앞의 판은 한 칸씩만 빼고 큰 구멍은 마지막에 남긴다.
	burst(toy, at.Position, if last then 3 else 1, if last then 4 else 13) -- 마지막 판이 돌 자리를 비워 둔다
	if last then
		-- 윗줄이 그쪽부터 내려앉는다.
		local side, def = outward(at.X), Config.Stages[SLOT]
		Kit.sweep(toy, toy.x + side * (def.gateW / 2 + 1), toy.x + side * (def.castleW / 2 - def.towerW), def.wallH * 0.72)
		Kit.shed(body, "Chain")
		slant(body, 1, 0)
	else
		drop(toy, index, turn, look.last ~= 3 and turn % 4 == 1) -- 옮길 것이 많아 나머지 원판은 파편으로 튄다
	end
	Kit.moment(toy, if last then "last" else "slam", at, last or turn == look.first[1], turn / 6)
end

local Toy: Kit.Def = {
	omen = "snap",
	finish = "last",
	both = function()
		return true
	end,
	after = 2.4,
	hides = function(part)
		local name = part.Name
		return (name == "TorchHolder" or name == "TorchFlame" or name == "Slit" or name == "SlitFrame")
			and math.abs(part.Position.X - Layout.stageX(SLOT)) < 23
			and part.Position.Z > Layout.WALL_Z - 6
	end,
	make = function(toy, folder)
		local panel = Kit.panel(toy.slot)
		local bodies: { Kit.Body } = {}
		local gap = (panel.outer - panel.inner) / 3
		-- 고리 하나에서 두 줄이 벌어져 내려와 철판의 두 귀를 잡는다.
		local chain = Vector3.new(0.55, -CORNER.Y + 0.5, 0.55)
		local function hung(side: number): CFrame
			return CFrame.new(side * (CORNER.X + HOOK) / 2, CORNER.Y / 2, 0) * CFrame.Angles(0, 0, side * (CORNER.X - HOOK) / -CORNER.Y)
		end
		for index = 1, 6 do
			local away = if index <= 3 then -panel.outer + (index - 0.5) * gap else panel.inner + (index - 3.5) * gap
			local body: Kit.Body = {
				home = CFrame.new(toy.x + away, PIVOT, Layout.WALL_Z + 1.9),
				pieces = {
					Kit.piece(folder, "Chain", BLOCK, chain, CHAIN, METAL, hung(-1)),
					Kit.piece(folder, "Chain", BLOCK, chain, CHAIN, METAL, hung(1)),
					Kit.piece(folder, "Plate", BLOCK, PLATE, IRON, METAL),
					Kit.piece(folder, "Boss", ROD, Vector3.new(0.7, 2.3, 2.3), RED, PLASTIC),
				},
			}
			slant(body, 1, 0)
			table.insert(bodies, body)
		end
		return bodies
	end,
	fill = heat,
	-- 찰수록 앞으로 들썩이며 벌어지고, 가끔 차례로 흔들려 서로 부딪힌다.
	stand = function(toy, tease, jolt, fill)
		for index, body in toy.bodies do
			local turn = if index <= 3 then index else 7 - index
			local wave = math.sin(tease * math.pi * 3 - turn * 0.8) * math.sin(tease * math.pi)
			pose(body, wave * 0.08 + math.sin(jolt * 16 + index) * jolt * 0.1, fill * 0.05 * turn + math.abs(wave) * 0.07 + jolt * 0.07)
		end
	end,
	hit = function(_toy, point, fill)
		Kit.sound("toyClang", 0.7 + fill * 0.4, 0.45)
		links(point, 2, 16, fill >= 0.5)
	end,
	step = function(toy)
		local look = LOOKS[toy.round % 3 + 1]
		local ended = false
		for turn = 1, 6 do
			local index = bodyOf(toy, turn)
			local body, knock, hitAt = toy.bodies[index], look.knock[turn], look.slam[turn]
			if toy.age >= hitAt then
				if Kit.due(toy, turn, hitAt) then
					slam(toy, look, turn, index)
				end
				if turn == look.last then
					ended = coin(toy, index, toy.age - hitAt)
				end
				continue
			end
			-- lead 는 그쪽에서 먼저 흔들린 판. 건너편이 울림에 따라 무너질 때는 안쪽 판이다.
			local near = turn <= 3
			local lead = bodyOf(toy, if near then 1 elseif table.find(look.first, 6) then 6 else 4)
			local starts = table.find(look.first, turn) ~= nil
			local other = if index == lead then bodyOf(toy, if near then 2 else 5) else lead
			local away = if index < other then -1 else 1 -- 밀려나는 쪽
			if index == lead and not starts then
				away = outward(body.home.Position.X)
			end
			-- 첫 판은 옆 판 쪽 사슬이, 맞은 판은 맞은 쪽 사슬이 끊긴다.
			local left = away -- 남은 사슬
			if Kit.due(toy, "cut" .. turn, if starts then 0 else knock) then
				local where = cut(body, -left)
				if starts then
					Kit.moment(toy, "snap", where)
				end
			end
			if Kit.due(toy, "knock" .. turn, knock) then
				Kit.moment(toy, "clang", body.home * CFrame.new(-away * 1.7, -REACH - 1, 1), false, turn / 6)
			end
			if toy.age < knock and not starts then
				continue -- 아직 아무도 안 건드렸다
			end
			local up = Kit.share(toy, knock, knock + RISE)
			local fell = Kit.share(toy, hitAt - FALL, hitAt)
			if up >= 1 and fell <= 0 then
				-- 꼭대기에서 꼼짝 않고 멎는다. 숨을 참는 반 박자.
				if toy.memo["held" .. turn] then
					continue
				end
				toy.memo["held" .. turn] = true
			end
			if fell > 0 and Kit.due(toy, "whoosh" .. turn, 0) then
				Kit.sound("toyWhoosh", 0.55 + turn * 0.04, 0.4)
			end
			-- 끊긴 쪽이 덜컥 처진다(조금 지나쳤다가 돌아온다).
			local loose = Kit.share(toy, if starts then 0 else knock, if starts then 0.26 else knock + RISE) - 1
			local tilt, room = roomy(toy, index, away)
			slant(body, left, tilt * (1 + 2.7 * loose ^ 3 + 1.7 * loose ^ 2) * (1 - fell))
			if toy.age < knock then
				-- 크게 물러났다가 점점 빨라지며 옆 판을 친다. 옆 탑에 박히지 않게 조금 앞으로.
				local swing = math.sin((toy.age / knock) ^ 0.8 * math.pi)
				pose(body, away * swing * math.min(0.5, room), swing * 0.3)
				continue
			end
			-- 밀린 기세 그대로 앞으로 들려 멎었다가, 점점 빨라지며 벽으로 떨어진다.
			local push = math.sin(up * math.pi) * (if starts then 0.12 else 0.34) + up * 0.13
			local high = OUT - 0.13 * (if near then turn - 1 else 6 - turn)
			pose(body, away * math.min(push, room) * (1 - fell), high * (1 - (1 - up) ^ 2.2) * (1 - fell * fell))
		end
		if Kit.due(toy, "hush", look.hush) then
			Kit.moment(toy, "hush", toy.bodies[bodyOf(toy, 1)].home)
		end
		return ended
	end,
	wreck = function(toy)
		for _, body in toy.bodies do
			Kit.chip(toy, body.home.Position + Vector3.new(0, -REACH, 0), 2)
		end
	end,
	moments = moments,
}

return Toy
