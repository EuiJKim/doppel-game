--!strict
-- 함께 잡는 거인. 잠든 산이 일어서고, 층이 벗겨질수록 속에서 다른 재질과 다른 표정이 나온다.
--   잠든 산 -> 옛 성벽 -> 무쇠 -> 수정 -> 불 -> 황금 아이. 층이 얇아질수록 몸은 홀쭉해지고 머리는 커 보인다.
--   규칙은 여기 없다. 서버가 준 상태(GiantView.set)와 그사이 맞은 수(GiantView.pulse)를 그리기만 한다.
--   모두가 같은 거인을 보지만, 어느 조각이 떨어지는지는 사람마다 다르다(내 화살이 닿은 곳부터 떨어진다).
--   파트와 입자의 수는 LIMITS 를 넘지 않는다. 남의 화살은 줄여 그린다.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))

local GiantView = {}

GiantView.LAYERS = 6
GiantView.CELLS = 40 -- 층 하나의 조각 수. 여섯 층이면 240
GiantView.WARN_SECONDS = 60 -- 이만큼 앞서 멀리서 보인다
GiantView.RAIN_SECONDS = 9 -- 금화와 수정이 내리는 시간
GiantView.LEAVE_SECONDS = 11 -- 손을 흔들고 걸어 나가는 시간

export type Result = "fight" | "down" | "leave"
export type State = {
	id: number, -- 몇 번째 거인인가
	startsAt: number, -- 싸움이 시작되는 서버 시각
	folks: number, -- 함께 쏘는 사람 수. 많을수록 조각이 크다
	gone: number, -- 떨어진 조각 수(0~240)
	storm: boolean, -- 모두의 폭풍
	result: Result,
	resultAt: number, -- 쓰러지거나 떠나기 시작한 서버 시각
}

-- 소리와 글자를 붙일 때 쓴다: "step" 발소리, "rise" 다 일어섬, "cells" 조각, "layer" 층이 벗겨짐(pieces 는 새 층 번호),
-- "storm" 모두의 폭풍, "fall" 무너짐, "rain" 금화 비, "leave" 걸어 나감
GiantView.broke = Signal.new() :: Signal.Signal<string, Vector3, number>

type Limit = {
	body: number, -- 몸, 얼굴, 장식, 구름
	fly: number, -- 떨어지는 조각
	bolts: number, -- 남의 화살과 폭풍의 화살(박힌 것까지)
	rain: number, -- 금화와 수정
	crowd: number, -- 1초에 그리는 남의 화살
	storm: number, -- 1초에 그리는 폭풍의 화살
	dust: number, -- 1초에 뿜는 먼지 입자
	decor: number, -- 층 하나의 장식
	clouds: number,
}
GiantView.LIMITS = {
	desktop = { body = 156, fly = 64, bolts = 84, rain = 280, crowd = 24, storm = 34, dust = 110, decor = 26, clouds = 8 },
	touch = { body = 122, fly = 26, bolts = 32, rain = 96, crowd = 9, storm = 12, dust = 36, decor = 12, clouds = 4 },
} :: { [string]: Limit }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function limits(): Limit
	return if InputMode.get() == "touch" then GiantView.LIMITS.touch else GiantView.LIMITS.desktop
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

local NEON, FOIL, GLASS = Enum.Material.Neon, Enum.Material.Foil, Enum.Material.Glass
local WHITE, BLACK = rgb(255, 255, 255), rgb(24, 20, 30)
local V3 = Vector3.new

----------------------------------------------------------------------------------------------------
-- 몸의 생김새. 뼈마다 조각을 단다. 숫자는 가장 두꺼운 첫 층의 것이다.

type Cell = { bone: string, at: Vector3, size: Vector3, back: boolean? }

local CELLS: { Cell } = {
	-- 머리 6
	{ bone = "head", at = V3(-14, 14, 8), size = V3(29, 24, 30) },
	{ bone = "head", at = V3(14, 14, 8), size = V3(29, 24, 30) },
	{ bone = "head", at = V3(0, 32, 7), size = V3(50, 16, 33) },
	{ bone = "head", at = V3(1, 42, -1), size = V3(38, 12, 32) },
	{ bone = "head", at = V3(0, 22, -12), size = V3(46, 36, 18), back = true },
	{ bone = "head", at = V3(0, 2, 8), size = V3(38, 12, 29) },
	-- 몸통 10
	{ bone = "torso", at = V3(-17, 8, 13), size = V3(38, 21, 32) },
	{ bone = "torso", at = V3(17, 8, 13), size = V3(38, 21, 32) },
	{ bone = "torso", at = V3(-19, 24, 13), size = V3(41, 21, 36) },
	{ bone = "torso", at = V3(19, 24, 13), size = V3(41, 21, 36) },
	{ bone = "torso", at = V3(-18, 41, 10), size = V3(40, 20, 36) },
	{ bone = "torso", at = V3(18, 41, 10), size = V3(40, 20, 36) },
	{ bone = "torso", at = V3(-42, 43, -1), size = V3(32, 27, 38) },
	{ bone = "torso", at = V3(42, 43, -1), size = V3(32, 27, 38) },
	{ bone = "torso", at = V3(0, 38, -15), size = V3(74, 32, 24), back = true },
	{ bone = "torso", at = V3(0, 13, -12), size = V3(62, 28, 24), back = true },
	-- 허리 2
	{ bone = "pelvis", at = V3(-14, 0, 0), size = V3(32, 21, 36) },
	{ bone = "pelvis", at = V3(14, 0, 0), size = V3(32, 21, 36) },
	-- 팔 10
	{ bone = "armL", at = V3(0, -7, 0), size = V3(23, 20, 25) },
	{ bone = "armL", at = V3(0, -22, 0), size = V3(21, 18, 23) },
	{ bone = "foreL", at = V3(0, -6, 0), size = V3(23, 18, 25) },
	{ bone = "foreL", at = V3(0, -20, 0), size = V3(27, 18, 28) },
	{ bone = "handL", at = V3(0, -8, 2), size = V3(26, 20, 26) },
	{ bone = "armR", at = V3(0, -7, 0), size = V3(23, 20, 25) },
	{ bone = "armR", at = V3(0, -22, 0), size = V3(21, 18, 23) },
	{ bone = "foreR", at = V3(0, -6, 0), size = V3(23, 18, 25) },
	{ bone = "foreR", at = V3(0, -20, 0), size = V3(27, 18, 28) },
	{ bone = "handR", at = V3(0, -8, 2), size = V3(26, 20, 26) },
	-- 다리 12
	{ bone = "thighL", at = V3(0, -5, 0), size = V3(29, 18, 33) },
	{ bone = "thighL", at = V3(0, -18, 1), size = V3(27, 16, 31) },
	{ bone = "shinL", at = V3(0, -5, 0), size = V3(26, 16, 29) },
	{ bone = "shinL", at = V3(0, -16, 1), size = V3(29, 14, 31) },
	{ bone = "footL", at = V3(-8, -2, 9), size = V3(17, 12, 40) },
	{ bone = "footL", at = V3(8, -2, 9), size = V3(17, 12, 40) },
	{ bone = "thighR", at = V3(0, -5, 0), size = V3(29, 18, 33) },
	{ bone = "thighR", at = V3(0, -18, 1), size = V3(27, 16, 31) },
	{ bone = "shinR", at = V3(0, -5, 0), size = V3(26, 16, 29) },
	{ bone = "shinR", at = V3(0, -16, 1), size = V3(29, 14, 31) },
	{ bone = "footR", at = V3(-8, -2, 9), size = V3(17, 12, 40) },
	{ bone = "footR", at = V3(8, -2, 9), size = V3(17, 12, 40) },
}

-- 마지막 층 '황금 아이'의 몸. 둥근 씨앗 한 덩이에 팔과 다리가 한 덩이씩, 온몸에 금화가 박혀 있다.
-- 1~34 는 금화(벗겨지면 그 자리에서 빛이 샌다), 35 는 씨앗 몸, 36~39 는 팔다리, 40 은 머리 꼭대기의 잎 받침.
-- 35 부터는 통째로 무너질 때까지 떨어지지 않는다.
type Seed = { bone: string, at: CFrame, size: Vector3, kind: string, back: boolean }

local COINS = 34
local SEED_MIDDLE, SEED_RADIUS = V3(0, 22, 0), V3(48, 53, 42)
local SEED: { Seed } = {}

local function coin(bone: string, middle: Vector3, radius: Vector3, turn: number, high: number, wide: number)
	local a, b = math.rad(turn), math.rad(high)
	local out = V3(math.cos(b) * math.sin(a), math.sin(b), math.cos(b) * math.cos(a))
	local spot = middle + out * radius
	local face = (out / radius).Unit
	table.insert(SEED, {
		bone = bone,
		at = CFrame.lookAt(spot, spot + face) * CFrame.Angles(0, math.pi / 2, 0), -- 원기둥의 축(X)이 몸 밖을 본다
		size = V3(3.4, wide, wide),
		kind = "Cylinder",
		back = math.abs(turn) > 100,
	})
end

-- 얼굴 자리(앞 가운데)는 비워 둔다
for _, row in
	{
		{ -32, 16, -54, -18, 18, 54 },
		{ -56, 14, -38, 0, 38 },
		{ 2, 15, -70, 70, -104, 104 },
		{ 32, 14, -74, 74 },
		{ 56, 12, -62, 0, 62 },
		{ -26, 16, -94, 94, -142, 142, 180 },
		{ 12, 16, -150, 150, 180 },
		{ 42, 14, -130, 130 },
	}
do
	for index = 3, #row do
		coin("torso", SEED_MIDDLE, SEED_RADIUS, row[index], row[1], row[2])
	end
end
for _, side in { "L", "R" } do
	coin("arm" .. side, V3(0, -32, 0), V3(12, 34, 13), 0, 8, 10)
	coin("arm" .. side, V3(0, -32, 0), V3(12, 34, 13), 0, -36, 11)
	coin("thigh" .. side, V3(0, -26, 2), V3(15, 29, 19), 0, -14, 11)
	coin("thigh" .. side, V3(0, -26, 2), V3(15, 29, 19), if side == "L" then -60 else 60, -30, 10)
end
for _, lump in
	{
		{ "torso", SEED_MIDDLE, SEED_RADIUS },
		{ "armL", V3(0, -32, 0), V3(12, 34, 13) },
		{ "armR", V3(0, -32, 0), V3(12, 34, 13) },
		{ "thighL", V3(0, -26, 2), V3(15, 29, 19) },
		{ "thighR", V3(0, -26, 2), V3(15, 29, 19) },
		{ "torso", V3(0, 74, 0), V3(15, 4.5, 14) },
	} :: { { any } }
do
	table.insert(SEED, { bone = lump[1], at = CFrame.new(lump[2]), size = lump[3] * 2, kind = "Egg", back = false })
end

-- 표정: 눈꺼풀이 덮은 만큼, 눈 크기, 눈동자 크기, 눈썹의 기울기와 높이, 입의 폭과 높이, 이
type Face = { lid: number, eye: number, pupil: number, brow: number, lift: number, wide: number, open: number, teeth: boolean }

-- 장식: 어느 조각에 붙는지(그 조각이 떨어지면 같이 사라진다), 그 뼈에서의 자리
type Decor = { cell: number, at: CFrame, size: Vector3, color: Color3, material: Enum.Material, kind: string? }

type Skin = {
	name: string,
	colors: { Color3 },
	materials: { Enum.Material },
	round: boolean,
	thick: number, -- 몸의 두께
	head: number, -- 머리의 크기. 몸보다 덜 줄어서 속으로 갈수록 머리가 커 보인다
	eye: Color3,
	face: Face,
	horn: Color3,
	decor: { Decor },
}

local function decor(
	cell: number,
	x: number,
	y: number,
	z: number,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	kind: string?,
	turn: CFrame?
): Decor
	return {
		cell = cell,
		at = CFrame.new(x, y, z) * (turn or CFrame.identity),
		size = size,
		color = color,
		material = material,
		kind = kind,
	}
end

local function tree(list: { Decor }, cell: number, x: number, y: number, z: number, tall: number)
	local green = rgb(58, 118, 62)
	table.insert(list, decor(cell, x, y + tall * 0.3, z, V3(tall * 0.72, tall * 0.7, tall * 0.72), green, Enum.Material.Grass, "Egg"))
	table.insert(
		list,
		decor(
			cell,
			x,
			y + tall * 0.75,
			z,
			V3(tall * 0.46, tall * 0.62, tall * 0.46),
			green:Lerp(rgb(150, 206, 96), 0.35),
			Enum.Material.Grass,
			"Egg"
		)
	)
end

local function hillDecor(): { Decor }
	local list: { Decor } = {}
	-- 정수리와 어깨의 숲, 왼쪽 어깨의 작은 집. 앞의 것일수록 전화에서도 보인다.
	tree(list, 4, -11, 47, 2, 15)
	tree(list, 4, 9, 47, 0, 19)
	tree(list, 8, 47, 56, 2, 17)
	table.insert(list, decor(7, -43, 60, 4, V3(13, 9, 12), rgb(244, 226, 190), Enum.Material.SmoothPlastic))
	table.insert(
		list,
		decor(7, -43, 67, 4, V3(12, 12, 14), rgb(206, 74, 56), Enum.Material.SmoothPlastic, nil, CFrame.Angles(0, 0, math.pi / 4))
	)
	table.insert(list, decor(7, -43, 59, 10.4, V3(3.4, 5, 0.6), rgb(255, 214, 110), NEON))
	-- 턱에서 가슴으로 떨어지는 폭포 수염
	for n = -1, 1 do
		local long = if n == 0 then 40 else 27
		table.insert(
			list,
			decor(
				6,
				n * 9,
				-2 - long * 0.42,
				25,
				V3(8.4, long, 5),
				if n == 0 then rgb(214, 242, 255) else rgb(150, 212, 244),
				Enum.Material.SmoothPlastic
			)
		)
	end
	tree(list, 7, -54, 55, -4, 13)
	tree(list, 4, 21, 45, 2, 12)
	tree(list, 8, 36, 56, -6, 14)
	tree(list, 1, -27, 25, 6, 9)
	table.insert(list, decor(5, 0, 15, 30, V3(44, 3, 3), rgb(96, 150, 70), Enum.Material.Grass, nil, CFrame.Angles(0, 0, 0.03)))
	table.insert(list, decor(10, -12, 33, 30, V3(18, 3, 4), rgb(120, 176, 84), Enum.Material.Grass, nil, CFrame.Angles(0, 0, 0.16)))
	table.insert(list, decor(22, 0, -12, 13, V3(20, 4, 5), rgb(120, 176, 84), Enum.Material.Grass))
	table.insert(list, decor(27, 2, -10, 13, V3(20, 4, 5), rgb(96, 150, 70), Enum.Material.Grass))
	return list
end

local function wallDecor(): { Decor }
	local list: { Decor } = {}
	local stone, lamp = rgb(176, 168, 152), rgb(255, 214, 110)
	-- 어깨와 정수리의 성벽 이빨, 불 켜진 창, 깃발. 안에 누가 산다.
	for _, spot in { { 9, -24, 27 }, { 10, 24, 27 }, { 7, -14, 9 }, { 12, 26, 44 } } do
		table.insert(list, decor(spot[1], spot[2], spot[3], 31, V3(6, 9, 2.4), lamp, NEON))
	end
	for n = 0, 2 do
		table.insert(list, decor(7, -52 + n * 11, 59, 8, V3(7, 9, 9), stone, Enum.Material.Cobblestone))
		table.insert(list, decor(8, 32 + n * 11, 59, 8, V3(7, 9, 9), stone, Enum.Material.Cobblestone))
	end
	for n = -1, 1 do
		table.insert(list, decor(4, n * 14, 51, 6, V3(8, 9, 12), stone, Enum.Material.Cobblestone))
	end
	table.insert(list, decor(8, 54, 72, -8, V3(2, 32, 2), rgb(96, 70, 52), Enum.Material.Wood))
	table.insert(list, decor(8, 64, 82, -8, V3(18, 11, 1), rgb(214, 66, 62), Enum.Material.Fabric))
	table.insert(list, decor(17, -14, -4, 20, V3(14, 20, 1.4), rgb(214, 66, 62), Enum.Material.Fabric))
	table.insert(list, decor(18, 14, -4, 20, V3(14, 20, 1.4), rgb(64, 110, 190), Enum.Material.Fabric))
	return list
end

local function ironDecor(): { Decor }
	local list: { Decor } = {}
	local hot, brass = rgb(255, 146, 46), rgb(236, 186, 92)
	-- 가슴의 화덕, 어깨의 굴뚝, 굵은 못
	for n = 0, 2 do
		table.insert(list, decor(9, 0, 18 + n * 6.5, 31, V3(27, 3, 2.4), hot, NEON))
	end
	for _, side in { -1, 1 } do
		table.insert(
			list,
			decor(
				if side < 0 then 7 else 8,
				side * 44,
				64,
				-8,
				V3(26, 11, 11),
				rgb(70, 74, 84),
				Enum.Material.Metal,
				"Cylinder",
				CFrame.Angles(0, 0, math.pi / 2)
			)
		)
		table.insert(
			list,
			decor(
				if side < 0 then 7 else 8,
				side * 44,
				77,
				-8,
				V3(3, 14, 14),
				brass,
				Enum.Material.Metal,
				"Cylinder",
				CFrame.Angles(0, 0, math.pi / 2)
			)
		)
	end
	table.insert(list, decor(3, 0, 40, 23, V3(46, 4, 4), brass, Enum.Material.Metal))
	for _, side in { -1, 1 } do
		for n = 0, 2 do
			table.insert(
				list,
				decor(if side < 0 then 11 else 12, side * (10 + n * 9), 47, 28, V3(5, 5, 5), brass, Enum.Material.Metal, "Ball")
			)
		end
		table.insert(
			list,
			decor(
				if side < 0 then 22 else 27,
				0,
				-14,
				0,
				V3(6, 27, 27),
				brass,
				Enum.Material.Metal,
				"Cylinder",
				CFrame.Angles(0, 0, math.pi / 2)
			)
		)
		table.insert(
			list,
			decor(
				if side < 0 then 32 else 38,
				0,
				-10,
				0,
				V3(6, 30, 30),
				brass,
				Enum.Material.Metal,
				"Cylinder",
				CFrame.Angles(0, 0, math.pi / 2)
			)
		)
	end
	return list
end

local function gemDecor(): { Decor }
	local list: { Decor } = {}
	-- 등과 어깨와 정수리에서 솟은 수정 가시
	local function spike(cell: number, x: number, y: number, z: number, long: number, lean: number, n: number)
		local color = Theme.Gems[(n - 1) % 2 + 1]:Lerp(WHITE, 0.15)
		table.insert(
			list,
			decor(
				cell,
				x,
				y,
				z,
				V3(long * 0.24, long, long * 0.24),
				color,
				if n % 2 == 0 then NEON else GLASS,
				nil,
				CFrame.Angles(0.1, 0.6, lean)
			)
		)
	end
	spike(4, 0, 54, 0, 30, 0, 2)
	spike(4, -13, 51, 0, 22, 0.4, 1)
	spike(4, 14, 51, 0, 22, -0.4, 1)
	spike(7, -48, 64, 0, 36, 0.5, 1)
	spike(8, 48, 64, 0, 36, -0.5, 1)
	spike(7, -32, 60, -4, 26, 0.15, 2)
	spike(8, 32, 60, -4, 26, -0.15, 2)
	spike(7, -58, 50, 0, 26, 1, 2)
	spike(8, 58, 50, 0, 26, -1, 2)
	spike(22, -12, -12, 0, 20, 1.2, 1)
	spike(27, 12, -12, 0, 20, -1.2, 1)
	spike(31, -12, -8, 6, 18, 0.9, 2)
	spike(37, 12, -8, 6, 18, -0.9, 2)
	return list
end

local function fireDecor(): { Decor }
	local list: { Decor } = {}
	local hot, deep = rgb(255, 190, 60), rgb(255, 92, 24)
	-- 갈라진 틈마다 불이 비치고, 정수리에서 불꽃이 오른다
	local function flame(cell: number, x: number, y: number, z: number, tall: number, lean: number)
		table.insert(list, decor(cell, x, y, z, V3(tall * 0.5, tall, tall * 0.4), deep, NEON, "Egg", CFrame.Angles(0, 0, lean)))
		table.insert(
			list,
			decor(
				cell,
				x,
				y - tall * 0.12,
				z + tall * 0.1,
				V3(tall * 0.28, tall * 0.66, tall * 0.3),
				hot,
				NEON,
				"Egg",
				CFrame.Angles(0, 0, lean)
			)
		)
	end
	flame(4, 0, 58, 0, 36, 0)
	flame(4, -15, 53, 0, 24, 0.35)
	flame(4, 15, 53, 0, 26, -0.35)
	for _, line in
		{
			{ 9, -18, 24, 26, 0.5 },
			{ 10, 20, 27, 24, -0.7 },
			{ 11, -14, 42, 20, -0.3 },
			{ 12, 22, 43, 18, 0.9 },
			{ 7, -42, 42, 22, 0.7 },
			{ 8, 42, 42, 22, -0.7 },
			{ 17, -8, 2, 22, 1.1 },
			{ 19, 0, -12, 18, 0.5 },
			{ 24, 0, -12, 18, -0.5 },
			{ 21, 0, -8, 18, -0.6 },
			{ 26, 0, -8, 18, 0.6 },
			{ 29, 0, -8, 18, 0.4 },
			{ 35, 0, -8, 18, -0.4 },
			{ 32, 2, -12, 16, -0.7 },
			{ 38, -2, -12, 16, 0.7 },
		}
	do
		local front = if line[1] >= 9 and line[1] <= 12 then 30 elseif line[1] < 9 then 18 else 16
		table.insert(list, decor(line[1], line[2], line[3], front, V3(2.6, line[4], 3), hot, NEON, nil, CFrame.Angles(0, 0, line[5])))
	end
	return list
end

local function goldDecor(): { Decor }
	local list: { Decor } = {}
	-- 머리 꼭대기의 새싹과 꽃. 꽃의 가운데가 금화다. 첫 층의 숲이 이 씨앗에서 자라고 있었다.
	local leaf, petal = rgb(104, 206, 92), rgb(255, 150, 176)
	table.insert(list, decor(40, 0, 82, 0, V3(3.6, 16, 3.6), leaf, Enum.Material.SmoothPlastic))
	for side = -1, 1, 2 do
		table.insert(
			list,
			decor(40, side * 17, 84, 2, V3(32, 6, 15), leaf, Enum.Material.SmoothPlastic, "Egg", CFrame.Angles(0, 0, side * 0.5))
		)
	end
	for n = 1, 5 do
		local angle = n / 5 * math.pi * 2 + 0.3
		local turn = CFrame.Angles(0, 0, angle - math.pi / 2)
		table.insert(
			list,
			decor(40, math.cos(angle) * 9, 98 + math.sin(angle) * 9, 1, V3(11, 14, 4), petal, Enum.Material.SmoothPlastic, "Egg", turn)
		)
	end
	table.insert(list, decor(40, 0, 98, 3, V3(3, 11, 11), rgb(255, 226, 96), NEON, "Cylinder", CFrame.Angles(0, math.pi / 2, 0)))
	local pink = rgb(255, 146, 104)
	table.insert(list, decor(35, -30, 20, 32, V3(11, 7, 4), pink, Enum.Material.SmoothPlastic, "Egg", CFrame.Angles(0, -0.55, 0)))
	table.insert(list, decor(35, 30, 20, 32, V3(11, 7, 4), pink, Enum.Material.SmoothPlastic, "Egg", CFrame.Angles(0, 0.55, 0)))
	for n = 0, 3 do
		local angle = n / 4 * math.pi * 2 + 0.5
		local turn = CFrame.Angles(0, 0, math.pi / 4)
		table.insert(
			list,
			decor(35, math.cos(angle) * 66, 40 + math.sin(angle) * 44, -10, V3(5, 5, 2), rgb(255, 250, 214), NEON, nil, turn)
		)
	end
	return list
end

local SKINS: { Skin } = {
	{
		name = "잠든 산",
		colors = { rgb(92, 140, 74), rgb(112, 158, 84), rgb(126, 118, 106), rgb(82, 126, 72) },
		materials = { Enum.Material.Grass, Enum.Material.Grass, Enum.Material.Slate, Enum.Material.Grass },
		round = false,
		thick = 1,
		head = 1,
		eye = rgb(255, 214, 120),
		face = { lid = 0.5, eye = 1, pupil = 0.9, brow = 0, lift = 0, wide = 15, open = 2, teeth = false },
		horn = rgb(150, 138, 120),
		decor = hillDecor(),
	},
	{
		name = "옛 성벽",
		colors = { rgb(160, 152, 138), rgb(138, 132, 124), rgb(178, 168, 148), rgb(124, 120, 116) },
		materials = { Enum.Material.Cobblestone, Enum.Material.Brick },
		round = false,
		thick = 0.93,
		head = 0.97,
		eye = rgb(255, 244, 190),
		face = { lid = 0, eye = 1.12, pupil = 0.6, brow = 0.05, lift = 4, wide = 11, open = 9, teeth = false },
		horn = rgb(206, 196, 172),
		decor = wallDecor(),
	},
	{
		name = "무쇠",
		colors = { rgb(178, 100, 64), rgb(118, 124, 116), rgb(156, 86, 58), rgb(198, 120, 74) },
		materials = { Enum.Material.Metal, Enum.Material.CorrodedMetal },
		round = false,
		thick = 0.86,
		head = 0.93,
		eye = rgb(255, 190, 90),
		face = { lid = 0.28, eye = 1, pupil = 0.7, brow = -0.3, lift = -2, wide = 21, open = 2.6, teeth = false },
		horn = rgb(236, 186, 92),
		decor = ironDecor(),
	},
	{
		name = "수정",
		colors = { rgb(140, 92, 232), rgb(176, 120, 255), rgb(104, 110, 240), rgb(206, 140, 255) },
		materials = { Enum.Material.Glass, Enum.Material.SmoothPlastic },
		round = false,
		thick = 0.79,
		head = 0.9,
		eye = rgb(190, 255, 255),
		face = { lid = 0.1, eye = 1.08, pupil = 0.55, brow = -0.48, lift = -2, wide = 25, open = 10, teeth = true },
		horn = rgb(150, 240, 255),
		decor = gemDecor(),
	},
	{
		name = "불",
		colors = { rgb(62, 46, 50), rgb(78, 54, 52), rgb(50, 40, 46), rgb(92, 52, 44) },
		materials = { Enum.Material.Basalt, Enum.Material.CrackedLava },
		round = false,
		thick = 0.72,
		head = 0.87,
		eye = rgb(255, 244, 170),
		face = { lid = 0, eye = 1.3, pupil = 0.4, brow = 0.42, lift = 4, wide = 20, open = 7, teeth = true },
		horn = rgb(255, 120, 36),
		decor = fireDecor(),
	},
	{
		name = "황금 아이",
		colors = { rgb(255, 206, 64), rgb(255, 210, 74), rgb(255, 200, 58), rgb(255, 214, 84) },
		materials = { Enum.Material.SmoothPlastic },
		round = true,
		thick = 0.62,
		head = 1.08,
		eye = rgb(255, 255, 255),
		face = { lid = 0, eye = 1.35, pupil = 1.05, brow = 0.16, lift = 1, wide = 24, open = 17, teeth = false },
		horn = rgb(255, 240, 180),
		decor = goldDecor(),
	},
}

function GiantView.layerName(layer: number): string
	return SKINS[math.clamp(layer, 1, GiantView.LAYERS)].name
end

----------------------------------------------------------------------------------------------------
-- 돌려 쓰는 파트

local home: Folder? = nil
local shelf: { [string]: { Part } } = {}
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}
local moveAt: { [BasePart]: number } = {} -- 그 파트가 이번 프레임의 몇째인가

function GiantView.folder(): Folder
	local current = home
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "ArrowGiant"
	made.Parent = Workspace
	home = made
	table.clear(shelf)
	return made
end

local function push(part: BasePart, to: CFrame)
	local index = moveAt[part]
	if index then
		moveFrames[index] = to -- 한 프레임에 같은 파트는 한 번만 옮긴다(몸을 놓은 뒤 터지면서 곧바로 치울 때)
		return
	end
	table.insert(moveParts, part)
	table.insert(moveFrames, to)
	moveAt[part] = #moveParts
end

local function take(kind: string, name: string, size: Vector3, color: Color3, material: Enum.Material, clear: number?): Part
	local list = shelf[kind]
	local ready = list and table.remove(list)
	local part: Part = ready or DebrisPool.newPart(name)
	if not ready then
		part:SetAttribute("Kind", kind)
		if kind == "Egg" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
		elseif kind == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
		elseif kind == "Ball" then
			part.Shape = Enum.PartType.Ball
		end
		part.Parent = GiantView.folder()
	end
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = clear or 0
	return part
end

local function give(part: Part)
	local kind = part:GetAttribute("Kind")
	local key = if type(kind) == "string" then kind else "Block"
	local list = shelf[key] or {}
	shelf[key] = list
	table.insert(list, part)
	push(part, DebrisPool.PARK)
end

----------------------------------------------------------------------------------------------------
-- 지금 그리는 것

-- 몸에 붙은 것 하나. at 은 뼈에서의 자리. rest 와 full 은 부풀지 않았을 때의 자리와 크기
type Shown = { part: Part, slot: number, bone: string, at: CFrame, size: Vector3, rest: CFrame, full: Vector3 }
type Chunk =
	{ part: Part, pos: Vector3, vel: Vector3, turn: CFrame, axis: Vector3, spin: number, floor: number, age: number, rest: boolean }
type Bolt = {
	part: Part?,
	tip: Part?,
	from: Vector3,
	to: Vector3,
	lift: number,
	age: number,
	fly: number,
	slot: number, -- 박히는 조각
	bone: string,
	hold: CFrame, -- 그 조각의 뼈에서의 자리
	stay: number,
	stuck: boolean?, -- 박혔다
}
type Drop = { part: Part, pos: Vector3, speed: number, spin: number, axis: Vector3, age: number, wait: number, floor: number }

local state: State? = nil
local active = false -- 내가 거인의 섬에 있고 거인이 있다
local clock = 0
local turns = 0 -- 몇 번째 프레임인가. 휴대전화에서 멀고 작은 것은 번갈아 옮긴다
local layer = 1
local outer: { [number]: Shown } = {}
local inner: { [number]: Shown } = {}
local trim: { Shown } = {} -- 장식
local faceParts: { [string]: Part } = {}
local clouds: { { part: Part, angle: number, far: number, y: number, size: Vector3 } } = {}
local goldPile: { Part } = {}
local goneShown = 0
local chunks: { Chunk } = {}
local bolts: { Bolt } = {}
local drops: { Drop } = {}
local bones: { [string]: CFrame } = {}
local thick = 1 -- 지금 몸의 두께(층이 바뀌면 천천히 따라간다)
local headSize = 1
local plump = 1 -- 황금 아이가 부푼 정도
local lastHit: Vector3? = nil
local hurt = 0 -- 맞아서 움찔한 정도
local stagger = math.huge -- 층이 벗겨진 뒤 흐른 시간
local wave: Part? = nil
local waveAge = math.huge
local waveAt = -math.huge
local crowdWait = 0
local crowdBudget = 0
local stormBudget = 0
local dustBudget = 0
local lastStorm = false
local stepAt = 0
local told: { [string]: boolean } = {}
local fellAt = 0 -- 무너질 때 몇 조각까지 떨어뜨렸나
local hitBoxes: { Part } = {}
local skyOn: string? = nil
local face: Face = table.clone(SKINS[1].face)
local faceShift = 1 -- 표정이 바뀌는 중(0~1)
type Far = { part: Part, at: CFrame, size: Vector3, tag: string, n: number }
local peek: { Far } = {} -- 성에서 보이는 먼 산
local peekSlot = 0
local peekTall, peekZ = 0, 0 -- 산 머리의 높이와 서 있는 z
local peekLow, peekBand = 0, 0 -- 시작 화면에서 성벽 위로 보이는 하늘 띠의 아래끝과 폭
local peekShown = 0
local pulseLeft = 0

-- 이번 프레임에 옮길 차례인가. 휴대전화에서만 번갈아 옮긴다. 세는 수가 홀짝으로 갈려 한 프레임에 절반씩이다.
local function myTurn(index: number): boolean
	return (turns + index) % 2 == 0 or InputMode.get() ~= "touch"
end

local function base(): CFrame
	local area = Layout.Giant
	return CFrame.new(area.x, 0, area.targetZ)
end

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function emit(position: Vector3, amount: number, size: number)
	local count = math.min(math.floor(dustBudget), amount)
	if count >= 1 then
		dustBudget -= count
		ArrowFx.dust(position, count, size)
	end
end

local function shake(power: number)
	if not ClientState.reduced() then
		ArrowFx.shake(power)
	end
end

-- 발밑에서 퍼지는 고리. 1초에 두 번을 넘지 않는다.
local function ring(color: Color3)
	if clock - waveAt < 0.55 then
		return
	end
	waveAt = clock
	waveAge = 0
	local part = wave or take("Cylinder", "GiantWave", V3(1, 1, 1), color, NEON, 0.6)
	wave = part
	part.Color = color
end

----------------------------------------------------------------------------------------------------
-- 몸짓: 뼈 열다섯 개의 자리를 셈한다

type Pose = {
	lift: number, -- 땅에서 솟은 높이(0 이면 다 섰다)
	yaw: number,
	walkZ: number,
	lean: number, -- 윗몸을 앞으로
	roll: number,
	twist: number,
	nod: number,
	tilt: number,
	look: number,
	outL: number,
	outR: number,
	fwdL: number,
	fwdR: number,
	elbowL: number,
	elbowR: number,
	stepL: number,
	stepR: number,
}

local REST: Pose = {
	lift = 0,
	yaw = 0,
	walkZ = 0,
	lean = 0.04,
	roll = 0,
	twist = 0,
	nod = 0,
	tilt = 0,
	look = 0,
	outL = 0.3,
	outR = 0.3,
	fwdL = 0.1,
	fwdR = 0.1,
	elbowL = 0.35,
	elbowR = 0.35,
	stepL = 0,
	stepR = 0,
}
local pose: Pose = table.clone(REST)

local function smooth(t: number): number
	local k = math.clamp(t, 0, 1)
	return k * k * (3 - 2 * k)
end

-- 일어선 정도. 1분 전부터 등이 들썩이고, 마지막 9초에 땅을 짚고 일어선다.
local function riseOf(t: number): number
	if t >= 0 then
		return 1
	elseif t < -9 then
		return 0.16 * smooth((t + GiantView.WARN_SECONDS) / 50)
	end
	return 0.16 + 0.84 * smooth((t + 9) / 8)
end

local function wanted(s: State, t: number): Pose
	local calm = ClientState.reduced()
	local time = if calm then 0 else clock
	local out = table.clone(REST)
	local function set(values: { [string]: number })
		for key, value in values do
			(out :: any)[key] = value
		end
	end
	-- 숨과 흔들림
	out.lean += 0.025 * math.sin(time * 1.1)
	out.roll = 0.025 * math.sin(time * 0.7)
	out.look = 0.12 * math.sin(time * 0.43)
	out.tilt = 0.05 * math.sin(time * 0.6)
	out.fwdL += 0.1 * math.sin(time * 0.7)
	out.fwdR -= 0.1 * math.sin(time * 0.7)

	local up = riseOf(t)
	if up < 1 then
		-- 손이 먼저 나와 땅을 짚고, 등과 머리가 뒤따른다.
		out.lift = -128 * (1 - up)
		local press = math.sin(math.clamp((up - 0.16) / 0.84, 0, 1) * math.pi)
		out.lean = 0.5 * (1 - up) + 0.25 * press
		out.nod = 0.35 * (1 - up) - 0.15 * press
		out.outL, out.outR = 0.3 + 0.75 * press, 0.3 + 0.75 * press
		out.fwdL, out.fwdR = 0.3 * press, 0.3 * press
		out.elbowL, out.elbowR = 0.35 + 0.3 * press, 0.35 + 0.3 * press
		return out
	end

	if s.result == "leave" then
		local d = now() - s.resultAt
		if d < 3 then
			-- 손을 흔든다
			set({ outR = 2.55 + 0.28 * math.sin((if calm then 0 else d) * 9), elbowR = 0.2, tilt = -0.14 })
			return out
		end
		local turn = smooth((d - 3) / 1.6)
		local walk = math.max(0, d - 4)
		local stride = math.sin(walk * 3.4)
		set({
			yaw = math.pi * turn,
			walkZ = -24 * walk,
			lift = -3 * math.abs(stride) - math.max(0, walk - 5) ^ 2 * 9,
			stepL = 0.5 * stride * turn,
			stepR = -0.5 * stride * turn,
			fwdL = -0.5 * stride,
			fwdR = 0.5 * stride,
			roll = 0.06 * stride,
		})
		return out
	elseif s.result == "down" then
		-- 두 팔을 번쩍 들고 부풀어 오른다
		local d = now() - s.resultAt
		local k = smooth(d / 0.6)
		set({ outL = 0.3 + 2.2 * k, outR = 0.3 + 2.2 * k, elbowL = 0.2, elbowR = 0.2, nod = 0.06 * k, lean = -0.04 * k })
		return out
	end

	-- 층마다 다른 몸짓
	if layer == 1 then
		out.nod, out.lean = 0.12, out.lean + 0.05
	elseif layer == 2 then
		set({ outL = 0.5, outR = 0.5, elbowL = 0.7, elbowR = 0.7 })
	elseif layer == 3 then
		-- 허리에 손
		set({ outL = 0.85, outR = 0.85, elbowL = 0.5, elbowR = 0.5, fwdL = 0.25, fwdR = 0.25, nod = 0.1 })
	elseif layer == 4 then
		-- 두 주먹을 들고 씩씩댄다
		local beat = 0.16 * math.sin(time * 5)
		set({ outL = 1.5, outR = 1.5, fwdL = 0.3, fwdR = 0.3, elbowL = 1.5 + beat, elbowR = 1.5 - beat, nod = 0.08 })
	elseif layer == 5 then
		-- 뜨거워서 팔을 파닥인다
		local flap = 0.28 * math.sin(time * 7)
		set({ outL = 1.25 + flap, outR = 1.25 + flap, elbowL = 0.5, elbowR = 0.5, lean = -0.04 })
	else
		-- 신이 나서 두 팔을 벌리고 좌우로 까딱인다
		set({
			outL = 1.9,
			outR = 1.9,
			elbowL = 0.3,
			elbowR = 0.3,
			roll = 0.07 * math.sin(time * 3),
			tilt = 0.16 * math.sin(time * 3),
			lift = 3 * math.abs(math.sin(time * 3)),
		})
	end

	-- 층이 벗겨지면 뒤로 휘청한다
	if stagger < 1.6 then
		local k = math.sin(math.min(1, stagger / 1.6) * math.pi) * (if calm then 0.35 else 1)
		out.lean -= 0.3 * k
		out.nod -= 0.25 * k
		out.outL += 0.9 * k
		out.outR += 0.9 * k
	end
	out.nod -= 0.1 * hurt
	if not calm then
		out.twist += 0.05 * hurt * math.sin(clock * 9)
	end
	return out
end

local function bend(a: number, out: number, fwd: number): CFrame
	return CFrame.Angles(0, 0, a * out) * CFrame.Angles(-fwd, 0, 0)
end

local function setBones()
	local p = pose
	local wide = thick
	local root = base() * CFrame.new(0, p.lift, p.walkZ) * CFrame.Angles(0, p.yaw, 0)
	bones.root = root
	local pelvis = root * CFrame.new(0, 56, 0)
	bones.pelvis = pelvis
	local torso = pelvis * CFrame.Angles(p.lean, p.twist, p.roll)
	bones.torso = torso
	-- 황금 아이는 머리와 몸이 한 덩이다. 얼굴이 씨앗의 앞면을 따라 돈다.
	bones.head = torso
		* (if layer == 6 then CFrame.new(0, 35 * plump - 20 * headSize, 0) else CFrame.new(0, 47, 5))
		* CFrame.Angles(p.nod, p.look, p.tilt)
	for _, side in { -1, 1 } do
		local key = if side < 0 then "L" else "R"
		local out = if side < 0 then p.outL else p.outR
		local fwd = if side < 0 then p.fwdL else p.fwdR
		local elbow = if side < 0 then p.elbowL else p.elbowR
		local arm = torso * CFrame.new(side * (6 + 41 * wide), 42, 0) * bend(side, out, fwd)
		bones["arm" .. key] = arm
		-- 팔을 들수록 팔꿈치가 위로 접힌다
		local fore = arm * CFrame.new(0, -29, 0) * CFrame.Angles(-elbow * 0.6, 0, side * elbow * (if out > 1 then 0.9 else -0.25))
		bones["fore" .. key] = fore
		bones["hand" .. key] = fore * CFrame.new(0, -27, 0)
		local step = if side < 0 then p.stepL else p.stepR
		local thigh = root * CFrame.new(side * (7 + 15 * wide), 54, 0) * CFrame.Angles(-step, 0, side * 0.16)
		bones["thigh" .. key] = thigh
		local shin = thigh * CFrame.new(0, -24, 0) * CFrame.Angles(math.max(0, step) * 0.8, 0, -side * 0.1)
		bones["shin" .. key] = shin
		bones["foot" .. key] = shin * CFrame.new(0, -22, 0) * CFrame.Angles(0, side * 0.18, -side * 0.06)
	end
end

----------------------------------------------------------------------------------------------------
-- 몸을 세우고 벗긴다

-- 층과 번호로 정해지는 흔들림. 모두의 화면에서 같은 모양이 된다.
local function wobble(at: number, index: number, salt: number): number
	local v = math.sin(at * 12.9898 + index * 78.233 + salt * 37.719) * 43758.5453
	return (v - math.floor(v)) * 2 - 1
end

local function scaleOf(bone: string, at: number): number
	return if bone == "head" then SKINS[at].head else SKINS[at].thick
end

-- 조각 하나의 뼈에서의 자리와 크기
local function shapeOf(at: number, index: number): (CFrame, Vector3)
	local cell = CELLS[index]
	local k = scaleOf(cell.bone, at)
	local spot = CFrame.new(cell.at.X * k, cell.at.Y * (if cell.bone == "head" then k else 1), cell.at.Z * k)
		* CFrame.Angles(0.07 * wobble(at, index, 1), 0.12 * wobble(at, index, 2), 0.1 * wobble(at, index, 3))
	local tall = if cell.bone == "head" then k else 1
	return spot, V3(cell.size.X * k, cell.size.Y * tall * (1 + 0.1 * wobble(at, index, 4)), cell.size.Z * k)
end

local function dressCell(at: number, index: number): Shown
	local skin = SKINS[at]
	local color = skin.colors[(index * 7 + at) % #skin.colors + 1]
	color = color:Lerp(if wobble(at, index, 5) > 0 then WHITE else BLACK, 0.07 * math.abs(wobble(at, index, 6)))
	local material = skin.materials[(index * 7 + at) % #skin.materials + 1]
	local bone, spot, size = CELLS[index].bone, shapeOf(at, index)
	local part = take("Block", "GiantCell", size, color, material)
	return { part = part, slot = index, bone = bone, at = spot, size = size, rest = spot, full = size }
end

-- 황금 아이의 조각 하나
local function dressSeed(index: number): Shown
	local seed = SEED[index]
	local skin = SKINS[GiantView.LAYERS]
	local color, material = skin.colors[2], skin.materials[1]
	if index <= COINS then
		color, material = if index % 3 == 0 then rgb(255, 240, 150) else rgb(244, 164, 36), FOIL
	elseif index == GiantView.CELLS then
		color = rgb(84, 176, 80)
	end
	local part = take(seed.kind, "GiantCell", seed.size, color, material)
	return { part = part, slot = index, bone = seed.bone, at = seed.at, size = seed.size, rest = seed.at, full = seed.size }
end

local function dropList(list: { [number]: Shown })
	for _, item in list do
		give(item.part)
	end
	table.clear(list)
end

-- 바깥 층 아래에 다음 층(마지막이면 빛의 뼈대)을 미리 세운다. 바깥이 떨어진 자리로 보인다.
local function buildInner()
	dropList(inner)
	for index = 1, if layer < GiantView.LAYERS then GiantView.CELLS else COINS do
		if layer < GiantView.LAYERS - 1 then
			inner[index] = dressCell(layer + 1, index)
			continue
		end
		local item: Shown
		if layer == GiantView.LAYERS then
			-- 금화가 떨어진 자리에서 새는 빛
			local seed = SEED[index]
			local size = seed.size * V3(0.8, 0.84, 0.84)
			local part = take("Cylinder", "GiantCore", size, rgb(255, 250, 214), NEON)
			item = { part = part, slot = index, bone = seed.bone, at = seed.at, size = size, rest = seed.at, full = size }
		else
			-- 불 층의 틈으로 비치는 금빛. 씨앗은 층이 벗겨질 때 부풀어 나온다.
			local cell = CELLS[index]
			local spot, size = shapeOf(layer, index)
			size *= 0.86
			local part = take("Egg", "GiantCell", size, SKINS[GiantView.LAYERS].colors[2], NEON)
			item = { part = part, slot = index, bone = cell.bone, at = spot, size = size, rest = spot, full = size }
		end
		inner[index] = item
	end
end

-- 황금 아이를 통째로 부풀리거나 줄인다.
local function puff(scale: number)
	plump = scale
	for _, list in { outer, inner, trim } :: { { [number]: Shown } } do
		for _, item in list do
			item.at = CFrame.new(item.rest.Position * scale) * item.rest.Rotation
			item.size = item.full * scale
			item.part.Size = item.size
		end
	end
end

-- 바깥 조각을 세운다. gone 개는 벌써 떨어져 있다. 차례를 섞어 여기저기 비게 한다.
local function dressOuter(gone: number)
	for index = 1, GiantView.CELLS do
		if layer == GiantView.LAYERS then
			if index > COINS or (index * 13) % COINS >= gone then
				outer[index] = dressSeed(index)
			end
		elseif (index * 17) % GiantView.CELLS >= gone then
			outer[index] = dressCell(layer, index)
		end
	end
end

local function buildTrim()
	for _, item in trim do
		give(item.part)
	end
	table.clear(trim)
	local skin = SKINS[layer]
	for index, item in skin.decor do
		if index > limits().decor then
			break
		end
		if not outer[item.cell] then
			continue
		end
		local seed = layer == GiantView.LAYERS
		local bone = if seed then SEED[item.cell].bone else CELLS[item.cell].bone
		local k = if seed then 1 else scaleOf(bone, layer)
		local p = item.at.Position
		local at = CFrame.new(p.X * k, p.Y * (if bone == "head" then k else 1), p.Z * k + (1 - k) * 2) * item.at.Rotation
		local part = take(item.kind or "Block", "GiantTrim", item.size, item.color, item.material)
		table.insert(trim, { part = part, slot = item.cell, bone = bone, at = at, size = item.size, rest = at, full = item.size })
	end
end

local function buildFace()
	if next(faceParts) then
		return
	end
	local function add(name: string, kind: string, material: Enum.Material)
		faceParts[name] = take(kind, "GiantFace", Vector3.one, WHITE, material)
	end
	for _, side in { "L", "R" } do
		add("eye" .. side, "Egg", NEON)
		add("pupil" .. side, "Egg", Enum.Material.SmoothPlastic)
		add("glint" .. side, "Egg", NEON)
		add("lid" .. side, "Block", Enum.Material.Slate)
		add("brow" .. side, "Block", Enum.Material.Slate)
		add("horn" .. side, "Block", Enum.Material.Slate)
		add("hornTip" .. side, "Block", Enum.Material.Slate)
		add("teeth" .. side, "Block", Enum.Material.SmoothPlastic)
	end
	add("mouth", "Egg", Enum.Material.SmoothPlastic)
	add("nose", "Egg", Enum.Material.Slate)
	add("lip", "Egg", Enum.Material.SmoothPlastic)
end

local function buildClouds()
	if #clouds > 0 then
		return
	end
	for index = 1, limits().clouds do
		-- 둘씩 뭉쳐 한 덩이. 허리를 두르되 앞 가운데는 비운다. 얼굴에는 닿지 않는다.
		local group = (index - 1) // 2
		local second = index % 2 == 0
		local side = if group % 2 == 0 then -1 else 1
		local angle = side * (1.24 + (group // 2) * 0.85) + (if second then side * 0.07 else 0)
		local size = if second then V3(34, 32, 28) else V3(54, 25, 32)
		local part = take("Egg", "GiantCloud", size, rgb(250, 252, 255), Enum.Material.SmoothPlastic, 0.12)
		local y = 62 + 9 * (group % 3) + (if second then 8 else 0)
		table.insert(clouds, { part = part, angle = angle, far = 102, y = y, size = size })
	end
end

local function buildBoxes()
	if #hitBoxes > 0 then
		return
	end
	-- 눈에 보이는 화살이 닿는 곳. 몸이 흔들려도 그대로다.
	for _, row in { { 27, 54, 66, 44 }, { 78, 48, 104, 52 }, { 126, 48, 52, 46 } } do
		local part = DebrisPool.newPart("GiantHit")
		part.Size = V3(row[3], row[2], row[4])
		part.Transparency = 1
		part.CanQuery = true
		part.Parent = GiantView.folder()
		part.CFrame = base() * CFrame.new(0, row[1], 2)
		table.insert(hitBoxes, part)
	end
end

local function dropBoxes()
	for _, part in hitBoxes do
		part:Destroy()
	end
	table.clear(hitBoxes)
end

local KEEP = 6 -- 층마다 끝까지 버티는 조각 수

-- 층 하나를 통째로 세운다. gone 개는 벌써 떨어져 있다(늦게 온 사람).
local function buildLayer(at: number, gone: number)
	layer = at
	dropList(outer)
	dressOuter(math.min(gone, GiantView.CELLS - KEEP))
	buildInner()
	buildTrim()
	puff(1)
	faceShift = 0
end

local function retire(index: number)
	give(chunks[index].part)
	table.remove(chunks, index)
end

local function throw(part: Part, from: CFrame, velocity: Vector3)
	while #chunks >= limits().fly do
		retire(1)
	end
	local size = part.Size
	table.insert(chunks, {
		part = part,
		pos = from.Position,
		vel = velocity,
		turn = from.Rotation,
		axis = V3(math.random() - 0.5, math.random() - 0.5, math.random() - 0.49).Unit,
		spin = (0.8 + math.random() * 1.6) * (if ClientState.reduced() then 0.3 else 1),
		floor = math.min(size.X, size.Y, size.Z) * 0.42,
		age = 0,
		rest = false,
	})
end

-- 사람이 많을수록 떨어지는 조각이 크다: 혼자면 0.6배, 스무 명이면 1배
local function heft(): number
	local folks = if state then state.folks else 1
	return 0.6 + 0.4 * math.clamp((folks - 1) / 19, 0, 1)
end

-- 바깥 조각 하나를 떼어 낸다.
local function popCell(index: number, power: number)
	local item = outer[index]
	if not item then
		return
	end
	outer[index] = nil
	local from = bones[item.bone] * item.at
	local out = (from.Position - (bones.torso * V3(0, 20, -8))) * V3(1, 0.3, 1)
	out = if out.Magnitude > 1 then out.Unit else Vector3.zAxis
	local big = heft()
	if layer == GiantView.LAYERS then
		big *= 1.5 -- 금화 하나하나는 작으니 떨어질 때 커 보이게
	end
	item.part.Size = item.size * big
	item.part.Name = "GiantChunk"
	-- 옆으로 벌어지며 떨어진다. 앞으로는 조금만 나와서 얼굴과 내 시야를 가리지 않는다.
	local side = if math.abs(out.X) > 0.15 then math.sign(out.X) elseif math.random() < 0.5 then -1 else 1
	throw(item.part, from, V3(side * (20 + math.random() * 26), 6 + math.random() * 16, 5 + math.random() * 9) * power)
	-- 같은 재질의 부스러기가 함께 튄다
	for _ = 1, if InputMode.get() == "touch" then 1 else 3 do
		local size = (4 + math.random() * 5) * big
		-- 마지막 층에서는 부스러기가 금화다
		local chip = if layer == GiantView.LAYERS
			then take("Cylinder", "GiantChunk", V3(size * 0.25, size, size), Theme.Gold, FOIL)
			else take("Block", "GiantChunk", V3(size, size * 0.8, size * 1.2), item.part.Color, item.part.Material)
		throw(
			chip,
			from * CFrame.new((math.random() - 0.5) * item.size.X, (math.random() - 0.5) * item.size.Y, item.size.Z * 0.4),
			V3((math.random() - 0.5) * 80, 10 + math.random() * 36, 8 + math.random() * 20) * power
		)
	end
	for n = #trim, 1, -1 do
		local extra = trim[n]
		if extra.slot == index then
			table.remove(trim, n)
			extra.part.Name = "GiantChunk"
			throw(extra.part, bones[extra.bone] * extra.at, V3(out.X * 46, -8, 6))
		end
	end
	for n = #bolts, 1, -1 do
		local bolt = bolts[n]
		if bolt.slot == index and bolt.age >= bolt.fly then
			bolt.stay = 0
		end
	end
	emit(from.Position, 4, 9)
end

-- 맞은 자리에서 가장 가까운 조각
local function nearest(point: Vector3): number?
	local best, gap = nil, math.huge
	local seed = layer == GiantView.LAYERS
	for index, item in outer do
		if seed and index > COINS then
			continue
		end
		local back = if seed then SEED[index].back else CELLS[index].back
		local far = ((bones[item.bone] * item.at).Position - point).Magnitude + (if back then 30 else 0)
		if far < gap then
			best, gap = index, far
		end
	end
	return best
end

-- 층이 벗겨졌다: 남은 것이 한꺼번에 떨어지고 새 재질과 새 표정이 드러난다.
local function peel()
	for index = 1, GiantView.CELLS do
		popCell(index, 1.5)
	end
	-- 온몸에서 껍질이 튀어 나간다
	local old = SKINS[layer]
	for n = 1, limits().fly // 3 do
		local cell = CELLS[(n * 7) % GiantView.CELLS + 1]
		local size = (7 + math.random() * 9) * heft()
		local chip = take("Block", "GiantChunk", V3(size, size * 0.6, size * 1.1), old.colors[n % #old.colors + 1], old.materials[1])
		local from = bones[cell.bone] * CFrame.new(cell.at) * CFrame.new(0, 0, cell.size.Z * 0.5)
		throw(chip, from, V3((from.Position.X - Layout.Giant.x) * 1.7, 16 + math.random() * 40, 10 + math.random() * 22))
	end
	layer += 1
	if layer == GiantView.LAYERS then
		dropList(inner)
		dressOuter(0)
	else
		outer, inner = inner, outer -- 아래에 있던 층이 바깥이 된다
	end
	buildInner()
	buildTrim()
	puff(1)
	faceShift = 0
	stagger = 0
	shake(1)
	ring(SKINS[layer].colors[2])
	for side = -1, 1 do
		emit(base() * V3(side * 40, 6, 30), 10, 10)
	end
	GiantView.broke:Fire("layer", bones.torso * V3(0, 24, 20), layer)
end

----------------------------------------------------------------------------------------------------
-- 남의 화살과 모두의 폭풍

local function fireBolt(from: Vector3, color: Color3, fly: number, lift: number, big: boolean)
	local cost = if big then 2 else 1
	local used = 0
	for _, bolt in bolts do
		used += if bolt.tip then 2 else 1
	end
	if used + cost > limits().bolts then
		return
	end
	local picks = {}
	local seed = layer == GiantView.LAYERS
	for index, item in outer do
		if seed then
			if index <= COINS and not SEED[index].back then
				table.insert(picks, index)
			end
		elseif not CELLS[index].back and item.bone ~= "footL" and item.bone ~= "footR" then
			table.insert(picks, index)
		end
	end
	local slot = if #picks > 0 then picks[math.random(#picks)] elseif seed then 35 else 9
	local bone = if seed then SEED[slot].bone else CELLS[slot].bone
	local hold: CFrame
	if seed then
		-- 금화 위에 꽂힌다. 얼굴에는 금화가 없으므로 얼굴을 가리지 않는다.
		hold = if slot <= COINS
			then CFrame.new(SEED[slot].at.Position * plump + V3(math.random() * 8 - 4, math.random() * 8 - 4, 0))
			else CFrame.new((math.random() - 0.5) * 50, -6 - math.random() * 10, SEED_RADIUS.Z * 0.9)
	else
		local spot, size = shapeOf(layer, slot)
		hold = spot * CFrame.new((math.random() - 0.5) * size.X * 0.8, (math.random() - 0.5) * size.Y * 0.8, size.Z * 0.5)
	end
	local long = if big then 34 elseif lift <= 0 then 26 else 15
	local part = take("Block", "GiantBolt", V3(if big then 3.4 else 0.9, if big then 3.4 else 0.9, long), color, NEON)
	local tip = if big then take("Egg", "GiantBolt", V3(9, 9, 15), color:Lerp(WHITE, 0.5), NEON) else nil
	table.insert(bolts, {
		part = part,
		tip = tip,
		from = from,
		to = (bones[bone] * hold).Position,
		lift = lift,
		age = 0,
		fly = fly,
		slot = slot,
		bone = bone,
		hold = hold,
		stay = if big or lift <= 0 then 0.35 else 1.1 + math.random(),
	})
end

local function dropBolt(index: number)
	local bolt = table.remove(bolts, index) :: Bolt
	if bolt.part then
		give(bolt.part)
	end
	if bolt.tip then
		give(bolt.tip)
	end
end

local crowdTurn = 0
-- 함께 쏘는 사람의 활 자리. 가까이 있는 사람부터 돌아가며.
local function crowdSpot(): (Vector3, Color3)
	crowdTurn += 1
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if player ~= Players.LocalPlayer and root and root:IsA("BasePart") and Layout.inGiant(root.Position.X, root.Position.Z) then
			table.insert(list, root.Position + V3(0, 1.5, 0))
		end
	end
	local color = Theme.Rainbow[crowdTurn % #Theme.Rainbow + 1]
	if #list > 0 then
		return list[crowdTurn % #list + 1], color
	end
	local folks = if state then state.folks else 1
	local x, z = Layout.giantStart(crowdTurn % math.max(1, folks - 1) + 2)
	return V3(x, 4, z), color
end

local function stepBolts(dt: number, s: State)
	local cap = limits()
	local fighting = s.result == "fight" and now() >= s.startsAt
	-- 그사이 맞은 수(pulse)만큼 쏘되 한도까지만
	crowdBudget = math.min(4, crowdBudget + cap.crowd * dt)
	crowdWait += dt
	local gap = if pulseLeft > 0 then math.max(1 / cap.crowd, 0.25 / math.max(1, pulseLeft)) else math.huge
	if fighting and s.folks > 1 and pulseLeft > 0 and crowdBudget >= 1 and crowdWait >= gap then
		crowdWait = 0
		crowdBudget -= 1
		pulseLeft -= 1
		local from, color = crowdSpot()
		fireBolt(from, color, 0.75, 20, false)
	end
	if s.storm and fighting then
		stormBudget = math.min(4, stormBudget + cap.storm * dt)
		while stormBudget >= 1 do
			stormBudget -= 1
			local to = base() * V3((math.random() - 0.5) * 90, 90, 0)
			local from = to + V3((math.random() - 0.5) * 120, 110 + math.random() * 50, 70 + math.random() * 60)
			fireBolt(from, Theme.Rainbow[math.random(#Theme.Rainbow)], 0.8, 0, false)
		end
	end
	for index = #bolts, 1, -1 do
		local bolt = bolts[index]
		bolt.age += dt
		local goal = bones[bolt.bone] * bolt.hold
		if bolt.age > bolt.fly + bolt.stay then
			dropBolt(index)
			continue
		end
		local part = bolt.part
		if not part then
			continue
		end
		if bolt.age < bolt.fly then
			local k = bolt.age / bolt.fly
			local function spot(t: number): Vector3
				return bolt.from:Lerp(goal.Position, t) + V3(0, bolt.lift * 4 * t * (1 - t), 0)
			end
			if bolt.lift > 0 and k < 0.16 then
				push(part, DebrisPool.PARK) -- 막 떠난 화살은 내 카메라 바로 옆이라 크게 가린다. 조금 나아간 뒤부터 그린다
				continue
			end
			local at, ahead = spot(k), spot(math.min(1, k + 0.03))
			local way = if (ahead - at).Magnitude > 0.01 then CFrame.lookAt(at, ahead) else CFrame.new(at)
			push(part, way)
			if bolt.tip then
				push(bolt.tip, way * CFrame.new(0, 0, -part.Size.Z * 0.5))
			end
			bolt.to = at
		else
			-- 몸에 꽂힌 채 같이 흔들린다
			if bolt.stuck and not myTurn(index) then
				continue
			end
			local way = CFrame.lookAt(goal.Position, goal.Position + (goal.Position - bolt.from).Unit)
			push(part, way * CFrame.new(0, 0, part.Size.Z * 0.35))
			if bolt.tip and not bolt.stuck then
				push(bolt.tip, DebrisPool.PARK)
			end
			bolt.stuck = true
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 금화와 수정의 비

local RAIN_FROM = 1.75 -- 씨앗이 터지는 때부터

local function seedDrop(drop: Drop, first: boolean)
	local area = Layout.Giant
	-- 거인에서 내 발밑까지 고르게. 가까운 것은 작게 그려 시야를 막지 않는다.
	local z = area.targetZ + 20 + math.random() * (area.startZ - 12 - area.targetZ)
	local near = math.clamp((z - area.targetZ) / (area.startZ - area.targetZ), 0, 1)
	local reach = 100 - 62 * near
	local size = 7.4 - 5.6 * near + math.random() * 1.6
	drop.pos = V3(
		area.x + (math.random() * 2 - 1) * reach,
		(if first then 30 + math.random() * (170 - 80 * near) else (150 - 70 * near) + math.random() * 40),
		z
	)
	drop.speed = 46 + math.random() * 26
	drop.age = 0
	local part = drop.part
	if part:GetAttribute("Kind") == "Cylinder" then
		part.Size = V3(size * 0.22, size, size)
		drop.floor = size * 0.12 + 0.1
	else
		part.Size = V3(size * 0.6, size * 1.5, size * 0.6)
		drop.floor = size * 0.35
	end
end

-- 바닥에 누운 것은 처음 한 번만 옮긴다. 그래서 age 로 방금 닿았는지 본다.
local function stepRain(dt: number, d: number)
	local cap = limits().rain
	local raining = d > RAIN_FROM and d < RAIN_FROM + GiantView.RAIN_SECONDS
	if raining and #drops < cap then
		-- 반 초에 걸쳐 가득 찬다
		for _ = 1, math.min(cap - #drops, math.ceil(cap * dt * 2)) do
			local index = #drops + 1
			local gem = index % 4 == 0
			local part = if gem
				then take("Block", "GiantRain", Vector3.one, Theme.Gems[math.random(#Theme.Gems)], if index % 8 == 0 then NEON else GLASS)
				else take("Cylinder", "GiantRain", Vector3.one, if index % 3 == 0 then rgb(255, 232, 130) else Theme.Gold, FOIL)
			local drop: Drop = {
				part = part,
				pos = Vector3.zero,
				speed = 0,
				spin = 2 + math.random() * 5,
				axis = V3(math.random() - 0.5, math.random() - 0.5, math.random() - 0.49).Unit,
				age = 0,
				wait = 0.2 + math.random() * 0.5,
				floor = 0,
			}
			seedDrop(drop, true)
			table.insert(drops, drop)
		end
	end
	local calm = ClientState.reduced()
	local middle = (Layout.Giant.targetZ + Layout.Giant.startZ) / 2
	for index = #drops, 1, -1 do
		local drop = drops[index]
		drop.age += dt
		local y = drop.pos.Y - drop.speed * drop.age
		if y > drop.floor then
			-- 거인 쪽 절반은 멀고 작아 번갈아 옮긴다
			if drop.pos.Z > middle or drop.age <= dt or myTurn(index) then
				local turn = CFrame.fromAxisAngle(drop.axis, drop.spin * (if calm then 0.4 else drop.age) + index)
				push(drop.part, CFrame.new(drop.pos.X, y, drop.pos.Z) * turn)
			end
		elseif drop.age < drop.pos.Y / drop.speed + drop.wait then
			if y + drop.speed * dt > drop.floor then
				push(drop.part, CFrame.new(drop.pos.X, drop.floor, drop.pos.Z) * CFrame.Angles(0, index, math.pi / 2 - 0.1))
			end
		elseif raining then
			seedDrop(drop, false)
		else
			give(drop.part)
			table.remove(drops, index)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 얼굴

local SMILE = 0.35 -- 무너지기 시작해 이만큼 지나면 웃는다

local function placeFace(shownHead: boolean)
	local skin = SKINS[layer]
	local goal = skin.face
	local k = headSize
	local head = bones.head
	local seed = layer == GiantView.LAYERS
	-- 마지막 표정: 눈을 ^^ 로 감고 활짝 웃는다
	local laugh = seed and state ~= nil and state.result == "down" and now() - state.resultAt > SMILE
	local front = if seed then 37.5 * plump else 23.5 * k
	local blink = if not ClientState.reduced() and (clock % 4.3) < 0.14 then 1 else 0
	local stone, dark = skin.colors[1], skin.colors[3]:Lerp(BLACK, 0.45)
	local function put(name: string, at: CFrame, size: Vector3, color: Color3, hide: boolean?)
		local part = faceParts[name]
		if not part then
			return
		end
		if hide or not shownHead then
			push(part, DebrisPool.PARK)
			return
		end
		if (part.Size - size).Magnitude > 0.05 then
			part.Size = size
		end
		part.Color = color
		push(part, head * at)
	end
	local shock = if stagger < 1.2 then 1 else 0 -- 벗겨지는 순간에는 누구나 눈이 커진다
	local lid = math.max(face.lid * (1 - shock), blink)
	local eye = face.eye * (1 + 0.15 * shock)
	for _, side in { -1, 1 } do
		local key = if side < 0 then "L" else "R"
		local x, y = side * 11.5 * k, 20 * k
		local w, h = 12.5 * eye * k, 12.5 * eye * k
		local glance = pose.look * 5
		put("eye" .. key, CFrame.new(x, y, front), V3(w, h, 6), skin.eye, laugh)
		local pw = w * 0.5 * face.pupil
		put("pupil" .. key, CFrame.new(x + glance - side * 0.6, y - 0.4, front + 2.6), V3(pw, pw * 1.15, 3), BLACK, laugh)
		put("glint" .. key, CFrame.new(x + glance + pw * 0.2, y + pw * 0.3, front + 4), V3(pw * 0.34, pw * 0.34, 1), WHITE, laugh)
		put(
			"lid" .. key,
			CFrame.new(x, y + h * (0.5 - lid * 0.5) + 0.6, front + 2.6),
			V3(w * 1.12, math.max(0.2, h * lid + 1), 6),
			stone,
			lid < 0.04 or laugh
		)
		local brow = CFrame.new(x, y + h * 0.5 + 3.4 * k + face.lift * 0.8, front + 3) * CFrame.Angles(0, 0, -side * face.brow)
		put("brow" .. key, brow, V3(17 * k, 4.4, 6), dark, seed)
		if seed then
			-- 뿔이 없는 대신 그 파트로 감은 눈 ^ 를 그린다
			for n, name in { "horn", "hornTip" } do
				local lean = if n == 1 then 1 else -1
				local stroke = CFrame.new(x - lean * 4 * k, y, front + 3.5) * CFrame.Angles(0, 0, lean * 0.72)
				put(name .. key, stroke, V3(12.5 * k, 3.6 * k, 3), rgb(96, 52, 30), not laugh)
			end
			continue
		end
		-- 짝이 안 맞는 뿔: 왼쪽은 부러져 짧고, 오른쪽은 길게 휘었다
		local long = if side < 0 then 10 else 20
		local root = CFrame.new(side * 24 * k, 38 * k, 2) * CFrame.Angles(0, 0, -side * 0.95)
		put("horn" .. key, root * CFrame.new(0, long * 0.35, 0), V3(10 * k, long, 10 * k), skin.horn)
		local tip = root * CFrame.new(0, long * 0.8, 0) * CFrame.Angles(0, 0, side * 0.75) * CFrame.new(0, long * 0.34, 0)
		put("hornTip" .. key, tip, V3(6.6 * k, long * 0.9, 6.6 * k), skin.horn:Lerp(WHITE, 0.25), side < 0)
	end
	local open = math.max(face.open, 8 * shock) * (if laugh then 1.25 else 1)
	local wide = if shock > 0 then math.min(face.wide, 14) elseif laugh then face.wide * 1.25 else face.wide
	local mouthY = (if seed then 2.5 else 5.5) * k
	local lips = if seed then 40.5 * plump else front + 0.6
	put("mouth", CFrame.new(0, mouthY, lips), V3(wide * k, open * k, 4.6), if seed then rgb(150, 52, 44) else BLACK)
	put(
		"teethL",
		CFrame.new(-wide * 0.2 * k, mouthY + open * 0.24 * k, front + 2.4),
		V3(3.6, open * 0.4, 1.6),
		WHITE,
		not goal.teeth or shock > 0
	)
	put(
		"teethR",
		CFrame.new(wide * 0.2 * k, mouthY + open * 0.24 * k, front + 2.4),
		V3(3.6, open * 0.4, 1.6),
		WHITE,
		not goal.teeth or shock > 0
	)
	-- 황금 아이는 입을 크게 벌리고 웃는다. 입안에 혀가 보인다.
	put(
		"lip",
		CFrame.new(0, mouthY - open * 0.24 * k, lips + 1.6),
		V3(wide * 0.6 * k, open * 0.42 * k, 3),
		rgb(255, 128, 120),
		not seed or shock > 0
	)
	put("nose", CFrame.new(0, 13 * k, front + 2), V3(9 * k, 7 * k, 8 * k), stone:Lerp(WHITE, 0.15), seed)
end

local function stepFace(dt: number)
	faceShift = math.min(1, faceShift + dt / 0.5)
	local goal = SKINS[layer].face
	local rate = math.min(1, dt * 8)
	for _, key in { "lid", "eye", "pupil", "brow", "lift", "wide", "open" } do
		local values: any, goals: any = face, goal
		values[key] += (goals[key] - values[key]) * rate
	end
end

----------------------------------------------------------------------------------------------------
-- 성에서 쏘는 사람에게 보이는 먼 산. 숲과 집을 인 산이 하품을 하며 일어나고, 놀란 새 떼가 날아오른다.
-- 시작 화면에서 성벽 위로 보이는 하늘은 좁은 띠다. 그래서 머리만 내밀고 멈추지 않고 계속 일어서며 지나간다:
-- 숲과 집 -> 졸린 눈 -> 하품하는 입 -> 폭포가 흐르는 가슴. 고개를 들면 통째로 보인다.
-- 모두 성벽 뒤에 있어 보스와 성문을 가리지 않는다.

local PEEK_TOP = 0.985 -- 하늘 띠의 위끝이 오는 화면 높이
local YAWNS = { -14 } -- 하품하는 때(시작까지 남은 초)
local FLOCKS = { -45, -13.6 } -- 새 떼가 날아오르는 때
-- 그 시각에 성벽 꼭대기에 걸리는 산의 높이(산 머리의 높이를 1로)
local CLIMB = { { -60, 1.1 }, { -48, 0.68 }, { -24, 0.64 }, { -19, 0.3 }, { -16, 0.27 }, { -13.6, 0 }, { -9, -0.03 }, { 0, -0.5 } }

local function climbOf(t: number): number
	for index = 2, #CLIMB do
		local from, to = CLIMB[index - 1], CLIMB[index]
		if t < to[1] then
			return from[2] + (to[2] - from[2]) * smooth((t - from[1]) / (to[1] - from[1]))
		end
	end
	return CLIMB[#CLIMB][2]
end

-- 길이는 모두 산 머리의 높이를 1로 잰 것이다. y 0 이 턱 끝.
local function buildPeek(slot: number)
	peekSlot = slot
	local _, startZ = Layout.startPoint(slot)
	local eyeY, eyeZ = Layout.startCamera(startZ, Layout.startPitch(slot))
	local wall = Config.Stages[slot].wallH + 2.5
	peekTall = math.min(math.max(28, wall * 0.72), Config.Stages[slot].castleW * 0.36)
	peekZ = Layout.WALL_Z - Layout.ALCOVE_DEPTH - 8 - peekTall * 0.36
	local faceZ = peekZ + peekTall * 0.2 -- 집과 얼굴이 있는 z
	peekLow = eyeY + (wall - eyeY) * (eyeZ - faceZ) / (eyeZ - Layout.WALL_Z)
	local low, high = 0, 400
	for _ = 1, 18 do
		local middle = (low + high) / 2
		if Layout.startScreen(slot, middle, faceZ) < PEEK_TOP then
			low = middle
		else
			high = middle
		end
	end
	peekBand = math.max(3, low - peekLow)

	local function add(
		kind: string,
		x: number,
		y: number,
		z: number,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		turn: number?,
		tag: string?,
		n: number?
	)
		local tone = if material == NEON or tag == "bird" then color else color:Lerp(rgb(196, 220, 226), 0.14)
		local part = take(kind, "GiantPeek", size * peekTall, tone, material)
		part.Transparency = 0
		local at = CFrame.new(V3(x, y, z) * peekTall) * CFrame.Angles(0, 0, turn or 0)
		table.insert(peek, { part = part, at = at, size = size * peekTall, tag = tag or "", n = n or 0 })
	end
	local grass, slate, plain = Enum.Material.Grass, Enum.Material.Slate, Enum.Material.SmoothPlastic
	local hill, rock, wood, moss = rgb(118, 172, 88), rgb(146, 136, 122), rgb(54, 122, 66), rgb(78, 122, 64)
	-- 어깨와 등성이의 숲, 폭포가 흐르는 가슴
	add("Block", 0, -0.72, -0.12, V3(2, 1, 0.7), hill, grass)
	for _, side in { -1, 1 } do
		add("Block", side * 1, -0.42, -0.16, V3(1, 0.8, 0.7), moss, grass, -side * 0.24)
		for n, spot in { { 0.92, 0.32 }, { 1.2, 0.4 } } do
			add("Egg", side * spot[1], 0.14 - n * 0.09, -0.06, V3(0.24, spot[2], 0.24), wood, grass)
		end
	end
	for n = -1, 1 do
		local long = if n == 0 then 0.62 else 0.42
		add(
			"Block",
			n * 0.13,
			-0.08 - long / 2,
			0.3,
			V3(0.12, long, 0.06),
			if n == 0 then rgb(214, 242, 255) else rgb(150, 212, 244),
			plain
		)
	end
	-- 머리와 바위 이마, 짝이 안 맞는 뿔
	add("Block", 0, 0.14, 0, V3(1.5, 0.94, 0.6), hill, grass)
	add("Block", 0.03, 0.64, 0, V3(1.34, 0.13, 0.62), rock, slate, 0.02)
	add("Block", -0.8, 0.5, 0, V3(0.18, 0.3, 0.3), rock, slate, 0.6)
	add("Block", 0.84, 0.56, 0, V3(0.18, 0.46, 0.3), rock, slate, -0.6)
	-- 이마 위의 숲과 작은 집
	for _, spot in { { -0.5, 0.32 }, { -0.22, 0.24 }, { 0.5, 0.36 } } do
		add("Egg", spot[1], 0.7 + spot[2] * 0.3, 0.05, V3(0.3, spot[2] * 0.8, 0.3), wood, grass)
		add("Egg", spot[1], 0.7 + spot[2] * 0.68, 0.05, V3(0.19, spot[2] * 0.6, 0.19), wood:Lerp(rgb(150, 206, 96), 0.35), grass)
	end
	add("Block", 0.14, 0.77, 0.12, V3(0.27, 0.16, 0.2), rgb(250, 234, 200), plain)
	add("Block", 0.14, 0.86, 0.12, V3(0.2, 0.2, 0.24), rgb(222, 74, 56), plain, math.pi / 4)
	-- 졸린 얼굴
	for _, side in { -1, 1 } do
		add("Egg", side * 0.38, 0.44, 0.31, V3(0.3, 0.24, 0.06), rgb(255, 224, 130), NEON, 0, "eye", side)
		add("Egg", side * 0.36, 0.39, 0.34, V3(0.13, 0.14, 0.04), BLACK, plain, 0, "pupil", side)
		add("Block", side * 0.38, 0.5, 0.345, V3(0.36, 0.13, 0.08), moss, grass, -side * 0.08, "lid", side)
	end
	add("Egg", 0, 0.34, 0.34, V3(0.22, 0.13, 0.14), rock, slate)
	add("Egg", 0, 0.12, 0.31, V3(0.22, 0.05, 0.06), rgb(70, 34, 40), plain, 0, "mouth")
	add("Egg", 0, 0.07, 0.34, V3(0.34, 0.09, 0.05), rgb(232, 112, 112), plain, 0, "tongue")
	for n = 1, if InputMode.get() == "touch" then 4 else 8 do
		for _, wing in { -1, 1 } do
			add("Block", 0, 0, 0.4, V3(0.1, 0.028, 0.05), rgb(255, 128, 64), plain, 0, "bird", n * wing)
		end
	end
end

local function clearPeek()
	for _, item in peek do
		give(item.part)
	end
	table.clear(peek)
	peekShown = 0
end

-- 하품: 0(다문 입) ~ 1(가장 크게)
local function yawnOf(t: number): number
	local most = 0
	for _, at in YAWNS do
		most = math.max(most, smooth((t - at) / 1.1) * (1 - smooth((t - at - 2.4) / 0.9)))
	end
	return most
end

local function stepPeek(dt: number, s: State?, position: Vector3?)
	local slot: number? = nil
	if position and Layout.placeOf(position.X, position.Z) == "castle" and not Layout.inGiant(position.X, position.Z) then
		slot = Layout.zoneOf(position.X, position.Z)
	end
	local t = if s then now() - s.startsAt else math.huge
	-- 시작하면 몸을 돌려 섬으로 간다(가라앉는다)
	local want = if s and slot and t > -GiantView.WARN_SECONDS and t < 0 then 1 else 0
	if want <= 0 and peekShown <= 0.01 then
		if #peek > 0 then
			clearPeek()
		end
		return
	end
	if not slot then
		clearPeek()
		return
	end
	if #peek == 0 or peekSlot ~= slot then
		clearPeek()
		buildPeek(slot)
	end
	peekShown += math.clamp(want - peekShown, -dt / 2.5, dt / 2)
	local calm = ClientState.reduced()
	local tall = peekTall
	local yawn = yawnOf(t)
	local breath = if calm then 0 else 0.012 * math.sin(clock * 1.3)
	local y = peekLow - tall * (climbOf(t) + 1.6 * (1 - peekShown) - breath)
	-- 하품할 때는 고개가 옆으로 기운다
	local tilt = if calm then 0 else 0.05 * yawn + 0.02 * math.sin(clock * 0.6)
	local frame = CFrame.new(Layout.stageX(slot), y, peekZ) * CFrame.Angles(0, 0, tilt)
	local flown = math.huge
	for _, at in FLOCKS do
		if t >= at then
			flown = t - at
		end
	end
	for _, item in peek do
		local at, size = item.at, item.size
		if item.tag == "bird" then
			local n = math.abs(item.n)
			local age = flown - n * 0.13
			if calm or age < 0 or age > 3.6 or want <= 0 then
				push(item.part, DebrisPool.PARK)
				continue
			end
			-- 숲에서 솟아 양옆으로 퍼진다. 하늘 띠를 따라 간다.
			local side = if n % 2 == 0 then 1 else -1
			local x = side * (0.1 + 0.1 * n + age * (0.3 + 0.04 * n)) * tall
			local high = peekBand * (-0.3 + 0.95 * smooth(age / 0.8) + 0.12 * (n % 3) + 0.1 * math.sin(age * 5 + n)) + 3 * age
			local wing = math.sign(item.n)
			local flap = 0.75 * math.sin(clock * 15 + n)
			local body = CFrame.new(Layout.stageX(slot) + x, peekLow + high, peekZ + 0.3 * tall)
			push(item.part, body * CFrame.Angles(0, 0, wing * flap) * CFrame.new(wing * size.X * 0.45, 0, 0))
			continue
		elseif item.tag == "lid" then
			-- 하품할 때까지는 잠든 눈이다. 다 일어선 뒤에야 반쯤 뜬다
			local shut = 0.27 - 0.12 * smooth((t + 9) / 2)
			size = V3(size.X, shut * tall, size.Z)
			at = CFrame.new(at.X, (0.585 - shut * 0.5) * tall, at.Z) * at.Rotation
		elseif item.tag == "mouth" then
			size = V3((0.3 + 0.2 * yawn) * tall, (0.05 + 0.29 * yawn) * tall, size.Z)
			at = CFrame.new(0, (0.13 + 0.01 * yawn) * tall, at.Z)
		elseif item.tag == "tongue" and yawn < 0.5 then
			push(item.part, DebrisPool.PARK)
			continue
		end
		if (item.part.Size - size).Magnitude > 0.02 then
			item.part.Size = size
		end
		push(item.part, frame * at)
	end
end

----------------------------------------------------------------------------------------------------
-- 섬의 하늘

local SKIES: { [string]: Theme.SkyLook } = {
	fight = { ambient = rgb(104, 108, 124), outdoor = rgb(164, 168, 184), brightness = 2.5, haze = rgb(208, 222, 238), density = 0.3 },
	storm = { ambient = rgb(118, 92, 104), outdoor = rgb(178, 138, 132), brightness = 2.1, haze = rgb(250, 176, 128), density = 0.34 },
	rain = { ambient = rgb(132, 116, 88), outdoor = rgb(204, 178, 124), brightness = 2.8, haze = rgb(255, 224, 150), density = 0.3 },
}

function GiantView.sky(): Theme.SkyLook?
	return if skyOn then SKIES[skyOn] else nil
end

local function paint(look: Theme.SkyLook)
	local info = TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	TweenService:Create(Lighting, info, { Ambient = look.ambient, OutdoorAmbient = look.outdoor, Brightness = look.brightness }):Play()
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		TweenService:Create(atmosphere, info, { Color = look.haze, Density = look.density }):Play()
	end
end

local function setSky(key: string?, position: Vector3?)
	if key == skyOn then
		return
	end
	skyOn = key
	if key then
		paint(SKIES[key])
	elseif position then
		-- 이 섬에서 가장 가까운 성은 맑은 낮(1번)이라, 1~5번 성으로 돌아가면 아무도 다시 칠하지 않는다. 여기서 되돌린다.
		local slot = Layout.zoneOf(position.X, position.Z)
		if Layout.placeOf(position.X, position.Z) == "castle" and (slot == nil or slot <= 5) then
			paint(Theme.Day)
		end
	end
end

----------------------------------------------------------------------------------------------------

local function clearBody()
	dropList(outer)
	dropList(inner)
	for _, item in trim do
		give(item.part)
	end
	table.clear(trim)
	for _, part in faceParts do
		give(part)
	end
	table.clear(faceParts)
	for _, cloud in clouds do
		give(cloud.part)
	end
	table.clear(clouds)
end

local function clearAll()
	clearBody()
	for index = #chunks, 1, -1 do
		retire(index)
	end
	for index = #bolts, 1, -1 do
		dropBolt(index)
	end
	for _, drop in drops do
		give(drop.part)
	end
	table.clear(drops)
	for _, part in goldPile do
		give(part)
	end
	table.clear(goldPile)
	if wave then
		give(wave)
		wave = nil
	end
	waveAge = math.huge
	dropBoxes()
	active = false
end

-- 떨어진 조각 수를 몇 번째 층의 몇 개로 바꾼다. 마지막 하나는 통째로 무너질 때까지 남겨 둔다.
local function split(gone: number): (number, number)
	local total = math.clamp(math.floor(gone), 0, GiantView.LAYERS * GiantView.CELLS - 1)
	return math.min(GiantView.LAYERS, total // GiantView.CELLS + 1), total % GiantView.CELLS
end

local function enter(s: State)
	active = true
	table.clear(told)
	fellAt = 0
	local at, gone = split(s.gone)
	thick, headSize = SKINS[at].thick, SKINS[at].head
	pose = wanted(s, now() - s.startsAt)
	setBones()
	buildFace()
	buildClouds()
	buildBoxes()
	buildLayer(at, gone)
	face = table.clone(SKINS[at].face)
	goneShown = (at - 1) * GiantView.CELLS + gone
	stagger = math.huge
	lastStorm = s.storm
	stepAt = clock
	if s.result ~= "fight" and now() - s.resultAt > 2.4 and s.result == "down" then
		clearBody() -- 벌써 무너진 뒤에 들어왔다
		fellAt = GiantView.CELLS
		told.boom, told.fall = true, true
	end
end

-- 서버가 아는 만큼 조각을 떨어뜨린다. 한 프레임에 여럿이면 나눠서.
local function catchUp(s: State)
	local at, gone = split(s.gone)
	local goal = (at - 1) * GiantView.CELLS + gone
	local done = 0
	while goneShown < goal and done < 3 do
		-- 층의 마지막 몇 조각은 버티다가 층이 벗겨질 때 한꺼번에 떨어진다.
		local holding = goneShown % GiantView.CELLS >= GiantView.CELLS - KEEP
		local index = if holding
			then nil
			else nearest(lastHit or (bones.torso * V3((math.random() - 0.5) * 70, math.random() * 80 - 20, 24)))
		if index then
			local bone = outer[index].bone
			popCell(index, 1)
			GiantView.broke:Fire("cells", bones[bone].Position, 1)
			lastHit = nil
		end
		goneShown += 1
		done += 1
		if goneShown % GiantView.CELLS == 0 and layer < GiantView.LAYERS then
			peel()
		end
	end
end

-- 무너지는 차례(초): 부풀기 -> 활짝 웃는 얼굴이 또렷이 보이는 동안 금화가 아래부터 떨어짐 -> 펑
local SWELL, SHED, BURST = 0.6, 0.85, RAIN_FROM

-- 아래에 있는 금화부터
local SHED_ORDER: { number } = {}
for index = 1, COINS do
	table.insert(SHED_ORDER, index)
end
local function shedHeight(index: number): number
	local seed = SEED[index]
	return seed.at.Position.Y + (if seed.bone == "torso" then 0 elseif string.sub(seed.bone, 1, 5) == "thigh" then -60 else 40)
end
table.sort(SHED_ORDER, function(a, b)
	return shedHeight(a) < shedHeight(b)
end)

-- 웃는 동안 떨어지는 금화: 옆과 아래로만 간다. 얼굴 앞을 지나지 않는다.
local function shed(index: number, turn: number)
	local item = outer[index]
	if not item then
		return
	end
	outer[index] = nil
	if InputMode.get() == "touch" and turn % 2 == 0 then
		give(item.part)
		return
	end
	local from = bones[item.bone] * item.at
	local off = from.Position.X - Layout.Giant.x
	local side = if math.abs(off) > 2 then math.sign(off) elseif turn % 2 == 0 then 1 else -1
	local high = SEED[index].bone == "torso" and SEED[index].at.Position.Y > 50
	item.part.Name = "GiantChunk"
	throw(item.part, from, V3(side * (26 + math.random() * 30), if high then 14 else 2, if high then -40 else 4))
end

-- 펑: 씨앗이 통째로 터져 껍질 조각과 금화가 사방으로 튄다.
local function burst()
	local middle = bones.torso * (SEED_MIDDLE * plump)
	local touch = InputMode.get() == "touch"
	local big = heft()
	local skin = SKINS[GiantView.LAYERS]
	for index = 1, if touch then 20 else 46 do
		local angle = index * 2.4
		local up = (index % 7) / 6 * 2 - 0.9
		local out = V3(math.cos(angle), up * 0.9, math.sin(angle) * 0.5).Unit
		local shell = index % 3 == 0
		local size = (if shell then 20 + math.random() * 14 else 9 + math.random() * 8) * big
		local part = if shell
			then take("Egg", "GiantChunk", V3(size, size * 1.1, size * 0.36), skin.colors[index % #skin.colors + 1], skin.materials[1])
			else take(
				"Cylinder",
				"GiantChunk",
				V3(size * 0.2, size, size),
				if index % 2 == 0 then Theme.Gold else rgb(255, 236, 140),
				FOIL
			)
		local speed = 50 + math.random() * 50
		throw(part, CFrame.lookAt(middle + out * 30, middle + out * 60), V3(out.X * speed * 1.3, 34 + out.Y * speed, out.Z * speed * 0.5))
	end
	for index = #bolts, 1, -1 do
		dropBolt(index)
	end
end

local function stepDown(s: State, dt: number)
	local d = now() - s.resultAt
	local home_ = base()
	if not told.boom then
		told.boom = true
		-- 모두의 큰 한 방이 한꺼번에 떨어지고, 몸이 다시 꽉 찬 황금으로 부풀어 오른다.
		for index = #bolts, 1, -1 do
			dropBolt(index)
		end
		for n = 1, math.clamp(s.folks, 3, if InputMode.get() == "touch" then 4 else 10) do
			local angle = n * 2.4
			fireBolt(
				home_ * V3(math.cos(angle) * 90, 210 + n * 4, 70 + math.sin(angle) * 40),
				Theme.Rainbow[n % #Theme.Rainbow + 1],
				0.55,
				0,
				true
			)
		end
		if layer < GiantView.LAYERS then
			buildLayer(GiantView.LAYERS, 0)
		else
			dropList(outer)
			dressOuter(0)
			puff(1)
		end
	end
	local popped = fellAt >= GiantView.CELLS
	if not popped and d < BURST then
		local k = smooth(d / SWELL)
		puff(1 + 0.16 * k + (if ClientState.reduced() then 0 else 0.012 * math.sin(d * 40) * smooth((d - 1.2) / 0.4)))
		thick = SKINS[6].thick + 0.12 * k
		if d > SHED then
			if not told.fall then
				told.fall = true
				dropBoxes()
				GiantView.broke:Fire("fall", bones.torso.Position, GiantView.CELLS)
			end
			local goal = math.floor(math.clamp((d - SHED) / (BURST - SHED - 0.1), 0, 1) * COINS)
			while fellAt < goal do
				fellAt += 1
				shed(SHED_ORDER[fellAt], fellAt)
			end
		end
	elseif not popped then
		fellAt = GiantView.CELLS
		if not told.fall then
			told.fall = true
			dropBoxes()
			GiantView.broke:Fire("fall", bones.torso.Position, GiantView.CELLS)
		end
		burst()
		clearBody()
		shake(1)
		ring(rgb(255, 226, 120))
		for n = -2, 2 do
			emit(home_ * V3(n * 26, 10, 30), 10, 11)
		end
	end
	if d > BURST and not told.rain then
		told.rain = true
		GiantView.broke:Fire("rain", home_.Position, limits().rain)
	end
	-- 발밑에 금화 더미가 솟는다
	if #goldPile == 0 then
		for _ = 1, 4 do
			table.insert(goldPile, take("Egg", "GiantPile", Vector3.one, Theme.Gold, FOIL))
		end
	end
	local grow = smooth((d - BURST) / 2) * (1 - smooth((d - 15) / 2))
	for index, part in goldPile do
		local wide = ({ 130, 84, 92, 52 })[index] * math.max(0.02, grow)
		part.Size = V3(wide, wide * 0.36, wide * 0.7)
		push(part, home_ * CFrame.new(({ 0, -44, 42, 6 })[index], -2, ({ 0, 16, 12, 34 })[index]))
	end
	stepRain(dt, d)
end

local function stepChunks(dt: number)
	for index = #chunks, 1, -1 do
		local chunk = chunks[index]
		chunk.age += dt
		if chunk.age > 5 then
			retire(index)
			continue
		end
		local moving = not chunk.rest
		if moving then
			chunk.vel -= V3(0, 74 * dt, 0)
			chunk.pos += chunk.vel * dt
			if chunk.pos.Y < chunk.floor and chunk.vel.Y < 0 then
				chunk.pos = V3(chunk.pos.X, chunk.floor, chunk.pos.Z)
				if chunk.part.Size.X > 12 and chunk.vel.Y < -40 then
					emit(chunk.pos, 4, 9)
				end
				if chunk.vel.Y > -26 then
					chunk.rest = true
				else
					chunk.vel = V3(chunk.vel.X * 0.45, -chunk.vel.Y * 0.24, chunk.vel.Z * 0.45)
					chunk.spin *= 0.4
				end
			end
			-- 사람이 선 곳까지는 굴러오지 않는다
			local front = Layout.Giant.targetZ + 48
			if chunk.pos.Z > front then
				chunk.pos = V3(chunk.pos.X, chunk.pos.Y, front)
				chunk.vel *= V3(1, 1, 0)
			end
			chunk.turn = CFrame.fromAxisAngle(chunk.axis, chunk.spin * dt) * chunk.turn
		end
		local sink = math.max(0, chunk.age - 4.2) * 24
		-- 작은 조각은 떠난 뒤 번갈아 옮긴다. 누운 것은 가라앉을 때까지 그대로 둔다.
		local big = math.max(chunk.part.Size.Y, chunk.part.Size.Z) > 18
		if (moving and (big or chunk.rest or chunk.age <= dt or myTurn(index))) or sink > 0 then
			push(chunk.part, CFrame.new(chunk.pos - V3(0, sink, 0)) * chunk.turn)
		end
	end
end

local function stepBody(s: State, dt: number)
	local t = now() - s.startsAt
	local goal: any = wanted(s, t)
	local values: any = pose
	-- 일어서기와 걸어 나가기는 정해진 대로, 나머지 몸짓은 부드럽게 따라간다.
	local rate = if t < 0.5 or s.result ~= "fight" then 1 else math.min(1, dt * 7)
	if s.result == "leave" or s.result == "down" then
		rate = math.min(1, dt * 12)
	end
	for key, value in goal do
		values[key] += (value - values[key]) * rate
	end
	if t < 0 then
		pose.lift = goal.lift
	end
	if s.result ~= "down" then
		thick += (SKINS[layer].thick - thick) * math.min(1, dt * 3)
		headSize += (SKINS[layer].head - headSize) * math.min(1, dt * 3)
	end
	if layer == GiantView.LAYERS and s.result ~= "down" and (stagger < 0.7 or plump ~= 1) then
		-- 껍질을 깨고 퐁 부풀어 나온다
		local k = math.min(1, stagger / 0.6)
		puff(if k >= 1 then 1 elseif ClientState.reduced() then 0.6 + 0.4 * smooth(k) else 1 - 0.45 * (1 - k) ^ 2 * math.cos(k * 7))
	end
	setBones()
	for _, list in { outer, inner } :: { { [number]: Shown } } do
		for _, item in list do
			push(item.part, bones[item.bone] * item.at)
		end
	end
	for index, item in trim do
		if t < 0.5 or myTurn(index) then
			push(item.part, bones[item.bone] * item.at)
		end
	end
	stepFace(dt)
	if next(faceParts) then
		placeFace(true)
	end
	-- 구름은 거인이 일어선 뒤 허리를 천천히 돈다
	local up = smooth((t + 6) / 8) * (if s.result == "fight" then 1 else math.max(0, 1 - (now() - s.resultAt) / 1.5))
	for index, cloud in clouds do
		local drift = if ClientState.reduced() then 0 else 0.07 * math.sin(clock * 0.16 + index)
		local angle = cloud.angle + drift
		cloud.part.Transparency = 1 - 0.86 * up
		if not myTurn(index) then
			continue
		end
		push(
			cloud.part,
			if up > 0.01
				then base() * CFrame.new(
					math.sin(angle) * cloud.far,
					cloud.y + 2 * math.sin(clock * 0.3 + index),
					math.cos(angle) * cloud.far * 0.72
				)
				else DebrisPool.PARK
		)
	end

	-- 발소리: 일어서는 동안 4초마다, 마지막에는 더 자주. 걸어 나갈 때는 걸음마다.
	local leaving = s.result == "leave" and now() - s.resultAt > 4 and now() - s.resultAt < GiantView.LEAVE_SECONDS
	if t < 0 or leaving then
		local gap = if leaving then 0.93 elseif t < -12 then 4 else 1.3
		if clock - stepAt >= gap then
			stepAt = clock
			shake(if t < -12 then 0.3 else 0.6)
			for side = -1, 1 do
				emit(bones.root.Position * V3(1, 0, 1) + V3(side * 46, 4, 26), 6, 10)
			end
			GiantView.broke:Fire("step", bones.root.Position, 1)
		end
	elseif not told.rise and t < 2 then
		told.rise = true
		shake(1)
		ring(rgb(255, 236, 190))
		GiantView.broke:Fire("rise", bones.head.Position, 1)
	end
	if s.result == "leave" and not told.leave then
		told.leave = true
		dropBoxes()
		GiantView.broke:Fire("leave", bones.head.Position, 1)
	end
	if s.storm and not lastStorm then
		ring(rgb(255, 200, 255))
		GiantView.broke:Fire("storm", bones.head.Position, 1)
	end
	lastStorm = s.storm
end

local function stepWave(dt: number)
	local part = wave
	if not part or waveAge == math.huge then
		return
	end
	waveAge += dt
	local k = waveAge / 0.9
	if k >= 1 then
		waveAge = math.huge
		push(part, DebrisPool.PARK)
		return
	end
	local wide = 60 + 190 * (1 - (1 - k) * (1 - k))
	part.Size = V3(0.6, wide, wide)
	part.Transparency = 0.66 + 0.34 * k
	push(part, base() * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.pi / 2))
end

-- 다 끝나서 더 그릴 것이 없는가
local function over(s: State): boolean
	local d = now() - s.resultAt
	return (s.result == "down" and d > 18) or (s.result == "leave" and d > GiantView.LEAVE_SECONDS)
end

function GiantView.step(dt: number)
	clock += dt
	turns += 1
	local cap = limits()
	dustBudget = math.min(cap.dust * 0.5, dustBudget + cap.dust * dt)
	local s = state
	local position = rootPosition()
	stepPeek(dt, s, position)

	local here = position ~= nil and Layout.inGiant(position.X, position.Z)
	local wantBody = s ~= nil and here and now() > s.startsAt - GiantView.WARN_SECONDS and not over(s)
	if active and not wantBody then
		clearAll()
	end
	if s and wantBody then
		if not active then
			enter(s)
		end
		stagger += dt
		hurt = math.max(0, hurt - dt * 2.5)
		if s.result == "fight" then
			catchUp(s)
		end
		stepBody(s, dt)
		if s.result == "down" then
			stepDown(s, dt)
		end
		stepBolts(dt, s)
		stepChunks(dt)
		stepWave(dt)
	end
	setSky(
		if not here
			then nil
			elseif s and s.result == "down" and not over(s) then "rain"
			elseif s and s.storm and s.result == "fight" then "storm"
			else "fight",
		position
	)
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
		table.clear(moveAt)
	end
end

-- 서버가 아는 거인. 0.25초마다 불러도 된다. 없으면 nil.
function GiantView.set(next_: State?)
	local was = state
	if active and (not next_ or not was or was.id ~= next_.id or next_.gone < was.gone) then
		clearAll()
	end
	state = next_
end

-- 지난 0.25초 동안 남들이 맞힌 수. 그만큼(한도까지) 남의 화살이 날아가 꽂힌다.
function GiantView.pulse(hits: number)
	pulseLeft = math.clamp(hits, 0, math.ceil(limits().crowd * 0.25) + 2)
end

-- 내 화살이 거인에 닿았다. 다음에 떨어질 조각은 여기서 가장 가까운 것이다.
function GiantView.hit(point: Vector3)
	if not active then
		return
	end
	lastHit = point
	hurt = math.min(1, hurt + 0.25)
	local skin = SKINS[layer]
	DebrisPool.shower(point, 1, 1.6, skin.colors[math.random(#skin.colors)], skin.materials[1], 22)
end

-- 자동 조준이 겨누는 점. 가슴과 머리 사이. spread 는 0~1.
function GiantView.aimPoint(spread: number): Vector3
	local area = Layout.Giant
	return V3(area.x + (math.random() * 2 - 1) * 30 * spread, 92 + (math.random() * 2 - 1) * 30 * spread, area.targetZ + 26)
end

-- 지금 그리고 있는 수(시험과 지표용)
function GiantView.stats(): {
	active: boolean,
	layer: number,
	outer: number,
	body: number,
	fly: number,
	bolts: number,
	rain: number,
	peek: number,
	made: number,
	gone: number,
}
	local function size(list: { [any]: any }): number
		local count = 0
		for _key in list do
			count += 1
		end
		return count
	end
	local arrows = 0
	for _, bolt in bolts do
		arrows += if bolt.tip then 2 else 1
	end
	return {
		active = active,
		layer = layer,
		outer = size(outer),
		body = size(outer) + size(inner) + #trim + size(faceParts) + #clouds + #goldPile + (if waveAge < math.huge then 1 else 0),
		fly = #chunks,
		bolts = arrows,
		rain = #drops,
		peek = #peek,
		made = #GiantView.folder():GetChildren(),
		gone = goneShown,
	}
end

function GiantView.start()
	RunService.RenderStepped:Connect(GiantView.step)
	InputMode.changed:Connect(function()
		if active then
			clearAll() -- 한도가 바뀌었으니 다음 프레임에 다시 세운다
		end
	end)
end

return GiantView
