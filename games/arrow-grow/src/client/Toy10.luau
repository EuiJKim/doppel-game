--!strict
-- 10번 성의 장치: 별 다섯. 깊은 성에서도 다섯 가운데 하나(15번, 20번 …)에 선다(Beyond.toy).
--   벽의 어두운 판에 붉은 별 넷이 박혀 있다. 맞을수록 하나씩 금빛으로 켜지고 빛줄로 이어진다. 다섯째 별의 자리는 비어 있다.
--   터지는 차례: 별이 음계처럼 차례로 울린다 → 빛줄이 한곳으로 모여 벽 앞에 다섯째 별이 태어난다 → 벽 칸이 별빛에 물들어 뽑혀 그리로 빨려 든다
--     → 숨을 멈춘다 → 쾅! 양쪽 벽의 윗줄이 통째로 넘어오고, 삼킨 벽돌과 별 조각이 마당 가득 쏟아진다.
--   세 가지 모습: 0 삼킬수록 커진 별이 마당에 떨어져 쾅 / 1 양쪽에 쌍둥이 별이 태어나 펑, 쾅 / 2 벽 칸이 은하처럼 돌다가 얼어붙고 한꺼번에 흩어진다
--   PC 에서는 성문 위가 이름판에 가린다. 그래서 태어나고 삼키고 터지는 것이 모두 성문 옆 벽 앞이다.

local Layout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Layout"))
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local Kit = require(script.Parent:WaitForChild("ToyKit"))

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local WHITE = Color3.new(1, 1, 1)
local RED, WARM = rgb(255, 70, 78), rgb(255, 150, 60) -- 안 켜진 별, 곧 켜질 별
local GOLD, AMBER, BEAM = rgb(255, 212, 64), rgb(255, 168, 36), rgb(170, 214, 255)
local VIOLET, PINK, TEAL = rgb(150, 104, 240), rgb(255, 128, 196), rgb(104, 210, 236)
local NIGHT = rgb(30, 26, 62) -- 별이 박힌 판. 어느 깊은 성의 벽에서도 별이 도드라진다
local PLASTIC, NEON = Enum.Material.SmoothPlastic, Enum.Material.Neon
local BLOCK, BALL, ROD, WEDGE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge

local SLOT = 10
local DEF = Config.Stages[SLOT]
local WALL = Layout.WALL_Z
local SIDE = DEF.gateW / 2 -- 성문 앞은 비운다
local OUTER = DEF.castleW / 2 - DEF.towerW -- 벽과 탑이 만나는 곳
local CORE = Vector3.new(32, 39, WALL + 7) -- 다섯째 별이 태어나는 자리(성 가운데에서, 바깥쪽이 +x)
local CORNER = Vector3.new(20.5, 57, WALL + 2) -- 건너편의 빛줄이 꺾이는 성문 모서리

-- 별 넷: 왼쪽 아래, 왼쪽 위, 오른쪽 위, 오른쪽 아래. { x, y, 크기 }
local STARS = { { -33.5, 10, 7 }, { -32.5, 29, 8.4 }, { 32.5, 29, 8.4 }, { 33.5, 10, 7 } }
local PAIRS = { { 1, 2 }, { 4, 3 } } -- 왼쪽과 오른쪽의 아래 별, 위 별
local DEEP = 1.7 -- 별의 두께
local SCALE = { 1, 1.125, 1.25, 1.5, 2 } -- 도 레 미 솔 도

-- 때(초)
local NOTE = 0.09 -- 별과 별 사이
local CLIMB, BORN = 0.3, 0.52
local PULL, PULL_GAP, PULL_FOR = 0.64, 0.035, 0.34
local BLAST = 0.34 -- 터진 별이 커지며 사라지는 시간
local DROP = 0.16 -- 큰 별이 떨어지는 시간
local ROW = DEF.wallH * 0.67 -- 터질 때 이보다 높은 벽이 통째로 밀려 나온다

-- 모습마다: 숨을 멈추는 때, 터지는 때, 터지는 자리, 뽑히는 칸(터지는 쪽, 건너편), 함께 빨려 드는 부스러기(한쪽), 연기 색.
type Look = { hush: number, boom: number, at: Vector3, near: number, far: number, crumbs: number, fog: { Color3 } }
local LOOKS: { Look } = {
	{ hush = 1.24, boom = 1.62, at = Vector3.new(34, 10, WALL + 16), near = 8, far = 0, crumbs = 6, fog = { AMBER, PINK, VIOLET } },
	{ hush = 1.42, boom = 1.62, at = CORE, near = 5, far = 3, crumbs = 2, fog = { VIOLET, PINK, TEAL } },
	{ hush = 1.38, boom = 1.6, at = Vector3.new(35, 33, WALL + 12), near = 8, far = 0, crumbs = 5, fog = { TEAL, VIOLET, PINK } },
}
local FIRST_HUSH, FIRST = 1.1, 1.26 -- 쌍둥이 가운데 건너편 것이 숨을 멈추는 때와 터지는 때

-- 마지막 터짐이 번쩍여도 되었는가. 아니면 빛나지 않는 금빛으로 작게 그린다.
local bright = false

local moments: { [string]: Kit.Moment } = {}

----------------------------------------------------------------------------------------------------
-- 별 하나는 쐐기 다섯이다. 쐐기마다 뾰족한 끝 하나를 맡아 바람개비처럼 겹친다.

local WIDE, TALL = 0.9511, 0.6910 -- 쐐기의 두 변(별의 반지름이 1일 때)

-- 반지름이 radius 인 별의 index 번째 끝이 놓일 곳.
local function tip(index: number, radius: number): CFrame
	local angle = math.rad(90 + index * 72)
	local out = Vector3.new(math.cos(angle), math.sin(angle), 0)
	local turned = angle + math.rad(72)
	local mid = Vector3.new(math.cos(turned), math.sin(turned), 0)
	local up, back = -mid, (mid * 0.309 - out).Unit
	return CFrame.fromMatrix((out - mid * 0.382) * radius / 2, up:Cross(back), up, back)
end

local function star(folder: Instance, home: CFrame, radius: number, color: Color3, material: Enum.Material): Kit.Body
	local pieces: { Kit.Piece } = {}
	for index = 1, 5 do
		local size = Vector3.new(DEEP, TALL * radius, WIDE * radius)
		table.insert(pieces, Kit.piece(folder, "StarTip", WEDGE, size, color, material, tip(index, radius)))
	end
	return { home = home, pieces = pieces }
end

-- 별을 그 크기로 바꾼다. 놓는 것은 따로 한다.
local function swell(body: Kit.Body, radius: number, deep: number?)
	for index, piece in body.pieces do
		piece.part.Size = Vector3.new(deep or DEEP, TALL * radius, WIDE * radius)
		piece.offset = tip(index, radius)
	end
end

local function paint(body: Kit.Body, color: Color3, material: Enum.Material, clear: number?)
	for _, piece in body.pieces do
		piece.part.Color = color
		piece.part.Material = material
		piece.part.Transparency = clear or 0
	end
end

-- 두 점을 잇는 빛줄. share 만큼만 뻗는다.
local function stretch(body: Kit.Body, from: Vector3, to: Vector3, share: number)
	local reach = from:Lerp(to, math.max(0.02, share))
	local part = body.pieces[1].part
	part.Size = Vector3.new((reach - from).Magnitude, 1.3, 1.3)
	part.Transparency = 0
	body.home = CFrame.lookAt((from + reach) / 2, to) * CFrame.Angles(0, math.pi / 2, 0)
	Kit.place(body, body.home)
end

local function beam(folder: Instance, at: CFrame): Kit.Body
	local made = Kit.piece(folder, "StarBeam", ROD, Vector3.new(1, 1.3, 1.3), BEAM, NEON)
	made.part.Transparency = 1
	return { home = at, pieces = { made } }
end

-- 성 가운데에서 본 자리를 그 쪽의 진짜 자리로.
local function spot(toy: Kit.Toy, at: Vector3, side: number): Vector3
	return Vector3.new(toy.x + at.X * side, at.Y, at.Z)
end

-- 켜지는 차례. 맞힌 별이 다음에 켜진다.
local function order(toy: Kit.Toy): { number }
	local list = toy.memo.order
	if not list then
		list = { 2, 1, 3, 4 }
		toy.memo.order = list
	end
	return list
end

----------------------------------------------------------------------------------------------------
-- 순간

-- 첫 별이 울린다.
function moments.ring(_slot, at)
	Kit.sound("toyRing", SCALE[1], 0.7)
	Kit.dust(at.Position, 4, 3)
end

-- 다음 별이 울린다. power 는 몇 번째인가.
function moments.note(_slot, at, _light, power)
	Kit.sound("toyRing", SCALE[power] or 1, 0.7)
	Kit.dust(at.Position, 4, 3)
end

-- 빛줄이 한곳으로 모인다.
function moments.climb(_slot, _at)
	Kit.sound("toyWhoosh", 1.5, 0.45)
end

-- 다섯째 별이 태어난다.
function moments.born(_slot, at)
	Kit.sound("toyRing", SCALE[5], 1)
	Kit.dust(at.Position, 8, 6)
end

-- 벽이 뜯겨 나간다. 별이 박혀 있던 판도 깨진다.
function moments.pull(slot, at)
	local p = at.Position
	Kit.sound("toyKnock", 0.55, 0.9)
	Kit.sound("toyWhoosh", 0.5, 0.9)
	Kit.shake(0.55)
	Kit.dust(p, 14, 9)
	Kit.puff(slot, p + Vector3.new(0, -16, 2), 10, rgb(196, 190, 226), false)
	Kit.shower(p + Vector3.new(0, -8, 1), 5, 3.4, NIGHT, PLASTIC, 20)
end

-- 칸 하나를 꿀꺽 삼킨다. 삼킬수록 소리가 높아진다.
function moments.gulp(_slot, at, _light, power)
	Kit.sound("toyPop", 1.3 + power * 1.1, 0.25)
	Kit.dust(at.Position, 2, 3)
end

-- 은하가 점점 빠르게 돈다.
function moments.spin(_slot, at)
	Kit.sound("toyWhoosh", 1.3, 0.6)
	Kit.dust(at.Position, 6, 8)
end

-- 숨을 멈춘다.
function moments.hush(_slot, _at)
	Kit.sound("toyHiss", 2.6, 0.4)
end

-- 큰 별이 떨어진다.
function moments.fall(_slot, _at)
	Kit.sound("toyRocket", 1.3, 0.8)
end

-- 쌍둥이 가운데 먼저 터지는 별. 늘 번쩍이지 않는다(흰 빛은 마지막 한 번뿐이다).
function moments.pop(slot, at)
	local p = at.Position
	Kit.sound("toyPop", 0.9, 0.8)
	Kit.sound("toyBoom", 1.1, 0.5)
	Kit.sound("toyRing", 1.5, 0.8)
	Kit.shake(0.8)
	Kit.dust(p, 14, 9)
	Kit.puff(slot, Vector3.new(p.X, 6, WALL + 6), 11, TEAL, false, 0.08)
	Kit.shower(p, 4, 2.3, GOLD, NEON, 34, BALL)
	Kit.shower(p, 3, 2.1, BEAM, NEON, 38)
end

-- 가장 크게 터진다. power 는 모습의 번호(0~2).
function moments.nova(slot, at, light, power)
	local p = at.Position
	local look = LOOKS[power + 1]
	bright = light
	Kit.sound("toyCrash", 0.5, 1)
	Kit.sound("toyBoom", 0.8, 0.9)
	Kit.sound("toyRing", 0.75, 1)
	Kit.shake(1.1)
	for n = -1, 1 do
		-- 연기는 벽 쪽 바닥에만 깐다. 가운데는 튀어나오는 벽돌과 별 조각이 보이게 비운다.
		Kit.dust(p + Vector3.new(n * 10, 0, 0), 12, 9)
		Kit.puff(slot, Vector3.new(p.X + n * 13, 5, WALL + 5), 12 - math.abs(n) * 2, look.fog[n + 2], false, 0.08 + math.abs(n) * 0.05)
	end
	if light then
		Kit.sparkle(p, GOLD, 24)
		Kit.sparkle(p + Vector3.new(0, 4, 0), BEAM, 16)
	end
	-- 별가루
	Kit.shower(p, 5, 2.6, GOLD, NEON, 38, BALL)
	Kit.shower(p, 4, 2.2, BEAM, NEON, 44)
	Kit.shower(p, 3, 2.4, PINK, NEON, 34, BALL)
end

----------------------------------------------------------------------------------------------------
-- 터진 뒤 쏟아지는 것

-- 빨려 드는 것 하나.
type Brick = {
	body: Kit.Body,
	big: boolean, -- 뽑힌 벽 칸인가. 아니면 부스러기
	from: Vector3,
	size: Vector3,
	color: Color3,
	side: number,
	at: number,
	turn: number,
	glow: Color3,
	ate: boolean,
}
type Core = { body: Kit.Body, side: number, ate: number, gulp: number, hush: number, boom: number }

-- 별빛에 물든 벽. 밤의 벽은 어두워서 그대로 날리면 안 보인다.
local GLOWS = { rgb(178, 150, 255), rgb(255, 156, 206), rgb(140, 220, 244) }
local PALE = rgb(206, 200, 255)

-- 한쪽 마당에 쌓이는 자리 { 성문 옆에서, 벽에서, 몇 층 }. 앞의 것부터 쓴다. 뒤의 둘은 한 박자 늦게 떨어진다.
local PILE = {
	{ 1, 10, 0 },
	{ 12, 9, 0 },
	{ 6, 21, 0 },
	{ 22, 13, 0 },
	{ 7, 13, 1 },
	{ 17, 24, 0 },
	{ 17, 13, 1 },
	{ 30, 21, 0 },
	{ 11, 20, 1 },
	{ 1, 27, 0 },
	{ 13, 15, 2 },
}
local LATE = 9 -- 이 번째 뒤의 벽돌은 늦게 떨어진다

-- 벽돌 하나가 from 에서 날아가 마당의 index 번째 자리에 눕는다.
local function rain(toy: Kit.Toy, index: number, from: Vector3, side: number, rise: number)
	local place, look = PILE[index], Kit.look(toy.slot)
	local late = index > LATE
	local size = Kit.grown(Vector3.new(9 + math.random() * 2, 8 + math.random() * 3, 6.5))
	local lit = index % 3 -- 1은 아직 빛나고, 2는 물만 들었고, 0은 벽 그대로다
	local glow = GLOWS[(index + index // 3) % 3 + 1]
	local dark = 1 - math.max(look.wall.R, look.wall.G, look.wall.B)
	Kit.throw(toy.slot, {
		shape = BLOCK,
		size = size,
		color = if lit == 1
			then glow
			elseif lit == 2 then look.wall:Lerp(glow, 0.85)
			else look.wall:Lerp(PALE, dark * (0.8 + math.random() * 0.2)),
		material = if lit == 1 then NEON else look.wallMaterial,
		from = if late then Vector3.new(toy.x + side * (SIDE + 6 + index % 2 * 9), ROW - 6, WALL + 3) else from,
		to = Vector3.new(
			toy.x + side * (SIDE + size.X * 0.55 + 1 + place[1] + Kit.spread(1.5)),
			size.Y * 0.36 + place[3] * math.min(size.Y * 0.62, 6.5),
			WALL + place[2] + Kit.spread(1.5)
		),
		rest = CFrame.Angles(Kit.spread(0.45), math.random() * 6, Kit.spread(0.45)),
		rise = if late then 8 else rise,
		spin = Kit.spread(9),
		wait = if late then BLAST + 0.04 + index % 2 * 0.1 else nil,
	})
end

-- 터진 별의 뾰족한 끝이 마당에 꽂힌다. 깨진 별이 남아 한동안 반짝인다.
local function shard(toy: Kit.Toy, index: number, from: Vector3, side: number)
	local size = Kit.grown(Vector3.new(2.2, 7.6, 10.5))
	Kit.throw(toy.slot, {
		shape = WEDGE,
		size = size,
		color = if index % 2 == 0 then AMBER else GOLD,
		material = NEON,
		from = from + tip(index, 7).Position,
		to = Vector3.new(toy.x + side * (SIDE + 8 + index * 5 + Kit.spread(2)), 3.4, WALL + 24 + (index * 7) % 8),
		rest = CFrame.Angles(0, math.random() * 6, 0) * CFrame.Angles(-1.1 + Kit.spread(0.35), 0, Kit.spread(0.4)),
		rise = 24 + index * 6,
		spin = Kit.spread(16),
		hop = 0.1,
	})
end

----------------------------------------------------------------------------------------------------
-- 터지는 차례

-- from 에서 over 쪽으로 부풀어 to 로 휘어 드는 길.
local function bend(from: Vector3, over: Vector3, to: Vector3, share: number): Vector3
	return from:Lerp(over, share):Lerp(over:Lerp(to, share), share)
end

-- 별 index 에서 다섯째 별까지의 길. 건너편의 별은 성문 위로 돌아서 간다.
local function route(toy: Kit.Toy, round: number, index: number): { Vector3 }
	local side = if index <= 2 then -1 else 1
	local path = { toy.bodies[index].home.Position }
	if index == 1 or index == 4 then
		table.insert(path, toy.bodies[if side < 0 then 2 else 3].home.Position)
	end
	if round ~= 1 and side ~= toy.side then
		table.insert(path, spot(toy, CORNER, side))
		table.insert(path, spot(toy, CORNER, toy.side))
		table.insert(path, spot(toy, CORE, toy.side))
	else
		table.insert(path, spot(toy, CORE, side))
	end
	return path
end

-- 길의 share 만큼 간 자리.
local function along(path: { Vector3 }, share: number): Vector3
	local most = #path - 1
	local now = math.clamp(math.floor(share * most) + 1, 1, most)
	return path[now]:Lerp(path[now + 1], share * most - now + 1)
end

-- 벽 칸을 뽑고, 그 자리에서 부스러기도 몇 개 떼어 낸다.
local function snatch(toy: Kit.Toy, look: Look, folder: Instance): { Brick }
	local bricks: { Brick } = {}
	for _, side in { toy.side, -toy.side } do
		local most = if side == toy.side then look.near else look.far
		if most == 0 then
			continue
		end
		local taken = Kit.take(toy, toy.x + side * SIDE, toy.x + side * OUTER, 0, ROW, spot(toy, CORE, side), most)
		for index, cell in taken do
			table.insert(bricks, {
				body = toy.bodies[Kit.lift(toy, cell)],
				big = true,
				from = cell.cf.Position,
				size = cell.size,
				color = cell.color,
				side = side,
				at = PULL + (index - 1) * PULL_GAP,
				turn = (index - 1) / #taken * math.pi * 2,
				glow = GLOWS[(index + index // 3) % 3 + 1],
				ate = false,
			})
		end
		for index = 1, look.crumbs do
			local glow = GLOWS[index % 3 + 1]
			local size = Vector3.new(3, 2.4, 2.4) * (0.8 + math.random() * 0.5)
			local home = CFrame.new(spot(toy, Vector3.new(SIDE + 3 + math.random() * 18, 6 + math.random() * 30, WALL + 2), side))
			local body: Kit.Body = { home = home, pieces = { Kit.piece(folder, "Lifted", BLOCK, size, glow, NEON) } }
			table.insert(toy.bodies, body)
			table.insert(bricks, {
				body = body,
				big = false,
				from = home.Position,
				size = size,
				color = glow,
				side = side,
				at = PULL + 0.05 + index * 0.04,
				turn = index * 2.4,
				glow = glow,
				ate = false,
			})
		end
	end
	return bricks
end

-- 다섯째 별의 지금 자리.
local function heart(toy: Kit.Toy, round: number, core: Core): Vector3
	local look = LOOKS[round + 1]
	local home, to = spot(toy, CORE, core.side), spot(toy, look.at, core.side)
	if round == 0 then
		-- 배가 부른 별은 잠깐 떠올랐다가 마당으로 떨어진다.
		local up = Kit.share(toy, look.hush, look.boom - DROP)
		local share = Kit.share(toy, look.boom - DROP, look.boom)
		local top = home + Vector3.new(0, 4 * up * (2 - up), 0)
		return Vector3.new(top.X + (to.X - top.X) * share, top.Y + (to.Y - top.Y) * share * share, top.Z + (to.Z - top.Z) * share)
	end
	local share = Kit.share(toy, PULL, PULL + 0.3)
	return home:Lerp(to, share * share * (3 - 2 * share))
end

-- 빨려 드는 것의 지금 자리. share 는 얼마나 빨려 들었는가.
local function pulled(toy: Kit.Toy, round: number, brick: Brick, core: Vector3, clock: number, share: number): Vector3
	local from, ease = brick.from, share * share * (3 - 2 * share)
	local at: Vector3
	if round == 0 then
		-- 앞으로 불쑥 나왔다가 휘어 든다.
		at = bend(from, Vector3.new(from.X + brick.side * 5, from.Y + 3, WALL + 22), core, ease)
	elseif round == 2 then
		-- 은하: 비스듬히 누운 고리를 점점 빠르게 돈다.
		local angle = brick.turn + (clock - PULL) * (clock - PULL) * 11
		local wide = if brick.big then 16 else 9
		at = from:Lerp(
			core
				+ Vector3.new(
					math.cos(angle) * wide,
					math.sin(angle) * wide * 0.56 + math.cos(angle) * 4 * brick.side,
					math.sin(angle) * wide * -0.56
				),
			ease
		)
	else
		-- 소용돌이: 돌면서 가운데로 좁혀 든다.
		local away = from - core
		local turned = CFrame.Angles(0, 0, -brick.side * ease * 4) * Vector3.new(away.X, away.Y, 0) * (1 - ease)
		at = Vector3.new(core.X + turned.X, core.Y + turned.Y, from.Z + (core.Z - from.Z) * ease + math.sin(ease * math.pi) * 7)
	end
	local out = math.max(SIDE + 3, (at.X - toy.x) * brick.side) -- 성문 앞은 비운다
	return Vector3.new(toy.x + out * brick.side, at.Y, at.Z + (if round == 0 then 0 else math.sin(share * math.pi) * 4))
end

-- 한쪽에서 쏟아진다. 그쪽 벽의 윗줄은 통째로 밀려 나오고, 마당에는 벽돌과 별 조각이 쌓인다.
local function spill(toy: Kit.Toy, round: number, side: number, middle: Vector3)
	local near = side == toy.side
	local own = near or round == 1 -- 이쪽에 터진 별이 있다
	Kit.sweep(toy, toy.x + side * (SIDE + 0.5), toy.x + side * OUTER, ROW)
	local froms: { Vector3 } = {}
	for _, brick in toy.memo.bricks or {} do
		if brick.side == side then
			if brick.big and round == 2 then
				table.insert(froms, brick.body.home.Position) -- 은하는 돌던 자리에서 흩어진다
			end
			Kit.shed(brick.body, "Lifted")
		end
	end
	for index = 1, if near then #PILE else 7 do
		local from: Vector3
		if own then
			-- 한 점이 아니라 별만 한 자리에서 꽃처럼 벌어진다.
			local angle = index * 2.4
			from = froms[index]
				or Vector3.new(
					toy.x + side * math.max(SIDE + 7, (middle.X - toy.x) * side + math.cos(angle) * 8),
					math.max(6, middle.Y + math.sin(angle) * 8),
					middle.Z + 2
				)
		else
			from = spot(toy, Vector3.new(SIDE + 5 + index % 3 * 7, 18 + index * 5, WALL + 3), side) -- 건너편은 벽에서 터져 나온다
		end
		rain(
			toy,
			index,
			from,
			side,
			if own and round == 0 then 30 + index * 7 % 9 * 6 elseif own then 8 + index * 11 % 42 else 10 + index * 3
		)
	end
	for index = 1, 5 do
		if (index <= 3) == near then
			shard(toy, index, if own then middle else spot(toy, Vector3.new(SIDE + 12, 34, WALL + 4), side), side)
		end
	end
end

-- 터지기 시작했다. 울리는 차례를 정하고, 터지는 동안 쓸 빛줄을 미리 만든다.
--   한 프레임이 길어 어느 때를 건너뛰어도 뒤의 일이 멈추지 않게, 만드는 것은 모두 떼는 것보다 먼저 한다.
local function begin(toy: Kit.Toy, round: number, folder: Instance)
	local memo = toy.memo
	-- 맞힌 별부터, 저절로면 볼 때마다 다른 별부터.
	local first = if toy.from >= 1 and toy.from <= 4 then toy.from else ({ 1, 4, 2 })[round + 1]
	local list = { first }
	for n = 1, 3 do
		table.insert(list, (first - 1 + n * (if first > 2 then 3 else 1)) % 4 + 1)
	end
	memo.list = list
	memo.beams = {}
	for index = 2, 3 do
		local path = route(toy, round, index)
		for n = 1, #path - 1 do
			local made = beam(folder, toy.bodies[index].home)
			table.insert(toy.bodies, made)
			table.insert(
				memo.beams,
				{ body = made, from = path[n], to = path[n + 1], first = (n - 1) / (#path - 1), last = n / (#path - 1) }
			)
		end
	end
	Kit.moment(toy, "ring", toy.bodies[first].home)
end

-- 별 넷이 차례로 울리며 부푼다. 흰빛으로 번쩍이지 않고 금빛으로만 부푼다.
local function ring(toy: Kit.Toy)
	for turn, index in toy.memo.list do
		local began = (turn - 1) * NOTE
		if toy.age < began then
			continue
		end
		if turn > 1 and Kit.due(toy, "note" .. turn, began) then
			Kit.moment(toy, "note", toy.bodies[index].home, false, turn)
		end
		local body = toy.bodies[index]
		local past = math.min(1, (toy.age - began) / 0.24)
		if past < 1 or Kit.due(toy, "calm" .. index, 0) then
			local up = math.sin(past * math.pi)
			swell(body, STARS[index][3] * (1 + up * 0.34))
			Kit.place(body, body.home * CFrame.new(0, 0, up * 1.2) * CFrame.Angles(0, 0, past * math.pi * 0.4))
		end
	end
end

-- 별 모양이 커지며 사라진다. 번쩍여도 될 때만 희고 크게 빛나고, 아니면 빛나지 않는 금빛으로 작게 그린다.
local function fade(core: Core, middle: Vector3, share: number, light: boolean)
	local open = 1 - (1 - share) ^ 3
	middle += Vector3.new(core.side * 1.2, 0, 0) -- 성문 앞으로 뻗지 않게
	if light then
		paint(core.body, GOLD:Lerp(WHITE, 1 - share), NEON, 0.2 + share * 0.8)
	else
		paint(core.body, GOLD, PLASTIC, 0.5 + share * share * 0.5)
		middle += Vector3.new(0, 0, 8) -- 벽돌에 묻히지 않게 앞에 그린다
	end
	swell(core.body, if light then 8 + open * 24 else 11 + open * 7, 0.8)
	Kit.place(core.body, CFrame.new(middle) * CFrame.Angles(0, 0, share * 0.5 * core.side))
end

local function step(toy: Kit.Toy): boolean
	local round, age, memo = toy.round % 3, toy.age, toy.memo
	local look = LOOKS[round + 1]
	if not memo.folder then
		memo.folder = toy.bodies[1].pieces[1].part.Parent
		begin(toy, round, memo.folder)
	end
	local folder: Instance = memo.folder
	if age < PULL then
		ring(toy)
	end

	-- 빛줄이 다섯째 별의 자리로 모인다.
	if Kit.due(toy, "climb", CLIMB) then
		Kit.moment(toy, "climb", CFrame.new(spot(toy, CORE, toy.side)))
	end
	if age >= CLIMB and age < PULL then
		local share = Kit.share(toy, CLIMB, BORN)
		for _, line in memo.beams do
			if share > line.first then
				stretch(line.body, line.from, line.to, math.min(1, (share - line.first) / (line.last - line.first)))
			end
		end
	end

	-- 다섯째 별이 태어난다. 쌍둥이면 양쪽에.
	if Kit.due(toy, "born", BORN) then
		local cores: { Core } = {}
		local sides: { number } = if round == 1 then { toy.side, -toy.side } else { toy.side }
		for index, side in sides do
			local body = star(folder, CFrame.new(spot(toy, CORE, side)), 1, GOLD, NEON)
			table.insert(toy.bodies, body)
			table.insert(cores, {
				body = body,
				side = side,
				ate = 0,
				gulp = -1,
				hush = if index == 2 then FIRST_HUSH else look.hush,
				boom = if index == 2 then FIRST else look.boom,
			})
			Kit.moment(toy, "born", body.home)
		end
		memo.cores = cores
	end
	local cores: { Core } = memo.cores or {}
	if #cores == 0 then
		return false
	end

	-- 벽 칸과 별 넷이 뽑혀 나온다. 별은 빛 한 알로 줄어 빛줄의 길을 따라간다.
	if Kit.due(toy, "pull", PULL) then
		memo.bricks = snatch(toy, look, folder)
		for _, line in memo.beams do
			Kit.shed(line.body, "StarBeam")
		end
		memo.paths = {}
		for index = 1, 4 do
			memo.paths[index] = route(toy, round, index)
			local body = toy.bodies[index]
			if index == 2 or index == 3 then
				Kit.moment(toy, "pull", body.home)
			end
			Kit.shed(body, "StarTip")
			table.insert(body.pieces, Kit.piece(folder, "StarSeed", BALL, Vector3.one * 3.6, GOLD, NEON))
		end
		for n = 1, 2 do
			Kit.shed(toy.bodies[4 + n], "StarBeam")
			Kit.shed(toy.bodies[6 + n], "StarBoard")
		end
	end
	local bricks: { Brick } = memo.bricks or {}
	if age >= PULL then
		for index = 1, 4 do
			local body = toy.bodies[index]
			local share = Kit.share(toy, PULL + index * 0.03, PULL + 0.26 + index * 0.03)
			if share >= 1 then
				Kit.shed(body, "StarSeed")
			else
				Kit.place(body, CFrame.new(along(memo.paths[index], share)))
			end
		end
		-- 은하는 숨을 멈추면 그 자리에 얼어붙는다.
		local clock = if round == 2 then math.min(age, look.hush) else age
		for index, brick in bricks do
			local core = cores[if round == 1 and brick.side ~= toy.side then 2 else 1]
			local share = math.clamp((clock - brick.at) / PULL_FOR, 0, 1)
			if brick.ate or share <= 0 or age >= core.boom or (round == 2 and age > look.hush + 0.02) then
				continue
			end
			local middle = heart(toy, round, core)
			if share >= 1 and (round < 2 or not brick.big) then
				brick.ate = true
				core.ate += if brick.big then 1 else 0.3
				Kit.shed(brick.body, "Lifted")
				if brick.big then
					core.gulp = age
					Kit.moment(toy, "gulp", CFrame.new(middle), false, index / #bricks)
				end
				continue
			end
			local at = pulled(toy, round, brick, middle, clock, share)
			local part = brick.body.pieces[1].part
			part.Size = brick.size * (1 - share * (if round == 2 then 0.34 else 0.62))
			part.Color = brick.color:Lerp(brick.glow, math.min(1, 0.3 + share * 2))
			if share > 0.2 then
				part.Material = NEON
			end
			brick.body.home = CFrame.new(at) * CFrame.Angles(share * 3 + index, share * 5 + clock * 2, share * 2 * brick.side)
			Kit.place(brick.body, brick.body.home)
		end
	end

	if round == 2 and Kit.due(toy, "spin", look.hush - 0.3) then
		Kit.moment(toy, "spin", CFrame.new(heart(toy, round, cores[1])))
	end
	if Kit.due(toy, "hush", look.hush) then
		Kit.moment(toy, "hush", CFrame.new(heart(toy, round, cores[1])))
	end
	if round == 0 and age >= look.hush and age < look.boom then
		local land = spot(toy, look.at, toy.side)
		Kit.shade(toy.slot, Vector3.new(land.X, 0, land.Z), 34, 26, Kit.share(toy, look.hush, look.boom))
		if Kit.due(toy, "fall", look.boom - DROP) then
			Kit.moment(toy, "fall", CFrame.new(heart(toy, round, cores[1])))
		end
	end

	-- 다섯째 별: 태어나고, 삼킬 때마다 불룩해지고, 숨을 멈추고, 터진다.
	local done = true
	for index, core in cores do
		local middle = heart(toy, round, core)
		if age < core.boom then
			done = false
			local grown = Kit.share(toy, BORN, BORN + 0.12)
			local radius = 5.5 * grown * (1 + math.sin(grown * math.pi) * 0.5) + core.ate * (if round == 0 then 0.72 else 0.6)
			radius += math.max(0, 1 - (age - core.gulp) / 0.12) * 1.6
			local held = Kit.share(toy, core.hush, core.hush + 0.08)
			if round == 0 then
				radius *= 1 + held * 0.08 * math.sin(age * 90) -- 터질 듯이 떤다
			else
				radius += (2.4 - radius) * held -- 콩알만 해진다
			end
			if held > 0 then
				middle += Vector3.new(math.sin(age * 130), math.cos(age * 111), 0) * 0.35
			end
			paint(core.body, if held >= 1 and round > 0 then WHITE else GOLD, NEON) -- 콩알만 해진 뒤에만 희다
			swell(core.body, math.max(0.5, radius), if round == 0 then DEEP + core.ate * 0.25 else nil)
			Kit.place(core.body, CFrame.new(middle) * CFrame.Angles(0, 0, (age - BORN) * (age - BORN) * (if round == 0 then 5 else 9)))
			continue
		end
		local last = index == 1
		if Kit.due(toy, "boom" .. index, core.boom) then
			Kit.shade(toy.slot, nil)
			for n = 1, 4 do
				Kit.shed(toy.bodies[n], "StarSeed")
			end
			spill(toy, round, core.side, middle)
			if round ~= 1 then
				spill(toy, round, -core.side, middle) -- 건너편 벽도 함께 무너진다
			end
			bright = false
			Kit.moment(toy, if last then "nova" else "pop", CFrame.new(middle), last, round)
			core.ate = if bright then 1 else 0 -- 이제부터는 번쩍이는가를 적어 둔다
		end
		local share = Kit.share(toy, core.boom, core.boom + BLAST)
		if share < 1 then
			done = false
			fade(core, middle, share, core.ate == 1)
		elseif #core.body.pieces > 0 then
			Kit.shed(core.body, "StarTip")
		end
	end
	return done
end

----------------------------------------------------------------------------------------------------

local Toy: Kit.Def = {
	omen = "ring",
	finish = "nova",
	both = function()
		return true
	end,
	after = 1.9, -- 가장 늦은 쾅(1.62초)을 보고 나서
	hides = function(part)
		return part.Name == "TorchHolder" or part.Name == "TorchFlame"
	end,
	make = function(toy, folder)
		toy.memo.order, toy.memo.lit = nil, 0
		local bodies: { Kit.Body } = {}
		for _, def in STARS do
			table.insert(bodies, star(folder, CFrame.new(toy.x + def[1], def[2], WALL + 1.9), def[3], RED, PLASTIC))
		end
		for _, side in { -1, 1 } do
			table.insert(bodies, beam(folder, CFrame.new(toy.x + side * 30, 20, WALL + 0.9)))
		end
		for _, side in { -1, 1 } do
			local board = Kit.piece(folder, "StarBoard", BLOCK, Vector3.new(16.5, 38, 0.8), NIGHT, PLASTIC)
			table.insert(bodies, { home = CFrame.new(toy.x + side * 32.6, 20, WALL + 0.4), pieces = { board } })
		end
		return bodies
	end,
	fill = function(toy, share)
		local list = order(toy)
		local lit = math.floor(share * 4 + 0.01)
		for turn, index in list do
			local body = toy.bodies[index]
			if turn <= lit then
				paint(body, GOLD, NEON)
			elseif turn == lit + 1 and share * 4 - lit > 0.1 then
				paint(body, WARM, PLASTIC)
			else
				paint(body, RED, PLASTIC)
			end
		end
		-- 켜진 별끼리 이어진다. 같은 쪽 둘이 켜지면 서로, 건너편의 별과 짝이면 성문 모서리 쪽으로 한 줄기.
		local back = Vector3.new(0, 0, -1)
		for n, pair in PAIRS do
			local low = (table.find(list, pair[1]) or 9) <= lit
			local high = (table.find(list, pair[2]) or 9) <= lit
			local link = toy.bodies[4 + n]
			if low and high then
				stretch(link, toy.bodies[pair[1]].home.Position + back, toy.bodies[pair[2]].home.Position + back, 1)
			elseif (low or high) and lit >= 2 then
				local from = toy.bodies[pair[if high then 2 else 1]].home.Position + back
				stretch(link, from, spot(toy, CORNER, n * 2 - 3), if high then 0.55 else 0.35)
			else
				link.pieces[1].part.Transparency = 1
			end
		end
		if lit > (toy.memo.lit or 0) and toy.phase == "stand" then
			Kit.sound("toyRing", SCALE[lit], 0.45)
		end
		toy.memo.lit = lit
	end,
	hit = function(toy, point, fill)
		-- 맞힌 별이 다음 차례가 된다.
		local list, best, gap = order(toy), 1, math.huge
		for index = 1, 4 do
			local far = (toy.bodies[index].home.Position - point).Magnitude
			if far < gap then
				best, gap = index, far
			end
		end
		local lit = toy.memo.lit or 0
		local now = table.find(list, best) or 1
		if now > lit + 1 then
			table.remove(list, now)
			table.insert(list, lit + 1, best)
		end
		Kit.sound("toyRing", 1 + fill, 0.35)
		Kit.shower(point, 2, 1.3, GOLD, NEON, 16, BALL)
	end,
	-- 쉴 때는 별이 하나씩 빙그르르 돈다.
	stand = function(toy, tease, jolt)
		for index = 1, 4 do
			local body = toy.bodies[index]
			local turns = math.clamp(tease * 1.9 - (index - 1) * 0.3, 0, 1)
			local up = if tease > 0 then math.sin(turns * math.pi) else 0
			swell(body, STARS[index][3] * (1 + up * 0.16 + jolt * 0.08))
			Kit.place(
				body,
				body.home * CFrame.new(0, 0, up * 0.8) * CFrame.Angles(0, 0, turns * math.pi * 0.4 + math.sin(jolt * 20) * jolt * 0.12)
			)
		end
	end,
	step = step,
	wreck = function(toy)
		for index, def in STARS do
			Kit.chip(toy, Vector3.new(toy.x + def[1], def[2] + (if index == 2 or index == 3 then 6 else 0), WALL), 4)
		end
	end,
	moments = moments,
}

return Toy
