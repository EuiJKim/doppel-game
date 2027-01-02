--!strict
-- 4번 성의 장치: 얼어붙은 벽(docs/design-castles.md).
--   맞은 자리에서 흰 금이 거미줄로 세 번에 걸쳐 뻗고, 반 박자 숨이 멎었다가, 벽 한쪽이 한꺼번에 쨍 깨져 얼음 판이 마당으로 쏟아진다.
--   큰 판은 통째로 앞으로 넘어와 땅을 치고, 갈라지거나 미끄러져 내 앞까지 온다. 벽돌은 얼음을 다 본 뒤에 쏟아진다.
--   볼 때마다 다르다: 맞은 쪽이 깨진다 / 금이 성문 위를 건너가 양쪽이 함께 깨진다 / 판 하나가 툭 넘어와 땅에 닿는 순간 와르르.
--   4번 자리 전용: 자리와 색이 4번 성의 수로 적혀 있다. 깊은 성에서 돌려 쓰려면 Kit.panel 과 Kit.look 에 맞춰 늘린다.

local Layout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Layout"))
local Kit = require(script.Parent:WaitForChild("ToyKit"))

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local PALE, MID, DEEP = rgb(132, 226, 240), rgb(78, 200, 226), rgb(42, 168, 208) -- 벽보다 짙은 청록
local FULL, HUSH = rgb(30, 120, 224), rgb(14, 62, 140) -- 다 찼을 때, 숨이 멎었을 때
local CRACK, SNOW = rgb(240, 252, 255), rgb(244, 250, 255)
local SPLIT = { CRACK, rgb(104, 226, 255), rgb(24, 104, 212) } -- 깨진 조각은 흰 것, 밝은 청록, 짙은 파랑이 섞인다
local PLATE = rgb(120, 232, 255) -- 통째로 넘어오는 판
local RED = rgb(226, 52, 48)
local ICE, NEON, METAL = Enum.Material.Ice, Enum.Material.Neon, Enum.Material.Metal
local BLOCK, WEDGE, ROUND = Enum.PartType.Block, Enum.PartType.Wedge, Enum.PartType.Cylinder

local WALL = Layout.WALL_Z
local TICKS = { 0.04, 0.34, 0.64 } -- 금이 한 번씩 뻗는 때
local GROW = 0.13
local HUSH_AT = 0.9 -- 여기서 모두 멈춘다
local LONE, TOPPLE = 1.02, 0.4 -- 셋째 모습에서 판 하나가 넘어오기 시작하는 때, 판이 땅에 닿기까지
local BANG = { 1.24, 1.24, LONE + TOPPLE } -- 모습마다 깨지는 때
local SPEED = 130 -- 깨짐이 번지는 빠르기(스터드/초)
local HOLE, LAST = 0.22, 0.38 -- 깨지기 시작해 벽에 구멍이 나고, 벽 위쪽이 쏟아질 때까지. 그 앞에는 얼음만 보인다
local SLIDE = 0.5 -- 넘어온 판이 마당을 미끄러지는 시간
local LANDED = 1.25 -- 날던 조각이 거의 다 내려앉는 때. 그때까지 옆 성의 장치가 들썩이지 않는다
local ECHO = 0.62 -- 남은 쪽의 얼음이 떨어지기 시작하는 때

-- 한쪽의 판: 가운데에서 바깥으로 u, 높이, 너비, 키, 기운 정도, 앞으로 나온 정도
local PANES = {
	{ 17.4, 5.2, 7.2, 8.8, 0.1, 1.5 },
	{ 23.4, 4.6, 7.4, 8, -0.12, 2.1 },
	{ 28.6, 5.6, 6, 9.4, 0.07, 1.4 },
	{ 17.6, 13, 6.8, 9, -0.1, 2 },
	{ 23.2, 12.6, 6.8, 9.6, 0.14, 1.5 },
	{ 28.5, 14, 6.2, 9, -0.08, 2.1 },
	{ 20, 18, 8.6, 6.4, 0.16, 1.6 },
	{ 27, 18.4, 8, 6, -0.14, 1.5 },
}
-- 판 위로 자란 얼음 가시: u, 높이, 너비, 키, 뒤집는가
local SPIKES = { { 18.6, 20.6, 4, 7, 1 }, { 25.4, 20.3, 4.4, 8.2, -1 } }
local HINT = { 21.4, 6.4, 0.75 } -- 찰수록 길어지는 금: u, 높이, 기운 정도
local SHIELD = { 22.8, 12.4 } -- 얼음에 갇힌 붉은 방패. 쏘고 싶은 표시다
-- 통째로 넘어오는 판(맨 앞의 것은 땅을 치며 갈라진다): 그 쪽에서 몇 번째 판인가, 멈추는 자리의 u 와 벽에서의 거리, 늦게 떨어지는 만큼
local PLATES = {
	{ { 7, 18, 27, 0 }, { 5, 23, 20, 0.07 }, { 8, 28, 14, 0.14 } },
	{ { 7, 18, 26, 0 }, { 6, 25, 18, 0.08 } },
	{ { 8, 27, 15, 0 }, { 7, 23, 20, 0.08 } },
}
local EACH = #PANES + #SPIKES + 2 -- 한쪽의 덩이 수

local function at(toy: Kit.Toy, side: number, u: number, y: number, z: number): Vector3
	return Vector3.new(toy.x + side * u, y, WALL + z)
end

-- 두 점 사이의 금 하나
local function streak(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt((from + to) / 2, to)
end

local function paint(toy: Kit.Toy, goal: Color3, share: number)
	for index, body in toy.bodies do
		local piece = body.pieces[1]
		if piece and (piece.part.Name == "Pane" or piece.part.Name == "Spike") then
			local base = if index % 3 == 0 then PALE elseif index % 3 == 1 then MID else DEEP
			piece.part.Color = base:Lerp(goal, share)
			piece.part.Transparency = 0.22 * (1 - share)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 순간

local moments: { [string]: Kit.Moment } = {}

-- 쩍. power 0, 1, 2 로 갈수록 높고 크다.
function moments.crack(_slot, where, _light, power)
	Kit.sound("toyKnock", 1.5 + power * 0.35, 0.6)
	Kit.sound("toyRing", 1.5 + power * 0.3, 0.3)
	Kit.shower(where.Position, 3 + power * 2, 1, PALE, ICE, 12)
	Kit.shake(0.12 + power * 0.1)
end

-- 숨 멎는 순간. 아주 작게 한 번 울린다.
function moments.hush(_slot, _where)
	Kit.sound("toyRing", 2.6, 0.18)
end

-- 판 하나가 톡.
function moments.drop(_slot, where)
	Kit.sound("toyRing", 2, 0.6)
	Kit.sound("toyKnock", 1.2, 0.5)
	Kit.shower(where.Position, 4, 1.1, CRACK, ICE, 12)
end

-- 쨍: 맞은 자리가 먼저 뚫린다.
function moments.smash(slot, where, light, power)
	local p = where.Position
	Kit.sound("toyRing", 0.85, 1)
	Kit.sound("toyPop", 1.7, 0.7)
	Kit.shake(0.8)
	Kit.shower(p, 9, 1.7, CRACK, ICE, 32)
	Kit.shower(p, 7, 1.7, SPLIT[2], ICE, 26)
	for turn = -1, 1 - power * 2, 2 do -- 양쪽이 함께 깨질 때는 하나만(옮기는 파트를 아낀다)
		Kit.puff(slot, Vector3.new(p.X + turn * 5, 2, WALL + 2), 9, SNOW, false) -- 발치에서 눈가루가 인다
	end
	if light then
		Kit.sparkle(p, CRACK, 22)
	end
end

-- 와르르: 벽 위쪽까지 쏟아진다.
function moments.fall(slot, where)
	local p = where.Position
	Kit.sound("toyCrash", 0.62, 1)
	Kit.sound("toyRing", 0.6, 0.9)
	Kit.sound("toyBoom", 0.8, 0.6)
	Kit.shake(1.1)
	Kit.shower(p, 14, 2, CRACK, ICE, 26)
	for turn = -1, 1, 2 do
		Kit.puff(slot, Vector3.new(p.X + turn * 5, 2, WALL + 6), 10, SNOW, false, 0.3)
	end
	Kit.dust(Vector3.new(p.X, 1, WALL + 8), 10, 4)
end

----------------------------------------------------------------------------------------------------
-- 금

type Streak = { body: Kit.Body, from: Vector3, to: Vector3, wide: number, turn: number, done: boolean }

local function streakTo(toy: Kit.Toy, list: { Streak }, from: Vector3, to: Vector3, wide: number, turn: number)
	local made = Kit.piece(toy.memo.folder, "Crack", BLOCK, Vector3.new(wide, wide, 0.1), CRACK, NEON)
	made.part.Transparency = 1
	local body: Kit.Body = { home = streak(from, to), pieces = { made } }
	table.insert(toy.bodies, body)
	table.insert(list, { body = body, from = from, to = to, wide = wide, turn = turn, done = false })
end

-- 금이 벽 위에 놓이는 앞뒤 자리. 얼음 위에서는 얼음 앞, 맨 벽에서는 벽 앞.
local function front(u: number, y: number): number
	return if y > 24 or u < 14 or u > 32 then 0.8 else 4
end

-- 한쪽에 거미줄 하나. 살은 두 번에, 테는 그 뒤에 이어진다.
local function web(toy: Kit.Toy, list: { Streak }, side: number, u: number, y: number, spokes: number, rings: number)
	local function spot(angle: number, far: number): Vector3
		local su = math.clamp(u + math.cos(angle) * far, 12.5, 32.5)
		local sy = math.clamp(y + math.sin(angle) * far, 1.5, 36)
		return at(toy, side, su, sy, front(su, sy))
	end
	local middle = at(toy, side, u, y, 4)
	local start = math.random() * 6
	local near: { Vector3 }, far: { Vector3 } = {}, {}
	for spoke = 1, spokes do
		local angle = start + (spoke + Kit.spread(0.18)) * 2 * math.pi / spokes
		near[spoke] = spot(angle, 5 + math.random() * 1.6)
		far[spoke] = spot(angle + Kit.spread(0.28), 13 + math.random() * 6)
		streakTo(toy, list, middle, near[spoke], 0.85, 1)
		streakTo(toy, list, near[spoke], far[spoke], 0.6, 2)
	end
	for spoke = 1, spokes do
		local next = spoke % spokes + 1
		if spoke <= rings then
			streakTo(toy, list, near[spoke], near[next], 0.45, 2)
		end
		if spoke <= rings - 1 then
			streakTo(toy, list, near[spoke]:Lerp(far[spoke], 0.6), near[next]:Lerp(far[next], 0.6), 0.45, 3)
		end
	end
end

-- 성문 위를 건너가는 번개 모양의 금
local function bridge(toy: Kit.Toy, list: { Streak }, side: number)
	local last = at(toy, side, 15, 24, 0.9)
	for turn = 1, 5 do
		local next = at(toy, side, 15 - turn * 6, if turn % 2 == 1 then 34.5 else 31, 0.9)
		streakTo(toy, list, last, next, 0.8, 2)
		last = next
	end
end

local function grow(toy: Kit.Toy, list: { Streak })
	for _, one in list do
		local began = TICKS[one.turn]
		-- 화면이 길게 멈췄다 와도 끝까지는 한 번 그린다.
		if toy.age >= began and not one.done and one.body.pieces[1] then
			local share = math.max(0.05, Kit.share(toy, began, began + GROW))
			one.done = share >= 1
			local to = one.from:Lerp(one.to, share)
			local part = one.body.pieces[1].part
			part.Transparency = 0
			part.Size = Vector3.new(one.wide, one.wide * 0.5, (to - one.from).Magnitude + one.wide * 0.5)
			Kit.place(one.body, streak(one.from, to))
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 깨짐

-- 얼음 하나를 조각내 마당으로 쏟는다. 한 번은 벽 밑에 쌓이고, 한 번은 마당 앞까지 날아온다.
local function burst(toy: Kit.Toy, body: Kit.Body, count: number)
	local first = body.pieces[1]
	if not first then
		return
	end
	local size = first.part.Size
	local p = body.home.Position
	local side = if p.X < toy.x then -1 else 1
	Kit.shed(body, first.part.Name)
	for _ = 1, count do
		local made = (toy.memo.made or 0) + 1
		toy.memo.made = made
		local far = made % 2 == 0
		local wide, tall = size.X / (if count > 1 then 1.25 else 1.15), size.Y / (if count > 1 then 1.6 else 1.15)
		local shard = Kit.grown(Vector3.new(1.2, tall * (0.8 + math.random() * 0.4), wide * (0.75 + math.random() * 0.35)))
		local u = math.clamp(math.abs(p.X - toy.x) + Kit.spread(4) + 1, 15.5, if far then 24 else 33)
		-- 앞까지 온 것은 눈밭에 비스듬히 꽂히고, 벽 밑의 것은 거의 층층이 눕는다.
		local stuck = far or math.random() < 0.3
		local rest = if stuck
			then CFrame.Angles(Kit.spread(0.4), math.random() * 6, Kit.spread(0.35))
			else CFrame.Angles(Kit.spread(0.3), math.random() * 6, 1.2 + Kit.spread(0.25))
		Kit.throw(toy.slot, {
			shape = if made % 4 == 1 then BLOCK else WEDGE,
			size = shard,
			color = SPLIT[made % 3 + 1],
			material = ICE,
			from = p + Vector3.new(Kit.spread(size.X / 4), Kit.spread(size.Y / 4), 0.5),
			to = Vector3.new(
				toy.x + side * u,
				if stuck then shard.Y * 0.38 else 1 + made % 3 * 1.2,
				WALL + (if far then 17 + math.random() * 10 else 7 + math.random() * 8)
			),
			rest = rest,
			rise = (if far then 16 else 9) + math.random() * 12,
			spin = Kit.spread(8),
		})
	end
end

-- 갇혀 있던 방패가 튀어나와 마당에 비스듬히 꽂힌다.
local function free(toy: Kit.Toy, body: Kit.Body)
	local size, p = body.pieces[1].part.Size, body.home.Position
	local side = if p.X < toy.x then -1 else 1
	Kit.shed(body, "Shield")
	Kit.throw(toy.slot, {
		shape = ROUND,
		size = size,
		color = RED,
		material = METAL,
		from = p,
		to = Vector3.new(toy.x + side * 16.5, 2, WALL + 19),
		rest = CFrame.Angles(0, math.pi / 2 - side * 0.3, 0) * CFrame.Angles(0, 0, 0.5),
		rise = 34,
		spin = -9,
	})
end

-- 통째로 앞으로 넘어와 땅을 치고, 눈밭을 미끄러져 내 앞까지 온다.
type Plate = {
	body: Kit.Body,
	from: CFrame,
	touch: Vector3,
	stop: Vector3,
	yaw: number,
	lean: number,
	began: number,
	landed: boolean,
	loud: number,
	breaks: boolean,
}

local function topple(toy: Kit.Toy, body: Kit.Body, u: number, out: number, began: number, loud: number, rims: number)
	local p = body.home.Position
	local side = if p.X < toy.x then -1 else 1
	local part = body.pieces[1].part
	local size = Kit.grown(part.Size)
	local plates: { Plate } = toy.memo.plates
	part.Size, part.Color, part.Transparency = size, PLATE, 0
	-- 깨진 모서리가 하얗게 빛난다.
	local edge = Vector3.new(size.X + 0.3, 0.5, 0.5)
	if rims > 0 then
		table.insert(body.pieces, Kit.piece(toy.memo.folder, "Rim", BLOCK, edge, CRACK, NEON, CFrame.new(0, size.Y / 2, 0)))
	end
	if rims > 1 then
		edge = Vector3.new(0.5, size.Y, 0.5)
		table.insert(body.pieces, Kit.piece(toy.memo.folder, "Rim", BLOCK, edge, CRACK, NEON, CFrame.new(-side * size.X / 2, 0, 0)))
	end
	-- 먼저 내린 조각을 타고 올라 뒤쪽이 들린다. 그래야 납작하지 않고 넓은 면이 이쪽을 본다.
	local lean = 0.3 + math.random() * 0.3
	local low = 0.5 + math.sin(lean) * size.Y / 2
	local stop = Vector3.new(toy.x + side * math.max(u, 13 + size.X / 2), low, WALL + out)
	table.insert(plates, {
		body = body,
		from = body.home,
		touch = Vector3.new(p.X + (stop.X - p.X) * 0.6, 0.8, WALL + math.min(out, size.Y / 2 + 4 + out * 0.25)),
		stop = stop,
		yaw = Kit.spread(0.45),
		lean = lean,
		began = began,
		landed = false,
		loud = loud,
		breaks = loud == 1,
	})
end

-- 땅을 친 판이 세 쪽으로 쩍 갈라져 내 앞으로 튄다.
--   at 은 판에서의 자리, size 는 크기(너비와 키의 몫), go 는 멈출 자리(가로, 앞뒤), pitch 는 누운 각(1.57 이 납작하게 누운 것)
type Chunk = { at: Vector2, size: Vector2, go: Vector2, pitch: number }
local PARTS: { Chunk } = {
	{ at = Vector2.new(-0.24, 0.1), size = Vector2.new(0.52, 0.8), go = Vector2.new(-3.4, -1), pitch = 2.1 },
	{ at = Vector2.new(0.26, 0.24), size = Vector2.new(0.48, 0.52), go = Vector2.new(3.2, 2.5), pitch = 2.3 },
	{ at = Vector2.new(0.24, -0.27), size = Vector2.new(0.56, 0.6), go = Vector2.new(1.6, -4.6), pitch = 0.5 },
}
local function split(toy: Kit.Toy, one: Plate, cf: CFrame)
	local part = one.body.pieces[1].part
	local size, color = part.Size, part.Color
	for order, p in PARTS do
		local shard = Vector3.new(size.X * p.size.X, size.Y * p.size.Y, size.Z)
		Kit.throw(toy.slot, {
			shape = if order == 3 then WEDGE else BLOCK,
			size = shard,
			color = if order == 2 then CRACK else color,
			material = ICE,
			from = (cf * CFrame.new(size.X * p.at.X, size.Y * p.at.Y, 0)).Position,
			to = Vector3.new(one.stop.X + p.go.X, 0.5 + math.abs(math.cos(p.pitch)) * shard.Y * 0.42, one.stop.Z + p.go.Y),
			rest = CFrame.Angles(0, one.yaw + (order - 2) * 0.35, 0) * CFrame.Angles(p.pitch, 0, Kit.spread(0.15)),
			rise = 15 + order * 4,
			spin = 0.7,
		})
	end
	for _, piece in one.body.pieces do
		piece.part:Destroy()
	end
	table.clear(one.body.pieces)
end

-- 넘어오는 판을 모두 한 프레임 옮긴다. 아직 움직이는 것이 있으면 true.
local function slide(toy: Kit.Toy): boolean
	local busy = false
	for _, one in toy.memo.plates :: { Plate } do
		if #one.body.pieces == 0 then
			continue
		end
		busy = true
		local past = toy.age - one.began
		if past < 0 then
			continue
		end
		local fall, push = math.min(1, past / TOPPLE), math.clamp((past - TOPPLE) / SLIDE, 0, 1)
		push = 1 - (1 - push) * (1 - push)
		local spot = one.from.Position:Lerp(one.touch, fall)
		spot = Vector3.new(spot.X, one.from.Y + (one.touch.Y - one.from.Y) * fall * fall, spot.Z):Lerp(one.stop, push)
		if past > TOPPLE then
			spot += Vector3.new(0, 1.1 * math.sin(math.min(1, (past - TOPPLE) / 0.16) * math.pi), 0)
		end
		local flat = CFrame.Angles(0, one.yaw * (fall + push) / 2, 0) * CFrame.Angles(math.pi / 2 + one.lean * push, 0, 0)
		local cf = CFrame.new(spot) * one.from.Rotation:Lerp(flat, fall ^ 1.3)
		if fall >= 1 and not one.landed then
			one.landed = true
			Kit.sound("toyThud", 1.2, 0.7 * one.loud)
			Kit.sound("toyRing", 0.9 + math.random() * 0.4, 0.5 * one.loud)
			Kit.shake(0.45 * one.loud)
			Kit.dust(one.touch, math.floor(7 * one.loud), 3)
			Kit.shower(one.touch, math.floor(4 * one.loud), 1.3, CRACK, ICE, 20)
		end
		if one.landed and one.breaks then
			split(toy, one, cf)
			continue
		end
		if past < TOPPLE + SLIDE then
			Kit.place(one.body, cf)
			continue
		end
		-- 다 멈췄으면 무더기에 맡긴다. 거기서 때맞춰 가라앉는다.
		for _, piece in one.body.pieces do
			local lies = cf * piece.offset
			Kit.throw(toy.slot, {
				shape = BLOCK,
				size = piece.part.Size,
				color = piece.part.Color,
				material = piece.part.Material,
				from = lies.Position,
				to = lies.Position,
				rest = lies.Rotation,
				rise = 0,
				hop = 0,
				held = true,
				stay = Kit.rest - 6.5 + math.random() * 1.2, -- 늦게 누운 만큼 일찍 가라앉는다
			})
			piece.part:Destroy()
		end
		table.clear(one.body.pieces)
	end
	return busy
end

local function names(body: Kit.Body): string
	return if body.pieces[1] then body.pieces[1].part.Name else ""
end

local Toy: Kit.Def = {
	omen = "crack",
	finish = "fall",
	both = function()
		return true -- 한쪽만 깨져도 건너편의 얼음이 뒤따라 넘어온다
	end,
	after = LONE + TOPPLE + LAST + 0.1, -- 가장 늦은 모습의 와르르 뒤
	hides = function(part)
		return part.Name == "Shard" or part.Name == "TorchHolder" or part.Name == "TorchFlame"
	end,
	make = function(toy, folder)
		local bodies: { Kit.Body } = {}
		for _, side in { -1, 1 } do
			for _, p in PANES do
				table.insert(bodies, {
					home = CFrame.new(at(toy, side, p[1], p[2], p[6])) * CFrame.Angles(0.05 * side, p[5] * 0.8, -p[5] * side),
					pieces = { Kit.piece(folder, "Pane", BLOCK, Vector3.new(p[3], p[4], 1.3), MID, ICE) },
				})
			end
			for _, p in SPIKES do
				table.insert(bodies, {
					home = CFrame.new(at(toy, side, p[1], p[2], 1.3)) * CFrame.Angles(0, p[5] * side * math.pi / 2, 0),
					pieces = { Kit.piece(folder, "Spike", WEDGE, Vector3.new(1.4, p[4], p[3]), PALE, ICE) },
				})
			end
			table.insert(bodies, {
				home = CFrame.new(at(toy, side, HINT[1], HINT[2], 3.1)) * CFrame.Angles(0, 0, HINT[3] * side),
				pieces = { Kit.piece(folder, "Hint", BLOCK, Vector3.new(3, 0.45, 0.3), CRACK, NEON) },
			})
			table.insert(bodies, {
				home = CFrame.new(at(toy, side, SHIELD[1], SHIELD[2], 2.9)) * CFrame.Angles(0.06, math.pi / 2 - 0.1 * side, 0),
				pieces = { Kit.piece(folder, "Shield", ROUND, Vector3.new(0.9, 5.2, 5.2), RED, METAL) },
			})
		end
		return bodies
	end,
	fill = function(toy, share)
		paint(toy, FULL, share * 0.7)
		for _, body in toy.bodies do
			if names(body) == "Hint" then
				local part = body.pieces[1].part
				part.Transparency = if share < 0.25 then 1 else 0
				part.Size = Vector3.new(2 + 9 * share, 0.45, 0.3)
			end
		end
	end,
	stand = function(toy, tease, jolt)
		-- 얼음은 흔들리지 않는다. 맞으면 안으로 눌렸다 튀어나오고, 들썩일 때는 판이 물결치듯 돋는다.
		for index, body in toy.bodies do
			local wave = if tease > 0 then math.max(0, math.sin((tease * 1.6 - (index % 10) * 0.06) * math.pi)) * 0.6 else 0
			Kit.place(body, CFrame.new(0, 0, wave + math.sin(jolt * 18) * jolt * 0.5) * body.home)
		end
	end,
	hit = function(_toy, point, fill)
		Kit.sound("toyRing", 1.7 + fill * 0.6, 0.35)
		Kit.sound("toyKnock", 1.6 + fill * 0.4, 0.3)
		Kit.shower(point, 3, 1.1, PALE, ICE, 15)
	end,
	step = function(toy)
		local memo, age = toy.memo, toy.age
		local kind = toy.round % 3 + 1
		local panel = Kit.panel(toy.slot)
		local bang = BANG[kind]
		local sides: { number } = if kind == 2 then { toy.side, -toy.side } else { toy.side }
		if not memo.list then
			memo.folder, memo.plates = toy.bodies[1].pieces[1].part.Parent, {}
			-- 금은 맞은 자리에서 뻗는다. 저절로 터지면 그 쪽 얼음 한가운데쯤에서.
			local point = toy.point
			local u = if point then math.abs(point.X - toy.x) else 22.5 + Kit.spread(2.5)
			local y = if point then point.Y else 12 + Kit.spread(3)
			u, y = math.clamp(u, panel.inner + 3, panel.outer - 3), math.clamp(y, 5, 20)
			local list: { Streak } = {}
			if kind == 2 then
				web(toy, list, toy.side, u, y, 6, 3)
				bridge(toy, list, toy.side)
				web(toy, list, -toy.side, 20, 20, 5, 1)
				for _, one in list do
					-- 건너편의 금은 다리가 닿은 뒤에 뻗는다.
					if (one.from.X - toy.x) * toy.side < -14 then
						one.turn = 3
					end
				end
			else
				web(toy, list, toy.side, u, y, 7, 6)
			end
			memo.list, memo.origin = list, at(toy, toy.side, u, y, 2)
			for _, body in toy.bodies do
				if names(body) == "Hint" then
					Kit.shed(body, "Hint")
				end
			end
		end
		local origin: Vector3 = memo.origin
		for turn, when in TICKS do
			if Kit.due(toy, "tick" .. turn, when) then
				local where = if kind == 2 and turn == 3 then at(toy, -toy.side, 20, 20, 3) else origin
				Kit.moment(toy, "crack", CFrame.new(where), false, turn - 1)
				-- 금이 뻗을 때마다 판이 한 번씩 툭 밀려 나온다.
				for _, body in toy.bodies do
					local p = body.home.Position
					if names(body) == "Pane" and (p - where).Magnitude < (if kind == 2 then 9 else turn * 9) then
						Kit.place(body, CFrame.new(0, 0, turn * 0.22) * body.home * CFrame.Angles(Kit.spread(0.04), Kit.spread(0.05), 0))
					end
				end
			end
		end
		grow(toy, memo.list)
		if Kit.due(toy, "hush", HUSH_AT) then
			paint(toy, HUSH, 0.8) -- 얼음이 어두워지고 금만 하얗게 남는다
			Kit.moment(toy, "hush", CFrame.new(origin))
		end
		if kind == 3 and Kit.due(toy, "drop", LONE) then
			-- 맞은 자리 곁의 판 하나가 툭 넘어온다. 땅에 닿는 순간 나머지가 터진다.
			local lone, gap = nil :: Kit.Body?, math.huge
			for _, body in toy.bodies do
				local p = body.home.Position
				local far = (p - origin).Magnitude
				if names(body) == "Pane" and (p.X - toy.x) * toy.side > 0 and p.Y < 15 and far > 5 and far < gap then
					lone, gap = body, far
				end
			end
			if lone then
				local p, size = lone.home.Position, lone.pieces[1].part.Size
				Kit.moment(toy, "drop", lone.home)
				for _, one in memo.list :: { Streak } do
					local middle = (one.from + one.to) / 2
					if math.abs(middle.X - p.X) < size.X / 2 + 0.5 and math.abs(middle.Y - p.Y) < size.Y / 2 + 0.5 then
						Kit.shed(one.body, "Crack") -- 그 판 위의 금은 판과 함께 사라진다
					end
				end
				topple(toy, lone, 18, 27, LONE, 0.8, 2)
			end
		end

		-- 쨍. 맞은 자리에서 둥글게 번진다.
		if Kit.due(toy, "smash", bang) then
			Kit.moment(toy, "smash", CFrame.new(origin), true, if kind == 2 then 1 else 0)
			for turn, side in sides do
				for order, one in PLATES[kind] do
					local body = toy.bodies[(if side < 0 then 0 else EACH) + one[1]]
					if names(body) == "Pane" and #body.pieces == 1 then
						topple(
							toy,
							body,
							one[2],
							one[3],
							bang + one[4] + (turn - 1) * 0.06,
							if order + turn == 2 then 1 else 0.6,
							if kind == 2 then 1 else 2
						)
					end
				end
			end
		end
		if age >= bang then
			local reach = (age - bang) * SPEED + 4
			for _, body in toy.bodies do
				local p, name = body.home.Position, names(body)
				local struck = (p.X - toy.x) * toy.side > 0
				local away = if struck then (p - origin).Magnitude else math.abs(math.abs(p.X - toy.x) - 20)
				if away > reach or name == "" or #body.pieces > 1 then
					continue -- 파트가 둘 이상이면 통째로 넘어오는 판이다
				elseif name == "Crack" then
					Kit.shed(body, "Crack")
				elseif not struck and kind ~= 2 then
					continue
				elseif name == "Shield" then
					free(toy, body)
				else
					burst(toy, body, if kind ~= 2 and name == "Pane" then 2 else 1)
				end
			end
		end
		if Kit.due(toy, "hole", bang + HOLE) then
			Kit.chip(toy, origin, 5)
			if kind == 2 then
				Kit.chip(toy, at(toy, -toy.side, 20, 20, 0), 3)
			end
		end
		if Kit.due(toy, "fall", bang + LAST) then
			Kit.moment(toy, "fall", CFrame.new(at(toy, toy.side, 23, 22, 2)))
			for _, side in sides do
				Kit.sweep(toy, toy.x + side * 13, toy.x + side * 33, 25)
			end
		end

		-- 여운: 남은 쪽의 얼음이 위에서부터 한 장씩 벽에서 떨어져 넘어온다.
		local left = false
		for index, body in toy.bodies do
			local name = names(body)
			if name == "" or #body.pieces > 1 or memo[index] then
				continue
			end
			left = true
			local order = EACH - 1 - (index - 1) % EACH
			if Kit.due(toy, index, bang + ECHO + order * 0.05) then
				if name == "Pane" and order % 2 == 0 then
					topple(toy, body, math.abs(body.home.X - toy.x) + Kit.spread(1.5), 8 + order * 1.3, age, 0.3, 0)
				elseif name == "Shield" then
					free(toy, body)
				else
					burst(toy, body, 1)
				end
			end
		end
		return not slide(toy) and not left and age >= bang + LANDED
	end,
	wreck = function(toy)
		local side = toy.side
		Kit.chip(toy, at(toy, side, 23, 12, 0), 5)
		Kit.chip(toy, at(toy, side, 23, 26, 0), 5)
	end,
	moments = moments,
}

return Toy
