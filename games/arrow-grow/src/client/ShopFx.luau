--!strict
-- 상점 꾸미기의 그림: 큰 한 방의 불꽃 모양, 활 모양, 발자국, 망토 무늬, 진열대.
-- 누가 무엇을 입었는지는 Look.of(player, slot) 하나로 안다(입어 보는 중인 것도 여기에 나온다).
--   거의 모두 빛줄기(Beam)로 그린다. 파트를 쓰는 것은 진열대의 화살 셋뿐이라, 놀이로 얻은 모습(Gear)의 파트 몫을 빼앗지 않는다.
--   색은 놀이로 얻은 것에서 가져온다: 활은 지금 활대의 색, 망토는 빛의 단계의 천, 불꽃은 받은 색. 더 많이 논 사람이 입으면 더 곱다.
--   벗으면 만든 것을 모두 없앤다. 남의 것은 가까운 몇 사람만 그린다.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Shop = require(Shared:WaitForChild("Shop"))

local Aura = require(script.Parent:WaitForChild("Aura"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Gear = require(script.Parent:WaitForChild("Gear"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Look = require(script.Parent:WaitForChild("Look"))
local RareFx = require(script.Parent:WaitForChild("RareFx"))
local Rebirth = require(script.Parent:WaitForChild("Rebirth"))

local ShopFx = {}

ShopFx.OTHERS = { desktop = 6, touch = 2 } -- 나 말고 몇 사람까지 그리는가

local RANGE = 110
local CHECK = 0.25
local WHITE = Color3.new(1, 1, 1)
local FAR = CFrame.new(0, -60, 0)

local clock = 0
local timer = 0

----------------------------------------------------------------------------------------------------
-- 빛줄기

-- 그 자리에서 dir 쪽을 보는 이음매. 빛줄기는 이음매의 X 쪽으로 나와서 휜다.
local function joint(at: Vector3, dir: Vector3): CFrame
	local x = dir.Unit
	local other = if math.abs(x.Z) > 0.9 then Vector3.yAxis else Vector3.zAxis
	local y = other:Cross(x).Unit
	return CFrame.fromMatrix(at, x, y)
end

type Line = { beam: Beam, a: Attachment, b: Attachment }

local function newLine(host: BasePart, glow: number): Line
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Name, b.Name = "ShopA", "ShopB"
	a.Parent, b.Parent = host, host
	local beam = Instance.new("Beam")
	beam.Name = "ShopBeam"
	beam.Attachment0, beam.Attachment1 = a, b
	beam.FaceCamera = true
	beam.Segments = 1
	beam.CurveSize0, beam.CurveSize1 = 0, 0
	beam.LightEmission = glow
	beam.LightInfluence = 1 - glow
	beam.Transparency = NumberSequence.new(0)
	beam.Parent = host
	return { beam = beam, a = a, b = b }
end

-- 두 점을 곧게 잇는다. 굵기는 wide 에서 tip 으로.
local function lay(line: Line, from: Vector3, to: Vector3, wide: number, tip: number)
	line.a.CFrame, line.b.CFrame = CFrame.new(from), CFrame.new(to)
	line.beam.Width0, line.beam.Width1 = wide, tip
end

local function tint(line: Line, from: Color3, to: Color3)
	line.beam.Color = ColorSequence.new(from, to)
end

local function fade(line: Line, clear: number)
	line.beam.Transparency = NumberSequence.new(clear)
end

local function wipe(lines: { Line })
	for _, line in lines do
		line.beam:Destroy()
		line.a:Destroy()
		line.b:Destroy()
	end
	table.clear(lines)
end

-- 두 가닥으로 된 마름모(가운데가 넓다). 작은 별과 꽃잎에 쓴다.
local function diamond(lines: { Line }, first: number, from: Vector3, to: Vector3, wide: number, belly: number)
	local middle = from:Lerp(to, belly)
	lay(lines[first], from, middle, wide * 0.12, wide)
	lay(lines[first + 1], middle, to, wide, 0)
end

-- 세상에 서 있는 그림(불꽃과 발자국)이 매달릴, 보이지 않는 파트 하나. 모두가 함께 쓴다.
local anchor: Part? = nil
local function ground(): Part
	local current = anchor
	if current and current.Parent then
		return current
	end
	local made = DebrisPool.newPart("ShopAnchor")
	made.Size = Vector3.one * 0.2
	made.Transparency = 1
	made.CFrame = CFrame.identity
	made.Parent = Aura.folder()
	anchor = made
	return made
end

----------------------------------------------------------------------------------------------------
-- 큰 한 방의 불꽃 모양. 가운데는 비워 두어 보스가 보인다. 한 번 퍼지고 한 번 사라진다(깜박이지 않는다).

local BLAST_SECONDS = 0.85
local BLASTS = 3 -- 한꺼번에 보이는 수
local BLAST_GAP = 0.34 -- 번쩍임이 1초에 세 번을 넘지 않게

type Blast = { star: boolean, lines: { Line }, base: CFrame, age: number, reach: number }
local blasts: { Blast } = {}
local blastAt = -math.huge

local function onRing(base: CFrame, angle: number, radius: number): Vector3
	return base * Vector3.new(math.sin(angle) * radius, math.cos(angle) * radius, 0)
end

local FRONT = 7 -- 맞은 자리에서 내 쪽으로 이만큼 앞에 편다. 몸통에 파묻히면 모양이 끊겨 보인다
local PETALS = 5
local BLOOM_LINES = PETALS * 2 + 2 -- 꽃잎 테두리, 꽃잎 결, 가운데 동그라미

local function drawBlast(blast: Blast)
	local calm = ClientState.reduced()
	local t = math.clamp(blast.age / BLAST_SECONDS, 0, 1)
	local grown = if calm then 0.8 else 0.3 + 0.7 * (1 - (1 - t) ^ 3)
	local reach = blast.reach * grown
	local base = blast.base
	if blast.star then
		for index = 0, 4 do
			local turn = index / 5 * math.pi * 2
			local half = math.pi / 5
			local tip, left, right =
				onRing(base, turn, reach), onRing(base, turn - half, reach * 0.45), onRing(base, turn + half, reach * 0.45)
			lay(blast.lines[index * 3 + 1], left, tip, reach * 0.13, reach * 0.04)
			lay(blast.lines[index * 3 + 2], right, tip, reach * 0.13, reach * 0.04)
			-- 뿔 끝에서 바깥으로 뻗는 빛살
			lay(blast.lines[index * 3 + 3], onRing(base, turn, reach * 1.06), onRing(base, turn, reach * 1.32), reach * 0.1, 0)
		end
	else
		-- 꽃잎 다섯. 골에서 골로 이어지는 굵은 테두리 하나씩이라, 이어서 보면 꽃 한 송이의 윤곽이 된다.
		local half = math.pi / PETALS
		for index = 0, PETALS - 1 do
			local turn = index / PETALS * math.pi * 2
			local edge = blast.lines[index * 2 + 1]
			local left, right = turn - math.pi / 6, turn + math.pi / 6
			edge.a.CFrame = joint(onRing(base, turn - half, reach * 0.5), onRing(base, left, 1) - base.Position)
			edge.b.CFrame = joint(onRing(base, turn + half, reach * 0.5), base.Position - onRing(base, right, 1))
			edge.beam.CurveSize0, edge.beam.CurveSize1 = reach * 0.85, reach * 0.85
			edge.beam.Width0, edge.beam.Width1 = reach * 0.1, reach * 0.1
			lay(blast.lines[index * 2 + 2], onRing(base, turn, reach * 0.34), onRing(base, turn, reach * 0.66), reach * 0.03, reach * 0.1)
		end
		for side = 1, 2 do
			local way = if side == 1 then 1 else -1
			local ring = blast.lines[PETALS * 2 + side]
			local up, across = onRing(base, 0, 1) - base.Position, onRing(base, math.pi / 2, 1) - base.Position
			local round = reach * 0.2
			ring.a.CFrame, ring.b.CFrame = joint(base.Position + up * round, across * way), joint(base.Position - up * round, across * -way)
			ring.beam.CurveSize0, ring.beam.CurveSize1 = round * 4 / 3, round * 4 / 3
			ring.beam.Width0, ring.beam.Width1 = reach * 0.08, reach * 0.08
		end
	end
	local clear = (if calm then 0.5 else 0.15) + (if calm then 0.5 else 0.85) * math.clamp((t - 0.3) / 0.7, 0, 1)
	for _, line in blast.lines do
		fade(line, clear)
	end
end

-- 큰 한 방이 point 에 닿았다. id 는 "blast_flower" 따위, outer 와 inner 는 놀이로 얻은 불꽃 색(없으면 흰빛), size 는 퍼지는 크기(스터드).
function ShopFx.blast(point: Vector3, id: string, outer: Color3, inner: Color3, size: number)
	if (id ~= "blast_flower" and id ~= "blast_star") or Rebirth.active() or #blasts >= BLASTS or clock - blastAt < BLAST_GAP then
		return
	end
	blastAt = clock
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else point + Vector3.new(0, 0, 40)
	if (eye - point).Magnitude < 0.1 then
		return
	end
	local star = id == "blast_star"
	local blast: Blast = {
		star = star,
		lines = {},
		base = CFrame.lookAt(point, eye) * CFrame.new(0, 0, -math.min(FRONT, (eye - point).Magnitude / 2)),
		age = 0,
		reach = size / 2,
	}
	local host = ground()
	for index = 1, if star then 15 else BLOOM_LINES do
		local line = newLine(host, 0.6)
		if star then
			tint(line, if index % 3 == 0 then outer else inner, outer)
		else
			-- 테두리는 제 색, 꽃잎 결과 가운데는 밝은 색
			local edge = index <= PETALS * 2 and index % 2 == 1
			line.beam.Segments = if index > PETALS * 2 then 10 elseif edge then 16 else 1
			tint(line, if edge then outer else inner, if edge then outer else inner)
		end
		table.insert(blast.lines, line)
	end
	drawBlast(blast)
	table.insert(blasts, blast)
end

local function stepBlasts(dt: number)
	for index = #blasts, 1, -1 do
		local blast = blasts[index]
		blast.age += dt
		if blast.age >= BLAST_SECONDS or Rebirth.active() then
			wipe(blast.lines)
			table.remove(blasts, index)
		else
			drawBlast(blast)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 몸에 붙는 것. 자리마다 한 벌이고, 바뀌면 통째로 없애고 다시 만든다.

type Worn = {
	key: string,
	host: BasePart, -- 이것이 사라지거나 바뀌면 다시 만든다
	lines: { Line },
	parts: { Part },
	step: ((dt: number) -> ())?,
	check: (() -> ())?, -- 0.25초마다
}
type Dress = { [string]: Worn }
local dresses: { [Player]: Dress } = {}

local function strip(worn: Worn)
	wipe(worn.lines)
	for _, part in worn.parts do
		part:Destroy()
	end
	table.clear(worn.parts)
end

local function takeOff(player: Player, slot: string)
	local dress = dresses[player]
	local worn = dress and dress[slot]
	if worn then
		strip(worn)
		dress[slot] = nil
	end
end

local function undress(player: Player)
	local dress = dresses[player]
	if dress then
		for _, worn in dress do
			strip(worn)
		end
		dresses[player] = nil
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- 활: 지금 활대의 색을 그대로 입는다. 재질 활을 들었으면 그 재질의 색이 된다.
-- 등 뒤에서 보면 활은 세로줄 하나라, 모양은 옆으로 펼쳐야 보인다.
local function wearBow(worn: Worn, player: Player, id: string)
	local tool = worn.host.Parent :: Instance
	local long = Gear.bow(Gear.levelOf(player)).long
	local function limb(name: string): BasePart?
		local part = tool:FindFirstChild(name)
		return if part and part:IsA("BasePart") then part else nil
	end
	if id == "bow_wing" then
		-- 활대 위쪽에서 양옆으로 펼친 깃 셋씩. 바깥 깃일수록 길다.
		local FEATHERS = { { 0.75, 1.1, 1.95 }, { 0.5, 1.3, 1.3 }, { 0.25, 1.1, 0.7 } } -- 뿌리 높이, 끝의 옆, 끝의 높이
		for _, side in { -1, 1 } do
			for _, spot in FEATHERS do
				local line = newLine(worn.host, 0)
				local from, to = Vector3.new(side * 0.06, spot[1] * long, 0.15), Vector3.new(side * spot[2], spot[3] * long, 0.5)
				line.a.CFrame = joint(from, Vector3.new(side, 0.1, 0))
				line.b.CFrame = joint(to, Vector3.new(side * 0.25, 1, 0))
				line.beam.CurveSize0, line.beam.CurveSize1 = 0.55, 0.5
				line.beam.Segments = 6
				line.beam.Width0, line.beam.Width1 = 0.46, 0.1
				table.insert(worn.lines, line)
			end
		end
	else
		-- 위아래 끝은 뾰족하고 가운데가 두툼한 초승달
		for _, side in { 1, -1 } do
			for layer = 1, 2 do
				local line = newLine(worn.host, 0)
				local out = if layer == 1 then 0.95 else 1.2
				line.a.CFrame = joint(Vector3.new(0, side * 2.45 * long, 0.7), Vector3.new(1, side * -0.35, -0.2))
				line.b.CFrame = joint(Vector3.new(out, 0, 0), Vector3.new(0, -side, 0))
				line.beam.CurveSize0, line.beam.CurveSize1 = 0.9, 1.5 * long
				line.beam.Segments = 10
				line.beam.Width0, line.beam.Width1 = if layer == 1 then 0.04 else 0.02, if layer == 1 then 0.62 else 0.13
				table.insert(worn.lines, line)
			end
		end
	end
	local painted = ""
	worn.check = function()
		local stem, tip = limb("UpperLimb"), limb("UpperTip")
		if not stem or not tip then
			return
		end
		local sign = tostring(stem.Color) .. tostring(tip.Color) .. stem.Material.Name
		if sign == painted then
			return
		end
		painted = sign
		local glow = if stem.Material == Enum.Material.Neon then 0.6 else 0.1
		for index, line in worn.lines do
			line.beam.LightEmission, line.beam.LightInfluence = glow, 1 - glow
			if id == "bow_wing" then
				tint(line, stem.Color, tip.Color:Lerp(WHITE, 0.35))
			elseif index % 2 == 1 then
				tint(line, tip.Color, stem.Color)
			else
				tint(line, tip.Color, tip.Color:Lerp(WHITE, 0.5)) -- 바깥 테두리의 밝은 선
			end
		end
	end
end

-- 망토 무늬. 천의 색을 밝게 한 것이라 빛의 단계가 오르면 무늬의 색도 바뀐다.
-- 별자리의 점은 { 옆(-0.5~0.5), 위에서부터의 깊이(0~1), 크기 }. 실제 별자리도, 남의 표식도 아닌 우리 모양이다.
local SKY = { { -0.34, 0.16, 0.3 }, { 0.36, 0.24, 0.42 }, { 0.3, 0.6, 0.26 }, { 0.02, 0.86, 0.46 }, { -0.36, 0.64, 0.28 } }
local LINKS = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 } }
-- 물결의 { 깊이(0~1), 굵기 }. 화살통과 날개가 가리는 가운데를 피해 위와 아래에 둔다.
local WAVES = { { 0.14, 0.1 }, { 0.25, 0.04 }, { 0.62, 0.05 }, { 0.75, 0.12 }, { 0.89, 0.05 } }

local function wearCape(worn: Worn, id: string)
	local cape = worn.host
	local wide, long = cape.Size.X, cape.Size.Y
	local face = cape.Size.Z / 2 + 0.05
	local pale = cape.Color:Lerp(WHITE, 0.72)
	if id == "cape_wave" then
		for _, wave in WAVES do
			local line = newLine(cape, 0.1)
			local thick = wave[2] >= 0.1
			line.beam.Segments = 12
			line.beam.Width0 = wave[2] * long
			line.beam.Width1 = line.beam.Width0
			tint(line, if thick then pale else WHITE, if thick then cape.Color:Lerp(WHITE, 0.45) else pale)
			table.insert(worn.lines, line)
		end
		local function flow()
			local time = if ClientState.reduced() then 0.6 else clock
			for index, line in worn.lines do
				local y = long * (0.5 - WAVES[index][1])
				local slope = 0.75 + 0.3 * math.sin(time * 1.7 + index * 0.35)
				local dir = Vector3.new(1, slope, 0)
				line.a.CFrame = joint(Vector3.new(-wide * 0.48, y, face), dir)
				line.b.CFrame = joint(Vector3.new(wide * 0.48, y, face), dir)
				line.beam.CurveSize0, line.beam.CurveSize1 = wide * 0.62, wide * 0.62
			end
		end
		worn.step = flow
		flow()
		return
	end
	local function at(star: { number }): Vector3
		return Vector3.new(star[1] * wide, long * (0.5 - star[2]), face)
	end
	for _, link in LINKS do
		local line = newLine(cape, 0.2)
		lay(line, at(SKY[link[1]]), at(SKY[link[2]]), 0.06, 0.06)
		tint(line, pale, pale)
		fade(line, 0.25)
		table.insert(worn.lines, line)
	end
	local lift = Vector3.new(0, 0, 0.03)
	local shining: { { line: Line, star: number } } = {}
	for index, star in SKY do
		local middle, size = at(star) + lift, star[3] * math.clamp(long / 2.2, 0.75, 1.2)
		if star[3] > 0.4 then
			-- 큰 별은 다섯 뿔
			for ray = 0, 4 do
				local angle = ray / 5 * math.pi * 2
				local line = newLine(cape, 0.4)
				lay(line, middle, middle + Vector3.new(math.sin(angle), math.cos(angle), 0) * size, size * 0.62, 0)
				table.insert(shining, { line = line, star = index })
			end
		else
			-- 작은 별은 마름모
			for _, side in { 1, -1 } do
				local line = newLine(cape, 0.4)
				lay(line, middle, middle + Vector3.new(0, side * size, 0), size * 1.1, 0)
				table.insert(shining, { line = line, star = index })
			end
		end
	end
	for _, item in shining do
		tint(item.line, WHITE, pale)
		table.insert(worn.lines, item.line)
	end
	worn.step = function()
		for _, item in shining do
			-- 별마다 따로, 아주 천천히 숨 쉰다(4초에 한 번)
			fade(item.line, if ClientState.reduced() then 0 else 0.2 + 0.2 * math.sin(clock * 1.6 + item.star * 1.9))
		end
	end
end

-- 진열대: 놀이로 얻은 화살 셋이 머리 뒤에 부채꼴로 뜬다. 가장 귀한 것이 가운데다.
-- 셋은 길이와 기울기가 같다. 몸통이 화살 모양이 아닌 것(물고기, 벽돌, 별똥별)은 그 몸통을 촉으로 단 화살로 보인다.
local FAN = { 0, -0.42, 0.42 } -- 가운데, 왼쪽, 오른쪽의 기울기
local PIVOT, SPREAD = -0.2, 1.6 -- 부채의 밑점 높이와 화살 가운데까지의 길이. 등의 날개와 망토보다 위다.
local TROPHY = 1.55 -- 화살 하나의 길이
local HEAD = 0.78 -- 촉으로 단 몸통의 길이

-- 가장 긴 쪽이 위로, 다음으로 긴 쪽이 옆으로 가게 세운다. 넓은 것도 판처럼 가로로 눕지 않는다.
local function upright(size: Vector3): CFrame
	local x, y, z = size.X, size.Y, size.Z
	local up, side = Vector3.yAxis, Vector3.xAxis
	local right: Vector3, top: Vector3
	if x >= y and x >= z then
		right = up
		top = if y >= z then side else side:Cross(up)
	elseif y >= z then
		top = up
		right = if x >= z then side else up:Cross(side)
	else
		right = if x >= y then side else side:Cross(up)
		top = if x >= y then up:Cross(side) else side
	end
	return CFrame.fromMatrix(Vector3.zero, right, top)
end

local function wearStand(worn: Worn, text: string)
	local torso = worn.host
	local unit = math.clamp(torso.Size.X / 2, 0.5, 1.6)
	local depth = torso.Size.Z / 2 + 1.05 * unit
	local long = TROPHY * unit
	local character = torso.Parent :: Instance
	local spots: { { weld: Weld, frame: CFrame, set: CFrame } } = {}
	local silver, dim = Color3.fromRGB(226, 230, 240), Color3.fromRGB(176, 184, 204)
	for index, trophy in Shop.readTrophies(text) do
		local lean = FAN[index]
		local pieces = Bodies.small(trophy.arrow)
		local main, second = pieces[1], pieces[2]
		local size = main.size
		local most = math.max(size.X, size.Y, size.Z)
		local slim = second ~= nil and second.cf.Position.Z < -0.3 -- 촉이 앞에 달린 진짜 화살
		local cube = most - math.min(size.X, size.Y, size.Z) < 0.01
		local part = DebrisPool.newPart("Trophy")
		local scale = (if slim then long * 0.8 elseif cube then HEAD * 0.64 * unit else HEAD * unit) / most
		Bodies.paint(part, main, scale, 1)
		if trophy.rare > 0 then
			RareFx.wear(part, main, scale, trophy.rare, 2) -- 그 빛의 가장 밝은 색
		end
		if slim then
			part.Size = Vector3.new(math.max(part.Size.X, 0.15 * unit), math.max(part.Size.Y, 0.15 * unit), part.Size.Z) -- 가는 화살대도 멀리서 보이게
		end
		part.Anchored, part.Massless = false, true
		-- 화살의 좌표: 가운데가 0, 위가 촉
		local set = CFrame.new(0, if slim then -long * 0.1 else (long - HEAD * unit) / 2, 0)
			* (if cube then main.cf.Rotation else upright(size))
		local frame = CFrame.new(math.sin(lean) * SPREAD * unit, (PIVOT + math.cos(lean) * SPREAD) * unit, depth)
			* CFrame.Angles(0, 0, -lean)
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1 = torso, part
		weld.C0 = frame * set
		weld.Parent = part
		part.CFrame = torso.CFrame * weld.C0
		part.Parent = character
		worn.parts[index] = part
		spots[index] = { weld = weld, frame = frame, set = set }

		local function stroke(x0: number, y0: number, x1: number, y1: number, wide: number, tip: number, color: Color3, glow: number): Line
			local line = newLine(part, glow)
			local function here(x: number, y: number): Vector3
				return set:PointToObjectSpace(Vector3.new(x * unit, y * unit, 0))
			end
			lay(line, here(x0, y0), here(x1, y1), wide * unit, tip * unit)
			tint(line, color, color)
			table.insert(worn.lines, line)
			return line
		end
		local top = TROPHY / 2
		local rare = if trophy.rare > 0 then RareFx.COLORS[trophy.rare] else nil
		if slim then
			stroke(0, top - 0.5, 0, top, 0.52, 0, second.color, 0.1)
		else
			stroke(0, -top, 0, top - HEAD * 0.8, 0.17, 0.17, if second then second.color else silver, 0.1)
		end
		for _, side in { -1, 1 } do
			stroke(side * 0.03, -top + 0.34, side * 0.19, -top, 0.1, 0.18, rare or silver, 0.1) -- 깃
		end
		if rare then
			-- 별난 화살은 제 빛을 두른다: 뒤의 여린 마름모 빛과 촉 끝의 반짝임
			for _, half in { -1, 1 } do
				local glow = stroke(0, 0.15, 0, half * (top + 0.05), 0.5, 0, rare, 0.7)
				glow.beam.ZOffset = -0.6
				fade(glow, 0.66)
			end
			for _, way in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				stroke(0, top, way[1] * 0.2, top + way[2] * 0.2, 0.18, 0, WHITE, 0.7)
			end
		end
	end
	-- 셋을 받치는 가는 호
	for _, side in { -1, 1 } do
		local line = newLine(torso, 0.1)
		line.a.CFrame = joint(Vector3.new(0, 0.66 * unit, depth), Vector3.new(side, 0, 0))
		line.b.CFrame = joint(Vector3.new(side * 0.78 * unit, 0.42 * unit, depth), Vector3.new(side * 0.8, -0.6, 0))
		line.beam.CurveSize0, line.beam.CurveSize1 = 0.25 * unit, 0.25 * unit
		line.beam.Segments = 6
		line.beam.Width0, line.beam.Width1 = 0.09 * unit, 0.05 * unit
		tint(line, silver, dim)
		table.insert(worn.lines, line)
	end
	worn.step = function()
		-- 셋이 함께 천천히 떠오르내린다. 따로 움직이면 줄이 흐트러진다.
		local bob = if ClientState.reduced() then 0 else 0.05 * math.sin(clock * 1.5)
		for _, spot in spots do
			spot.weld.C0 = CFrame.new(0, bob, 0) * spot.frame * spot.set
		end
	end
end

-- 꽃잎 발자국: 걸은 자리에 다섯 잎 꽃이 피었다 진다. 서 있으면 이따금 둘레에 핀다. 빛의 무늬보다 낮게 깔고 그 밖에 놓는다.
local LEAVES = 5
local BLOOM_SECONDS = 2.6
local BLOOM_GAP = 2.4
local BLOOM_WAIT = 0.9
local LILAC, CREAM = Color3.fromRGB(196, 150, 244), Color3.fromRGB(255, 250, 255)
type Bloom = { age: number, at: CFrame, size: number }

local function wearFloor(worn: Worn, player: Player)
	local mine = player == Players.LocalPlayer
	local count = if not mine then 3 elseif InputMode.get() == "touch" then 4 else 6
	local blooms: { Bloom } = {}
	for index = 1, count do
		for leaf = 1, LEAVES * 2 do
			local line = newLine(worn.host, 0.15)
			if leaf % 2 == 1 then
				tint(line, CREAM, LILAC:Lerp(CREAM, 0.35))
			else
				tint(line, LILAC:Lerp(CREAM, 0.35), LILAC)
			end
			line.beam.Enabled = false
			table.insert(worn.lines, line)
		end
		blooms[index] = { age = math.huge, at = FAR, size = 1 }
	end
	local root = rootOf(player)
	local last = if root then root.Position else Vector3.zero
	local turn, rest = 0, 0
	local function open(x: number, z: number)
		turn += 1
		local bloom = blooms[turn % count + 1]
		bloom.age = 0
		bloom.at = CFrame.new(x, 0.44, z) * CFrame.Angles(0, turn * 1.1, 0)
		bloom.size = 0.95 + 0.2 * (turn % 3)
	end
	worn.step = function(dt: number)
		local now = rootOf(player)
		if not now then
			return
		end
		local here = now.Position
		local way = Vector3.new(here.X - last.X, 0, here.Z - last.Z)
		rest += dt
		if way.Magnitude > 20 then
			last = here
		elseif way.Magnitude > BLOOM_GAP then
			last, rest = here, 0
			if here.Y < 4.3 then
				-- 발자국 바깥쪽에 번갈아 핀다
				local side = CFrame.lookAt(here, here + way) * CFrame.new(if turn % 2 == 0 then 1.3 else -1.3, 0, 1)
				open(side.X, side.Z)
			end
		elseif rest > BLOOM_WAIT and here.Y < 4.3 then
			rest = 0
			local mark = player:GetAttribute("FloorMark")
			local far = if type(mark) == "number" and mark > 0 then 6.4 else 2.9
			local angle = turn * 2.4
			open(here.X + math.sin(angle) * far, here.Z + math.cos(angle) * far)
		end
		local calm = ClientState.reduced()
		for index, bloom in blooms do
			if bloom.age == math.huge then
				continue
			end
			bloom.age += dt
			local done = bloom.age >= BLOOM_SECONDS
			local open01 = if calm then 1 else 1 - (1 - math.clamp(bloom.age / 0.35, 0, 1)) ^ 2
			local clear = math.clamp((bloom.age - 1.2) / (BLOOM_SECONDS - 1.2), 0, 1)
			for leaf = 1, LEAVES do
				local first = ((index - 1) * LEAVES + leaf - 1) * 2 + 1
				local one, two = worn.lines[first], worn.lines[first + 1]
				one.beam.Enabled, two.beam.Enabled = not done, not done
				if done then
					continue
				end
				local angle = leaf / LEAVES * math.pi * 2
				local out = bloom.at:VectorToWorldSpace(Vector3.new(math.sin(angle), 0, math.cos(angle)))
				local heart = bloom.at.Position
				local size = bloom.size * open01
				diamond(worn.lines, first, heart + out * 0.12 * size, heart + out * size, 0.62 * size, 0.6)
				fade(one, clear)
				fade(two, clear)
			end
			if done then
				bloom.age = math.huge
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 누구에게 무엇을

-- 그 자리의 그림이 매달릴 파트. 아직 없으면(몸이 덜 왔으면) 기다린다.
local function hostOf(player: Player, slot: string): BasePart?
	if slot == "floor" then
		return ground()
	end
	local character = player.Character
	if not character then
		return nil
	end
	local found: Instance? = nil
	if slot == "bow" then
		local tool = character:FindFirstChildOfClass("Tool")
		found = tool and tool:FindFirstChild("Handle")
	elseif slot == "cape" then
		local folder = character:FindFirstChild("ArrowGear")
		found = folder and folder:FindFirstChild("Cape")
	else
		found = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	end
	return if found and found:IsA("BasePart") then found else nil
end

local SLOTS = { "bow", "cape", "stand", "floor" }

local function dressUp(player: Player)
	local dress = dresses[player]
	if not dress then
		dress = {}
		dresses[player] = dress
	end
	for _, slot in SLOTS do
		local id = Look.of(player, slot)
		local host = if id ~= "" then hostOf(player, slot) else nil
		-- 아바타의 모습이 늦게 와서 몸통 크기가 바뀌면 진열대도 다시 맞춘다
		local key = if slot == "bow" then id .. Gear.levelOf(player) elseif slot == "stand" and host then id .. tostring(host.Size) else id
		local worn = dress[slot]
		if worn and (worn.key ~= key or worn.host ~= host) then
			takeOff(player, slot)
			worn = nil :: any
		end
		if not worn and host then
			local made: Worn = { key = key, host = host, lines = {}, parts = {} }
			dress[slot] = made
			if slot == "bow" then
				wearBow(made, player, id)
			elseif slot == "cape" then
				wearCape(made, id)
			elseif slot == "stand" then
				wearStand(made, id)
			else
				wearFloor(made, player)
			end
			worn = made
		end
		if worn and worn.check then
			worn.check()
		end
	end
end

local function choose()
	local me = rootOf(Players.LocalPlayer)
	local near: { { player: Player, gap: number } } = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		local gap = if player == Players.LocalPlayer then -1 elseif root and me then (root.Position - me.Position).Magnitude else math.huge
		if gap < RANGE then
			for _, slot in SLOTS do
				if gap < 0 or Look.of(player, slot) ~= "" then
					table.insert(near, { player = player, gap = gap })
					break
				end
			end
		end
	end
	table.sort(near, function(a, b): boolean
		return a.gap < b.gap
	end)
	local most = 1 + (if InputMode.get() == "touch" then ShopFx.OTHERS.touch else ShopFx.OTHERS.desktop)
	local chosen: { [Player]: boolean } = {}
	for index = 1, math.min(#near, most) do
		chosen[near[index].player] = true
		dressUp(near[index].player)
	end
	for player in dresses do
		if not chosen[player] then
			undress(player)
		end
	end
end

function ShopFx.step(dt: number)
	clock += dt
	timer -= dt
	if timer <= 0 then
		timer = CHECK
		choose()
	end
	for _, dress in dresses do
		for _, worn in dress do
			if worn.step then
				worn.step(dt)
			end
		end
	end
	stepBlasts(dt)
end

function ShopFx.start()
	RunService.RenderStepped:Connect(ShopFx.step)
	Players.PlayerRemoving:Connect(undress)
end

return ShopFx
