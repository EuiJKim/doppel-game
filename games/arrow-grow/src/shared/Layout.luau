--!strict
-- 맵의 배치를 숫자로만 정한다. 서버(맞았는지 판정, 맵 만들기)와 클라이언트(성문/보스 그리기)가 같이 쓴다.
-- 좌표: 땅 윗면이 y = 0, 성은 모두 +Z(남쪽)를 보고 X축을 따라 한 줄로 서 있다.

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

export type Box = {
	minX: number,
	minY: number,
	minZ: number,
	maxX: number,
	maxY: number,
	maxZ: number,
}

local Layout = {}

Layout.WALL_Z = -50 -- 성벽 앞면의 z
Layout.WALL_THICK = 10 -- 성벽 두께
Layout.ALCOVE_DEPTH = 22 -- 성문 안쪽 통로 깊이(보스가 나오기 전 숨어 있는 곳)
Layout.FIRST_X = 96 -- 첫 성의 가운데 x
Layout.CASTLE_GAP = 26 -- 성과 성 사이 빈틈
Layout.ZONE_DEPTH = 120 -- 성 앞에서 "이 성 구역"으로 치는 깊이
Layout.PLAZA_Z = 14 -- 성 앞 돌바닥이 끝나는 z(길과 맞닿는다)
Layout.ROAD_Z = 22 -- 길의 가운데 z
Layout.ROAD_WIDTH = 16
Layout.SPAWN_X = 0
Layout.SPAWN_Z = 22

-- 각 성의 가운데 x를 미리 계산한다.
local stageX: { number } = {}
do
	local x = Layout.FIRST_X
	for i, stage in Config.Stages do
		if i > 1 then
			local prev = Config.Stages[i - 1]
			x += (prev.castleW + stage.castleW) / 2 + Layout.CASTLE_GAP
		end
		stageX[i] = x
	end
end

local last = Config.Stages[#Config.Stages]
Layout.ISLAND_MIN_X = -70
Layout.ISLAND_MAX_X = stageX[#stageX] + last.castleW / 2 + 50
Layout.ISLAND_MIN_Z = -122
Layout.ISLAND_MAX_Z = 80

-- n번 성이 서는 자리(1~10). 11번부터는 모두 10번 자리에 선다.
function Layout.slot(stage: number): number
	return math.clamp(stage, 1, #Config.Stages)
end

local function defAt(stage: number)
	return Config.Stages[Layout.slot(stage)]
end

function Layout.stageX(stage: number): number
	return stageX[Layout.slot(stage)]
end

-- 로블록스 기본 카메라: 시야각(세로), 캐릭터에서 떨어진 거리, 카메라가 도는 중심의 높이.
Layout.CAMERA_FOV = 70
Layout.CAMERA_ZOOM = 12.5
Layout.CAMERA_FOCUS = 4.5
local HALF_VIEW = math.tan(math.rad(Layout.CAMERA_FOV / 2))
local BOSS_SHARE = 0.38 -- 시작 자리에서 보스가 화면 높이에서 차지하려는 비율

-- n번 성을 마주 보고 서는 자리(땅 위의 x, z). 접속하면 여기에 세운다.
-- 보스가 화면 높이의 38%쯤 되게 성 크기에 맞춰 선다. 큰 성은 길 위가 한도다.
function Layout.startPoint(stage: number): (number, number)
	local _, _, bossZ = Layout.bossFeet(stage)
	local away = defAt(stage).bossH / (2 * HALF_VIEW * BOSS_SHARE)
	return Layout.stageX(stage), math.min(Layout.ROAD_Z, bossZ + away - Layout.CAMERA_ZOOM)
end

-- 시작 자리에서 위를 보는 각(라디안). 성벽 윗부분이 화면 위로 잘리지 않을 만큼만 든다.
function Layout.startPitch(stage: number): number
	local _, z = Layout.startPoint(stage)
	local pitch = math.rad(-8)
	for _ = 1, 6 do
		local y, distance = Layout.startCamera(z, pitch)
		local top = math.atan((defAt(stage).wallH + 3 - y) / (distance - Layout.WALL_Z))
		pitch = math.max(math.rad(-8), top - math.rad(Layout.CAMERA_FOV / 2 - 3))
	end
	return pitch
end

-- 그 자리에 서서 그 각으로 볼 때 카메라의 높이와 z.
function Layout.startCamera(z: number, pitch: number): (number, number)
	return Layout.CAMERA_FOCUS - Layout.CAMERA_ZOOM * math.sin(pitch), z + Layout.CAMERA_ZOOM * math.cos(pitch)
end

-- 시작 자리에서 보이는 높이: z 에 선 것의 높이 y 가 화면 아래(0)에서 위(1) 가운데 어디에 오는가.
function Layout.startScreen(stage: number, y: number, z: number): number
	local _, startZ = Layout.startPoint(stage)
	local pitch = Layout.startPitch(stage)
	local cameraY, cameraZ = Layout.startCamera(startZ, pitch)
	return 0.5 + math.tan(math.atan((y - cameraY) / (cameraZ - z)) - pitch) / (2 * HALF_VIEW)
end

-- 성문(문짝)이 차지하는 상자.
function Layout.gateBox(stage: number): Box
	local def = defAt(stage)
	local x = Layout.stageX(stage)
	return {
		minX = x - def.gateW / 2,
		maxX = x + def.gateW / 2,
		minY = 0,
		maxY = def.gateH,
		minZ = Layout.WALL_Z - 1.5,
		maxZ = Layout.WALL_Z + 1.5,
	}
end

-- 보스의 폭, 키, 두께.
function Layout.bossSize(stage: number): (number, number, number)
	local h = defAt(stage).bossH
	return h * 0.62, h, h * 0.36
end

-- 보스가 서 있는 자리(발 가운데).
function Layout.bossFeet(stage: number): (number, number, number)
	local _, _, depth = Layout.bossSize(stage)
	return Layout.stageX(stage), 0, Layout.WALL_Z + 5 + depth / 2
end

-- 보스가 나오기 전에 숨어 있는 자리의 z.
function Layout.bossHideZ(stage: number): number
	local _, _, depth = Layout.bossSize(stage)
	return Layout.WALL_Z - Layout.ALCOVE_DEPTH + depth / 2 + 2
end

function Layout.bossBox(stage: number): Box
	local w, h, d = Layout.bossSize(stage)
	local x, y, z = Layout.bossFeet(stage)
	return {
		minX = x - w / 2,
		maxX = x + w / 2,
		minY = y,
		maxY = y + h,
		minZ = z - d / 2,
		maxZ = z + d / 2,
	}
end

-- 지금 쏴야 하는 목표의 상자: 성문이 남아 있으면 성문, 부서졌으면 보스.
function Layout.targetBox(stage: number, gateBroken: boolean): Box
	if gateBroken then
		return Layout.bossBox(stage)
	end
	return Layout.gateBox(stage)
end

-- 화살이 맞았는지 셈하는 상자. 마지막 자리에는 팔, 주먹, 다리가 넓게 벌어진 보스(11번부터)도 서므로,
-- 보이는 몸을 겨눈 화살이 빗나가지 않게 보스의 상자를 넉넉히 잡는다. 겨누는 점과 발 자리는 bossBox 그대로다.
local WIDE, HIGH = 1.3, 1.22 -- 키에 대한 비율
function Layout.hitBox(stage: number, gateBroken: boolean): Box
	local box = Layout.targetBox(stage, gateBroken)
	if gateBroken and stage == Config.TIERS then
		local _, h = Layout.bossSize(stage)
		local x = Layout.stageX(stage)
		box.minX, box.maxX, box.maxY = x - h * WIDE / 2, x + h * WIDE / 2, box.minY + h * HIGH
	end
	return box
end

-- 자동 조준이 겨누는 점.
function Layout.targetCenter(stage: number, gateBroken: boolean): (number, number, number)
	local box = Layout.targetBox(stage, gateBroken)
	local y = if gateBroken then box.minY + (box.maxY - box.minY) * 0.6 else (box.minY + box.maxY) / 2
	return (box.minX + box.maxX) / 2, y, (box.minZ + box.maxZ) / 2
end

-- 그 자리에 선 사람의 등 뒤에서 앞(성, 마차, 수정)을 보는 카메라. 성 앞에 세워 줄 때와 환생 연출이 끝날 때 쓴다.
function Layout.startView(position: Vector3): CFrame
	local focus = Vector3.new(position.X, Layout.CAMERA_FOCUS, position.Z)
	local place: Types.Place = Layout.placeOf(position.X, position.Z)
	local pitch = if place == "castle"
		then Layout.startPitch(Layout.zoneOf(position.X, position.Z) or 1)
		elseif place == "giant" then Layout.giantPitch()
		else Layout.fieldPitch(place)
	local flat = Vector3.new(0, 0, -1)
	if place == "giant" then
		-- 옆자리에 선 사람도 거인의 가운데를 본다
		flat = Vector3.new(Layout.Giant.x - focus.X, 0, Layout.Giant.targetZ - focus.Z).Unit
	end
	local look = flat * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)
	return CFrame.lookAt(focus - look * Layout.CAMERA_ZOOM, focus)
end

----------------------------------------------------------------------------------------------------
-- 성의 장치(Config.Toy)가 서 있는 자리. 서버와 화면이 같은 것을 쓴다.

local TOY_PAD = 0.8 -- 장치의 상자는 이만큼 넉넉하게 본다
local TOY_REACH = 4 -- 겨눈 점에서 이만큼 더 가서 닿는 것까지 장치를 겨눈 것으로 본다. 그보다 앞에서 멈추면 벽을 겨눈 것이다
Layout.BARRELS = { -17.5, -14, -10.5, 10.5, 14, 17.5 } -- 1번 성: 화약통 여섯의 x(성 가운데에서)
Layout.BARREL_Z = Layout.WALL_Z + 2.5
local toyBoxes: { [number]: { Box } } = {}

-- 2번, 4번, 6~10번의 장치가 서는 벽: 성문과 탑 사이, 시작 화면에서 보스에 안 가리는 곳. 양쪽이 같다.
--   inner, outer 는 성 가운데에서의 거리, low, high 는 높이, front 는 벽 앞면에서 나온 정도.
export type Panel = { inner: number, outer: number, low: number, high: number, front: number }
function Layout.toyPanel(slot: number): Panel
	local def = defAt(slot)
	return {
		inner = def.gateW / 2 + 3,
		outer = def.castleW / 2 - def.towerW - 1,
		low = if slot == 8 then 7 else 1, -- 8번 성의 벽 아래에는 구름이 앞으로 나와 있다
		high = math.floor(def.wallH * 0.6),
		front = 3.5,
	}
end

local function around(x: number, half: number, low: number, high: number, z: number, deep: number): Box
	return { minX = x - half, maxX = x + half, minY = low, maxY = high, minZ = z - deep, maxZ = z + deep }
end

-- 그 자리의 장치를 둘러싼 상자들. 장치가 없는 성이면 빈 표.
function Layout.toyBoxes(slot: number): { Box }
	local ready = toyBoxes[slot]
	if ready then
		return ready
	end
	local boxes: { Box } = {}
	local x, wall = Layout.stageX(slot), defAt(slot).wallH
	if slot == 1 then
		for _, side in { -14, 14 } do
			table.insert(boxes, around(x + side, 5.1, 0, 4.4, Layout.BARREL_Z, 1.6)) -- 화약통 셋
		end
	elseif slot == 3 then
		table.insert(boxes, around(x, 14, wall + 4, wall + 30, Layout.WALL_Z - 20, 13)) -- 금 지붕
	elseif slot == 5 then
		table.insert(boxes, around(x, 10, wall, wall + 34, Layout.WALL_Z - 24, 10)) -- 줄기
		table.insert(boxes, around(x, 40, wall + 30, wall + 73, Layout.WALL_Z - 24, 16)) -- 잎
		table.insert(boxes, around(x - 26, 20, wall + 24, wall + 48, Layout.WALL_Z - 20, 14)) -- 양옆의 처진 잎
		table.insert(boxes, around(x + 27, 21, wall + 25, wall + 51, Layout.WALL_Z - 20, 14))
	elseif slot <= #Config.Stages then
		local panel = Layout.toyPanel(slot)
		local middle, half = (panel.inner + panel.outer) / 2, (panel.outer - panel.inner) / 2
		for _, side in { -1, 1 } do
			table.insert(boxes, around(x + side * middle, half, panel.low, panel.high, Layout.WALL_Z + panel.front / 2, panel.front / 2))
		end
	end
	toyBoxes[slot] = boxes
	return boxes
end

-- 시작점에서 겨눈 점 쪽으로 쏜 화살이 그 자리의 장치에 닿는 거리. 안 닿거나, 겨눈 점이 장치보다 앞이면 nil.
function Layout.hitsToy(ox: number, oy: number, oz: number, ax: number, ay: number, az: number, slot: number, range: number): number?
	local dx, dy, dz = ax - ox, ay - oy, az - oz
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	if length < 1e-6 or length ~= length then
		return nil
	end
	local best: number? = nil
	for _, box in Layout.toyBoxes(slot) do
		local t = Layout.rayBox(ox, oy, oz, dx / length, dy / length, dz / length, box, TOY_PAD)
		if t and t <= range and t <= length + TOY_REACH and (not best or t < best) then
			best = t
		end
	end
	return best
end

-- 플레이어가 서 있는 성의 자리(1~10). 어느 성 앞도 아니면 nil.
function Layout.zoneOf(x: number, z: number): number?
	if z < Layout.WALL_Z - Layout.ALCOVE_DEPTH or z > Layout.WALL_Z + Layout.ZONE_DEPTH then
		return nil
	end
	for i, def in Config.Stages do
		local half = def.castleW / 2 + Layout.CASTLE_GAP / 2
		if x >= stageX[i] - half and x < stageX[i] + half then
			return i
		end
	end
	return nil
end

----------------------------------------------------------------------------------------------------
-- 마차 길과 채석장. 성이 있는 섬의 서쪽에 따로 떨어진 두 섬이고, 단추로만 오간다.
-- 성과 같이 남쪽에 서서 북쪽(-Z)을 본다.

export type FieldArea = {
	x: number, -- 가운데
	startZ: number, -- 사람이 서는 자리
	targetZ: number, -- 부술 것이 서는 줄
	top: number, -- 부술 것이 올라선 언덕의 높이. 시작 화면에서 내 캐릭터가 가리지 않게 올렸다
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

Layout.Fields = {
	wagon = { x = -340, startZ = 2, targetZ = -32, top = 8, minX = -415, maxX = -265, minZ = -90, maxZ = 50 },
	rock = { x = -640, startZ = 14, targetZ = -34, top = 12, minX = -715, maxX = -565, minZ = -90, maxZ = 50 },
} :: { [string]: FieldArea }

Layout.WAGON_RUN = 26 -- 마차가 가운데에서 양쪽으로 가는 거리
Layout.TRAIN_ENTER = 1 -- 황금 기차가 들어오는 시간(초)
Layout.FIELD_PAD = 3 -- 통신이 늦는 동안 마차가 움직인 만큼 더 넓게 맞힌다

-- 서 있는 곳. 두 섬 밖이면 모두 성이다.
function Layout.placeOf(x: number, z: number): Types.Place
	for place, area in Layout.Fields do
		if x >= area.minX and x <= area.maxX and z >= area.minZ and z <= area.maxZ then
			return place :: Types.Place
		end
	end
	if Layout.inGiant(x, z) then
		return "giant"
	end
	return "castle"
end

function Layout.fieldStart(place: Types.Place): (number, number)
	local area = Layout.Fields[place]
	return area.x, area.startZ
end

-- 부술 것의 폭, 키, 두께.
function Layout.fieldSize(place: Types.Place, train: boolean?): (number, number, number)
	if place == "rock" then
		return 32, 34, 22
	elseif train then
		return 72, 16, 13
	end
	return 20, 14, 12
end

-- 시작 자리에서 위를 보는 각. 부술 것의 위쪽이 화면 안에 들어올 만큼만 든다.
function Layout.fieldPitch(place: Types.Place): number
	return if place == "rock" then math.rad(3) else math.rad(0)
end

-- 지금 보이는가. 마차는 지나가고 나면 잠깐 비었다가 다시 온다.
function Layout.fieldUp(place: Types.Place, target: Types.FieldTarget, now: number): boolean
	local age = now - target.bornAt
	if age < 0 then
		return false
	end
	local wagon = Config.Field.wagon
	return place ~= "wagon" or target.train or target.jam or age % (wagon.crossSeconds + wagon.gap) <= wagon.crossSeconds
end

-- 그 시각의 가운데 x. 서버의 판정과 화면의 그림이 모두 이것을 쓴다.
function Layout.fieldX(place: Types.Place, target: Types.FieldTarget, now: number): number
	local x = Layout.Fields[place].x
	local age = math.max(0, now - target.bornAt)
	if place == "rock" or target.jam then
		return x
	elseif target.train then
		return x - 40 * (1 - math.min(1, age / Layout.TRAIN_ENTER))
	end
	local wagon = Config.Field.wagon
	local along = math.min(1, age % (wagon.crossSeconds + wagon.gap) / wagon.crossSeconds)
	return x + Layout.WAGON_RUN * (2 * along - 1)
end

function Layout.fieldBox(place: Types.Place, target: Types.FieldTarget, now: number): Box
	local w, h, d = Layout.fieldSize(place, target.train)
	local x = Layout.fieldX(place, target, now)
	local z, top = Layout.Fields[place].targetZ, Layout.Fields[place].top
	return { minX = x - w / 2, maxX = x + w / 2, minY = top, maxY = top + h, minZ = z - d / 2, maxZ = z + d / 2 }
end

----------------------------------------------------------------------------------------------------
-- 거인의 섬. 채석장보다 더 서쪽에 있다. 모두가 남쪽에 서서 한 거인을 본다.

export type GiantArea = {
	x: number, -- 거인이 서는 가운데
	startZ: number, -- 사람이 서는 첫 줄
	frontZ: number, -- 사람이 더 못 가는 줄
	targetZ: number, -- 거인이 서는 줄
	height: number,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

Layout.Giant = {
	x = -1060,
	startZ = 54,
	frontZ = -34,
	targetZ = -96,
	height = 150,
	minX = -1215,
	maxX = -905,
	minZ = -280,
	maxZ = 90,
} :: GiantArea

Layout.GIANT_ROW = 20 -- 한 줄에 서는 사람 수. 뒤에 선 사람이 앞사람의 카메라를 막지 않게 넓게 한 줄로 선다

function Layout.inGiant(x: number, z: number): boolean
	local area = Layout.Giant
	return x >= area.minX and x <= area.maxX and z >= area.minZ and z <= area.maxZ
end

-- n번째로 온 사람이 서는 자리. 가운데부터 양옆으로, 거인을 둘러싸듯 휘어서 선다. 스무 명이 넘으면 앞에 한 줄 더.
function Layout.giantStart(index: number): (number, number)
	local area = Layout.Giant
	local place = (math.max(1, index) - 1) % (Layout.GIANT_ROW * 2)
	local row, seat = place // Layout.GIANT_ROW, place % Layout.GIANT_ROW
	local side = if seat % 2 == 0 then 1 else -1
	local off = side * ((seat + 1) // 2) * 6.5 + row * 3.2
	return area.x + off, area.startZ - row * 22 - off * off / 420
end

-- 시작 자리에서 위를 보는 각. 머리 꼭대기까지 화면에 들어온다.
function Layout.giantPitch(): number
	return math.rad(17)
end

-- 서버가 맞았는지 볼 때 쓰는 상자. 팔을 흔들어도 바뀌지 않는다.
function Layout.giantBox(): Box
	local area = Layout.Giant
	return {
		minX = area.x - 54,
		maxX = area.x + 54,
		minY = 0,
		maxY = area.height,
		minZ = area.targetZ - 26,
		maxZ = area.targetZ + 26,
	}
end

-- 광선(시작점 o, 방향 d)이 상자에 닿는 거리. 방향은 길이 1이어야 한다. 닿지 않으면 nil.
function Layout.rayBox(ox: number, oy: number, oz: number, dx: number, dy: number, dz: number, box: Box, pad: number): number?
	local tMin = 0
	local tMax = math.huge

	local function slab(origin: number, dir: number, lo: number, hi: number): boolean
		if math.abs(dir) < 1e-9 then
			return origin >= lo and origin <= hi
		end
		local t1 = (lo - origin) / dir
		local t2 = (hi - origin) / dir
		if t1 > t2 then
			t1, t2 = t2, t1
		end
		if t1 > tMin then
			tMin = t1
		end
		if t2 < tMax then
			tMax = t2
		end
		return tMin <= tMax
	end

	if not slab(ox, dx, box.minX - pad, box.maxX + pad) then
		return nil
	end
	if not slab(oy, dy, box.minY - pad, box.maxY + pad) then
		return nil
	end
	if not slab(oz, dz, box.minZ - pad, box.maxZ + pad) then
		return nil
	end
	return tMin
end

-- 시작점에서 겨눈 점 쪽으로 쏜 화살이 지금 나와 있는 것에 맞는가.
function Layout.hitsField(
	ox: number,
	oy: number,
	oz: number,
	ax: number,
	ay: number,
	az: number,
	place: Types.Place,
	target: Types.FieldTarget,
	now: number,
	range: number
): boolean
	local dx, dy, dz = ax - ox, ay - oy, az - oz
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	if length < 1e-6 or length ~= length or not Layout.fieldUp(place, target, now) then
		return false
	end
	local box = Layout.fieldBox(place, target, now)
	local t = Layout.rayBox(ox, oy, oz, dx / length, dy / length, dz / length, box, Layout.FIELD_PAD)
	return t ~= nil and t <= range
end

-- 시작점에서 겨눈 점 쪽으로 쏜 화살이 어느 성의 목표에 맞는지 고른다.
-- gates[n]은 그 플레이어가 n번 자리에 지금 선 성의 문을 부쉈는지. 맞으면 그 자리(1~10)와 거리, 아니면 nil.
function Layout.pickStage(
	ox: number,
	oy: number,
	oz: number,
	ax: number,
	ay: number,
	az: number,
	gates: { boolean },
	range: number,
	pad: number
): (number?, number)
	local dx, dy, dz = ax - ox, ay - oy, az - oz
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	if length < 1e-6 or length ~= length then
		return nil, 0
	end
	dx, dy, dz = dx / length, dy / length, dz / length

	local best: number? = nil
	local bestT = range
	for i = 1, #Config.Stages do
		local t = Layout.rayBox(ox, oy, oz, dx, dy, dz, Layout.hitBox(i, gates[i] == true), pad)
		if t and t <= bestT then
			best = i
			bestT = t
		end
	end
	return best, bestT
end

-- 그 자리의 장치를 겨누었는가. pickStage 는 깊은 성의 보스 때문에 마지막 자리의 상자를 넓게 잡아 양옆의 장치까지 덮는다.
-- 그래서 장치를 겨눈 것인지는 넓히지 않은 상자로 본다. 성문이나 보스의 몸이 앞에 있으면 그쪽이 먼저다.
function Layout.atToy(eye: Vector3, aim: Vector3, slot: number, gateBroken: boolean, range: number, pad: number): boolean
	local way = aim - eye
	if not Layout.hitsToy(eye.X, eye.Y, eye.Z, aim.X, aim.Y, aim.Z, slot, range) then
		return false
	end
	local unit = way.Unit
	return Layout.rayBox(eye.X, eye.Y, eye.Z, unit.X, unit.Y, unit.Z, Layout.targetBox(slot, gateBroken), pad) == nil
end

return Layout
