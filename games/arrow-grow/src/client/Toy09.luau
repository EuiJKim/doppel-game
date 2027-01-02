--!strict
-- 9번 성의 장치: 용암이 도는 벽.
--   벽 틈으로 용암이 아래에서 위로 돌고, 맞을수록 높이 차오르며 붉은 물집이 부푼다.
--   조짐: 벽이 아래부터 벌겋게 달아오른다 → 숨: 빛이 꺼지고 물집이 쏙 들어간다 → 터짐: 벽이 줄째 주저앉아 튕겨 구르고 용암 혀가 마당으로 밀려온다
--   → 잿빛으로 굳고 잠깐 조용하다 → 네온 금이 쫙 뻗는다 → 마지막: 쩍. 굳은 껍데기가 들고일어나고 용암이 솟아 방울로 쏟아진다.
--   세 가지 모습: 밑동이 터져 나가고 남은 윗벽이 통째로 떨어진다 / 위부터 한 줄씩 미끄러지고 밑벽이 마지막에 튀어나온다 / 양쪽이 번갈아 주저앉고 함께 솟구친다.

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Kit = require(script.Parent:WaitForChild("ToyKit"))

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local HOT, LAVA, DEEP = rgb(255, 226, 96), rgb(255, 126, 26), rgb(206, 48, 14)
local BLISTER, DULL, CRUST, ASH = rgb(214, 46, 30), rgb(96, 34, 26), rgb(74, 58, 58), rgb(136, 116, 110)
local EMBER, SCORCH, SHELL = rgb(240, 84, 20), rgb(138, 56, 38), rgb(112, 94, 90) -- 붉은 용암, 달궈진 바위, 굳은 겉
local STEAM, SOOT = rgb(236, 224, 214), rgb(70, 60, 60)
local NEON, ROCK, MOLTEN = Enum.Material.Neon, Enum.Material.Basalt, Enum.Material.CrackedLava
local BLOCK = Enum.PartType.Block

local WALL = Layout.WALL_Z
local FACE = WALL + 0.5 -- 틈의 용암이 놓이는 깊이
local ROWS = 6 -- 벽 한쪽은 여섯 줄, 두 칸씩이다

local BREATH, MELT = 0.5, 0.68 -- 숨을 멈추는 때, 터지는 때. 큰 한 방의 벽 줄과 탑(1.2초)보다 먼저 벽을 녹인다
local COLD, SPLIT = 0.34, 0.17 -- 마지막에서 거꾸로: 다 굳는 때, 금이 뻗기 시작하는 때. 그 사이가 조용하다
local CREAK, FALL = 0.5, 0.3 -- 마지막에서 거꾸로: 윗벽이 덜컹하는 때, 떨어지기 시작하는 때

-- 벽의 틈. { 바깥으로, 높이 } 두 점을 잇는 굵은 줄기 넷과 가지 넷. 아래에서 위로 적는다.
type Vein = { ax: number, ay: number, bx: number, by: number, wide: number }
local VEINS: { Vein } = {
	{ ax = 29.5, ay = 0, bx = 26.6, by = 9.5, wide = 3.6 },
	{ ax = 26.6, ay = 9.5, bx = 31.2, by = 18, wide = 3.1 },
	{ ax = 31.2, ay = 18, bx = 26.4, by = 27.5, wide = 2.7 },
	{ ax = 26.4, ay = 27.5, bx = 30.5, by = 37.5, wide = 2.2 },
	{ ax = 27.2, ay = 11, bx = 37.6, by = 7.5, wide = 2.0 },
	{ ax = 30, ay = 16, bx = 20.6, by = 20, wide = 1.8 },
	{ ax = 29, ay = 23, bx = 38, by = 27, wide = 1.7 },
	{ ax = 28, ay = 31, bx = 21, by = 35, wide = 1.6 },
}
-- 물집: { 바깥으로, 높이, 크기 }
local BLISTERS = { { 35.5, 7.5, 6.4 }, { 22.8, 19.6, 5 }, { 35.6, 26.6, 5.8 } }

-- 마당으로 밀려오는 용암 혀: 벽의 자리에서 끝의 자리까지. { 바깥으로, 끝의 바깥으로, 끝(벽에서), 폭, 높이 }
type Lane = { from: number, to: number, tip: number, wide: number, high: number }
local INNER: Lane = { from = 27, to = 23.5, tip = 45, wide = 13, high = 7.5 }
local OUTER: Lane = { from = 35, to = 49, tip = 40, wide = 14, high = 8 }
local BROAD: Lane = { from = 30, to = 33, tip = 18, wide = 23, high = 11 }
-- 벽에서 나온 바위가 눕는 자리 { 바깥으로, 벽에서 }. 앞으로 많이 나온 것은 작다(가까워서 커 보인다). 보스의 앞과 마당의 장식(모루, 용 머리뼈)을 비킨다.
local SPOTS = {
	{ 32, 21 },
	{ 41, 10 },
	{ 26, 52 },
	{ 20.5, 36 },
	{ 47, 22 },
	{ 30, 10 },
	{ 54, 33 },
	{ 37, 15 },
	{ 22, 9 },
	{ 26, 31 },
	{ 45, 5 },
	{ 55, 18 },
	{ 35, 6 },
	{ 27, 16 },
}

local function wallHeight(slot: number): number
	return Config.Stages[slot].wallH
end

-- 달아오른 정도(0~1)의 색: 검붉다가 주황, 노랑.
local function glow(heat: number): Color3
	if heat < 0.4 then
		return DULL:Lerp(DEEP, heat / 0.4)
	elseif heat < 0.75 then
		return DEEP:Lerp(LAVA, (heat - 0.4) / 0.35)
	end
	return LAVA:Lerp(HOT, (heat - 0.75) / 0.25)
end

local function paint(part: Part, color: Color3, material: Enum.Material)
	part.Color = color
	if part.Material ~= material then
		part.Material = material
	end
end

----------------------------------------------------------------------------------------------------
-- 순간마다 튀는 것. at 은 바닥이나 벽의 그 자리.

local moments: { [string]: Kit.Moment } = {}

-- 성 가운데에서 바깥쪽(-1, 1)
local function outward(slot: number, x: number): number
	return if x < Layout.stageX(slot) then -1 else 1
end

-- 용암 한 방울. 날아가 마당에 철퍽 눕는다. dark 면 겉이 굳은 검붉은 돌이다.
local function blob(slot: number, from: Vector3, to: Vector3, wide: number, rise: number, dark: boolean, wait: number?)
	Kit.throw(slot, {
		size = Vector3.new(wide * 0.85, wide * (if dark then 0.8 else 0.6), wide * 1.35),
		color = if dark then SCORCH else (if math.random() < 0.5 then LAVA else EMBER),
		material = if dark then MOLTEN else NEON,
		from = from,
		to = Vector3.new(to.X, wide * (if dark then 0.28 else 0.1), to.Z),
		rest = CFrame.Angles(0, math.random() * 6, 0),
		rise = rise,
		spin = 4,
		wait = wait,
		hop = 0.1,
	})
end

-- 용암이 분수처럼 튄다(작은 파편).
local function fountain(from: Vector3, count: number, speed: number)
	Kit.shower(from, math.ceil(count * 0.6), 2.4, if count % 2 == 0 then LAVA else EMBER, NEON, speed)
	Kit.shower(from, count // 2, 1.1, HOT, NEON, speed * 1.15)
end

-- 벽 칸 하나가 달궈진 바위가 되어 마당으로 구른다. turn 은 그쪽에서 몇 번째 바위인가.
local function boulder(toy: Kit.Toy, side: number, from: Vector3, size: Vector3, rise: number, wait: number?)
	local count: { [number]: number } = toy.memo.stones
	local turn = count[side]
	count[side] = turn + 1
	local spot = SPOTS[turn % #SPOTS + 1]
	local big = Vector3.new(size.X * 0.8, size.Y * 0.8, size.Z * 1.35) * (1 - 0.06 * (turn % 3) - math.max(0, spot[2] - 24) * 0.013)
	local lean = Kit.spread(0.35)
	Kit.throw(toy.slot, {
		shape = BLOCK,
		size = Kit.grown(big):Min(big * 1.25), -- 더 크면 보스의 발을 덮는다
		color = if turn % 3 == 1 then CRUST else SCORCH:Lerp(CRUST, 0.3 * (turn % 3)),
		material = if turn % 3 == 1 then ROCK else MOLTEN,
		from = from,
		to = Vector3.new(toy.x + side * spot[1], big.Y * 0.34, WALL + spot[2]),
		rest = CFrame.Angles(0, Kit.spread(0.6), 0) * CFrame.Angles(0.35 + lean, 0, side * (0.3 + Kit.spread(0.35))),
		rise = rise,
		spin = Kit.spread(3) + side * 5,
		wait = wait,
		held = true,
		hop = 0.16,
	})
end

-- 조짐: 땅속이 우르릉거리고 틈에서 김이 샌다.
function moments.rumble(slot, at)
	Kit.sound("toyHiss", 0.7, 0.5)
	Kit.sound("toyKnock", 0.45, 0.7)
	Kit.shake(0.25)
	Kit.puff(slot, at.Position + Vector3.new(0, 3, 4), 7, STEAM, false)
	Kit.dust(at.Position, 5, 4)
end

-- 조짐: 물집이 차례로 뽁뽁 끓는다. power 는 몇 번째인가(0~1).
function moments.bubble(slot, at, _light, power)
	local p = at.Position
	Kit.sound("toyKnock", 0.8 + power * 0.7, 0.45)
	Kit.puff(slot, p + Vector3.new(0, 2, 3), 5 + power * 3, STEAM, false)
	Kit.shower(p + Vector3.new(0, 0, 2), 1, 1.8, LAVA, NEON, 14)
end

-- 숨: 훅 빨려 들어간다.
function moments.gulp(_slot, _at)
	Kit.sound("toyWhoosh", 0.5, 0.25)
end

-- 터짐: 밑에서 용암이 터져 나온다. power 가 1이면 맞은 쪽.
function moments.gush(slot, at, bright, power)
	local p = at.Position
	Kit.sound("toyBoom", 0.8, 0.45 + power * 0.35)
	Kit.sound("toySplash", 0.5, 0.8)
	Kit.shake(0.4 + power * 0.4)
	if bright then
		Kit.sparkle(p, HOT, 22)
		Kit.puff(slot, Vector3.new(p.X, 8, WALL + 3), 13, LAVA, true)
	end
	Kit.puff(slot, Vector3.new(p.X - 7, 6, WALL + 2), 11, SOOT, false, 0.08)
	Kit.dust(Vector3.new(p.X, 3, WALL + 4), 10, 6)
	fountain(Vector3.new(p.X, 6, WALL + 5), 5 + power * 5, 42)
end

-- 벽 한 줄이 주저앉기 시작한다. 이어질수록 소리가 낮아진다.
function moments.slump(slot, at, _light, power)
	Kit.sound("toyCreak", 0.8 - power * 0.25, 0.4)
	Kit.shower(at.Position + Vector3.new(0, 0, 2), 2, 2, Kit.look(slot).wall, ROCK, 14)
end

-- 떨어진 줄이 용암에 처박힌다.
function moments.slam(_slot, at, _light, power)
	local p = at.Position
	Kit.sound("toyThud", 0.95 - power * 0.25, 0.6)
	Kit.sound("toySplash", 0.7 - power * 0.15, 0.4)
	Kit.shake(0.3 + power * 0.15)
	Kit.dust(p, 6, 5)
	fountain(p + Vector3.new(0, 1, 4), 4, 36)
end

-- 마지막 앞: 굳은 것 위에서 남은 벽이 덜컹한다.
function moments.creak(slot, at)
	Kit.sound("toyCreak", 0.5, 0.8)
	Kit.dust(at.Position, 6, 5)
	Kit.shower(at.Position, 3, 1.6, Kit.look(slot).wall, ROCK, 6)
end

-- 굳은 겉에 금이 뻗는다. power 는 몇 번째인가(0~1).
function moments.fissure(_slot, _at, _light, power)
	Kit.sound("toyKnock", 1.3 + power * 0.9, 0.5)
	Kit.shake(0.12 + power * 0.15)
end

----------------------------------------------------------------------------------------------------
-- 세우기

type Side = { veins: Kit.Body, blisters: { Kit.Body }, pool: Kit.Body }

-- 몸통의 차례: 왼쪽 { 틈, 물집 셋, 웅덩이 }, 오른쪽 같은 것.
local function sideOf(toy: Kit.Toy, side: number): Side
	local first = if side < 0 then 0 else 5
	local b = toy.bodies
	return { veins = b[first + 1], blisters = { b[first + 2], b[first + 3], b[first + 4] }, pool = b[first + 5] }
end

local function make(toy: Kit.Toy, folder: Instance): { Kit.Body }
	local bodies: { Kit.Body } = {}
	for _, side in { -1, 1 } do
		local home = CFrame.new(toy.x + side * 29, 18, FACE)
		local veins: Kit.Body = { home = home, pieces = {} }
		for index, vein in VEINS do
			local from = Vector3.new(toy.x + side * vein.ax, vein.ay, FACE)
			local to = Vector3.new(toy.x + side * vein.bx, vein.by, FACE)
			local cf = CFrame.lookAt((from + to) / 2, to)
			local size = Vector3.new(1.1, vein.wide, (to - from).Magnitude + vein.wide * 0.6)
			table.insert(veins.pieces, Kit.piece(folder, "Vein" .. index, BLOCK, size, DULL, ROCK, home:ToObjectSpace(cf)))
		end
		table.insert(bodies, veins)
		for _, spot in BLISTERS do
			local size = Vector3.new(spot[3], spot[3], spot[3] * 0.6)
			table.insert(bodies, {
				home = CFrame.new(toy.x + side * spot[1], spot[2], FACE + 0.3),
				pieces = { Kit.piece(folder, "Blister", nil, size, BLISTER, MOLTEN) },
			})
		end
		table.insert(bodies, {
			home = CFrame.new(toy.x + side * 29, 0.5, WALL + 1.5),
			pieces = { Kit.piece(folder, "Pool", nil, Vector3.new(13, 3, 5), LAVA, NEON) },
		})
	end
	return bodies
end

-- 틈의 빛. high 는 용암이 차오른 높이, pulse 는 줄기를 따라 올라가는 밝은 마디(0~1, 없으면 -1).
local function light(veins: Kit.Body, high: number, pulse: number)
	for index, piece in veins.pieces do
		local vein = VEINS[index]
		if vein.ay <= high then
			local near = if pulse < 0 then 1 else math.abs(vein.ay / 36 - pulse)
			paint(piece.part, if near < 0.16 then HOT else LAVA, NEON)
		else
			paint(piece.part, DULL, ROCK)
		end
	end
end

local function swell(body: Kit.Body, index: number, scale: number, puffed: number)
	local wide = BLISTERS[index][3] * scale
	body.pieces[1].part.Size = Vector3.new(wide, wide, wide * (0.5 + 0.35 * puffed))
end

local function fill(toy: Kit.Toy, share: number)
	for _, side in { -1, 1 } do
		local one = sideOf(toy, side)
		light(one.veins, share * 36, -1)
		for index, body in one.blisters do
			swell(body, index, 0.95 + 0.35 * share, share)
			paint(body.pieces[1].part, BLISTER:Lerp(LAVA, share * 0.5), if share > index * 0.28 then NEON else MOLTEN)
		end
		one.pool.pieces[1].part.Size = Vector3.new(11 + 7 * share, 2.4 + 2 * share, 5 + 1.5 * share)
	end
end

-- 서 있는 동안: 밝은 마디가 틈을 타고 천천히 올라간다(1초에 네 번만 칠한다). 들썩일 때는 물집이 아래부터 꿀렁인다.
local function stand(toy: Kit.Toy, tease: number, jolt: number, share: number)
	local beat = if Kit.calm() then -1 else math.floor(toy.age * 4)
	local moving = tease > 0 or jolt > 0
	if toy.memo.beat ~= beat then
		toy.memo.beat = beat
		for _, side in { -1, 1 } do
			light(sideOf(toy, side).veins, share * 36, if beat < 0 then -1 else beat % 8 / 6)
		end
	end
	if not moving and not toy.memo.moving then
		return
	end
	toy.memo.moving = moving
	for _, side in { -1, 1 } do
		for index, body in sideOf(toy, side).blisters do
			local turn = math.clamp((tease - (index - 1) * 0.2) / 0.5, 0, 1)
			swell(body, index, (0.95 + 0.35 * share) * (1 + 0.35 * math.sin(turn * math.pi) - 0.25 * jolt), share)
		end
	end
end

local function hit(_toy: Kit.Toy, point: Vector3, share: number)
	Kit.sound("toySplash", 0.9 + share * 0.5, 0.4)
	Kit.sound("toyKnock", 0.7 + share * 0.4, 0.35)
	Kit.shower(point + Vector3.new(0, 0, 1), 2, 1.3, LAVA, NEON, 15)
	Kit.shower(point, 1, 1.5, CRUST, ROCK, 13)
end

----------------------------------------------------------------------------------------------------
-- 터지기

-- 주저앉는 벽 한 줄. 칸 둘이 한 덩이로 떨어져 용암에 처박히고, 바위 둘로 갈라져 튕긴다.
type Fall = { body: number, at: number, last: number, side: number, tilt: number, power: number }
-- 밀려오는 용암 혀 하나: 길게 늘어나는 몸과 맨 앞의 볼록한 물마루.
type Flow = { body: number, at: number, side: number, lane: Lane, lead: boolean, full: boolean }
-- 굳은 껍데기가 들고일어난 모습: { 바깥으로, 벽에서, 폭, 길이, 일어선 정도, 옆으로 기운 정도 }
type Plates = { { number } }

-- 벽 한 줄의 차례: { 쪽(1 이 맞은 쪽), 줄(아래가 1), 언제(MELT 에서), 1이면 앞으로 터져 나간다 }
-- 혀의 차례: { 쪽, 언제, 어느 혀 }
type Look = {
	finish: number,
	rows: { { number } },
	flows: { { side: number, at: number, lane: Lane } },
	plates: Plates,
	across: Plates, -- 건너편
	last: string,
}
local LOOKS: { Look } = {
	-- 밑동이 터져 나간다. 허공에 남은 윗벽이 덜컹하더니 통째로 떨어져 굳은 용암을 깬다.
	{
		finish = 2.16,
		rows = { { 1, 1, 0, 1 }, { 1, 2, 0.06, 1 }, { -1, 1, 0.3, 1 }, { -1, 2, 0.36, 0 }, { -1, 3, 0.48, 0 } },
		flows = {
			{ side = 1, at = 0, lane = BROAD },
			{ side = 1, at = 0.05, lane = INNER },
			{ side = 1, at = 0.14, lane = OUTER },
			{ side = -1, at = 0.32, lane = BROAD },
		},
		plates = { { 24, 23, 10, 11, 0.85, -0.3 } },
		across = { { 39, 10, 9, 9, 0.7, -0.45 } },
		last = "drop",
	},
	-- 촛농처럼 위부터 한 줄씩 미끄러져 떨어진다. 남은 밑벽이 마지막에 튀어나온다.
	{
		finish = 2.28,
		rows = { { 1, 6, 0, 0 }, { 1, 5, 0.13, 0 }, { 1, 4, 0.26, 0 }, { 1, 3, 0.38, 0 }, { -1, 4, 0.47, 0 }, { -1, 3, 0.58, 0 } },
		flows = {
			{ side = 1, at = 0, lane = OUTER },
			{ side = 1, at = 0.32, lane = BROAD },
			{ side = -1, at = 0.56, lane = INNER },
		},
		plates = {
			{ 24, 9, 10, 12, 1.0, 0.35 },
			{ 33, 14, 11, 10, 0.8, -0.1 },
			{ 41, 17, 9, 12, 0.95, -0.4 },
			{ 47, 27, 9, 9, 0.6, 0.3 },
			{ 27, 21, 8, 8, 0.5, 0.5 },
		},
		across = { { 25, 21, 10, 10, 0.85, -0.3 } },
		last = "burst",
	},
	-- 양쪽이 번갈아 쿵쿵 주저앉는다. 마지막에는 양쪽이 함께 솟구친다.
	{
		finish = 2.36,
		rows = {
			{ 1, 1, 0, 1 },
			{ 1, 2, 0.08, 0 },
			{ -1, 1, 0.26, 1 },
			{ -1, 2, 0.34, 0 },
			{ 1, 3, 0.46, 0 },
			{ 1, 4, 0.56, 0 },
			{ -1, 3, 0.7, 0 },
			{ -1, 4, 0.8, 0 },
		},
		flows = {
			{ side = 1, at = 0.02, lane = INNER },
			{ side = -1, at = 0.28, lane = INNER },
			{ side = 1, at = 0.48, lane = BROAD },
			{ side = -1, at = 0.6, lane = BROAD },
		},
		plates = { { 26, 13, 11, 12, 0.95, 0.3 }, { 37, 11, 11, 10, 0.8, -0.35 } },
		across = { { 35, 12, 12, 12, 0.95, -0.25 }, { 25, 18, 10, 9, 0.75, 0.4 } },
		last = "both",
	},
}

local function folderOf(toy: Kit.Toy): Instance
	return toy.memo.folder
end

-- 벽의 그 줄에 큰 칸이 남아 있는가. 내 화면에 놓인 벽 칸(Rubble)의 파트를 그대로 본다.
local function standing(toy: Kit.Toy): { [number]: { [number]: boolean } }
	local out: { [number]: { [number]: boolean } } = { [-1] = {}, [1] = {} }
	local cells = Workspace:FindFirstChild("ArrowRubble")
	local tall = wallHeight(toy.slot) / ROWS
	if not cells then
		return out
	end
	for _, part in cells:GetChildren() do
		if part:IsA("BasePart") and part.Size.X > 8 and part.Size.Y > 8 then
			local p = part.CFrame.Position
			local away = math.abs(p.X - toy.x)
			if away > 20 and away < 40 and p.Y > 0 and p.Z > WALL - 3.5 then
				out[if p.X < toy.x then -1 else 1][math.floor(p.Y / tall) + 1] = true
			end
		end
	end
	return out
end

-- 그쪽 벽에서 그 줄에 가까운 큰 칸을 most 개까지 빼낸다. 그 줄이 비었으면 남은 줄에서 나온다. 요철은 파편으로 튄다.
local function pull(toy: Kit.Toy, side: number, row: number, most: number, low: number?): { Kit.Taken }
	local wall, panel = wallHeight(toy.slot), Kit.panel(toy.slot)
	local from, to = toy.x + side * (panel.inner - 3), toy.x + side * (panel.outer + 2)
	local near = Vector3.new(toy.x + side * 28.5, (row - 0.5) * wall / ROWS, WALL - 2)
	local cells = Kit.take(toy, from, to, low or 0, wall, near, most)
	local top = false
	for _, cell in cells do
		top = top or cell.cf.Position.Y > wall * (ROWS - 1) / ROWS
	end
	if top then
		for _, cell in Kit.take(toy, from, to, wall, wall + 4, near, 6) do
			Kit.shower(cell.cf.Position, 2, 2.6, cell.color, cell.material, 20)
		end
	end
	return cells
end

-- 부술 칸이 없어도 땅속에서 바위가 솟는다.
local function erupt(toy: Kit.Toy, side: number, count: number)
	for n = 1, count do
		local from = Vector3.new(toy.x + side * (24 + n * 4), 3, WALL + 7)
		boulder(toy, side, from, Vector3.new(9 - n % 2 * 2, 8 - n % 2, 5), 34 + n * 5, n * 0.03)
	end
end

-- 칸들을 한 덩이로 묶는다. 밑변과 앞면의 금만 달아 있고 몸은 벽의 색 그대로다.
local function bundle(toy: Kit.Toy, cells: { Kit.Taken }, name: string, cracked: boolean): number
	local left, right, low = math.huge, -math.huge, math.huge
	local middle = Vector3.zero
	for _, cell in cells do
		local p, half = cell.cf.Position, cell.size / 2
		left, right, low = math.min(left, p.X - half.X), math.max(right, p.X + half.X), math.min(low, p.Y - half.Y)
		middle += p / #cells
	end
	local home = CFrame.new(middle)
	local body: Kit.Body = { home = home, pieces = {} }
	for _, cell in cells do
		local color = cell.color:Lerp(DEEP, 0.12)
		table.insert(body.pieces, Kit.piece(folderOf(toy), name, BLOCK, cell.size, color, cell.material, home:ToObjectSpace(cell.cf)))
	end
	local front = 2.4
	local function seam(ax: number, ay: number, bx: number, by: number, thick: number)
		local from, to = Vector3.new(ax, ay, front), Vector3.new(bx, by, front)
		local size = Vector3.new(0.9, thick, (to - from).Magnitude + thick * 0.5)
		table.insert(body.pieces, Kit.piece(folderOf(toy), "Seam", BLOCK, size, LAVA, NEON, CFrame.lookAt((from + to) / 2, to)))
	end
	local base = low - middle.Y
	seam(left - middle.X + 0.3, base + 0.4, right - middle.X - 0.3, base + 0.4, 1.8)
	if cracked then
		seam(-6, base + 1, -1, base + 11, 1.5)
		seam(-1, base + 11, -5, base + 19, 1.2)
		seam(-1, base + 11, 6, base + 16, 1)
	end
	table.insert(toy.bodies, body)
	return #toy.bodies
end

local function scrap(body: Kit.Body)
	for _, piece in body.pieces do
		piece.part:Destroy()
	end
	table.clear(body.pieces)
end

-- 벽 한 줄이 무너지기 시작한다.
local function crumble(toy: Kit.Toy, side: number, row: number, out: boolean, power: number)
	local cells = pull(toy, side, row, 2)
	if #cells == 0 then
		erupt(toy, side, 2)
	elseif out then
		for index, cell in cells do
			boulder(toy, side, cell.cf.Position + Vector3.new(0, 0, 2), cell.size, 20 + math.random() * 10, (index - 1) * 0.04)
		end
	else
		local y = cells[1].cf.Position.Y
		table.insert(toy.memo.falls, {
			body = bundle(toy, cells, "Lifted", false),
			at = toy.age,
			last = 0.17 + 0.345 * y / wallHeight(toy.slot), -- 더 높은 벽에 서도 떨어지는 줄이 겹치지 않는다
			side = side,
			tilt = (if row % 2 == 0 then 1 else -1) * (0.16 + math.random() * 0.1),
			power = power,
		})
	end
end

-- 떨어지는 줄들을 한 프레임만큼 옮긴다: 앞으로 밀려 나와 기우뚱하다가 뚝 떨어진다.
local function sag(toy: Kit.Toy)
	local falls: { Fall } = toy.memo.falls
	for index = #falls, 1, -1 do
		local fall = falls[index]
		local body = toy.bodies[fall.body]
		local along = math.min(1, (toy.age - fall.at) / fall.last)
		local low = 1.5 - body.home.Position.Y + 3
		Kit.place(
			body,
			body.home
				* CFrame.new(0, low * along * along, 4.5 * math.min(1, along * 2.5) + 2 * along)
				* CFrame.Angles(0.5 * along * along, 0, fall.tilt * math.min(1, along * 1.6))
		)
		if along >= 1 then
			for _, piece in body.pieces do
				if piece.part.Name == "Lifted" then
					local cf = body.home * CFrame.new(0, low, 6.5) * piece.offset
					boulder(toy, fall.side, cf.Position, piece.part.Size, 20 + math.random() * 12)
				end
			end
			Kit.moment(toy, "slam", CFrame.new(body.home.Position.X, 3, WALL + 6), false, fall.power)
			scrap(body)
			table.remove(falls, index)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 용암 혀

-- 혀가 share 만큼 나왔을 때의 자리: 몸의 가운데에서 끝을 본다(-Z 가 끝).
local function laneAt(toy: Kit.Toy, side: number, lane: Lane, share: number): (CFrame, number)
	local from = Vector3.new(toy.x + side * lane.from, 0.3, WALL - 4)
	local to = Vector3.new(toy.x + side * (lane.from + (lane.to - lane.from) * share), 0.3, WALL + lane.tip * share)
	return CFrame.lookAt((from + to) / 2, to), (to - from).Magnitude
end

local function pour(toy: Kit.Toy, side: number, lane: Lane, lead: boolean)
	local home = laneAt(toy, side, lane, 0.01)
	local body: Kit.Body = {
		home = home,
		pieces = {
			Kit.piece(folderOf(toy), "Flow", nil, Vector3.one, LAVA, NEON),
			Kit.piece(folderOf(toy), "Crest", nil, Vector3.one, HOT, NEON),
			-- 물마루에 떠밀려 오는 굳은 딱지 둘. 매끈한 덩이로 보이지 않게 한다.
			Kit.piece(folderOf(toy), "Scab", BLOCK, Vector3.new(lane.wide * 0.34, 1.2, 6), CRUST, ROCK),
			Kit.piece(folderOf(toy), "Rind", BLOCK, Vector3.new(lane.wide * 0.27, 1.2, 5), SHELL, ROCK),
		},
	}
	if lane ~= INNER then
		Kit.shed(body, "Rind") -- 딱지 둘은 눈앞까지 오는 혀에만. 나머지는 하나다
	end
	table.insert(toy.bodies, body)
	table.insert(toy.memo.flows, { body = #toy.bodies, at = toy.age, side = side, lane = lane, lead = lead, full = false })
end

-- 벽 밑을 그대로 두고 앞으로만 늘어난다. 물마루가 높이 일었다가 가라앉는다. 다 나오면 잿빛으로 굳는다.
local function spill(toy: Kit.Toy, cold: number)
	for index, flow in toy.memo.flows :: { Flow } do
		local body, lane = toy.bodies[flow.body], flow.lane
		local long, crest = body.pieces[1], body.pieces[2]
		if not flow.full then
			local along = math.clamp((toy.age - flow.at) / 0.5, 0, 1)
			local share = 1 - (1 - along) ^ 2.2
			local cf, length = laneAt(toy, flow.side, lane, math.max(0.02, share))
			local surge = math.sin(along * math.pi)
			body.home = cf
			long.part.Size = Vector3.new(lane.wide * (0.6 + 0.4 * share), lane.high * (0.5 + 0.5 * share), length + 4)
			crest.part.Size = Vector3.new(lane.wide * (0.75 + 0.3 * share), lane.high * (0.75 + 0.65 * surge), 9 + 3 * surge)
			crest.offset = CFrame.new(0, 0, -length / 2 + 2)
			local half = crest.part.Size / 2
			body.pieces[3].offset = crest.offset
				* CFrame.new(-half.X * 0.42, half.Y * 0.7, -half.Z * 0.42)
				* CFrame.Angles(-0.5 - 0.3 * surge, 0.3, 0.42)
			if body.pieces[4] then
				body.pieces[4].offset = crest.offset
					* CFrame.new(half.X * 0.5, half.Y * 0.55, -half.Z * 0.56)
					* CFrame.Angles(-0.75, -0.4, -0.5 - 0.3 * surge)
			end
			paint(long.part, if flow.lead then LAVA else EMBER, NEON)
			paint(crest.part, if flow.lead then LAVA:Lerp(HOT, 0.35 * surge) else EMBER, NEON)
			Kit.place(body, cf)
			flow.full = along >= 1
		elseif cold > 0 then
			for turn = 1, 2 do
				local piece = body.pieces[turn]
				local late = math.clamp(cold * 1.5 - (index + turn) % 3 * 0.25, 0, 1)
				local was = if flow.lead and turn == 1 then LAVA else EMBER
				paint(piece.part, was:Lerp(SHELL, late), if late > 0.65 then ROCK elseif late > 0 then MOLTEN else NEON)
			end
		end
	end
end

-- 굳은 물마루의 앞면에 뻗는 금: 옆으로 각, 높이각인 두 점씩. 꼭대기에서 땅까지 내려오며 갈라진다.
local CRACKS = {
	{ 0.1, 1.25, -0.25, 0.85 },
	{ -0.25, 0.85, 0.28, 0.5 },
	{ -0.25, 0.85, -0.95, 0.6 },
	{ 0.28, 0.5, -0.08, 0.1 },
	{ 0.28, 0.5, 1, 0.28 },
}

-- 금이 차례로 뻗는다. 하나씩 나타나므로 한 프레임에 한둘만 옮긴다.
local function fissure(toy: Kit.Toy, share: number)
	local flows: { Flow } = toy.memo.flows
	local all = #flows * #CRACKS
	local cracks: { number } = toy.memo.cracks
	while #cracks < math.min(all, math.ceil(share * all)) do
		local n = #cracks
		local flow = flows[n % #flows + 1]
		local spot = CRACKS[n // #flows + 1]
		local body = toy.bodies[flow.body]
		local crest = body.pieces[2]
		local half = crest.part.Size / 2
		local function on(aside: number, up: number): Vector3
			local out = Vector3.new(math.sin(aside) * math.cos(up), math.sin(up), -math.cos(aside) * math.cos(up))
			return body.home * (crest.offset.Position + out * half * 1.13)
		end
		local from, to = on(spot[1], spot[2]), on(spot[3], spot[4])
		local home = CFrame.lookAt((from + to) / 2, to)
		local main = n // #flows == 0 -- 첫 금은 굵고 밝게, 거기서 갈라진 금은 가늘고 붉게
		local thick = if main then 1.1 else 0.7
		local size = Vector3.new(thick, 1.2, (to - from).Magnitude + 0.7)
		local made: Kit.Body =
			{ home = home, pieces = { Kit.piece(folderOf(toy), "Fissure", BLOCK, size, if main then HOT else LAVA, NEON) } }
		table.insert(toy.bodies, made)
		table.insert(cracks, #toy.bodies)
		Kit.place(made, home)
	end
end

----------------------------------------------------------------------------------------------------
-- 달아오르는 벽, 조짐

-- 줄마다 얇은 판을 덧대 아래부터 붉게 비친다. 칸이 없는 줄에는 대지 않는다.
local function heat(toy: Kit.Toy)
	local panels: { [number]: { [number]: Kit.Body } } = toy.memo.panels
	local wall = wallHeight(toy.slot) / ROWS
	for _, side in { -1, 1 } do
		for row = 1, 4 do
			if toy.memo.up[side][row] and Kit.due(toy, "heat" .. side .. row, 0.02 + row * 0.07) then
				local home = CFrame.new(toy.x + side * 28.5, (row - 0.5) * wall, WALL + 0.3)
				local piece = Kit.piece(folderOf(toy), "Heat", BLOCK, Vector3.new(22.6, wall - 0.3, 0.3), DEEP, NEON)
				piece.part.Transparency = 1
				local body: Kit.Body = { home = home, pieces = { piece } }
				table.insert(toy.bodies, body)
				panels[side][row] = body
				Kit.place(body, home)
			end
		end
		for row, body in panels[side] do
			local piece = body.pieces[1]
			if piece then
				local warm = Kit.share(toy, 0.02 + row * 0.07, 0.26 + row * 0.06)
				local dim = Kit.share(toy, BREATH, BREATH + 0.07)
				piece.part.Transparency = 1 - warm * (0.5 - row * 0.07) * (1 - 0.75 * dim)
				piece.part.Color = glow(0.25 + warm * 0.45)
			end
		end
	end
end

-- 그쪽의 틈과 물집을 치운다. 파트를 없애므로 옮긴 수에 안 잡힌다.
local function strip(toy: Kit.Toy, side: number)
	local one = sideOf(toy, side)
	scrap(one.veins)
	scrap(one.pool)
	for _, body in one.blisters do
		scrap(body)
	end
	for _, body in toy.memo.panels[side] :: { [number]: Kit.Body } do
		scrap(body)
	end
end

-- 뒤에 벽이 없는 틈과 물집은 뗀다. 구멍 위에 떠 보인다.
local function prune(toy: Kit.Toy)
	local tall = wallHeight(toy.slot) / ROWS
	for _, side in { -1, 1 } do
		local one = sideOf(toy, side)
		for index, vein in VEINS do
			if not toy.memo.up[side][math.floor((vein.ay + vein.by) / 2 / tall) + 1] then
				Kit.shed(one.veins, "Vein" .. index)
			end
		end
		for index, body in one.blisters do
			if not toy.memo.up[side][math.floor(BLISTERS[index][2] / tall) + 1] then
				scrap(body)
			end
		end
	end
end

-- 조짐과 숨.
local function omen(toy: Kit.Toy)
	heat(toy)
	local lead = sideOf(toy, toy.side)
	if Kit.due(toy, "omen", 0) then
		Kit.moment(toy, "rumble", lead.pool.home)
	end
	for index, body in lead.blisters do
		if Kit.due(toy, "bubble" .. index, 0.07 + index * 0.12) then
			Kit.moment(toy, "bubble", body.home, false, index / 3)
		end
	end
	if Kit.due(toy, "gulp", BREATH) then
		Kit.moment(toy, "gulp", lead.pool.home)
	end
	local still = Kit.share(toy, BREATH, BREATH + 0.06)
	for _, side in { -1, 1 } do
		local one = sideOf(toy, side)
		for index, body in one.blisters do
			if #body.pieces == 0 then
				continue
			end
			-- 점점 부풀며 떨다가, 숨을 멈출 때 쏙 들어간다.
			local big = Kit.share(toy, 0.03, 0.08 + index * 0.12)
			local shiver = math.sin(toy.age * 52 + index * 2) * 0.06 * big
			swell(body, index, (1.15 + 0.3 * big + shiver) * (1 - still) + 0.5 * still, 1 + big * 0.6)
			paint(body.pieces[1].part, BLISTER:Lerp(EMBER, 0.7 * big):Lerp(DULL, still), if big > 0.5 then NEON else MOLTEN)
		end
		if still > 0 then
			for _, piece in one.veins.pieces do
				paint(piece.part, LAVA:Lerp(DULL, still), NEON)
			end
			paint(one.pool.pieces[1].part, LAVA:Lerp(DEEP, still), NEON)
		else
			light(one.veins, 40, toy.age * 2.6 % 1.3)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 솟구치는 용암: 가운데의 뾰족한 줄기와, 부챗살로 갈라져 활처럼 휘어 떨어지는 갈래들.
--   자리는 나타날 때 한 번만 정하고 그 뒤로는 크기만 바뀐다. 밑동부터 이어지듯 나타났다가 밑동부터 가늘어진다.

type Jet = { body: number, size: Vector3, at: number, life: number, spike: boolean }
-- 가운데 줄기(늘인 공의 아래 절반은 땅속): { 옆으로, 굵기, 높이, 기운 각, 앞으로 }
local SPIKES = { { 0, 8, 44, 0.03, 0 }, { 0.5, 5.5, 25, -0.06, 3.5 } }
-- 갈래: { 옆으로 떨어지는 거리, 꼭대기, 앞으로 떨어지는 거리, 굵기 }
local ARCS = { { 10, 37, 9, 7 }, { -6.5, 31, 8, 6.5 }, { 22, 27, 15, 6.5 }, { 15, 18, 20, 6 } }
local BENDS = { 0.02, 0.22, 0.43, 0.64, 0.86 } -- 갈래 하나를 넷으로 나누는 자리
local SPOUT, BURP = 0.95, 0.55 -- 솟았다가 꺼지기까지: 마지막의 큰 것, 벽이 터질 때의 작은 것

local function spout(toy: Kit.Toy, side: number, lift: number, life: number, lead: boolean)
	local jets: { Jet } = toy.memo.jets
	local root = Vector3.new(toy.x + side * 30, 0, WALL + 6 + 8 * lift)
	local function strand(home: CFrame, size: Vector3, color: Color3, wait: number, lasts: number, spike: boolean)
		local piece = Kit.piece(folderOf(toy), "Jet", nil, Vector3.one * 0.1, color, NEON)
		table.insert(toy.bodies, { home = home, pieces = { piece } })
		table.insert(jets, { body = #toy.bodies, size = size, at = toy.age + wait, life = lasts, spike = spike })
	end
	for n, one in SPIKES do
		if n == 1 or lead then -- 건너편은 밝은 심 없이 붉게만. 연달아 번쩍이지 않는다
			local home = CFrame.new(root + Vector3.new(side * one[1], 0, one[5])) * CFrame.Angles(0, 0, -side * one[4])
			local size = Vector3.new(one[2] * (0.6 + 0.4 * lift), one[3] * 2 * lift, one[2] * 0.7)
			strand(home, size, if n == 2 then HOT elseif lead then LAVA else EMBER, 0, life, true)
		end
	end
	for n = 1, if lift < 0.7 then 2 elseif lead then #ARCS else #ARCS - 1 do
		local arc = ARCS[n]
		-- 둘에 하나는 검붉어 밝은 것과 갈린다.
		local color = if n % 2 == 0 then DEEP:Lerp(EMBER, 0.25) elseif not lead then DEEP:Lerp(EMBER, 0.6) elseif n == 1 then LAVA else EMBER
		local function at(share: number): Vector3
			return root + Vector3.new(side * arc[1] * share, arc[2] * 4 * share * (1 - share), arc[3] * share) * lift
		end
		for part = 1, #BENDS - 1 do
			local from, to = at(BENDS[part]), at(BENDS[part + 1])
			local thick = arc[4] * (0.55 + 0.45 * lift) * (1.2 - part * 0.17)
			local size = Vector3.new(thick, thick, (to - from).Magnitude * 1.65)
			strand(CFrame.lookAt((from + to) / 2, to), size, color, part * 0.055 * lift + n * 0.02, life * 0.75, false)
		end
	end
end

local function spew(toy: Kit.Toy)
	local jets: { Jet } = toy.memo.jets
	for index = #jets, 1, -1 do
		local jet = jets[index]
		local body = toy.bodies[jet.body]
		local along = (toy.age - jet.at) / (jet.life - 0.04)
		if along >= 1 then
			Kit.shed(body, "Jet")
			table.remove(jets, index)
		elseif along > 0 then
			if Kit.due(toy, jet, 0) then
				Kit.place(body, body.home)
			end
			local part, wave = body.pieces[1].part, 1 + 0.14 * math.sin(toy.age * 34 + index * 2)
			if jet.spike then
				-- 훅 솟아 꼭대기에서 잠깐 떨다가 가늘어지며 주저앉는다.
				local up = if along < 0.3 then 1 - (1 - along / 0.3) ^ 2.6 else 1 - ((along - 0.3) / 0.7) ^ 2.4
				local thick = (0.55 + 0.45 * up) * wave
				part.Size = Vector3.new(jet.size.X * thick, jet.size.Y * math.max(0.02, up), jet.size.Z * thick)
			else
				local thick = math.max(0.05, math.min(1, along / 0.16) * (1 - math.max(0, (along - 0.4) / 0.6) ^ 1.5)) * wave
				part.Size = Vector3.new(jet.size.X * thick, jet.size.Y * thick, jet.size.Z * math.min(1, 0.4 + along * 4))
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 마지막

-- 바닥에 그대로 놓는다. 굳은 혀와 금이 무더기로 남는 데 쓴다.
local function lay(slot: number, shape: Enum.PartType?, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material, wait: number)
	Kit.throw(slot, {
		shape = shape,
		size = size,
		color = color,
		material = material,
		from = cf.Position,
		to = cf.Position,
		rest = cf.Rotation,
		rise = 0,
		spin = 0,
		hop = 0,
		wait = wait,
		held = true,
	})
end

-- 떨어진 윗벽이 쪼개져 마당으로 쏟아진다.
local function shatter(toy: Kit.Toy)
	local body = toy.bodies[toy.memo.top]
	for index, piece in body.pieces do
		local part = piece.part
		if part.Name == "Top" then
			boulder(toy, toy.side, part.CFrame.Position, part.Size, 2 + math.random() * 12, index * 0.012)
		end
	end
	scrap(body)
	toy.memo.top = nil
	Kit.moment(toy, "slam", CFrame.new(toy.x + toy.side * 29, 3, WALL + 8), false, 1)
end

-- 굳은 것을 모두 무더기로 바꾸고, 껍데기가 들고일어난다.
local function breakUp(toy: Kit.Toy, look: Look)
	local slot, count = toy.slot, 0
	for _, flow in toy.memo.flows :: { Flow } do
		local body = toy.bodies[flow.body]
		local long, crest = body.pieces[1].part, body.pieces[2].part
		count += 1
		lay(slot, nil, long.CFrame, long.Size * Vector3.new(1, 0.7, 1), CRUST, ROCK, count * 0.03)
		lay(slot, nil, crest.CFrame, crest.Size * Vector3.new(0.92, 0.62, 0.95), if flow.lead then LAVA else EMBER, NEON, count * 0.03)
		-- 물마루의 겉이 둘로 쪼개져 양옆으로 벌어진다. 사이로 빛이 비친다.
		for _, half in { -1, 1 } do
			local size = Vector3.new(crest.Size.X * 0.42, 2.2, crest.Size.Z * 0.95)
			local cf = crest.CFrame * CFrame.new(half * crest.Size.X * 0.4, crest.Size.Y * 0.3, 0)
			Kit.throw(slot, {
				shape = BLOCK,
				size = size,
				color = if half < 0 then SHELL else SHELL:Lerp(CRUST, 0.45),
				material = ROCK,
				from = crest.CFrame.Position,
				to = cf.Position,
				rest = crest.CFrame.Rotation * CFrame.Angles(Kit.spread(0.2), 0, -half * (0.7 + Kit.spread(0.2))),
				rise = 18 + math.random() * 14,
				spin = half * 2,
				hop = 0.14,
			})
		end
	end
	for _, side in { toy.side, -toy.side } do
		for n, plate in if side == toy.side then look.plates else look.across do
			local size = Vector3.new(plate[3], 2.6, plate[4])
			local lift = plate[5] + Kit.spread(0.12)
			Kit.throw(slot, {
				shape = BLOCK,
				size = Kit.grown(size):Min(size * 1.25),
				color = SHELL:Lerp(ASH, (n % 3) * 0.3),
				material = ROCK,
				from = Vector3.new(toy.x + side * (plate[1] * 0.8 + 6), 1, WALL + plate[2]),
				to = Vector3.new(toy.x + side * plate[1], 1 + math.sin(lift) * plate[4] * 0.36, WALL + plate[2]),
				rest = CFrame.Angles(0, 0, side * plate[6]) * CFrame.Angles(lift, 0, 0),
				rise = (if side == toy.side then 30 else 20) + math.random() * 12,
				spin = Kit.spread(4),
				hop = 0.14,
			})
		end
	end
	for _, body in toy.bodies do
		scrap(body)
	end
	table.clear(toy.memo.jets)
end

-- 건너편이 갈라진다.
function moments.split(_slot, at)
	local p = at.Position
	Kit.sound("toyCrash", 0.9, 0.5)
	Kit.dust(p, 8, 6)
	Kit.shower(p + Vector3.new(0, 3, 0), 4, 2.4, SHELL, ROCK, 34)
end

-- 마지막: 쩍. 굳은 용암이 한꺼번에 갈라지고 갇혀 있던 것이 솟구쳐 부챗살로 쏟아진다. power 는 방울의 수.
function moments.crack(slot, at, bright, power)
	local p = at.Position
	local middle = Layout.stageX(slot)
	local out = outward(slot, p.X)
	Kit.sound("toyCrash", 0.5)
	Kit.sound("toyRing", 0.4, 0.5)
	Kit.sound("toyBoom", 0.55, 0.9)
	Kit.shake(1.1)
	if bright then
		Kit.sparkle(p + Vector3.new(0, 4, 0), HOT, 30)
		Kit.puff(slot, Vector3.new(p.X, 6, WALL + 1), 11, LAVA, true)
	end
	for n = 1, power do
		-- 가운데에서 바깥으로 갈라져 떨어진다. 절반은 겉이 굳은 돌이다.
		local share = (n - 0.5) / power
		blob(
			slot,
			Vector3.new(p.X + out * (share - 0.5) * 6, 8, WALL + 10),
			Vector3.new(middle + out * (19 + share * 38), 0, WALL + 20 + (n * 11) % 20),
			4 + (n * 5) % 4,
			48 + (n * 17) % 24, -- 더 높이 뜨면 4초가 지나도 떨어지는 중이다
			n % 2 == 0,
			0.03 + (n % 3) * 0.05
		)
	end
	Kit.puff(slot, p + Vector3.new(-9, 5, -4), 12, STEAM, false, 0.25)
	Kit.puff(slot, p + Vector3.new(11, 4, -5), 13, SOOT, false, 0.32)
	Kit.dust(p, 16, 9)
	Kit.shower(p + Vector3.new(0, 4, 0), 6, 2.8, SHELL, ROCK, 46)
	fountain(p + Vector3.new(0, 6, 0), 16, 48)
end

-- 마지막에 떨어질 윗벽을 한 덩이로 떼어 낸다. 남은 칸이 둘이 안 되면 그냥 둔다.
local function hang(toy: Kit.Toy)
	local low = wallHeight(toy.slot) * 2 / ROWS
	local cells = pull(toy, toy.side, 4, 8, low)
	if #cells >= 2 then
		toy.memo.top = bundle(toy, cells, "Top", #cells >= 4)
	elseif #cells == 1 then
		boulder(toy, toy.side, cells[1].cf.Position, cells[1].size, 6)
	end
end

-- 허공에 남은 윗벽: 덜컹 내려앉아 기우뚱하다가 통째로 떨어진다.
local function drop(toy: Kit.Toy, slip: number, fall: number)
	local body = toy.bodies[toy.memo.top]
	local key = slip + fall
	if toy.memo.hung == key then
		return -- 매달려 있는 동안에는 옮길 것이 없다
	end
	toy.memo.hung = key
	local low = wallHeight(toy.slot) * 2 / ROWS - 3
	Kit.place(
		body,
		body.home
			* CFrame.new(0, -1.8 * slip - (low - 1.8) * fall * fall, 2 * slip + 5 * fall)
			* CFrame.Angles(0.04 * slip + 0.14 * fall, 0, toy.side * (0.05 * slip + 0.07 * fall))
	)
end

local function begin(toy: Kit.Toy)
	local memo = toy.memo
	memo.falls, memo.flows, memo.jets, memo.cracks = {}, {}, {}, {}
	memo.panels, memo.stones = { [-1] = {}, [1] = {} }, { [-1] = 0, [1] = 0 }
	memo.folder = toy.bodies[1].pieces[1].part.Parent
	memo.up = standing(toy)
	prune(toy)
end

local function step(toy: Kit.Toy): boolean
	local memo = toy.memo
	if not memo.folder then
		begin(toy)
	end
	local look = LOOKS[toy.round % #LOOKS + 1]
	local finish = look.finish
	if toy.age < MELT then
		omen(toy)
		return false
	end
	spew(toy)
	if memo.cracked then
		return toy.age >= finish + SPOUT + 0.05
	end
	for index, row in look.rows do
		if Kit.due(toy, "row" .. index, MELT + row[3]) then
			local side, lead = row[1] * toy.side, row[1] > 0
			local at = CFrame.new(toy.x + side * 28.5, (row[2] - 0.5) * wallHeight(toy.slot) / ROWS, WALL + 1)
			if Kit.due(toy, "gush" .. side, 0) then
				strip(toy, side)
				Kit.moment(toy, "gush", at, lead, if lead then 1 else 0)
				spout(toy, side, 0.5, BURP, lead)
			else
				Kit.moment(toy, "slump", at, false, index / #look.rows)
			end
			crumble(toy, side, row[2], row[4] > 0, index / #look.rows)
		end
	end
	sag(toy)
	for index, flow in look.flows do
		if Kit.due(toy, "flow" .. index, MELT + flow.at) then
			pour(toy, flow.side * toy.side, flow.lane, flow.side > 0)
		end
	end
	spill(toy, Kit.share(toy, finish - COLD - 0.28, finish - COLD))

	local ground = CFrame.new(toy.x + toy.side * 30, 2, WALL + 10)
	if look.last == "drop" then
		local creak = finish - CREAK
		local fall = finish - FALL
		if Kit.due(toy, "hang", MELT + 0.23) then
			hang(toy)
		end
		if memo.top and Kit.due(toy, "creak", creak) then
			Kit.moment(toy, "creak", CFrame.new(toy.x + toy.side * 28.5, wallHeight(toy.slot) * 2 / ROWS, WALL + 2))
		end
		if memo.top then
			drop(toy, Kit.share(toy, creak, creak + 0.06), Kit.share(toy, fall, fall + FALL))
		end
	elseif Kit.due(toy, "creak", finish - CREAK + 0.12) then
		Kit.moment(toy, "creak", ground)
	end
	if toy.age >= finish - SPLIT then
		if Kit.due(toy, "crack1", 0) then
			Kit.moment(toy, "fissure", ground, false, 0.2)
		elseif Kit.due(toy, "crack2", finish - SPLIT / 2) then
			Kit.moment(toy, "fissure", ground, false, 1)
		end
		fissure(toy, Kit.share(toy, finish - SPLIT, finish - 0.03))
	end
	if toy.age < finish then
		return false
	end

	memo.cracked = true
	local broken = 0
	if memo.top then
		shatter(toy)
		broken = 8
	elseif look.last ~= "both" then
		-- 남은 밑벽이 갇힌 용암에 밀려 튀어나온다.
		for index, cell in pull(toy, toy.side, 1, 4) do
			boulder(toy, toy.side, cell.cf.Position + Vector3.new(0, 0, 3), cell.size, 26 + math.random() * 14, index * 0.02)
			broken += 1
		end
	end
	if broken < 2 then
		erupt(toy, toy.side, if look.last == "both" then 2 else 3)
	end
	if look.last == "both" then
		erupt(toy, -toy.side, 1)
	end
	breakUp(toy, look)
	Kit.moment(toy, "split", CFrame.new(toy.x - toy.side * 30, 2, WALL + 10))
	Kit.moment(toy, "crack", ground, true, if broken > 4 then 5 else 7)
	spout(toy, toy.side, 1, SPOUT, true)
	if look.last == "both" then
		spout(toy, -toy.side, 0.8, SPOUT, false)
	end
	return false
end

return {
	omen = "rumble",
	finish = "crack",
	both = function(round)
		return LOOKS[round % #LOOKS + 1].last == "both"
	end,
	after = 2.45, -- 가장 늦은 쩍(2.36초)을 보고 나서
	hides = function(part)
		return part.Name == "WallLava" -- 벽에 이미 있는 곧은 용암 줄기. 우리 것이 대신 돈다
	end,
	needs = 2,
	always = true,
	make = make,
	fill = fill,
	stand = stand,
	hit = hit,
	step = step,
	wreck = function(toy)
		for _, side in { -1, 1 } do
			Kit.chip(toy, Vector3.new(toy.x + side * 28.5, 8, WALL), 5)
		end
	end,
	moments = moments,
} :: Kit.Def
