--!strict
-- 성마다 크게 부서지는 장치(docs/design-castles.md).
--   1번 화약통, 3번 금 지붕, 5번 큰 나무는 여기 있다. 나머지는 Toy02, Toy04 ... 파일이 모습과 움직임을 정하고(ToyKit.Def),
--   언제 서고 터지고 쉬는지는 여기서 똑같이 정한다.
--   언제 터지는지는 서버가 정해 결과(ShotResult.toy)에 실어 준다. 여기서는 내 화면에서 벽을 부수고 장치를 움직인다.
--   피해와 골드는 건드리지 않는다. 모습은 ToyLook 이 맡는다.
--   깊은 성(11번부터)은 모두 10번 자리에 서므로, 번호마다 6~10번의 장치를 돌려 세운다(Beyond.toy).
-- 겹칠 때의 차례:
--   1. 성 전체가 무너지거나 환생 연출이 시작되면 장치는 바로 거둔다. 서 있던 지붕과 나무는 성과 함께 무너진다.
--   2. 탑이 넘어지는 중이면 다 넘어진 뒤에 터진다.
--   3. 큰 한 방이면 장치가 먼저 터지고, 벽 줄과 탑(Might)은 1.2초 뒤에 이어진다(장치가 더 길면 Def.after).
--   4. 벽이 거의 없으면 터지지 않고 조용히 내려앉는다. 장치가 아직 안 섰으면 아무 일도 없다. 다음에 다시 선다.

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Beyond = require(Shared:WaitForChild("Beyond"))
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowRay = require(script.Parent:WaitForChild("ArrowRay"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local SlotSkin = require(script.Parent:WaitForChild("SlotSkin"))
local ToyKit = require(script.Parent:WaitForChild("ToyKit"))
local ToyLook = require(script.Parent:WaitForChild("ToyLook"))

local CastleToy = {}

local WALL_UP = 0.6 -- 벽이 이만큼 서 있어야 장치가 다시 선다
local MEND_AGAIN = 2.5 -- 벽을 세우라고 한 뒤 다시 시키기까지(초)
local WALL_LEFT = 0.35 -- 벽이 이보다 적게 남았으면 터지지 않는다
local RISE_SECONDS = 0.8
local GATE_WAIT = 0.35 -- 성문이 부서진 뒤 이만큼 있다가 터진다. 문짝이 쏟아지는 것을 먼저 본다
local HUSH = 2.5 -- 터진 뒤 이만큼은 옆 성의 장치가 들썩이지 않는다(초)
local ROOM = 3 -- 이번 프레임에 이만큼 넘게 옮겼으면 서 있는 장치는 다음 프레임에 움직인다
local MIGHT_WAIT = 1.2 -- 장치가 터진 뒤 벽 줄과 탑이 이어질 때까지
local LATER_GAP = 0.3 -- 쌍둥이 한 방의 둘째는 첫 한 방의 이만큼 뒤에(초)
local LONGEST_WAIT = 2 -- 탑이 넘어지기를 기다리는 한도
local SINK_SECONDS = 0.4 -- 움직임 줄이기: 제자리에서 내려앉는 시간
local TEASE_EVERY, TEASE_FOR = 2.6, 0.55 -- 준비된 장치가 들썩이는 사이와 길이
local AWAY = Vector3.new(0, 0, -1)

local FUSE = 0.35 -- 심지가 타는 시간
local ROCKET, ROCKET_HIGH = 0.5, 16 -- 하늘로 솟는 통의 시간과 높이. 시작 자리의 화면 안에서 터지는 높이다
local TIP = 0.6 -- 지붕이 기울어 벽 끝에 걸릴 때까지
local DOME_RADIUS = 14
local DOME_LOW = Vector3.new(0, -6, 0) -- 지붕 덩이의 가운데. 세운 자리에서 이만큼 아래다
local LEAP, FALL = 0.16, 0.26 -- 나무가 한 번 삐걱이고 벽을 넘어 고꾸라질 때까지, 그리고 넘어오는 시간
local TREE_ROWS = 2 -- 나무가 물고 떨어지는 벽의 줄 수

type Phase = ToyKit.Phase
type Toy = ToyKit.Toy

local toys: { [number]: Toy } = {}
local files: { [number]: ToyKit.Def } = {} -- 번호마다 파일이 만드는 장치
local clock = 0
local quietUntil = 0 -- 이때까지는 어느 장치도 들썩이지 않는다(clock)
local heaped = 0 -- 앞 프레임에 옮긴 조각과 무더기의 파트 수
local turn = 1
local mayFlash: () -> boolean = function()
	return false
end
local parts, frames = ToyKit.parts, ToyKit.frames
local place, park, shed = ToyKit.place, ToyKit.park, ToyKit.shed

CastleToy.moved = 0 -- 마지막 프레임에 옮긴 파트 수(시험이 본다)

local function castleOf(slot: number): Instance?
	local world = Workspace:FindFirstChild("ArrowWorld")
	return world and world:FindFirstChild("Castle" .. slot)
end

local WHOLE: { [number]: { [string]: boolean } } = {
	[3] = { Onion = true, OnionNeck = true, OnionSpire = true, OnionBead = true },
	[5] = { GiantTrunk = true, Canopy = true },
}

-- 그 자리에 지금 서야 할 장치. 깊은 성에서는 다른 번호의 것을 빌려 온다.
local function defFor(slot: number): ToyKit.Def?
	local stage = SlotSkin.stage(slot)
	return if stage > Config.TIERS then files[Beyond.toy(stage)] or files[slot] else files[slot]
end

-- 감출 서버 파트. 빌려 온 장치여도 감출 것은 그 자리의 파일이 안다.
local function hiddenBy(def: ToyKit.Def, slot: number): { BasePart }
	local found: { BasePart } = {}
	local hides, castle = def.hides, castleOf(slot)
	if hides and castle then
		for _, item in castle:GetDescendants() do
			if item:IsA("BasePart") and hides(item) then
				table.insert(found, item)
			end
		end
	end
	return found
end

-- 서버가 세운 큰 지붕과 큰 나무의 파트. 탑 꼭대기의 작은 것은 이름이 같아도 벽 가까이에 있어 걸러진다.
local function wholeParts(slot: number): { BasePart }
	local found: { BasePart } = {}
	local names, castle = WHOLE[slot], castleOf(slot)
	if names and castle then
		for _, item in castle:GetChildren() do
			if item:IsA("BasePart") and names[item.Name] and item.Position.Z < Layout.WALL_Z - 15 then
				table.insert(found, item)
			end
		end
	end
	return found
end

-- 서버 파트를 감추거나 다시 보인다. 감춘 동안에는 화살도 지나간다(내가 만든 덩이가 대신 맞는다).
local function hide(toy: Toy, on: boolean)
	for _, part in toy.sources do
		if toy.def then
			Rubble.veil(part, on)
		else
			part.Transparency = if on then 1 else 0
		end
		if on then
			ArrowRay.skip(part)
		else
			ArrowRay.heed(part)
		end
	end
end

local function dropBodies(toy: Toy)
	Rubble.spare(toy.slot, false)
	local def = toy.def
	if def and def.stop and #toy.bodies > 0 then
		def.stop(toy)
	end
	for _, body in toy.bodies do
		for _, piece in body.pieces do
			piece.part:Destroy()
		end
	end
	table.clear(toy.bodies)
	table.clear(toy.gone)
	ToyLook.clear(toy.slot)
end

-- 장치를 세운다. 아직 성의 파트가 덜 왔으면 false.
local function build(toy: Toy): boolean
	dropBodies(toy)
	local slot = toy.slot
	local x, wall = Layout.stageX(slot), Config.Stages[slot].wallH
	local folder = ToyLook.folder()
	local def, own = toy.def, files[slot] or toy.def
	if def and own then
		if #toy.sources == 0 then
			toy.sources = hiddenBy(own, slot)
		end
		if #toy.sources < (own.needs or 0) then
			table.clear(toy.sources)
			return false
		end
		toy.bodies = def.make(toy, folder)
		if #toy.bodies == 0 then
			table.clear(toy.sources)
			return false
		end
		hide(toy, true)
	elseif slot == 1 then
		for _, away in Layout.BARRELS do
			table.insert(toy.bodies, ToyLook.barrel(folder, CFrame.new(x + away, 0.2, Layout.BARREL_Z)))
		end
	else
		if #toy.sources == 0 then
			toy.sources = wholeParts(slot)
		end
		if #toy.sources < (if slot == 3 then 4 else 5) then
			table.clear(toy.sources)
			return false
		end
		local home = if slot == 3
			then CFrame.new(x, wall + 8 + DOME_RADIUS, Layout.WALL_Z - 20)
			else CFrame.new(x, wall - 8, Layout.WALL_Z - 24)
		table.insert(toy.bodies, ToyLook.copy(folder, home, toy.sources))
		hide(toy, true)
	end
	toy.fill, toy.done, toy.still, toy.shown = 0, 0, false, -1
	for _, body in toy.bodies do
		place(body, body.home)
	end
	return true
end

-- 거둔다. whole 이면 서버가 세운 것을 다시 보인다(성과 함께 무너지게, 또는 멀어져서).
local function clear(toy: Toy, whole: boolean, far: boolean?)
	dropBodies(toy)
	ToyLook.sink(toy.slot, far)
	if whole then
		hide(toy, false)
		table.clear(toy.sources)
	end
	toy.phase, toy.age = if whole then "none" else "rest", 0
	toy.fill, toy.done = 0, 0
	toy.after, toy.later = nil, nil
end

-- 땅속으로 내려가는 깊이.
local function depthOf(toy: Toy, short: number): number
	local wall = Config.Stages[toy.slot].wallH
	if toy.def then
		return toy.def.depth or wall * 0.6 + 8
	end
	return if toy.slot == 1 then short else wall + 40
end

-- 찬 정도를 그린다. 파일로 만든 장치는 8단계가 바뀔 때만 부른다.
local function show(toy: Toy, fill: number)
	local def = toy.def
	if not def then
		ToyLook.fill(toy.slot, toy.bodies, fill)
		return
	end
	local step = math.ceil(math.clamp(fill, 0, 1) * 8)
	if toy.shown ~= step then
		toy.shown = step
		def.fill(toy, step / 8)
	end
end

local function enter(toy: Toy, phase: Phase)
	toy.phase, toy.age = phase, 0
end

local function spent(toy: Toy)
	dropBodies(toy)
	quietUntil = clock + HUSH
	enter(toy, "rest")
	toy.fill, toy.done = 0, 0
end

----------------------------------------------------------------------------------------------------
-- 터지는 모습. 다 끝나면 true.
--   셋 다 조짐 → 터짐 → 무너져 쌓임의 차례다. 조짐은 반 초쯤: 심지가 타고, 지붕이 삐걱이고, 나무가 기운다.
--   볼 때마다 조금씩 다르다. 그 성에서 몇 번째 터지는가(round)를 세어 모습 셋을 차례로 돌려 쓴다.

type Act = {
	round: number,
	step: number,
	when: { number },
	flight: number,
	shapes: { [BasePart]: { size: Vector3, offset: CFrame } }, -- 줄어들기 전의 모습
}
local acts: { [number]: Act } = {}

-- 터지기 시작한 첫 프레임이면 새로 적는다.
local function actOf(toy: Toy): (Act, boolean)
	local act = acts[toy.slot]
	if act and toy.done > 0 then
		return act, false
	end
	local fresh: Act = { round = if act then act.round + 1 else 0, step = 0, when = {}, flight = 0, shapes = {} }
	acts[toy.slot] = fresh
	toy.done = 1
	ToyLook.fill(toy.slot, toy.bodies, 1)
	return fresh, true
end

-- 덩이를 줄인다. 벽 뒤에 있던 큰 것이 눈앞의 마당으로 나오므로, 그대로 두면 화면을 넘는다.
-- share 는 줄어든 정도(0~1), small 은 다 줄었을 때의 배. 잎은 옆으로 더 오므린다.
local function shrink(act: Act, body: ToyLook.Body, middle: Vector3, small: number, share: number)
	for _, piece in body.pieces do
		local shape = act.shapes[piece.part]
		if not shape then
			shape = { size = piece.part.Size, offset = piece.offset }
			act.shapes[piece.part] = shape
		end
		local scale = 1 + (small - 1) * share
		local wide = if piece.part.Name == "Canopy" then scale * (1 - 0.3 * share) else scale
		local from = shape.offset.Position - middle
		piece.part.Size = Vector3.new(shape.size.X * wide, shape.size.Y * scale, shape.size.Z * scale)
		piece.offset = CFrame.new(middle + Vector3.new(from.X * wide, from.Y * scale, from.Z * scale)) * shape.offset.Rotation
	end
end

-- 1번: 통이 터지는 차례. 사이가 점점 짧아지다가, 마지막 하나는 한 박자 쉬고 크게 터진다.
local BEATS = { 0, 0.17, 0.31, 0.42, 0.51, 0.74 }
local PAIRS = { 0, 0.2, 0.5 }

local function order(toy: Toy, round: number): { number }
	local count = #toy.bodies
	local half = count // 2
	local when: { number } = table.create(count, 0)
	if toy.from > 0 then
		-- 맞힌 통에서 가까운 것부터. 그쪽이 다 터지면 건너편의 안쪽부터.
		local list: { number } = {}
		for index = 1, count do
			table.insert(list, index)
		end
		local left = toy.from <= half
		local function far(index: number): number
			if (index <= half) == left then
				return math.abs(index - toy.from) + index * 0.01
			end
			return 10 + (if index <= half then half - index else index - half - 1)
		end
		table.sort(list, function(a, b): boolean
			return far(a) < far(b)
		end)
		for step, index in list do
			when[index] = BEATS[step]
		end
		return when
	end
	for index = 1, count do
		local step = if index <= half then half - index else index - half - 1 -- 안쪽이 0
		if round % 3 == 0 then
			when[index] = PAIRS[step + 1] + (if index > half then 0.03 else 0) -- 양쪽이 나란히 바깥으로
		elseif round % 3 == 1 then
			when[index] = BEATS[step * 2 + (if (index > half) == (toy.side > 0) then 1 else 2)] -- 왼쪽 오른쪽을 오가며
		else
			when[index] = BEATS[if (index <= half) == (toy.side > 0) then step + 1 else step + half + 1] -- 한쪽이 다 터진 뒤 건너편으로
		end
	end
	return when
end

local function chain(toy: Toy): boolean
	local act, first = actOf(toy)
	if first then
		act.when = order(toy, act.round)
		for index, body in toy.bodies do
			ToyLook.moment(1, "fuse", body.home, false, if index == 1 then 1 else 0) -- 소리는 한 번만
		end
	end
	local last, latest = 1, -1
	for index, at in act.when do
		if at >= latest then
			last, latest = index, at
		end
	end
	local left = 0
	for index, body in toy.bodies do
		if toy.gone[index] then
			continue
		end
		local age = toy.age - FUSE - act.when[index]
		if age < 0 then
			-- 심지가 타는 동안 통이 점점 세게 들썩인다.
			local shake = math.clamp(1 + age / FUSE, 0, 1)
			local beat = toy.age * 46 + index * 2
			place(
				body,
				body.home * CFrame.new(0, math.abs(math.sin(beat)) * 0.45 * shake, 0) * CFrame.Angles(0, 0, math.sin(beat) * 0.13 * shake)
			)
			left += 1
			continue
		end
		local wall = Vector3.new(body.home.X, 5, Layout.WALL_Z)
		if index == last and act.round % 3 == 1 then
			-- 마지막 통은 불발인가 싶더니 하늘로 솟구쳐 성 위에서 터진다.
			if act.flight == 0 then
				act.flight = 1
				ToyLook.moment(1, "rocket", body.home * CFrame.new(0, 1, 0), false)
				Rubble.chip(1, wall, AWAY, 2)
			end
			local along = math.min(1, age / ROCKET)
			if along < 1 then
				place(
					body,
					body.home
						* CFrame.new(math.sin(along * 9) * 1.5, along * (2 - along) * ROCKET_HIGH, 0)
						* CFrame.Angles(along * 5, along * 14, 0)
				)
				left += 1
				continue
			end
			park(toy, index)
			ToyLook.moment(1, "boom", body.home * CFrame.new(0, ROCKET_HIGH, 0), mayFlash(), 1)
			continue
		end
		park(toy, index)
		act.step += 1
		ToyLook.moment(
			1,
			if index == last then "boom" else "pop",
			body.home * CFrame.new(0, 2, 0),
			(act.step == 1 or index == last) and mayFlash(),
			act.step / #toy.bodies
		)
		Rubble.chip(1, wall, AWAY, 2)
	end
	return left == 0
end

-- 3번: 지붕이 지나는 자리. at 은 그때, x 는 구르는 쪽으로, y 는 땅에서, z 는 벽 앞면에서, hop 은 그리로 튀어 오르는 높이.
--   벽 뒤와 벽 위는 시작 자리의 화면 밖이다. 그래서 벽 끝에 잠깐 걸렸다가 곧바로 마당으로 떨어져 거기서 구른다.
--   마당을 가로지를 때는 0.4초쯤에 지나가 보스를 오래 가리지 않는다.
type Stop = { at: number, x: number, y: number, z: number, hop: number, kind: string, power: number, spin: number? }
local PATHS: { { Stop } } = {
	-- 반대쪽으로 떨어져 마당을 낮게 가로질러 구른다.
	{
		{ at = 0.88, x = -21, y = 12, z = 15, hop = 0, kind = "thud", power = 1 },
		{ at = 1.04, x = -18, y = 12, z = 15, hop = 2, kind = "thud", power = 0 },
		{ at = 1.44, x = 20, y = 12, z = 15, hop = 1, kind = "clang", power = 0 },
		{ at = 1.72, x = 21, y = 10, z = 15, hop = 6, kind = "crash", power = 0 },
	},
	-- 한쪽에서 통통 튀다가 터진다.
	{
		{ at = 0.88, x = 20, y = 12, z = 14, hop = 0, kind = "thud", power = 1 },
		{ at = 1.2, x = 23, y = 12, z = 15, hop = 5, kind = "clang", power = 0 },
		{ at = 1.44, x = 20, y = 12, z = 15, hop = 3, kind = "thud", power = 0.3 },
		{ at = 1.76, x = 21, y = 10, z = 15, hop = 5, kind = "crash", power = 0 },
	},
	-- 보스의 머리 위로 크게 튀어 건너간 뒤, 팽이처럼 돌며 버티다가 터진다.
	{
		{ at = 0.88, x = -21, y = 12, z = 15, hop = 0, kind = "thud", power = 1 },
		{ at = 1.4, x = 20, y = 12, z = 15, hop = 14, kind = "clang", power = 0 },
		{ at = 1.9, x = 21, y = 12, z = 15, hop = 0, kind = "thud", power = 0.3, spin = 13 },
		{ at = 2.1, x = 21, y = 10, z = 15, hop = 4, kind = "crash", power = 0 },
	},
}
local ROUND = 13 -- 한 바퀴를 셈할 때의 반지름
local DOME_SMALL = 0.8
local LIP_X, LIP_Y, LIP_Z = 18, -12, 13 -- 벽 끝에 걸린 자리(벽 꼭대기와 앞면에서)

-- 그 쪽 벽의 윗줄과 요철이 날아간다. 성문 바로 위는 남긴다(조각이 보스 앞으로 쏟아지지 않게).
local function scrape(x: number, way: number)
	local def = Config.Stages[3]
	Rubble.sweep(3, x + way * def.gateW / 2, x + way * (def.castleW / 2 - def.towerW), def.wallH * 0.8)
end

local function roll(toy: Toy): boolean
	local act, first = actOf(toy)
	local body = toy.bodies[1]
	local home, side = body.home, toy.side
	local wall = Config.Stages[3].wallH
	local path = PATHS[act.round % #PATHS + 1]
	local way = if path[1].x < 0 then -side else side -- 처음 떨어지는 쪽
	local lip = Vector3.new(home.X + way * LIP_X, wall + LIP_Y, Layout.WALL_Z + LIP_Z)
	local fall = Vector3.new(home.X + side * path[1].x, 0, Layout.WALL_Z + path[1].z)
	if first then
		ToyLook.moment(3, "tip", CFrame.new(fall.X, home.Y, home.Z), false)
	end
	if toy.age < path[1].at then
		ToyLook.shade(3, fall, 30, 24, toy.age / path[1].at)
	else
		ToyLook.shade(3, nil)
	end
	local low = CFrame.new(-DOME_LOW)
	if toy.age < TIP then
		-- 덜컹 앞으로 밀렸다가, 벽 끝까지 미끄러져 나와 대롱대롱 걸린다.
		local along = toy.age / TIP
		local top = home.Position + DOME_LOW
		local pushed = top + Vector3.new(way * 4, 0, 8)
		local slide = math.clamp((along - 0.18) / 0.34, 0, 1)
		local ease = 1 - (1 - slide) * (1 - slide)
		if slide > 0 and act.flight == 0 then
			act.flight = 1
			shed(body, "Chock")
			for _, out in { -1, 1 } do
				ToyLook.moment(3, "chock", CFrame.new(home.X + out * 8.5, wall + 2, Layout.WALL_Z + 1), false)
			end
		end
		if act.flight == 1 then
			shrink(act, body, DOME_LOW, DOME_SMALL, ease)
		end
		local spot = top:Lerp(pushed, math.min(1, along / 0.14)):Lerp(lip, ease)
		local wobble = if slide >= 1 then math.sin((along - 0.52) * 40) * 0.07 else 0
		place(body, CFrame.new(spot) * CFrame.Angles(0.5 * ease, 0, -way * 0.45 * ease + wobble) * low)
		return false
	end
	if act.flight < 2 then
		act.flight = 2
		shrink(act, body, DOME_LOW, DOME_SMALL, 1)
		scrape(home.X, way)
	end
	-- 지금 지나는 토막
	local now = 1
	while now < #path and toy.age >= path[now].at do
		now += 1
	end
	while act.step < #path and toy.age >= path[act.step + 1].at do
		act.step += 1
		local stop = path[act.step]
		local spot = Vector3.new(home.X + side * stop.x, stop.y, Layout.WALL_Z + stop.z)
		if stop.kind == "thud" and stop.power >= 1 then
			shed(body, "OnionSpire")
			shed(body, "OnionBead")
			shed(body, "OnionNeck")
		end
		if act.step == #path then
			park(toy, 1)
			ToyLook.moment(3, "crash", CFrame.new(spot), mayFlash())
			Rubble.chip(3, Vector3.new(spot.X, wall * 0.5, Layout.WALL_Z), AWAY, 4)
			return true
		end
		local touch = if stop.kind == "clang" then side * ROUND * 0.7 else 0
		ToyLook.moment(3, stop.kind, CFrame.new(spot + Vector3.new(touch, 0, 0)), stop.kind == "clang" and mayFlash(), stop.power)
		if stop.kind == "clang" then
			scrape(home.X, side)
		end
	end
	local to = path[now]
	local from = path[now - 1]
	local start = if from then Vector3.new(home.X + side * from.x, from.y, Layout.WALL_Z + from.z) else lip
	local finish = Vector3.new(home.X + side * to.x, to.y, Layout.WALL_Z + to.z)
	local began = if from then from.at else TIP
	local share = math.clamp((toy.age - began) / (to.at - began), 0, 1)
	local spot = start:Lerp(finish, share) + Vector3.new(0, to.hop * 4 * share * (1 - share), 0)
	if not from then
		spot = Vector3.new(spot.X, start.Y + (finish.Y - start.Y) * share * share, spot.Z) -- 떨어질 때는 점점 빨라진다
	end
	local facing = CFrame.Angles(0.5 + (if from then 0.6 else 0.6 * share), (to.spin or 0) * share, -way * 0.45 - (spot.X - lip.X) / ROUND)
	place(body, CFrame.new(spot) * facing * low)
	return false
end

-- 5번: 나무가 벽을 넘어 고꾸라져 큰 나무갓이 마당 위에 거꾸로 매달린다. 몇 번 삐걱이다가 옆으로 쓰러진다.
--   hang 은 매달려 있는 동안 삐걱이는 때, go 는 놓치는 때, land 는 땅에 닿는 때, turn 은 누운 나무가 앞뒤로 틀어진 정도.
local DROPS = {
	{ hang = { 0.45, 0.6 }, go = 0.76, land = 1.16, turn = 0.3 },
	{ hang = { 0.45, 0.58, 0.72, 0.86 }, go = 1, land = 1.34, turn = -0.2 },
	{ hang = { 0.48, 0.74 }, go = 0.8, land = 1.3, turn = 0.1 },
}
local TREE_SMALL = 0.55
local HUNG, HUNG_LEAN, HUNG_OVER = Vector3.new(32, 0, -2), 0.35, 2.44 -- 밑동이 벽 꼭대기 끝에 걸린 자리, 옆으로 기운 각, 앞으로 넘어간 각
local LAIN, LAIN_LEAN = Vector3.new(19, 6.5, 15), 1.35

-- 밑동의 자리, 옆으로 기운 각(lean), 벽 너머로 고꾸라진 각(over)으로 나무를 놓을 곳을 정한다.
local function treeAt(foot: Vector3, side: number, lean: number, over: number): CFrame
	return CFrame.new(foot) * CFrame.Angles(over, 0, 0) * CFrame.Angles(0, 0, -side * lean)
end

local function fell(toy: Toy): boolean
	local act, first = actOf(toy)
	local body = toy.bodies[1]
	local home, side, age = body.home, toy.side, toy.age
	local def = Config.Stages[5]
	local drop = DROPS[act.round % #DROPS + 1]
	local hung = Vector3.new(home.X + side * HUNG.X, def.wallH, Layout.WALL_Z + HUNG.Z)
	local lain = Vector3.new(home.X + side * LAIN.X, LAIN.Y, Layout.WALL_Z + LAIN.Z)
	if first then
		ToyLook.moment(5, "creak", home, false, 0)
	end
	ToyLook.shade(5, Vector3.new(home.X + side * 42, 0, Layout.WALL_Z + 16), 46, 26, age / drop.land)
	if age < LEAP then
		place(body, home * CFrame.Angles(0, 0, -side * 0.06 * math.min(1, age / 0.07)))
		return false
	end
	if act.flight == 0 then
		act.flight = 1
		ToyLook.moment(5, "snap", home, false)
		shed(body, "Notch")
		shed(body, "NotchGap")
	end
	if age < drop.go then
		local share = math.min(1, (age - LEAP) / FALL)
		local ease = share * (2 - share)
		if act.flight == 1 then
			shrink(act, body, Vector3.zero, TREE_SMALL, ease)
			if share >= 1 then
				act.flight = 2
			end
		end
		while act.step < #drop.hang and age >= drop.hang[act.step + 1] do
			act.step += 1
			ToyLook.moment(5, "creak", CFrame.new(hung.X, home.Y, home.Z), false, act.step / #drop.hang)
		end
		-- 매달린 채 삐걱일 때마다 더 크게 흔들린다.
		local last = drop.hang[act.step]
		local sway = if last then math.sin((age - last) * 34) * math.exp(-(age - last) * 9) * 0.07 * act.step else 0
		place(body, treeAt(home.Position:Lerp(hung, ease), side, HUNG_LEAN * ease + sway, HUNG_OVER * ease))
		return false
	end
	if act.flight < 3 then
		act.flight = 3
		shrink(act, body, Vector3.zero, TREE_SMALL, 1)
		-- 걸려 있던 벽의 윗줄을 물고 떨어진다.
		Rubble.sweep(5, home.X + side * 6, home.X + side * (def.castleW / 2 - def.towerW), def.wallH * (1 - TREE_ROWS * 0.17))
	end
	local share = math.min(1, (age - drop.go) / (drop.land - drop.go))
	local foot = hung:Lerp(lain, share)
	local low = share ^ 1.3
	local over = math.min(1, share * 1.6) -- 먼저 옆으로 눕는다. 그래야 나무갓이 화면 위로 다시 올라가지 않는다
	local pose = treeAt(
		Vector3.new(foot.X, hung.Y + (lain.Y - hung.Y) * low, foot.Z),
		side,
		HUNG_LEAN + (LAIN_LEAN - HUNG_LEAN) * over,
		HUNG_OVER + (drop.turn - HUNG_OVER) * share
	)
	if share >= 1 then
		ToyLook.shade(5, nil)
		-- 오른쪽이 줄기가 누운 쪽
		local along = (pose * CFrame.Angles(0, 0, math.pi / 2)).RightVector
		ToyLook.moment(5, "land", CFrame.lookAt(lain, lain + along) * CFrame.Angles(0, math.pi / 2, 0), mayFlash())
		park(toy, 1)
		return true
	end
	place(body, pose)
	return false
end

-- 움직임 줄이기: 구르거나 쓰러지지 않는다. 제자리에서 내려앉고 같은 만큼의 벽이 떨어진다.
local function settle(toy: Toy): boolean
	local x, def = Layout.stageX(toy.slot), Config.Stages[toy.slot]
	if toy.done == 0 then
		toy.done = 1
		ToyLook.moment(toy.slot, "calm", toy.bodies[1].home, false)
		if toy.def then
			if not toy.quiet then
				toy.def.wreck(toy)
			end
		elseif not toy.quiet and toy.slot == 1 then
			for _, away in Layout.BARRELS do
				Rubble.chip(1, Vector3.new(x + away, 5, Layout.WALL_Z), AWAY, 2)
			end
		elseif not toy.quiet then
			local wide = def.castleW / 2 - def.towerW
			Rubble.sweep(toy.slot, x, x + toy.side * wide, def.wallH * (if toy.slot == 3 then 0.8 else 1 - TREE_ROWS * 0.17))
		end
	end
	local along = math.min(1, toy.age / SINK_SECONDS)
	for _, body in toy.bodies do
		place(body, CFrame.new(0, -along * depthOf(toy, 6), 0) * body.home)
	end
	return along >= 1
end

----------------------------------------------------------------------------------------------------

-- 파일로 만든 장치가 터진다. 다 끝나면 true.
local function act(toy: Toy, def: ToyKit.Def, dt: number): boolean
	if toy.done == 0 then
		toy.done = 1
		toy.round += 1
		table.clear(toy.memo)
		show(toy, 1)
	end
	return def.step(toy, dt)
end

-- 그 자리에 장치가 있는가(지금 서 있는지는 따지지 않는다). 파일이 비어 있으면 false.
function CastleToy.has(slot: number): boolean
	return toys[slot] ~= nil
end

-- 그 자리의 장치가 서 있어 겨눌 수 있는가.
function CastleToy.ready(slot: number): boolean
	local toy = toys[slot]
	return toy ~= nil and toy.phase == "stand"
end

-- 지금 장치가 터지고 있는 쪽(-1 왼쪽, 1 오른쪽). 조용하면 0. 양쪽을 다 지나면 왼쪽으로 친다(왼쪽 벽에 매단 화살이 피한다).
function CastleToy.busySide(slot: number): number
	local toy = toys[slot]
	if not toy or (toy.phase ~= "wait" and toy.phase ~= "burst") or (toy.phase == "burst" and toy.quiet) then
		return 0
	elseif slot == 1 then
		return -1 -- 통은 어느 차례로 터지든 양쪽이 다 터진다
	elseif slot == 3 and not ClientState.reduced() then
		-- 지붕은 한쪽에 떨어져 건너편까지 구르기도 한다. 아직 터지기 전이면 다음 차례의 길을 본다.
		local last = acts[slot]
		local round = if not last then 0 elseif toy.done > 0 and toy.phase == "burst" then last.round else last.round + 1
		return if PATHS[round % #PATHS + 1][1].x < 0 then -1 else toy.side
	end
	local both = toy.def and toy.def.both
	if both and both(if toy.done > 0 and toy.phase == "burst" then toy.round else toy.round + 1) then
		return -1
	end
	return toy.side
end

-- 지금 겨눈 점이 그 자리의 장치인가(서버와 같은 셈). 서 있지 않으면 false.
function CastleToy.aimed(slot: number, from: Vector3, aim: Vector3, gateBroken: boolean): boolean
	return CastleToy.ready(slot) and Layout.atToy(from, aim, slot, gateBroken, Config.Combat.range, Config.Combat.hitPadding)
end

-- 눈에서 나간 선이 그 자리의 장치를 가리키면 겨눌 점, 아니면 nil. 휴대전화에서 두드린 자리를 볼 때 쓴다.
function CastleToy.pick(slot: number, origin: Vector3, direction: Vector3): Vector3?
	if not CastleToy.ready(slot) or direction.Magnitude < 1e-6 then
		return nil
	end
	local unit = direction.Unit
	local best: Vector3? = nil
	local bestAt = Config.Combat.range * 1.5
	for _, box in Layout.toyBoxes(slot) do
		local at = Layout.rayBox(origin.X, origin.Y, origin.Z, unit.X, unit.Y, unit.Z, box, 1.5)
		if at and at < bestAt then
			bestAt = at
			local touched = origin + unit * at
			local inX, inY = (box.maxX - box.minX) * 0.2, (box.maxY - box.minY) * 0.2
			best = Vector3.new(
				math.clamp(touched.X, box.minX + inX, box.maxX - inX),
				math.clamp(touched.Y, box.minY + inY, box.maxY - inY),
				(box.minZ + box.maxZ) / 2
			)
		end
	end
	return best
end

-- 옆 사람의 큰 한 방이 오른쪽 벽을 타고 내려오며 장치를 스쳤다. 움찔하고 부딪히는 소리가 난다. 찬 정도와 벽은 그대로다.
--   조각은 더 내지 않는다. 그 몸통이 이미 돌을 쏟고, 전화에서는 조각의 한도가 작다.
function CastleToy.brush(slot: number)
	local toy = toys[slot]
	if toy and toy.def and toy.phase == "stand" and not ClientState.reduced() then
		ToyLook.flinch(slot)
		ToyKit.sound("toyKnock", 0.8, 0.35)
	end
end

-- 처음 온 사람의 1번 성에서는 들썩이지 않는다. 저절로 터지는 것을 먼저 보고, 성문을 쏘는 일이 헷갈리지 않게 한다.
local function lures(slot: number): boolean
	local state = ClientState.get()
	if not state then
		return false
	end
	return slot ~= 1 or state.profile.rebirths > 0 or (state.profile.best or 1) > 1
end

-- 장치를 직접 맞혔는가(파일로 만든 장치). 그리는 것이 상자보다 조금 커도 맞은 것으로 본다.
local REACH = 2
local function touched(slot: number, point: Vector3): boolean
	for _, box in Layout.toyBoxes(slot) do
		if
			point.X > box.minX - REACH
			and point.X < box.maxX + REACH
			and point.Y > box.minY - REACH
			and point.Y < box.maxY + REACH
			and point.Z > box.minZ - REACH
			and point.Z < box.maxZ + REACH
		then
			return true
		end
	end
	return false
end

local function nearestBody(toy: Toy, point: Vector3): number
	local best, gap = 0, math.huge
	for index, body in toy.bodies do
		local far = (body.home.Position - point).Magnitude
		if far < gap then
			best, gap = index, far
		end
	end
	return best
end

-- 맞은 결과를 받았다. 이 화살로 장치가 터지면 true. after 는 장치가 다 터질 즈음 이어서 부를 것.
function CastleToy.onHit(slot: number, result: Types.ShotResult, point: Vector3, after: ((side: number) -> ())?, way: Vector3?): boolean
	local toy = toys[slot]
	local fill = result.toy
	if not toy or not fill then
		return false
	end
	local middle = Layout.stageX(slot)
	local def = toy.def
	local direct = if def
		then touched(slot, point)
		elseif slot == 1 then point.Z > Layout.WALL_Z + 0.5 and point.Y < 6 and math.abs(point.X - middle) > 8 and math.abs(
			point.X - middle
		) < 20
		else point.Z < Layout.WALL_Z - 4 and point.Y > Config.Stages[slot].wallH
	if fill < 1 then
		toy.fill = fill
		if direct and toy.phase == "stand" then
			if def then
				ToyLook.flinch(slot)
				def.hit(toy, point, fill)
			else
				ToyLook.hit(slot, point, fill)
			end
		end
		return false
	end

	toy.backAt = clock + Config.Toy.rest
	if toy.phase ~= "stand" and toy.phase ~= "rise" then
		return false -- 내 화면에는 아직 안 섰다
	end
	if Rubble.standing(slot) < WALL_LEFT then
		toy.quiet = true -- 부술 벽이 없다. 벽은 건드리지 않고 장치만 내려앉는다
		toy.done, toy.after = 0, nil
		enter(toy, "burst")
		return false
	end
	toy.quiet = false
	turn = -turn
	toy.side = turn
	toy.from = 0
	toy.point, toy.way = nil, way or AWAY
	if def then
		if direct then
			toy.point = point
			toy.side = if point.X < middle then -1 else 1
			toy.from = nearestBody(toy, point)
		end
	elseif direct and math.abs(point.X - middle) > 0.5 then
		toy.side = if point.X < middle then 1 else -1 -- 맞은 쪽의 반대로 넘어간다
	end
	if slot == 1 and direct then
		local gap = math.huge
		for index, away in Layout.BARRELS do
			if math.abs(middle + away - point.X) < gap then
				gap, toy.from = math.abs(middle + away - point.X), index
			end
		end
	end
	toy.hold = if result.flag and not result.finale then GATE_WAIT else 0
	toy.big = result.finale
	toy.after, toy.later = after, nil
	toy.afterAt, toy.laterAt = math.huge, math.huge
	enter(toy, "wait")
	return true
end

-- 장치가 터지는 동안 온 둘째 큰 한 방이면 첫 한 방의 뒤로 미루고 true. 먼저 부수면 나무나 지붕이 빈 벽 위로 떨어진다.
function CastleToy.follow(slot: number, later: (side: number) -> ()): boolean
	local toy = toys[slot]
	if not toy or toy.later then
		return false
	elseif not toy.after then
		-- 이어질 벽 줄이 없어도(환생 10번 아래) 장치가 다 부술 때까지는 기다린다.
		-- 보통 화살로 터지는 중에 온 것은 내 첫 큰 한 방이다. 기다리지 않고 바로 벽을 친다.
		if not toy.big or (toy.phase ~= "wait" and toy.phase ~= "burst") or toy.quiet then
			return false
		end
		toy.laterAt = if toy.phase == "wait" then math.huge else math.max(clock, toy.afterAt) + LATER_GAP
	end
	toy.later = later
	return true
end

-- 다른 성의 장치가 터지거나 솟는 중인가, 방금 터진 조각이 아직 나는 중인가. 그동안은 멈춰 선다(눈을 빼앗지 않고, 옮기는 파트도 아낀다).
--   쉬는 때의 나이로 세면 안 된다. 폐허이거나 멀어진 성은 나이를 먹지 않아 영영 조용해진다.
local function loud(toy: Toy): boolean
	if clock < quietUntil then
		return true
	end
	for _, other in toys do
		if other ~= toy and (other.phase == "wait" or other.phase == "burst" or other.phase == "rise") then
			return true
		end
	end
	return false
end

-- 카메라 앞에 있는 성의 장치. 들썩이는 것은 이것 하나뿐이다.
local function nearest(): Toy?
	local camera = Workspace.CurrentCamera
	local x = if camera then camera.CFrame.Position.X else 0
	local best: Toy?, gap = nil, math.huge
	for _, toy in toys do
		local far = math.abs(toy.x - x)
		if far < gap then
			best, gap = toy, far
		end
	end
	return best
end

-- 성의 번호가 바뀌어 다른 장치가 설 차례면 지금 것을 거둔다. 터지는 중이면 다 터진 뒤에.
local function swap(toy: Toy)
	local def = defFor(toy.slot)
	if def == toy.def or not def or toy.phase == "wait" or toy.phase == "burst" then
		return
	end
	if toy.phase ~= "none" and toy.phase ~= "rest" then
		dropBodies(toy)
		enter(toy, "rest")
		toy.fill = 0
	end
	toy.def = def
	ToyLook.teach(toy.slot, def.moments)
end

local function stepToy(toy: Toy, dt: number)
	swap(toy)
	toy.age += dt
	local slot, phase = toy.slot, toy.phase
	local calm = ClientState.reduced()
	local after = toy.after
	if after and clock >= toy.afterAt then
		toy.after = nil
		toy.laterAt = clock + LATER_GAP
		after(toy.side)
	end
	local later = toy.later
	if later and clock >= toy.laterAt then
		toy.later = nil
		later(toy.side)
	end
	if phase == "none" or phase == "rest" then
		if clock >= toy.backAt and #parts + heaped <= ROOM and not loud(toy) then
			local up = Rubble.standing(slot)
			-- 터진 뒤에는 조금만 부서졌어도 벽을 먼저 세운다. 그래야 다음에도 똑같이 부술 것이 있다.
			if (up < WALL_UP or (up < 1 and phase == "rest")) and clock >= toy.mendAt then
				toy.mendAt = clock + MEND_AGAIN
				Rubble.mend(slot)
			end
			if up >= WALL_UP and build(toy) then
				-- 처음 볼 때는 그냥 서 있고, 터진 뒤에는 솟아오른다.
				enter(toy, if phase == "rest" then "rise" else "stand")
				Rubble.spare(slot, true)
			end
		end
	elseif phase == "rise" then
		local along = math.min(1, toy.age / RISE_SECONDS)
		local left = (1 - along) * (1 - along)
		for _, body in toy.bodies do
			place(body, CFrame.new(0, -left * depthOf(toy, 5), 0) * body.home)
		end
		if along >= 1 then
			enter(toy, "stand")
		end
	elseif phase == "stand" then
		-- 찰수록 기울고, 맞으면 움찔하고, 가끔 들썩인다.
		show(toy, toy.fill)
		if loud(toy) or #parts + heaped > ROOM then
			return
		end
		local near = nearest()
		if toy ~= near and (toy.still or (near and not near.still)) then
			return -- 옆 성은 가만히 서 있다. 들썩이다 말았으면 앞의 것이 쉴 때 제자리로 돌아간다
		end
		local def = toy.def
		local jolt = ToyLook.jolt(slot, dt)
		local beat = toy.age % TEASE_EVERY
		local teasing = toy == near and not calm and beat < TEASE_FOR and lures(slot)
		local lean = if calm then 0 else toy.fill
		if teasing or jolt > 0 or lean ~= toy.leaned or not toy.still or (def and def.always) then
			toy.still = not teasing and (jolt == 0 or calm)
			toy.leaned = lean
			local shiver = if calm then 0 else math.sin(jolt * 20) * jolt
			if def and def.stand then
				def.stand(toy, if teasing then beat / TEASE_FOR else 0, if calm then 0 else jolt, lean)
				return
			end
			for index, body in toy.bodies do
				if slot == 1 then
					-- 통 셋이 안쪽부터 차례로 콩콩 뛴다.
					local turns = math.clamp((beat - math.abs(index - 3.5) * 0.09) / 0.32, 0, 1)
					local up = if teasing then math.sin(turns * math.pi) else 0
					place(
						body,
						body.home
							* CFrame.new(0, up * 0.9, 0)
							* CFrame.Angles(0, 0, up * 0.16 * (if index % 2 == 0 then 1 else -1) + shiver * 0.08)
					)
				else
					local sway = if teasing then math.sin(beat / TEASE_FOR * math.pi * 4) * (1 - beat / TEASE_FOR) else 0
					place(body, body.home * CFrame.Angles(0, 0, sway * 0.03 + shiver * 0.03 + lean * 0.06 * toy.side))
				end
			end
		end
	elseif phase == "wait" then
		toy.hold -= dt
		if toy.hold <= 0 and (not Rubble.toppling(slot) or toy.age > LONGEST_WAIT) then
			toy.done = 0
			toy.afterAt = clock + (toy.def and toy.def.after or MIGHT_WAIT)
			if toy.later and not toy.after then
				toy.laterAt = toy.afterAt + LATER_GAP
			end
			enter(toy, "burst")
		end
	elseif phase == "burst" then
		local ended = if calm or toy.quiet
			then settle(toy)
			elseif toy.def then act(toy, toy.def, dt)
			elseif slot == 1 then chain(toy)
			elseif slot == 3 then roll(toy)
			else fell(toy)
		if ended then
			spent(toy)
		end
	end
end

-- 매 프레임 한 번. Rubble.step 다음에 부른다. used 는 환생 연출이 쓰는 자리(없으면 0).
function CastleToy.step(dt: number, used: number?)
	clock += dt
	for slot, toy in toys do
		local _, cells = Rubble.count(slot)
		if Rubble.isRuined(slot) then
			continue -- 폐허인 동안에는 아무것도 하지 않는다
		elseif slot == used then
			if toy.phase ~= "none" or #toy.sources > 0 then
				clear(toy, true) -- 환생 연출이 그 성을 쓴다. 새 판에는 장치도 새로 선다
			end
			toy.backAt = 0
		elseif cells == 0 then
			-- 멀어져 벽의 칸을 거두었다. 터진 뒤 쉬는 중이면 때가 될 때까지 감춘 채로 둔다.
			if (toy.phase ~= "none" and toy.phase ~= "rest") or (#toy.sources > 0 and clock >= toy.backAt) then
				clear(toy, clock >= toy.backAt, true)
			end
		else
			stepToy(toy, dt)
		end
	end
	heaped = #parts
	local busy = false
	for _, toy in toys do
		busy = busy or toy.phase == "burst"
	end
	ToyLook.step(dt, parts, frames, busy)
	heaped = #parts - heaped
	CastleToy.moved = #parts
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

local BUILT_IN: { [number]: boolean } = { [1] = true, [3] = true, [5] = true }

-- 그 자리의 파일(Toy02 ...)을 읽는다. 없거나, 비어 있거나, 읽다가 잘못되면 nil.
local function load(slot: number): ToyKit.Def?
	local name = string.format("Toy%02d", slot)
	local file = script.Parent:FindFirstChild(name) or script.Parent:WaitForChild(name, 3)
	if not file then
		return nil
	end
	local read = require :: any
	local ok, def = pcall(read, file)
	if not ok then
		warn(string.format("장치 파일 %s 읽기 실패: %s", name, tostring(def)))
		return nil
	end
	return if type(def) == "table" and not def.blank and def.make then def else nil
end

-- flash 는 지금 번쩍여도 되는지 묻는 함수(StageView 가 모든 번쩍임을 한곳에서 센다).
function CastleToy.start(flash: () -> boolean)
	mayFlash = flash
	ToyKit.setFlash(flash)
	if not Config.Toy.on then
		return
	end
	for _, slot in Config.Toy.slots do
		local def: ToyKit.Def? = nil
		if not BUILT_IN[slot] then
			def = load(slot)
			if not def then
				continue -- 아직 안 만든 자리. 장치가 없는 성과 똑같다
			end
			files[slot] = def
			ToyLook.teach(slot, def.moments)
		end
		toys[slot] = {
			slot = slot,
			x = Layout.stageX(slot),
			def = def,
			shown = -1,
			point = nil,
			way = AWAY,
			round = -1,
			memo = {},
			phase = "none",
			age = 0,
			backAt = 0,
			bodies = {},
			gone = {},
			sources = {},
			fill = 0,
			side = 1,
			from = 0,
			done = 0,
			mendAt = 0,
			hold = 0,
			after = nil,
			afterAt = math.huge,
			later = nil,
			laterAt = math.huge,
			quiet = false,
			still = false,
			leaned = 0,
		}
	end
	-- 성 전체가 무너지기 바로 앞: 서 있던 지붕과 나무는 돌려놓아 함께 무너지게 한다.
	-- 이미 터져 쉬는 중이면 없는 채로 둔다. 성이 다시 선 뒤 때가 되면 솟는다.
	Rubble.falling:Connect(function(slot: number)
		local toy = toys[slot]
		if toy then
			if toy.phase ~= "none" and toy.phase ~= "rest" then
				ToyLook.moment(slot, "calm", toy.bodies[1].home, false)
			end
			clear(toy, clock >= toy.backAt)
		end
	end)
end

return CastleToy
