--!strict
-- 7번 바닷속 성의 장치: 물이 찬 벽(둑). 양쪽 벽에 붉은 마개로 막은 구멍이 셋씩 있다.
--   찰 때마다 마개가 하나씩(맞힌 쪽은 맞힌 구멍부터) 퐁 빠지고 물줄기가 뿜는다. 가운데 구멍에는 물고기가 끼어 있다.
--   조짐(물이 부풀고 벽에 금이 번진다) → 숨(물이 뚝 그친다) → 터짐(벽 칸 절반이 물결에 실려 내 앞까지 밀려온다) → 여운(웅덩이와 팔딱이는 물고기).
--   볼 때마다 다르다: 한쪽 뒤에 건너편 / 구멍이 따다닥 터진 뒤 양쪽 함께 / 커다란 물고기가 벽을 뚫고 나온다.
--   물은 빛줄기(Beam) 폭포와 땅을 구르는 물결로 그린다. 보스 앞(가운데에서 16 안쪽)으로는 가지 않는다.

local Layout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Layout"))
local Kit = require(script.Parent:WaitForChild("ToyKit"))

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local RED, GOLD = rgb(206, 44, 36), rgb(255, 196, 84)
local DEEP, WATER, LIGHT, FOAM = rgb(24, 128, 206), rgb(44, 172, 232), rgb(132, 226, 250), rgb(244, 253, 255)
local WET = rgb(12, 36, 62) -- 젖은 벽돌은 어두워진다. 밝은 물과 갈라 보인다
local ORANGE, YELLOW, INK = rgb(255, 128, 32), rgb(255, 214, 76), rgb(24, 26, 40)

local PLASTIC, NEON, WOOD = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Wood
local BLOCK, BALL, ROD, WEDGE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local WALL = Layout.WALL_Z
local FRONT = CFrame.Angles(0, math.pi / 2, 0) -- 원기둥을 앞으로 눕힌다

-- 구멍 셋: 가운데에서 옆으로, 높이, 마개가 빠지는 찬 정도, 물줄기가 떨어지는 거리
local HOLES = {
	{ x = 24.6, y = 27, open = 0.3, far = 17 },
	{ x = 33.4, y = 18, open = 0.6, far = 14 },
	{ x = 25, y = 8, open = 0.95, far = 10 },
}
local WIDE = 10 -- 구멍 테두리의 지름
local INNER = 17 -- 이보다 안쪽에는 아무것도 눕지 않는다

-- 터지는 차례(초). 숨은 HUSH 부터 첫 터짐까지.
local HUSH = 0.84
local FIRST, SECOND = 1.06, 1.46
local LAG = 0.07 -- 칸이 먼저 튀어나오고 물이 뒤따른다
local SPLASH = 0.16 -- 폭포가 땅에 닿아 물결이 이는 때
local ROLL = 0.74 -- 물결이 다 퍼질 때까지
local RUN = 0.87 -- 폭포가 쏟아지는 시간. 벽돌보다 오래 쏟아진다
local RIDE, ALOFT = 0.9, 0.16 -- 벽돌이 물결에 실려 오는 시간, 그 가운데 막 튀어나오는 동안
local DROP = 0.26 -- 받치던 칸이 쓸려 간 뒤 위 칸이 내려앉기까지
local BEATS = { 0.02, 0.3, 0.52, 0.68 } -- 금이 번지는 때. 점점 빨라진다
local POPS = { 0, 0.11, 0.2, 0.27, 0.33, 0.38 } -- 구멍이 잇달아 터지는 때

type Jet = { wide: Beam, core: Beam }
type Wave = { body: Kit.Body, index: number, side: number, spec: Spec, at: number }
type Spec = { x: number, to: number, front: number, ball: Vector3, pool: Vector3, color: Color3, foam: { { number } } }
type Raft = {
	body: Kit.Body,
	index: number,
	cell: Kit.Taken,
	size: Vector3,
	from: Vector3,
	to: Vector3,
	rest: CFrame,
	side: number,
	rise: number,
	at: number,
}
type Fish = { body: Kit.Body, from: Vector3, to: Vector3, at: number, fly: number, high: number, size: number, turn: number }
type Fall = { a: Attachment, b: Attachment, wide: Beam, core: Beam, from: Vector3, to: Vector3, thick: number }
type Torrent = { falls: { Fall }, at: number, done: boolean }

-- 물 폭포: 벽의 { x, y } 에서 마당의 { x, z } 로 휘어 떨어지는 굵은 물줄기와 굵기
local FALLS = {
	{ 24.5, 29, 26, 27, 9 },
	{ 31, 31, 35, 33, 10 },
	{ 38, 25, 48, 27, 9 },
	{ 26, 15, 28, 20, 9 },
	{ 35, 13, 42, 24, 11 },
}

-- 마당을 밀고 오는 물결. 앞머리(front)가 앞으로 달리고 몸은 뒤로 길게 눕는다.
--   foam 은 물마루의 흰 거품 { 옆으로(반폭의 몇 배), 지름 }. 다 퍼지면 웅덩이 앞 가장자리에 남는다.
local WAVES: { Spec } = {
	{
		x = 29,
		to = 35,
		front = 57, -- 길 바로 앞까지
		ball = Vector3.new(27, 20, 18),
		pool = Vector3.new(35, 3.6, 46),
		color = WATER,
		foam = { { -0.66, 8.5 }, { -0.2, 11 }, { 0.3, 10 }, { 0.72, 8 } },
	},
	{
		x = 40,
		to = 50,
		front = 40,
		ball = Vector3.new(23, 17, 15),
		pool = Vector3.new(28, 3.2, 31),
		color = DEEP,
		foam = { { -0.3, 9 }, { 0.35, 8 } },
	},
}

-- 물결에 실려 온 벽돌이 눕는 자리 { 옆으로, 벽에서 앞으로 }. 앞으로 올수록 화면에 크게 보인다.
local BEACH = { { 25, 45 }, { 43, 41 }, { 34, 34 }, { 52, 33 }, { 24, 33 } }

-- 금: 구멍과 구멍 사이를 꺾어 잇는 토막 { x, y, x, y, 번지는 박자 }
local CRACKS = {
	{ 27, 23, 31, 24.5, 1 },
	{ 31, 24.5, 33, 22, 1 },
	{ 31, 14, 27, 15.5, 2 },
	{ 27, 15.5, 26, 12, 2 },
	{ 23, 22.5, 21, 17, 2 },
	{ 21, 17, 23.5, 12, 3 },
	{ 26, 31.5, 31, 35, 3 },
	{ 31, 35, 37, 31, 4 },
	{ 36, 22, 38.5, 28, 4 },
}

local folder: Instance? = nil
local jets: { Jet } = {}
local open: { boolean } = {} -- 마개가 빠진 구멍
local wish: { [number]: number? } = {} -- 그 쪽에서 다음에 빠질 구멍(맞힌 자리에서 가장 가까운 것)
local restless = false -- 들썩이는 중이라 한 번 더 제자리에 놓아야 한다
local ripple = 0

local function sideOf(index: number): number
	return if index <= 3 then -1 else 1
end

local function ground(toy: Kit.Toy, side: number, away: number, y: number, out: number): Vector3
	return Vector3.new(toy.x + side * away, y, WALL + out)
end

----------------------------------------------------------------------------------------------------
-- 물줄기: 구멍에서 수평으로 나와 마당으로 휘어 떨어진다. 파트를 옮기지 않고 굵기만 바꾼다.

local function along(at: Vector3, way: Vector3): CFrame
	local x = way.Unit
	return CFrame.fromMatrix(at, x, Vector3.xAxis:Cross(x).Unit)
end

-- 두 점을 포물선으로 잇는다. host 는 자리를 재는 기준.
local function bend(a: Attachment, b: Attachment, beams: { Beam }, host: CFrame, start: Vector3, finish: Vector3)
	local reach = finish - start
	local level = Vector3.new(reach.X, 0, reach.Z)
	local down = Vector3.new(reach.X / 3, reach.Y * 2 / 3, reach.Z / 3)
	local turn = host:Inverse()
	a.CFrame, b.CFrame = turn * along(start, level), turn * along(finish, down)
	for _, beam in beams do
		beam.CurveSize0, beam.CurveSize1 = level.Magnitude / 3, down.Magnitude
	end
end

local function strand(host: Part, a: Attachment, b: Attachment, color: Color3, tip: Color3, clear: number, nearer: number): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a, b
	beam.FaceCamera = true
	beam.Segments = 14
	beam.Color = ColorSequence.new(color, tip)
	beam.Transparency = NumberSequence.new(clear)
	beam.LightInfluence = 1
	beam.ZOffset = nearer
	beam.Enabled = false
	beam.Parent = host
	return beam
end

local function ends(host: Part): (Attachment, Attachment)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = host, host
	return a, b
end

local function newJet(rim: Part, home: CFrame, far: number, out: number): Jet
	local a, b = ends(rim)
	local wide, core = strand(rim, a, b, WATER, LIGHT, 0.15, 0), strand(rim, a, b, FOAM, FOAM, 0.1, 0.3)
	local start = home.Position + Vector3.new(0, -0.5, 2.5)
	bend(a, b, { wide, core }, home * FRONT, start, Vector3.new(home.X + out * 3, 0.4, WALL + far))
	return { wide = wide, core = core }
end

-- power 0 이면 그친다.
local function spout(index: number, power: number)
	local jet = jets[index]
	if not jet or not jet.wide.Parent then
		return
	end
	local on = power > 0.02
	jet.wide.Enabled, jet.core.Enabled = on, on
	jet.wide.Width0, jet.wide.Width1 = 3.2 * power, 7.5 * power
	jet.core.Width0, jet.core.Width1 = 1.2 * power, 4.2 * power
end

----------------------------------------------------------------------------------------------------
-- 물고기

-- 앞(+Z)을 보는 물고기. big 은 크기의 배, face 는 눈이 달린 쪽(카메라를 보는 쪽).
local function fishPieces(into: Instance, big: number, face: number): { Kit.Piece }
	local function one(name: string, shape: Enum.PartType?, size: Vector3, color: Color3, offset: CFrame): Kit.Piece
		return Kit.piece(into, name, shape, size * big, color, PLASTIC, CFrame.new(offset.Position * big) * offset.Rotation)
	end
	local pieces = {
		one("FishBody", nil, Vector3.new(3.4, 4.6, 7), ORANGE, CFrame.identity),
		one("FishTail", WEDGE, Vector3.new(0.9, 5, 3), YELLOW, CFrame.new(0, 0, -4.4) * CFrame.Angles(0, math.pi, 0)),
		one("FishEye", BALL, Vector3.new(1.5, 1.5, 1.5), FOAM, CFrame.new(face * 1.25, 0.7, 2)),
		one("FishEye", BALL, Vector3.new(0.9, 0.9, 0.9), INK, CFrame.new(face * 1.85, 0.75, 2.2)),
	}
	if big > 2 then
		local fin = CFrame.new(0, 2.6, -0.4) * CFrame.Angles(0, math.pi, 0)
		table.insert(pieces, one("FishFin", WEDGE, Vector3.new(0.8, 2.2, 3.4), YELLOW, fin))
	end
	return pieces
end

-- 구멍에서 튀어나와 마당에 떨어진다. 그 뒤로는 팔딱인다.
local function leap(toy: Kit.Toy, side: number, size: number, land: Vector3, high: number, fly: number)
	local body: Kit.Body = {
		home = CFrame.new(toy.x + side * HOLES[2].x, HOLES[2].y, WALL + 4),
		pieces = fishPieces(folder :: Instance, size, -side),
	}
	table.insert(toy.bodies, body)
	local list = toy.memo.fish or {}
	toy.memo.fish = list
	table.insert(list, {
		body = body,
		from = body.home.Position,
		to = land,
		at = toy.age,
		fly = fly,
		high = high,
		size = size,
		turn = side * (if side > 0 then 1.1 else 1.3),
	})
	Kit.sound("toyWhoosh", 1.5 - size * 0.25, 0.5)
end

-- 땅에 철퍼덕.
local function flop(at: Vector3, size: number)
	Kit.sound("toyKnock", 1.7 - size * 0.35, 0.5)
	Kit.shower(at, 4, 1.3, FOAM, PLASTIC, 18, BALL)
	if size > 2 then
		Kit.shake(0.6)
	end
end

-- 옆모습이 보이게 눕거나 날아가는 물고기의 자리
local function fishAt(fish: Fish, age: number): CFrame
	local side = math.sign(fish.turn)
	local facing = CFrame.Angles(0, side * math.pi / 2, 0)
	if age < fish.fly then
		local share = age / fish.fly
		local spot = fish.from:Lerp(fish.to, share) + Vector3.new(0, fish.high * 4 * share * (1 - share), 0)
		local nose = (0.9 - 1.9 * share) * (if fish.size > 1.5 then 0.8 else 1)
		return CFrame.new(spot) * facing * CFrame.Angles(-nose, 0, math.sin(age * 30) * 0.12)
	end
	local beat = (age - fish.fly) / 0.24
	local hop = math.abs(math.sin(beat * math.pi)) * math.max(0, 1 - beat * 0.2)
	local flip = math.sin(beat * math.pi) * 0.45
	return CFrame.new(fish.to + Vector3.new(0, hop * 3.4, 0)) * facing * CFrame.Angles(flip, math.sin(beat * 5) * 0.2, 0)
end

local function swim(toy: Kit.Toy)
	ripple += 1
	local list: { Fish } = toy.memo.fish or {}
	for turn, fish in list do
		local age = toy.age - fish.at
		if (fish.size > 2 and age < fish.fly) or (turn + ripple) % 2 == 0 then
			Kit.place(fish.body, fishAt(fish, age)) -- 작은 것과 떨어진 것은 한 프레임 걸러 옮긴다
		end
		if Kit.due(toy, fish, fish.at + fish.fly) then
			flop(fish.to, fish.size)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 터짐

-- 덩이를 바로 없앤다. 옮기지 않으므로 옮기는 수에 들지 않는다.
local function vanish(toy: Kit.Toy, index: number)
	toy.gone[index] = true
	for _, piece in toy.bodies[index].pieces do
		piece.part:Destroy()
	end
	table.clear(toy.bodies[index].pieces)
end

local function soak(color: Color3): Color3
	return color:Lerp(WET, 0.12 + math.random() * 0.25)
end

-- 빼낸 칸 하나가 물을 앞질러 벽 가까이에 떨어진다. 먼저 떨어진 것 위에 얹힌다.
local function carry(toy: Kit.Toy, side: number, cell: Kit.Taken, rise: number, wait: number?)
	local size = cell.size * 0.84
	local half = math.max(size.X, size.Y) / 2
	local from = cell.cf.Position + Vector3.new(0, 0, 3)
	local away = math.clamp(math.abs(from.X - toy.x) + math.random() * 9, INNER + half, 54)
	local pile = math.min(size.X, size.Y) * 0.36 + math.max(0, 1 - math.abs(away - 32) / 12) * 3.5
	Kit.throw(toy.slot, {
		shape = BLOCK,
		size = size,
		color = soak(cell.color),
		material = cell.material,
		from = from,
		to = ground(toy, side, away, pile, 11 + from.Y * 0.3 + math.random() * 5),
		rest = CFrame.Angles(-0.5 + Kit.spread(0.6), Kit.spread(0.8), Kit.spread(0.6)),
		rise = rise + math.random() * 10,
		spin = -4 - math.random() * 4,
		wait = wait,
		held = wait ~= nil,
	})
end

-- 빼낸 칸 하나가 날아 내려 물결에 얹히고, 그대로 마당 앞쪽까지 밀려온다.
local function launch(toy: Kit.Toy, side: number, cell: Kit.Taken, rise: number)
	local key = if side < 0 then "beachL" else "beachR"
	local turn = (toy.memo[key] or 0) + 1
	local spot = BEACH[turn]
	if not spot then
		carry(toy, side, cell, rise)
		return
	end
	toy.memo[key] = turn
	local size = cell.size * 0.92
	local away = math.max(INNER + math.max(size.X, size.Y) / 2, spot[1] + Kit.spread(1.5))
	local body: Kit.Body = {
		home = cell.cf,
		pieces = { Kit.piece(folder :: Instance, "Raft", BLOCK, size, soak(cell.color), cell.material) },
	}
	table.insert(toy.bodies, body)
	toy.memo.rafts = toy.memo.rafts or {}
	local raft: Raft = {
		body = body,
		index = #toy.bodies,
		cell = cell,
		size = size,
		from = cell.cf.Position + Vector3.new(0, 0, 3),
		to = ground(toy, side, away, size.Z * 0.42 + 0.6, spot[2] + Kit.spread(1.5)),
		-- 거의 납작하게 눕는다. 서 있으면 뒤의 무더기와 웅덩이를 다 가린다
		rest = CFrame.Angles(0, Kit.spread(0.7), Kit.spread(0.12)) * CFrame.Angles(-1.35 + Kit.spread(0.14), 0, 0),
		side = side,
		rise = rise + math.random() * 8,
		at = toy.age,
	}
	table.insert(toy.memo.rafts, raft)
end

-- 실려 오는 벽돌의 자리: 날아가다 물결에 닿으면 그 위에서 출렁이며 미끄러진다.
local function raftAt(raft: Raft, age: number): CFrame
	local share = math.min(1, age / RIDE)
	local left = (1 - share) ^ 1.8
	local spot = raft.to:Lerp(raft.from, left)
	local deck = raft.to.Y + (1 - share) * (5 + math.sin(age * 19 + raft.index) * 1.6)
	local y = math.max(deck, raft.from.Y + raft.rise * age - 115 * age * age / 2)
	return CFrame.new(spot.X, y, spot.Z) * CFrame.Angles(left * 5, left * raft.side, left * raft.side * 1.4) * raft.rest
end

-- over 면 아직 오는 중인 것도 제자리에 놓는다(화면이 느려 늦게 떠난 것).
local function ride(toy: Kit.Toy, over: boolean)
	for turn, raft: Raft in toy.memo.rafts or {} do
		local age = toy.age - raft.at
		if toy.gone[raft.index] then
			continue
		elseif over or age >= RIDE then
			-- 다 왔다. 쿵 하고 눕는다.
			local color = raft.body.pieces[1].part.Color
			vanish(toy, raft.index)
			Kit.throw(toy.slot, {
				shape = BLOCK,
				size = raft.size,
				color = color,
				material = raft.cell.material,
				from = raft.to,
				to = raft.to,
				rest = raft.rest,
				rise = 0,
				spin = 0,
				hop = 0.12,
			})
			Kit.sound("toyKnock", 0.75 + math.random() * 0.3, 0.3)
		elseif age < ALOFT or (turn + ripple) % 2 == 0 then
			Kit.place(raft.body, raftAt(raft, age)) -- 튀어나온 뒤로는 번갈아 옮긴다
		end
	end
end

-- 그 쪽 벽의 빛나는 금을 지운다. 벽이 떨어진 뒤에 허공에 남지 않게 한다.
local function wipeCracks(toy: Kit.Toy, side: number)
	for _, index in toy.memo[if side < 0 then "cracksL" else "cracksR"] or {} do
		if not toy.gone[index] then
			vanish(toy, index)
		end
	end
end

-- 그 쪽 둑이 통째로 터진다. 벽 칸 count 개가 물과 함께 나온다.
local function flood(toy: Kit.Toy, side: number, count: number, kind: string, power: number)
	local first = if side < 0 then 1 else 4
	for index = first, first + 2 do
		vanish(toy, index)
	end
	wipeCracks(toy, side)
	local near = ground(toy, side, 29, 16, 0)
	for turn, cell in Kit.take(toy, toy.x + side * 18, toy.x + side * 42, 0, 36, near, count) do
		if turn % 3 == 0 then
			carry(toy, side, cell, 12)
		else
			launch(toy, side, cell, 10)
		end
	end

	-- 폭포는 안 보이는 파트 하나에 매단다.
	local spring = Kit.piece(folder :: Instance, "Spring", BLOCK, Vector3.one, WATER, PLASTIC)
	spring.part.Transparency = 1
	local host: Kit.Body = { home = CFrame.new(near), pieces = { spring } }
	table.insert(toy.bodies, host)
	Kit.place(host, host.home)
	local torrent: Torrent = { falls = {}, at = toy.age + LAG, done = false }
	for _, line in FALLS do
		local a, b = ends(spring.part)
		table.insert(torrent.falls, {
			a = a,
			b = b,
			wide = strand(spring.part, a, b, WATER, LIGHT, 0.12, 0),
			core = strand(spring.part, a, b, LIGHT, FOAM, 0.05, 0.4),
			from = ground(toy, side, line[1], line[2], -1),
			to = ground(toy, side, line[3], 0.5, line[4]),
			thick = line[5],
		})
	end
	toy.memo.torrents = toy.memo.torrents or {}
	table.insert(toy.memo.torrents, { torrent = torrent, home = host.home })

	toy.memo.waves = toy.memo.waves or {}
	for _, spec in WAVES do
		local pieces = { Kit.piece(folder :: Instance, "Wave", nil, Vector3.one, spec.color, PLASTIC) }
		for _ in spec.foam do
			table.insert(pieces, Kit.piece(folder :: Instance, "Foam", nil, Vector3.one, FOAM, PLASTIC))
		end
		local body: Kit.Body = { home = CFrame.new(ground(toy, side, spec.x, 0, 3)), pieces = pieces }
		table.insert(toy.bodies, body)
		table.insert(toy.memo.waves, { body = body, index = #toy.bodies, side = side, spec = spec, at = toy.age + LAG + SPLASH * 0.6 })
	end
	Kit.moment(toy, kind, CFrame.new(near), kind == "flood", power) -- 번쩍임은 가장 큰 마지막에만 쓴다
end

-- 폭포: 벽에서 뻗어 나와 굵게 쏟아지다가 가늘어지며 그친다.
local function gush(toy: Kit.Toy)
	for turn, item in toy.memo.torrents or {} do
		local torrent: Torrent = item.torrent
		local age = toy.age - torrent.at
		if torrent.done or age < 0 then
			continue
		end
		torrent.done = age >= RUN
		local reach = math.min(1, 0.3 + age / SPLASH * 0.7)
		local power = math.min(1, 0.4 + age / 0.12) * math.clamp((RUN - age) / 0.35, 0, 1)
		for n, fall in torrent.falls do
			if reach < 1 or not fall.wide.Enabled then
				-- 포물선을 따라 뻗는다.
				local tip = fall.from:Lerp(fall.to, reach)
				local y = fall.from.Y + (fall.to.Y - fall.from.Y) * reach * reach
				bend(fall.a, fall.b, { fall.wide, fall.core }, item.home, fall.from, Vector3.new(tip.X, y, tip.Z))
			elseif age - SPLASH < 0.05 then
				bend(fall.a, fall.b, { fall.wide, fall.core }, item.home, fall.from, fall.to)
			end
			local thick = fall.thick * power * (1 + math.sin(toy.age * 41 + n * 2 + turn) * 0.13)
			fall.wide.Enabled, fall.core.Enabled = power > 0.03, power > 0.03
			fall.wide.Width0, fall.wide.Width1 = thick * 0.75, thick * 1.35
			fall.core.Width0, fall.core.Width1 = thick * 0.22, thick * 0.75
		end
	end
end

-- 물결 하나의 모습. share 는 얼마나 달려왔는가(0~1). 몸과 거품의 크기를 맞추고 몸의 자리를 돌려준다.
local function shape(toy: Kit.Toy, wave: Wave, share: number, rise: number): CFrame
	local spec, pieces = wave.spec, wave.body.pieces
	local run = 1 - (1 - share) * (1 - share)
	local wide = math.clamp((share - 0.15) / 0.85, 0, 1)
	wide = wide * wide * (3 - 2 * wide)
	local size = (spec.ball * rise):Lerp(spec.pool, wide)
	pieces[1].part.Size = size
	for n, lump in spec.foam do
		-- 물마루에 얹혔다가, 물이 눕는 만큼 앞 가장자리로 미끄러져 내린다.
		local round = math.sqrt(1 - lump[1] * lump[1])
		local big = lump[2] * rise * (1 - 0.25 * wide)
		local bob = math.sin(share * 21 + n * 2.1) * 0.8 * (1 - wide)
		pieces[n + 1].part.Size = Vector3.new(big, big * (0.62 - 0.36 * wide), big * 0.8)
		pieces[n + 1].offset =
			CFrame.new(wave.side * lump[1] * size.X / 2, size.Y * 0.36 * round * (1 - wide) + bob, size.Z / 2 * round * (0.55 + 0.4 * wide))
	end
	local front = 12 + (spec.front - 12) * run
	-- 가운데가 땅에 거의 잠기게 둔다. 높이 띄우면 물이 아니라 튜브로 보인다.
	return CFrame.new(ground(toy, wave.side, spec.x + (spec.to - spec.x) * run, size.Y * 0.12, front - size.Z / 2))
end

-- 물결: 폭포 앞에서 솟아 앞으로 달리고, 납작한 웅덩이로 남는다. 웅덩이는 벽이 다시 서기 전에 저절로 가라앉는다.
local function roll(toy: Kit.Toy, over: boolean)
	for turn, wave: Wave in toy.memo.waves or {} do
		local age = toy.age - wave.at
		local share = if over then 1 else math.min(1, age / ROLL)
		if toy.gone[wave.index] or (age < 0 and not over) or (share < 1 and (turn + ripple) % 2 == 0) then
			continue -- 번갈아 옮긴다
		end
		local at = shape(toy, wave, share, math.min(1, 0.4 + age / 0.13))
		if Kit.due(toy, wave, wave.at + ROLL * 0.45) then
			-- 앞으로 튄 물방울이 내 발치까지 온다.
			Kit.shower((at * CFrame.new(0, 2, wave.spec.pool.Z * 0.3)).Position, 3, 1.9, FOAM, PLASTIC, 24, BALL)
		end
		if share < 1 then
			Kit.place(wave.body, at)
			continue
		end
		for n, piece in wave.body.pieces do
			local spot = (at * piece.offset).Position
			Kit.throw(toy.slot, {
				size = piece.part.Size,
				color = piece.part.Color,
				material = PLASTIC,
				from = spot,
				to = spot,
				rest = CFrame.identity,
				rise = 0,
				spin = 0,
				hop = 0.01,
				wait = n * 0.03, -- 한 프레임에 몰리지 않게
				held = true,
			})
		end
		vanish(toy, wave.index)
	end
end

-- 받치던 칸이 쓸려 간 뒤, 위에 남은 칸들이 뒤늦게 주저앉는다.
local function collapse(toy: Kit.Toy, side: number, count: number)
	local near = ground(toy, side, 30, 40, 0)
	for turn, cell in Kit.take(toy, toy.x + side * 18, toy.x + side * 42, 36, 60, near, count) do
		carry(toy, side, cell, 0, (turn - 1) * 0.05)
	end
end

-- 구멍 하나가 먼저 터진다. 그 자리의 칸 하나가 뻥 튀어나온다.
local function burstHole(toy: Kit.Toy, index: number, power: number)
	local home, side = toy.bodies[index].home, sideOf(index)
	vanish(toy, index)
	wipeCracks(toy, side)
	for _, cell in Kit.take(toy, toy.x + side * 18, toy.x + side * 42, 0, 36, home.Position, 1) do
		launch(toy, side, cell, 16)
		Kit.shower(home.Position + Vector3.new(0, 0, 4), 4, 3.4, soak(cell.color), cell.material, 24) -- 잔돌도 튄다
	end
	Kit.moment(toy, "gush", home, false, power)
end

-- 남는 것으로 바꾼다: 물고기는 한 번 더 팔딱이고 눕는다. 벽이 다시 서기 전에 저절로 가라앉는다.
local function leave(toy: Kit.Toy)
	for _, fish: Fish in toy.memo.fish or {} do
		local now = fishAt(fish, toy.age - fish.at)
		local pose = CFrame.new(fish.to) * now.Rotation
		for _, piece in fish.body.pieces do
			local part = piece.part
			local at = pose * piece.offset
			Kit.throw(toy.slot, {
				shape = if part.Name == "FishBody" then nil else part.Shape,
				size = part.Size,
				color = part.Color,
				material = PLASTIC,
				from = at.Position + Vector3.new(0, now.Y - fish.to.Y, 0),
				to = at.Position,
				rest = at.Rotation,
				rise = 20,
				spin = 0,
				hop = 0.3,
			})
		end
	end
end

-- 조짐: 물줄기가 점점 굵어지고 구멍의 물이 부풀고 금이 번진다. 숨: 물이 뚝 그치고 벽이 물을 들이마신다.
local function brew(toy: Kit.Toy)
	local age = toy.age
	ripple += 1
	for beat, at in BEATS do
		if not Kit.due(toy, beat, at) then
			continue
		end
		if beat > 1 then
			Kit.moment(toy, "crack", CFrame.new(ground(toy, toy.side, 28, 18, 1)), false, beat / #BEATS)
		end
		for _, side in { -1, 1 } do
			local key = if side < 0 then "cracksL" else "cracksR"
			local list = toy.memo[key] or {}
			toy.memo[key] = list
			for _, line in CRACKS do
				if line[5] ~= beat then
					continue
				end
				local a, b = ground(toy, side, line[1], line[2], 0.7), ground(toy, side, line[3], line[4], 0.7)
				local size = Vector3.new(1.3, 0.7, (b - a).Magnitude + 0.8)
				local body: Kit.Body = {
					home = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, 0, math.pi / 2),
					pieces = { Kit.piece(folder :: Instance, "Leak", BLOCK, size, LIGHT, NEON) },
				}
				table.insert(toy.bodies, body)
				table.insert(list, #toy.bodies)
				Kit.place(body, body.home)
			end
		end
	end
	local hush = Kit.share(toy, HUSH, HUSH + 0.1)
	local swell = Kit.share(toy, 0, HUSH)
	if Kit.due(toy, "hush", HUSH) then
		Kit.sound("toyWhoosh", 0.5, 0.25)
	end
	for index = 1, 6 do
		if toy.gone[index] then
			continue
		end
		local body = toy.bodies[index]
		local shake = swell * (1 - hush)
		spout(index, (1 + swell * 0.9 + math.sin(age * 50 + index * 2) * 0.14) * (1 - hush))
		local water = body.pieces[2].part
		local big = 1 + swell * 0.35 * (1 - hush) - 0.2 * hush
		water.Size = Vector3.new(7.6 * big, 7.6 * big, 2 + 7 * swell * (1 - hush))
		if (hush < 1 and (index + ripple) % 2 == 0) or (hush >= 1 and Kit.due(toy, "still" .. index, HUSH)) then
			-- 한 프레임에 절반씩만 떤다.
			local beat = age * 54 + index * 1.7
			Kit.place(
				body,
				body.home * CFrame.new(math.sin(beat) * 0.28 * shake, 0, 1.2 * shake) * CFrame.Angles(0, 0, math.cos(beat) * 0.1 * shake)
			)
		end
	end
end

-- 세 가지 모습. 마지막은 늘 가장 큰 물(flood)이다.
local function surge(toy: Kit.Toy, look: number)
	local near, far = toy.side, -toy.side
	if look == 0 then
		-- 한쪽 둑이 터지고, 한 박자 뒤 건너편이 더 크게 터진다.
		if Kit.due(toy, "near", FIRST) then
			flood(toy, near, 6, "gush", 0.7)
		end
		if Kit.due(toy, "nearFish", FIRST + 0.14) then
			leap(toy, near, 1.25, ground(toy, near, 33, 3, 46), 10, 0.55)
		end
		if Kit.due(toy, "nearDrop", FIRST + DROP) then
			collapse(toy, near, 3)
		end
	elseif look == 1 then
		-- 구멍이 위에서부터 이쪽저쪽 따다닥 터지고, 양쪽 둑이 한꺼번에 터진다.
		local first, other = if near < 0 then 0 else 3, if near < 0 then 3 else 0
		for turn, wait in POPS do
			if Kit.due(toy, "pop" .. turn, FIRST + wait) then
				local hole = (turn + 1) // 2
				burstHole(toy, hole + (if turn % 2 == 1 then first else other), (turn - 1) / 6)
			end
		end
	else
		if Kit.due(toy, "near", FIRST) then
			-- 커다란 물고기가 벽을 뚫고 튀어나온다.
			flood(toy, near, 6, "breach", 1)
			leap(toy, near, 2.6, ground(toy, near, 33, 6, 40), 7, 0.6)
		end
		if Kit.due(toy, "nearDrop", FIRST + DROP) then
			collapse(toy, near, 3) -- 벽이 넉넉히 비어야 다시 설 때 벽부터 새로 솟는다(CastleToy 의 WALL_UP)
		end
	end
	local last = SECOND + (if look == 1 then 0.1 else 0)
	if Kit.due(toy, "far", last) then
		if look == 1 then
			flood(toy, near, 4, "gush", 1)
		end
		flood(toy, far, 7, "flood", 1)
	end
	if look ~= 2 and Kit.due(toy, "farFish", last + 0.2) then
		leap(toy, far, 1.25, ground(toy, far, 33, 3, 46), 9, 0.5)
	end
	if Kit.due(toy, "farDrop", last + DROP + 0.1) then
		collapse(toy, far, if look == 0 then 4 else 3)
		if look == 1 then
			collapse(toy, near, 3)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 소리와 물방울

local moments: { [string]: Kit.Moment } = {}

function moments.swell(_slot, at)
	Kit.sound("toyHiss", 0.8, 0.5)
	Kit.sound("toySplash", 1.7, 0.4)
	Kit.dust(at.Position, 4, 4)
end

function moments.crack(_slot, at, _light, power)
	Kit.sound("toyCreak", 0.4 + power * 0.4, 0.4 + power * 0.3)
	Kit.shower(at.Position, 3, 1.4, LIGHT, PLASTIC, 12 + power * 10, BALL)
	Kit.shake(0.15 + power * 0.2)
end

function moments.gush(_slot, at, _light, power)
	local p = at.Position + Vector3.new(0, 0, 4)
	Kit.sound("toyPop", 0.8 + power * 0.5, 0.5)
	Kit.sound("toySplash", 1.25 - power * 0.35, 0.6)
	Kit.shower(p, 5 + math.floor(power * 7), 2.2, LIGHT, PLASTIC, 30, BALL)
	Kit.shake(0.4 + power * 0.3)
end

-- 커다란 물고기가 벽을 들이받고 나온다.
function moments.breach(slot, at, light, power)
	Kit.sound("toyBoom", 0.8, 0.7)
	moments.gush(slot, at, light, power)
end

function moments.flood(_slot, at, light)
	local p = at.Position + Vector3.new(0, 2, 5)
	Kit.sound("toyCrash", 0.6)
	Kit.sound("toySplash", 0.6, 1)
	Kit.shower(p, 12, 3.4, FOAM, PLASTIC, 38, BALL)
	Kit.shower(p, 8, 2.8, LIGHT, PLASTIC, 30, BALL)
	Kit.dust(p, 12, 9)
	Kit.shake(1.1)
	if light then
		Kit.sparkle(p, FOAM, 22)
	end
end

----------------------------------------------------------------------------------------------------

-- 그 쪽에서 빠진 마개를 want 개로 맞춘다.
local function unplug(side: number, want: number)
	local base = if side < 0 then 0 else 3
	local count = 0
	for n = 1, 3 do
		count += if open[base + n] then 1 else 0
	end
	for n = 1, 3 do
		if count < want then
			local first = wish[side]
			wish[side] = nil
			if first and not open[base + first] then
				open[base + first] = true
			else
				open[base + (table.find({ open[base + 1] == true, open[base + 2] == true, open[base + 3] == true }, false) or 1)] = true
			end
			count += 1
		elseif count > want and open[base + 4 - n] then
			open[base + 4 - n] = false
			count -= 1
		end
	end
end

local Toy: Kit.Def = {
	omen = "swell",
	finish = "flood",
	both = function()
		return true
	end,
	after = SECOND + 0.1 + DROP + 0.1, -- 가장 늦은 모습에서 받침을 잃은 벽까지 내려앉은 뒤
	always = true,
	needs = 6,
	hides = function(part)
		local name = part.Name
		return name == "Kelp" or ((name == "TorchHolder" or name == "TorchFlame") and math.abs(part.Position.X - Layout.stageX(7)) < 40)
	end,

	make = function(toy, into)
		folder = into
		table.clear(jets)
		table.clear(open)
		table.clear(wish)
		restless = false
		local bodies: { Kit.Body } = {}
		for _, side in { -1, 1 } do
			for n, hole in HOLES do
				local home = CFrame.new(ground(toy, side, hole.x, hole.y, 0))
				local pieces = {
					Kit.piece(into, "HoleRim", ROD, Vector3.new(1.8, WIDE, WIDE), GOLD, PLASTIC, CFrame.new(0, 0, 0.9) * FRONT),
					Kit.piece(into, "HoleWater", nil, Vector3.new(7.6, 7.6, 2), WATER, NEON, CFrame.new(0, 0, 1.9)),
					Kit.piece(into, "Plug", ROD, Vector3.new(2.6, 5.4, 5.4), RED, WOOD, CFrame.new(0, 0, 3) * FRONT),
				}
				if n == 2 then
					-- 구멍에 낀 물고기의 얼굴. 마개가 빠지면 보인다. 솟는 동안에도 마개 앞으로 비치지 않게 감춰 둔다.
					table.insert(pieces, Kit.piece(into, "Stuck", nil, Vector3.new(5, 5.4, 6), ORANGE, PLASTIC, CFrame.new(0, 0.4, 2.8)))
					for _, eye in { -1, 1 } do
						local offset = CFrame.new(eye * 1.35, 1.3, 5.1)
						table.insert(pieces, Kit.piece(into, "StuckEye", BALL, Vector3.one * 1.4, INK, PLASTIC, offset))
					end
				end
				for index = 4, #pieces do
					pieces[index].part.Transparency = 1
				end
				table.insert(bodies, { home = home, pieces = pieces })
				table.insert(jets, newJet(pieces[1].part, home * CFrame.new(0, 0, 0.9), hole.far, side))
			end
		end
		return bodies
	end,

	-- 찰 때마다 양쪽의 마개가 하나씩 빠진다. 빠진 수는 찬 정도를 따르고, 어느 것부터인지는 맞힌 자리를 따른다.
	fill = function(toy, share)
		local want = 0
		for _, hole in HOLES do
			want += if share >= hole.open then 1 else 0
		end
		local was = table.clone(open)
		unplug(-1, want)
		unplug(1, want)
		for index = 1, 6 do
			local body, hole = toy.bodies[index], HOLES[(index - 1) % 3 + 1]
			local plug = body.pieces[3].part
			local out = open[index] == true
			plug.Transparency = if out then 1 else 0
			plug.Color = RED:Lerp(rgb(255, 120, 60), share) -- 밀려 나올 듯 밝아진다
			for n = 4, #body.pieces do
				body.pieces[n].part.Transparency = if out then 0 else 1
			end
			body.pieces[2].part.Size = Vector3.new(7.6, 7.6, 2 + share * 2)
			spout(index, if out then 0.75 + share * 0.3 else 0)
			if out and not was[index] and not Kit.calm() then
				local p, side = body.home.Position + Vector3.new(0, 0, 4), sideOf(index)
				Kit.sound("toyPop", 1.2 + share * 0.5, 0.35)
				Kit.shower(p, 3, 1.5, LIGHT, PLASTIC, 20, BALL)
				Kit.throw(toy.slot, {
					shape = ROD,
					size = plug.Size,
					color = RED,
					material = WOOD,
					from = p,
					to = ground(toy, side, hole.x + 4 + Kit.spread(4), 1.5, hole.far + 6 + math.random() * 4),
					rest = Kit.tilt(0.3),
					rise = 26,
				})
			end
		end
	end,

	stand = function(toy, tease, jolt, fill)
		if tease > 0 or jolt > 0 or restless then
			restless = tease > 0 or jolt > 0
			for index = 1, 6 do
				-- 마개가 안에서 미는 물에 들썩인다.
				local push = math.abs(math.sin(tease * math.pi * 3 + index)) * (if tease > 0 then 1 - tease else 0)
				Kit.place(
					toy.bodies[index],
					toy.bodies[index].home * CFrame.new(0, 0, push * 0.9 + math.sin(jolt * 24 + index) * jolt * 0.5)
				)
			end
		end
		ripple += 1
		if ripple % 4 == 0 and not Kit.calm() then
			for index = 1, 6 do
				if open[index] then
					spout(index, 0.75 + fill * 0.3 + math.sin(toy.age * 23 + index * 2) * 0.1)
				end
			end
		end
	end,

	hit = function(toy, point, fill)
		-- 그 쪽에서 아직 막힌 구멍 가운데 맞은 자리에 가장 가까운 것이 다음에 빠진다.
		local side, gap = if point.X < toy.x then -1 else 1, math.huge
		for n, hole in HOLES do
			local far = math.abs(math.abs(point.X - toy.x) - hole.x) + math.abs(point.Y - hole.y)
			if not open[if side < 0 then n else n + 3] and far < gap then
				wish[side], gap = n, far
			end
		end
		Kit.sound("toySplash", 1.3 + fill * 0.4, 0.4)
		Kit.shower(point, 3, 1.5, LIGHT, PLASTIC, 18, BALL)
	end,

	step = function(toy)
		if Kit.due(toy, "omen", 0) then
			Kit.moment(toy, "swell", toy.bodies[if toy.side < 0 then 1 else 4].home, false)
		end
		if toy.age < FIRST then
			brew(toy)
			return false
		end
		local look = toy.round % 3
		surge(toy, look)
		local over = toy.age >= (if look == 1 then 2.49 else 2.42)
		gush(toy)
		roll(toy, over)
		swim(toy)
		ride(toy, over)
		if over then
			leave(toy)
			return true
		end
		return false
	end,

	wreck = function(toy)
		for index = 1, 6 do
			spout(index, 0)
		end
		for _, side in { -1, 1 } do
			Kit.chip(toy, ground(toy, side, 29, 16, 0), 5)
			-- 위의 칸은 그 자리에서 곧게 내려앉는다.
			for turn, cell in Kit.take(toy, toy.x + side * 18, toy.x + side * 42, 0, 60, ground(toy, side, 29, 30, 0), 4) do
				local at = cell.cf.Position + Vector3.new(0, 0, 1)
				Kit.throw(toy.slot, {
					shape = BLOCK,
					size = cell.size * 0.84,
					color = soak(cell.color),
					material = cell.material,
					from = at,
					to = Vector3.new(at.X, cell.size.Y * 0.4, at.Z + 4),
					rest = CFrame.identity,
					rise = 0,
					spin = 0,
					wait = 0.4 + turn * 0.07, -- 장치가 다 내려앉은 뒤
					held = true,
				})
			end
		end
	end,

	stop = function()
		table.clear(jets)
	end,

	moments = moments,
}

return Toy
