--!strict
-- 성문 문짝과 보스를 내 화면에만 그린다. 진행이 사람마다 다르기 때문에 서버가 아니라 여기서 만든다.
--   성문: 가로세로 칸으로 나뉘어 있고, 맞은 자리에서 가장 가까운 칸부터 떨어진다.
--   보스: 갑옷을 입고 걸어 나온다. 맞은 자리의 갑옷부터 떨어지고, 쓰러지면 온몸이 조각나 흩어진다.
--   성벽과 성 전체가 무너지는 것은 Rubble 이 맡고, 여기서 불러 준다.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Aura = require(script.Parent:WaitForChild("Aura"))
local BeyondBoss = require(script.Parent:WaitForChild("BeyondBoss"))
local BossBuilder = require(script.Parent:WaitForChild("BossBuilder"))
local BossCast = require(script.Parent:WaitForChild("BossCast"))
local CastleToy = require(script.Parent:WaitForChild("CastleToy"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Life = require(script.Parent:WaitForChild("Life"))
local Might = require(script.Parent:WaitForChild("Might"))
local Rebirth = require(script.Parent:WaitForChild("Rebirth"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local SlotSkin = require(script.Parent:WaitForChild("SlotSkin"))

local StageView = {}

-- 부서질 때마다 알린다: 종류, 성 번호, 자리, 조각 수.
-- 종류: "gate" 성문 칸, "armor" 갑옷 조각, "boss" 보스, "wall" 성벽 칸, "collapse" 성 전체
StageView.broke = Signal.new() :: Signal.Signal<string, number, Vector3, number>

local EMERGE_SECONDS = 0.7 -- 보스가 걸어 나오는 시간
local ASIDE = 60 -- 이보다 멀면 내가 쏘는 보스가 아니다
local IDLE_RANGE = 170 -- 이보다 먼 성의 보스는 가만히 둔다(보이지도 않는 것을 매 프레임 옮기지 않는다)
local FLASH_FADE = 7 -- 맞았을 때 번쩍임이 사라지는 빠르기
local FLASH_GAP = 0.5 -- 전체 번쩍임은 적어도 이만큼 띄운다(1초에 2번까지). 빛에 예민한 사람에게 위험하지 않게
local FLASH_FILL = 0.25 -- 번쩍일 때 하얗게 덮는 정도
local JOLT_FADE = 8 -- 맞은 문 조각이 움찔했다 돌아오는 빠르기
local SHAKE_GAP = 1 -- 보스가 쓰러질 때의 흔들림은 이만큼 띄운다
local SKY_CHECK = 0.5 -- 어느 성 앞인지 다시 보는 간격
local SKY_SECONDS = 1.6 -- 하늘빛이 바뀌는 시간
local BOSS_PIECES = 22 -- 보스가 쓰러질 때 튀는 조각 수
local CRACK_STRIPS = 3
local WEAK_RAYS = 7 -- 금 간 문의 갈래 수
local WEAK_GLOW = Color3.fromRGB(255, 214, 120)
local RUSH_LIFE = 2 -- 선 지 이 안에 쓰러졌으면 잇달아 잡는 중이다. 다음 보스는 걸어 나오지 않고 앞에 바로 선다
local STUDS = 5 -- 쇠띠 하나에 박힌 징
local DROP_SECONDS = 0.12 -- 그때 위에서 뛰어내리는 시간
local LAST_SHARE = 0.25 -- 체력이 이 아래면 마지막 숨
local LONG_LIFE = 3 -- 이보다 오래 버틴 보스만 굳었다가 쓰러지는 모습을 보인다
local HOLD_SECONDS = 0.08 -- 굳는 시간
local TOPPLE_SECONDS = 0.34 -- 쓰러지는 시간
local DREAD_RISE = 0.12 -- 놀라는 데 걸리는 시간
local DREAD_FADE = 0.08 -- 맞은 뒤 얼굴이 돌아오는 시간
local DREAD_LATE = 0.2 -- 결과가 이만큼 늦게 와도 놀란 채 기다린다
local DREAD_AGE = 0.6 -- 선 지 이만큼 안 된 보스는 놀라지 않는다. 한 발에 쓰러지는 때에는 바로 무너지는 편이 낫다
local DIZZY_SECONDS = 1.2 -- 살아남은 보스의 머리 위를 별이 도는 시간
local DIZZY_STARS = 3

type Cell = { part: Part, home: CFrame, cracked: boolean }

-- 놀라면 바뀌는 조각과 그 처음 크기. 놀라는 동안만 있는 입은 extra 다
type Face = { what: BossCast.Scare, size: Vector3, extra: boolean? }
type Faces = { [Part]: Face }

type Corpse = {
	model: Model,
	rig: BossBuilder.Rig,
	number: number,
	golden: boolean,
	base: CFrame,
	age: number,
	faces: Faces?, -- 놀란 채 쓰러졌으면 그 얼굴 그대로 넘어간다
	dread: number,
}

type View = {
	index: number, -- 자리(1~10)
	rising: number, -- 0보다 크면 옛 성이 무너지는 중이고, 이 시간(초) 뒤에 새 성이 올라온다
	fallen: number, -- 무너진 뒤 비워 두는 남은 시간(초)
	number: number, -- 그 자리에 선 성의 번호. 10번 자리에는 11번, 12번 ... 도 선다
	door: Model?,
	weak: boolean, -- 금이 간 채 선 문(환생한 뒤의 첫 성문)
	cells: { Cell },
	bands: { Part },
	strips: { Part }, -- 떨어지기 직전의 칸에 붙는 금
	doorGlow: Highlight?,
	boss: Model?,
	rig: BossBuilder.Rig?,
	golden: boolean,
	bossGlow: Highlight?,
	emerge: number, -- 0이면 통로 안, 1이면 다 나와 섬
	doorFlash: number,
	bossFlash: number,
	recoil: number, -- 맞고 뒤로 젖혀진 정도
	bornAt: number, -- 보스가 나온 때
	drop: number, -- 위에서 뛰어내리는 중이면 1~0
	share: number, -- 남은 체력(0~1)
	tired: number, -- 지친 정도(0~1)
	flung: number, -- 잇달아 쓰러질 때 튕겨 나갈 쪽(-1, 1)
	corpse: Corpse?, -- 굳었다가 쓰러지는 옛 보스
	shades: { BasePart }, -- 그림자를 드리우는 보스의 파트
	shaded: boolean, -- 지금 그림자가 켜져 있는가
	due: boolean, -- 이번 프레임에 꼭 자리를 다시 잡는다
	jolted: Cell?, -- 방금 맞아 움찔하는 문 조각
	jolt: number,
	settle: number, -- 걸어 나온 뒤 제자리에 맞추려고 더 옮길 프레임 수(휴대전화)
	dread: number, -- 떨어지는 큰 한 방에 놀란 정도(0~1)
	dreadEnd: number, -- 놀람이 풀리기 시작하는 때
	faces: Faces?, -- 놀라는 동안에만 있다
}

local views: { View } = {}
local early: { [number]: number } = {} -- 시작하기 전에 정해진 성 번호
local targets: Folder? = nil
local clock = 0
local beat = 0 -- 몇 번째 프레임인가
local parts: { BasePart } = {}
local frames: { CFrame } = {}

local flashedAt = -math.huge
local shookAt = -math.huge
local fellAt = -math.huge -- 마지막으로 보스가 무너지는 그림을 보인 때
local FALL_SECONDS = 1.1 -- 다음 번호의 성이 올라오기 전에, 무너지는 것을 보이는 시간
local rebirths = 0
local rebirthSlot = 0 -- 환생 연출이 벌어지는 자리. 아니면 0
local lastRun = 1 -- 바로 앞 판에서 든 가장 높은 화살
local runArrow = 1 -- 이번 판에 든 가장 높은 화살. 환생 연출에서 하늘로 올라간다

local skyStage = 0
local skyField: string? = nil -- 지금 칠한 하늘이 마차 길이나 채석장의 것이면 그곳
local skyTimer = 0
local dayClock = 14.5

local function targetFolder(): Folder
	if targets and targets.Parent then
		return targets
	end
	local folder = Instance.new("Folder")
	folder.Name = "ArrowTargets"
	folder.Parent = Workspace
	targets = folder
	return folder
end

local function makeGlow(parent: Instance): Highlight
	local glow = Instance.new("Highlight")
	glow.FillColor = Color3.new(1, 1, 1)
	glow.FillTransparency = 1
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Enabled = false -- 번쩍이는 동안에만 켠다
	glow.Parent = parent
	return glow
end

-- 지금 번쩍여도 되는가. 성문과 보스, 모든 성을 통틀어 센다.
local function mayFlash(): boolean
	if clock - flashedAt < FLASH_GAP then
		return false
	end
	flashedAt = clock
	return true
end

-- 내가 쏜 쪽에서 맞은 자리로 가는 방향. 파편이 튀는 쪽을 정한다.
local function shotDirection(point: Vector3): Vector3
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return point - root.Position
	end
	return Vector3.new(0, 0, -1)
end

----------------------------------------------------------------------------------------------------
-- 성문

local function doorPart(model: Model, name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	part.CastShadow = false -- 성벽 안쪽에 서 있어 그림자가 거의 보이지 않는다
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function nearestCell(view: View, point: Vector3): number
	local best, bestGap = 1, math.huge
	for n, cell in view.cells do
		local gap = (cell.home.Position - point).Magnitude
		if gap < bestGap then
			best, bestGap = n, gap
		end
	end
	return best
end

-- 환생한 뒤의 첫 성문은 몇 초면 부서진다(Rules.gateCrack). 그래 보이게 금이 가 있다.
local function isWeak(view: View): boolean
	local state = ClientState.get()
	return state ~= nil and state.profile.rebirths > 0 and Rules.gateCrack(state.profile, view.number) > 1
end

-- 문 가운데에서 여섯 갈래로 뻗은 금. 금은 칸에 붙어 있어 칸이 떨어질 때 같이 사라진다.
local function weaken(view: View, look: Theme.StageLook)
	local def = Formulas.stageDef(view.number)
	local middle = Vector3.new(Layout.stageX(view.index), def.gateH * 0.52, Layout.WALL_Z + 0.5)
	for n, cell in view.cells do
		-- 칸마다 어긋나고 그을렸다.
		local twist = ((n * 7) % 5 - 2) * 0.016
		cell.part.Color = cell.part.Color:Lerp(Color3.new(0, 0, 0), 0.14 + (n * 3 % 4) * 0.07)
		cell.part.CFrame = cell.home * CFrame.new(0, 0, (n * 5 % 3) * 0.28) * CFrame.Angles(twist, 0, twist * 1.6)
		cell.home = cell.part.CFrame
	end
	local reach = math.min(def.gateW, def.gateH) * 0.5
	for ray = 1, WEAK_RAYS do
		local angle = (ray + 0.25) * math.pi * 2 / WEAK_RAYS
		local at = middle
		for step = 1, 4 do
			local bend = angle + (if (step + ray) % 2 == 0 then 0.5 else -0.42)
			local long = reach / 4 * 1.25
			local way = Vector3.new(math.cos(bend), math.sin(bend), 0)
			local spot = at + way * long / 2
			at += way * long
			local owner = view.cells[nearestCell(view, spot)]
			if math.abs(spot.X - middle.X) < def.gateW / 2 and spot.Y > 0 and spot.Y < def.gateH then
				local thick = (5 - step) * 0.2
				local strip = doorPart(
					view.door :: Model,
					"Weak",
					Vector3.new(long * 1.06, thick, 0.16),
					Vector3.new(spot.X, spot.Y, Layout.WALL_Z + 0.84),
					if step <= 2 then WEAK_GLOW else look.dark,
					if step <= 2 then Enum.Material.Neon else Enum.Material.SmoothPlastic
				)
				strip.CFrame = CFrame.new(strip.Position) * CFrame.Angles(0, 0, bend)
				strip.CanCollide = false
				strip.CanQuery = false
				strip.Parent = owner.part
			end
		end
	end
end

local function buildDoor(view: View)
	local index = view.index
	local def = Formulas.stageDef(view.number)
	local look = Theme.stageLook(view.number)
	local x = Layout.stageX(index)

	local model = Instance.new("Model")
	model.Name = "Door" .. index

	local cells: { Cell } = {}
	for n, cell in Rubble.grid(def.gateCells, def.gateW, def.gateH) do
		local part = doorPart(
			model,
			"Cell",
			Vector3.new(cell[3] - 0.12, cell[4] - 0.12, 1.2),
			Vector3.new(x - def.gateW / 2 + cell[1], cell[2], Layout.WALL_Z - 0.4),
			look.door:Lerp(Color3.new(0, 0, 0), (n * 5 % 4) * 0.045),
			look.doorMaterial
		)
		cells[n] = { part = part, home = part.CFrame, cracked = false }
	end

	local bands: { Part } = {}
	for n, ratio in { 0.26, 0.74 } do
		bands[n] = doorPart(
			model,
			"Band",
			Vector3.new(def.gateW, 0.9, 0.3),
			Vector3.new(x, def.gateH * ratio, Layout.WALL_Z + 0.35),
			look.band,
			Enum.Material.Metal
		)
		-- 쇠띠에 박힌 징. 띠에 붙어 있어 띠가 떨어질 때 같이 사라진다.
		for stud = 1, STUDS do
			local spot = Vector3.new(x + ((stud - 0.5) / STUDS - 0.5) * def.gateW, def.gateH * ratio, Layout.WALL_Z + 0.55)
			local knob =
				doorPart(model, "Stud", Vector3.new(0.9, 0.9, 0.5), spot, look.band:Lerp(Color3.new(1, 1, 1), 0.4), Enum.Material.Metal)
			knob.CanCollide = false
			knob.CanQuery = false
			knob.Parent = bands[n]
		end
	end

	local strips: { Part } = {}
	for n = 1, CRACK_STRIPS do
		local strip = DebrisPool.newPart("Crack")
		strip.Color = look.dark
		strip.Material = Enum.Material.SmoothPlastic
		strip.Parent = model
		strips[n] = strip
	end

	view.door = model
	view.cells = cells
	view.bands = bands
	view.strips = strips
	view.doorGlow = makeGlow(model)
	view.weak = isWeak(view)
	if view.weak then
		weaken(view, look)
	end
	model.Parent = targetFolder()
end

local function hideStrips(view: View)
	for _, strip in view.strips do
		strip.CFrame = DebrisPool.PARK
	end
end

-- 맞은 칸에 금이 간다: 어두워지며 밀려나고, 지그재그로 갈라진다.
local function crackCell(view: View, cell: Cell)
	local size = cell.part.Size
	if not cell.cracked then
		cell.cracked = true
		cell.part.Color = cell.part.Color:Lerp(Color3.new(0, 0, 0), 0.22)
		cell.part.CFrame = cell.home * CFrame.new(0, 0, 0.25) * CFrame.Angles(0.02, 0.03, 0.035)
	end
	view.jolted = cell
	view.jolt = if ClientState.reduced() then 0 else 1 -- 움직임을 줄였으면 튀지 않고 금 간 자리에 바로 놓인다
	local face = cell.home * CFrame.new(0, 0, size.Z / 2 + 0.3)
	local step = size.Y / CRACK_STRIPS
	for n, strip in view.strips do
		strip.Size = Vector3.new(0.24, step * 1.25, 0.12)
		strip.CFrame = face * CFrame.new(0, size.Y / 2 - step * (n - 0.5), 0) * CFrame.Angles(0, 0, if n % 2 == 0 then 0.6 else -0.6)
	end
end

-- 맞은 자리에서 가까운 칸부터 count 개를 뗀다.
local function popCells(view: View, point: Vector3, direction: Vector3, count: number): number
	local popped = 0
	for _ = 1, count do
		if #view.cells == 0 then
			break
		end
		local cell = table.remove(view.cells, nearestCell(view, point)) :: Cell
		Rubble.shatter(cell.home, cell.part.Size, cell.part.Color, cell.part.Material, point, direction, 2, Layout.stageX(view.index))
		cell.part:Destroy()
		popped += 1
	end
	if popped > 0 then
		hideStrips(view)
		local total = Formulas.stageDef(view.number).gateCells
		if #view.cells < total / 2 and #view.bands >= 2 then
			local band = table.remove(view.bands) :: Part
			Rubble.shatter(band.CFrame, band.Size, band.Color, band.Material, point, direction, 3)
			band:Destroy()
		end
	end
	return popped
end

local function removeDoor(view: View)
	local door = view.door
	if not door then
		return
	end
	view.door = nil
	view.cells = {}
	view.bands = {}
	view.strips = {}
	view.doorGlow = nil
	door:Destroy()
end

----------------------------------------------------------------------------------------------------
-- 보스

local stars: { Part } = {} -- 어지러운 별. 한 번 만들어 돌려 쓴다
local dizzy: View? = nil -- 별이 도는 보스
local dizzyLeft = 0

local function hideStars()
	dizzy = nil
	for _, star in stars do
		star.CFrame = DebrisPool.PARK
	end
end

local function spinStars(view: View)
	if ClientState.reduced() then
		return
	end
	for n = #stars + 1, DIZZY_STARS do
		local star = DebrisPool.newPart("DizzyStar")
		star.Material = Enum.Material.Neon
		star.Color = Theme.Gold
		star.CFrame = DebrisPool.PARK
		star.Parent = targetFolder()
		stars[n] = star
	end
	local size = Formulas.stageDef(view.number).bossH * 0.1
	for _, star in stars do
		star.Size = Vector3.new(size, size, size * 0.4)
	end
	dizzy = view
	dizzyLeft = DIZZY_SECONDS
end

local function stepStars(dt: number)
	local view = dizzy
	if not view then
		return
	end
	dizzyLeft -= dt
	local rig = view.rig
	if dizzyLeft <= 0 or not rig then
		hideStars()
		return
	end
	local x, y, z = Layout.bossFeet(view.index)
	for n, star in stars do
		local angle = clock * 7 + n / #stars * math.pi * 2
		local spot = Vector3.new(
			x + math.cos(angle) * rig.wide * 0.3,
			y + rig.tall * (1.14 + 0.03 * math.sin(angle)),
			z + math.sin(angle) * rig.wide * 0.24
		)
		table.insert(parts, star)
		table.insert(frames, CFrame.new(spot) * CFrame.Angles(0, 0, math.pi / 4 + clock * 5))
	end
end

-- 놀란 얼굴의 크기를 처음대로 돌린다.
local function restFace(view: View)
	local faces, rig = view.faces, view.rig
	if faces then
		for part, face in faces do
			part.Size = face.size
			if face.extra and rig then
				for n, item in rig.parts do
					if item.part == part then
						table.remove(rig.parts, n)
						break
					end
				end
				part:Destroy()
			end
		end
	end
	view.faces = nil
	view.dread = 0
	view.dreadEnd = 0
end

-- 보스가 바뀐다. 새 보스는 놀라지도 어지럽지도 않다.
local function calmDown(view: View)
	restFace(view)
	if dizzy == view then
		hideStars()
	end
end

local function stepDread(view: View, dt: number)
	local faces = view.faces
	if not faces then
		return
	end
	view.dread = if clock < view.dreadEnd then math.min(1, view.dread + dt / DREAD_RISE) else view.dread - dt / DREAD_FADE
	if view.dread <= 0 then
		restFace(view)
		return
	end
	for part, face in faces do
		part.Size = face.size * Vector3.one:Lerp(face.what.grow, view.dread)
	end
end

-- 몸의 조각을 모두 제자리에 놓는다. base 는 발 가운데.
-- share 가 3이면 몸의 셋 가운데 하나씩만 옮긴다. 세 프레임이면 온몸이 한 번 옮겨진다. 1이면 모두.
-- fall 이 있으면(0~1) 쓰러지는 중이다. 둘로 갈라지는 몸이 있다.
-- faces 가 있으면 dread 만큼 놀란 얼굴이다. 놀람은 맞은 움찔과 지친 얼굴을 이긴다.
local function placeRig(
	rig: BossBuilder.Rig,
	base: CFrame,
	height: number,
	recoil: number,
	tired: number,
	share: number?,
	fall: number?,
	faces: Faces?,
	dread: number?
)
	local calm = ClientState.reduced()
	local fear = if faces and dread then dread else 0
	recoil *= 1 - fear
	tired *= 1 - fear
	for index, item in rig.parts do
		if share and (beat + index) % share ~= 0 then
			continue
		end
		local cf = item.cf
		if item.wave > 0 then
			cf *= CFrame.Angles(math.sin(clock * 2.6 + item.phase) * item.wave, 0, math.cos(clock * 2.1 + item.phase) * item.wave)
		elseif item.orbit then
			local hub = CFrame.new(0, rig.orbitY, 0)
			cf = hub * CFrame.Angles(0, 0, clock * 0.5) * hub:Inverse() * cf
		elseif item.face == "brow" then
			-- 맞으면 치켜뜨고, 지치면 안쪽으로 찌푸린다.
			cf = CFrame.new(0, 0.022 * height * recoil, 0) * cf * CFrame.Angles(0, 0, item.side * BossCast.BROW_TIRED * tired)
		elseif item.face == "jaw" then
			cf = CFrame.new(0, -height * (0.02 * recoil + 0.012 * tired), 0) * cf
		end
		local face = faces and faces[item.part]
		if face then
			cf = BossCast.startle(face.what, item.side, cf, height, fear)
		end
		if item.move and not calm then
			cf = BeyondBoss.move(item.move, cf, clock)
		end
		if fall then
			cf = BeyondBoss.split(rig.body, cf, height, fall)
		end
		table.insert(parts, item.part)
		table.insert(frames, base * cf)
	end
end

local function placeBoss(view: View, share: number?)
	local rig = view.rig
	if not rig then
		return
	end
	local height = Formulas.stageDef(view.number).bossH
	local x, y, standZ = Layout.bossFeet(view.index)
	local hideZ = Layout.bossHideZ(view.index)
	local t = math.clamp(view.emerge, 0, 1)
	local eased = 1 - (1 - t) * (1 - t)
	local calm = ClientState.reduced()
	local tired = view.tired * (1 - view.dread)
	local entry: CFrame?, walks = nil, true
	if t < 1 and not calm then
		entry, walks = BeyondBoss.enter(rig.body, height, eased)
	end
	-- 땅에서 솟거나 하늘에서 내려오는 보스는 선 자리에서 바로 나타난다. 기다리는 동안(t 가 0)에는 통로 안에 숨는다.
	local depth = if walks or t <= 0 then hideZ + (standZ - hideZ) * eased else standZ
	local base = CFrame.new(x, y + 0.5 * height * view.drop * view.drop, depth)
	if entry then
		base *= entry
	elseif t >= 1 then
		base *= BossCast.pose(rig.body, clock, height, view.recoil * (1 - view.dread), tired, calm)
		if view.dread > 0 and not calm then
			base *= BossCast.cower(view.number, clock, height, view.dread)
		end
	end
	placeRig(rig, base, height, view.recoil, view.tired, share, nil, view.faces, view.dread)
	-- 마지막 숨: 눈이 1초에 한 번 흐려진다.
	if view.tired > 0 and not calm then
		local dim = BossCast.dim(clock, tired)
		for _, eye in rig.eyes do
			eye.part.Color = eye.color:Lerp(Color3.new(0, 0, 0), dim)
		end
	end
end

local function dropBoss(view: View)
	calmDown(view)
	local boss = view.boss
	if boss then
		boss:Destroy()
	end
	view.boss = nil
	view.rig = nil
	view.bossGlow = nil
	view.golden = false
end

local function flush()
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

-- 보스를 새로 세운다. walkOut이 true면 통로 안에서 걸어 나온다.
local function spawnBoss(view: View, walkOut: boolean, golden: boolean)
	dropBoss(view)
	local model, _, rig = BossBuilder.build(view.number, golden)
	view.boss = model
	view.rig = rig
	view.golden = golden
	view.bossGlow = makeGlow(model)
	view.shades = {}
	for _, item in rig.parts do
		if item.part.CastShadow then
			table.insert(view.shades, item.part)
		end
	end
	view.shaded = true
	view.emerge = if walkOut then 0 else 1
	view.recoil = 0
	view.bornAt = clock
	view.drop = 0
	view.share = 1
	view.tired = 0
	-- 새 파트는 세계에 넣기 전에 제자리에 둔다. 아래 step 이 같은 프레임에 다시 옮기므로 여기서는 한꺼번에 옮기지 않는다.
	placeBoss(view)
	for index, part in parts do
		part.CFrame = frames[index]
	end
	table.clear(parts)
	table.clear(frames)
	model.Parent = targetFolder()
end

-- 잇달아 쓰러질 때: 모형을 버리지 않고 갑옷만 다시 입혀 앞에 바로 세운다.
local function reviveBoss(view: View, golden: boolean)
	local rig = view.rig
	if not rig or view.golden ~= golden then
		spawnBoss(view, false, golden)
	else
		calmDown(view)
		for _, item in rig.stowed do
			item.part.Parent = view.boss
			table.insert(rig.parts, item)
			table.insert(rig.armor, item.part)
		end
		table.clear(rig.stowed)
		for _, eye in rig.eyes do
			eye.part.Color = eye.color
		end
		view.emerge = 1
		view.recoil = 0
		view.bornAt = clock
		view.share = 1
		view.tired = 0
	end
	view.drop = if ClientState.reduced() then 0 else 1
	view.due = true -- 한 프레임에 여러 번 쓰러져도 자리는 step 에서 한 번만 잡는다
end

local function coins(point: Vector3, count: number, size: number)
	DebrisPool.shower(point, count, size, Theme.Gold, Enum.Material.Foil, 24, Enum.PartType.Cylinder)
end

-- 체력이 이만큼일 때 남아 있어야 할 갑옷 판 수. 규칙의 조각 수가 그림의 판 수보다 많으면 남은 비율대로 센다.
local function platesLeft(rig: BossBuilder.Rig, cells: number, hp: number, maxHp: number): number
	return math.ceil(rig.plates * (cells - Formulas.cellsGone(cells, hp, maxHp)) / cells)
end

-- 맞은 자리에서 가까운 갑옷부터 count 조각을 뗀다.
local function popArmor(view: View, point: Vector3, direction: Vector3, count: number): number
	local rig = view.rig
	if not rig then
		return 0
	end
	local popped = 0
	for _ = 1, count do
		local best, bestGap = 0, math.huge
		for n, plate in rig.armor do
			local gap = (plate.Position - point).Magnitude
			if gap < bestGap then
				best, bestGap = n, gap
			end
		end
		if best == 0 then
			break
		end
		local plate = table.remove(rig.armor, best) :: Part
		Rubble.shatter(plate.CFrame, plate.Size, plate.Color, plate.Material, point, direction, 2, Layout.stageX(view.index))
		if view.golden then
			coins(plate.Position, 5, 1.1)
		end
		for n, item in rig.parts do
			if item.part == plate then
				table.insert(rig.stowed, table.remove(rig.parts, n) :: BossBuilder.RigPart)
				break
			end
		end
		plate.Parent = nil
		popped += 1
	end
	return popped
end

-- 몸을 이루던 조각이 그대로 흩어져 바닥에 구른다. 흩어지는 모습은 보스마다 다르다(BossCast).
-- side 가 0이 아니면 잇달아 쓰러지는 중이라 통째로 그쪽으로 튕겨 나간다.
-- number 는 그 보스의 번호다. 쓰러지는 사이에 그 자리의 성이 다음 번호로 바뀌었을 수 있다.
local function scatter(view: View, rig: BossBuilder.Rig, number: number, golden: boolean, side: number): number
	local height = Formulas.stageDef(number).bossH
	local pieces: { Part } = {}
	for _, item in rig.parts do
		if item.part.Transparency < 1 then
			table.insert(pieces, item.part)
		end
	end
	table.sort(pieces, function(a: Part, b: Part): boolean
		return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
	end)
	local x, _, z = Layout.bossFeet(view.index)
	local count = math.min(#pieces, BOSS_PIECES)
	for n = 1, count do
		local part = pieces[n]
		local away = part.Position - Vector3.new(x, height * 0.45, z)
		-- 둥글게 늘인 조각은 공으로 바꿔 튀긴다(파편에는 늘이는 모양이 없다).
		local round = part:FindFirstChildOfClass("SpecialMesh") ~= nil
		local size = if round then Vector3.one * ((part.Size.X + part.Size.Y + part.Size.Z) / 4) else part.Size * 0.85
		DebrisPool.spawn(
			part.CFrame,
			size,
			part.Color,
			part.Material,
			BossCast.fling(rig.body, part.Name, away, height, side),
			if round then Enum.PartType.Ball else part.Shape
		)
	end
	if golden then
		coins(Vector3.new(x, height * 0.6, z), 26, 1.5)
	end
	local deep, _, glow = Theme.glowOf(number)
	ArrowFx.burst(Vector3.new(x, height * 0.5, z), if deep then glow else Theme.stageLook(number).eye, 30)
	ArrowFx.dust(Vector3.new(x, 2, z + 2), 14, height * 0.25)
	if clock - shookAt >= SHAKE_GAP then -- 한 방에 잡히는 낮은 성에서 화면이 쉬지 않고 흔들리지 않게
		shookAt = clock
		ArrowFx.shake(0.35)
	end
	return count
end

-- 보스가 바로 터진다.
local function shatterBoss(view: View): number
	local rig = view.rig
	local count = if rig then scatter(view, rig, view.number, view.golden, 0) else 0
	dropBoss(view)
	return count
end

local function endCorpse(view: View, burst: boolean)
	local corpse = view.corpse
	if corpse then
		view.corpse = nil
		if burst then
			scatter(view, corpse.rig, corpse.number, corpse.golden, 0)
		end
		corpse.model:Destroy()
	end
end

-- 오래 버틴 보스: 잠깐 굳었다가 저마다의 모습으로 쓰러진 뒤에 터진다. 새 보스는 그동안 통로 안에서 기다린다.
local function stepCorpse(view: View, dt: number)
	local corpse = view.corpse
	if not corpse then
		return
	end
	corpse.age += dt
	local t = (corpse.age - HOLD_SECONDS) / TOPPLE_SECONDS
	if t >= 1 then
		endCorpse(view, true)
	elseif t > 0 then
		local height = Formulas.stageDef(corpse.number).bossH
		local base = corpse.base * BossCast.topple(corpse.rig.body, height, t)
		if corpse.dread > 0 then
			base *= BossCast.cower(corpse.number, clock, height, corpse.dread * (1 - t)) -- 움츠렸던 몸이 펴지며 넘어간다
		end
		placeRig(corpse.rig, base, height, 1, 1, nil, t, corpse.faces, corpse.dread)
	end
end

-- 보스를 쓰러뜨린다. 튄 조각 수를 돌려준다.
local function fellBoss(view: View, golden: boolean): number
	local rig, model = view.rig, view.boss
	if not rig or not model then
		spawnBoss(view, true, golden)
		return 0
	end
	endCorpse(view, true)
	local age = clock - view.bornAt
	if age < RUSH_LIFE then
		view.flung = -view.flung
		local count = scatter(view, rig, view.number, view.golden, view.flung)
		reviveBoss(view, golden)
		return count
	elseif age <= LONG_LIFE or ClientState.reduced() then
		local count = shatterBoss(view)
		spawnBoss(view, true, golden)
		return count
	end
	local x, y, z = Layout.bossFeet(view.index)
	model.Name = "Fallen"
	view.corpse = {
		model = model,
		rig = rig,
		number = view.number,
		golden = view.golden,
		base = CFrame.new(x, y, z),
		age = 0,
		faces = view.faces,
		dread = view.dread,
	}
	local count = math.min(#rig.parts - 1, BOSS_PIECES)
	view.boss, view.rig, view.faces = nil, nil, nil
	spawnBoss(view, true, golden)
	view.emerge = -(HOLD_SECONDS + TOPPLE_SECONDS) / EMERGE_SECONDS
	return count
end

----------------------------------------------------------------------------------------------------

-- 서버가 보내 준 상태와 화면을 맞춘다(접속 직후, 초기화, 순서가 어긋났을 때).
local function reconcile(state: Types.PublicState)
	local arrow = state.profile.equipped
	if state.profile.rebirths ~= rebirths then
		rebirths = state.profile.rebirths
		lastRun = runArrow
		runArrow = arrow
	end
	runArrow = math.max(runArrow, arrow)
	for index, view in views do
		local def = Formulas.stageDef(view.number)
		if index == rebirthSlot or view.rising > 0 or view.fallen > 0 then
			continue -- 환생 연출이 끝나면 다시 세운다
		end
		if state.profile.gates[index] == true then
			removeDoor(view)
			local golden = ClientState.goldenStands(index)
			if not view.boss or view.golden ~= golden then
				spawnBoss(view, false, golden)
			end
			local rig = view.rig
			if rig then
				-- 떨어진 갑옷은 체력이 정한다. 체력이 가득인데 벗겨져 있으면(초기화) 새로 입힌다.
				-- 달아난 황금 보스의 옛 체력이 남아 있을 수 있으므로, 보통 보스는 화면이 아는 체력을 쓴다.
				local hp, maxHp = ClientState.target(view.number)
				if golden then
					hp, maxHp = state.session.bossHp[index], Formulas.bossHp(view.number, true)
				end
				local keep = platesLeft(rig, def.armorCells, hp, maxHp)
				view.share = hp / maxHp
				if #rig.armor < keep then
					spawnBoss(view, false, golden)
				end
				while view.rig and #view.rig.armor > keep do
					local plate = table.remove(view.rig.armor) :: Part
					for n, item in view.rig.parts do
						if item.part == plate then
							table.insert(view.rig.stowed, table.remove(view.rig.parts, n) :: BossBuilder.RigPart)
							break
						end
					end
					plate.Parent = nil
				end
			end
		else
			dropBoss(view)
			local keep = def.gateCells - Formulas.cellsGone(def.gateCells, state.session.gateHp[index], def.gateHp)
			if view.door and (#view.cells < keep or (not view.weak and isWeak(view))) then
				removeDoor(view)
			end
			if not view.door then
				buildDoor(view)
			end
			while #view.cells > keep do
				local cell = table.remove(view.cells) :: Cell
				cell.part:Destroy()
			end
		end
	end
end

local STONES = 6
-- 쓰러진 자리에서 돌이 튀어 올라 통로 안의 다음 보스에게 떨어진다.
local function throwStones(view: View)
	local x, y, z = Layout.bossFeet(view.index)
	local height = Formulas.stageDef(view.number).bossH
	for index = 1, STONES do
		local size = 0.9 + math.random() * 0.9
		DebrisPool.spawn(
			CFrame.new(x + (index - 3.5) * 1.6, y + height * 0.5, z + 5),
			Vector3.new(size, size * 0.8, size),
			Theme.stageLook(view.number).plaza,
			Enum.Material.Slate,
			Vector3.new((math.random() * 2 - 1) * 5, 20 + math.random() * 8, -9)
		)
	end
end

-- 한 번 쏜 결과를 화면에 반영한다. point 는 화살이 닿은 자리.
function StageView.onHit(result: Types.ShotResult, point: Vector3)
	local view = views[Layout.slot(result.stage)]
	if not view or view.number ~= result.stage or view.index == rebirthSlot or view.rising > 0 then
		return -- 아직 안 선 성이거나, 이미 다음 번호의 성으로 바뀐 뒤에 온 옛 결과
	end
	local def = Formulas.stageDef(view.number)
	local direction = shotDirection(point)

	if view.fallen > 0 then
		return -- 이긴 자리를 비워 둔 동안. 화살은 폐허에 꽂힌다
	end
	if result.kind == Rules.KIND_GATE then
		if mayFlash() then
			view.doorFlash = 1
		end
		local left = #view.cells
		if result.flag then
			popCells(view, point, direction, left)
			removeDoor(view)
			ArrowFx.dust(Vector3.new(Layout.stageX(view.index), def.gateH * 0.3, Layout.WALL_Z + 2), 20, def.gateH * 0.3)
			ArrowFx.shake(0.5)
			StageView.broke:Fire("gate", view.number, point, math.max(1, left))
			spawnBoss(view, true, result.golden)
			if result.crushed > 0 and view.rig then
				-- 무너진 문에 깔린 보스: 갑옷이 벗겨진 채 걸어 나온다.
				local rig = view.rig
				popArmor(view, point, direction, #rig.armor - platesLeft(rig, def.armorCells, 1 - Formulas.crush(view.number), 1))
			end
		else
			-- 떨어질 수는 서버가 알려 준 수와 체력에 맞춘 수 가운데 큰 쪽(어긋나도 저절로 맞는다).
			local keep = def.gateCells - Formulas.cellsGone(def.gateCells, result.hp, result.maxHp)
			local popped = popCells(view, point, direction, math.min(math.max(result.cells, left - keep), left - 1))
			if popped > 0 then
				ArrowFx.dust(point, 4, 2.6)
				StageView.broke:Fire("gate", view.number, point, popped)
			end
			if #view.cells > 0 then
				crackCell(view, view.cells[nearestCell(view, point)])
			end
		end
	elseif result.kind == Rules.KIND_BOSS then
		if mayFlash() then
			view.bossFlash = 1
		end
		view.recoil = if result.finale then 2.4 elseif result.crit then 1.4 else 1 -- 세게 맞을수록 크게 움찔한다
		-- 놀라게 하던 것이 닿았다. 쌍둥이의 둘째가 이미 떨어지는 중이면 놀란 채로 있는다.
		local landed = result.finale and view.faces ~= nil and view.dreadEnd - clock < DREAD_LATE * 2
		if landed then
			view.dreadEnd = clock
		end
		if result.flag and clock - fellAt < Config.BATCH_SECONDS then
			-- 한 발에 쓰러질 만큼 세졌다. 무너지는 그림은 모아서 보이고, 서 있는 보스만 새것으로 맞춘다.
			local rig = view.rig
			if view.golden ~= result.golden or (rig and #rig.armor < rig.plates) then
				reviveBoss(view, result.golden)
			end
			calmDown(view)
			view.bornAt = clock
		elseif result.flag then
			fellAt = clock
			local pieces = fellBoss(view, result.golden) -- 보스는 잡히는 즉시 다시 나온다
			StageView.broke:Fire("boss", view.number, point, math.max(1, pieces))
			local rig = view.rig
			local full = Formulas.bossHp(view.number, result.golden)
			if rig and result.nextHp and result.nextHp < full then
				-- 튀는 돌: 무너진 조각이 새로 선 보스를 때린다.
				throwStones(view)
				view.share = result.nextHp / full
				popArmor(view, point, direction, #rig.armor - platesLeft(rig, def.armorCells, result.nextHp, full))
			end
		else
			local late = result.golden and not ClientState.goldenStands(view.index) -- 이미 달아난 보스에게 맞은 늦은 결과
			if view.golden ~= result.golden and not late then
				spawnBoss(view, true, result.golden) -- 황금 보스가 달아났다
			end
			local rig = view.rig
			if rig and not late then
				view.share = result.hp / math.max(1e-9, result.maxHp)
				local keep = platesLeft(rig, def.armorCells, result.hp, result.maxHp)
				local popped = popArmor(
					view,
					point,
					direction,
					if rig.plates < def.armorCells then #rig.armor - keep else math.max(result.cells, #rig.armor - keep)
				)
				if popped > 0 then
					StageView.broke:Fire("armor", view.number, point, popped)
				end
				if landed then
					spinStars(view)
				end
			end
		end
	end

	if result.kind == Rules.KIND_GATE or result.kind == Rules.KIND_BOSS then
		Aura.mark(point, result.stage, result.kind == Rules.KIND_BOSS)
	end

	-- 차례: 성의 장치가 먼저 터지고, 큰 한 방의 벽 줄과 탑(Might)은 그 뒤에 이어진다.
	local after: ((side: number) -> ())? = nil
	if result.finale and Might.look().rows > 0 then
		after = function(side: number)
			-- 지붕이 부딪히고 나무가 덮친 바로 그 탑이 넘어간다.
			Rubble.strike(view.index, Vector3.new(Layout.stageX(view.index) + side * 2, point.Y, point.Z), direction, 0)
		end
	end
	if CastleToy.onHit(view.index, result, point, after, direction) then
		return
	end

	if result.finale then
		local function later(side: number)
			local at = Vector3.new(Layout.stageX(view.index) + side * 2, point.Y, point.Z)
			Rubble.strike(view.index, at, direction, Config.Wall.finaleCells)
			ArrowFx.dust(point, 10, 4) -- 벽이 이미 다 비었어도 떨어진 것은 보인다
		end
		if CastleToy.follow(view.index, later) then
			ArrowFx.dust(point, 10, 4) -- 벽 칸은 나중에 떨어져도 닿은 것은 바로 보인다
			return
		end
		local broken = Rubble.strike(view.index, point, direction, Config.Wall.finaleCells)
		if broken > 0 then
			ArrowFx.dust(point, 10, 4)
		end
	end
end

local FALLEN_SECONDS = 2.5 -- 이긴 자리를 비워 두는 시간

-- 새 화살을 얻은 순간 성 전체가 무너진다. 그 성을 떠날 때까지 폐허로 남는다.
function StageView.collapse(stage: number)
	local view = views[Layout.slot(stage)]
	if view and view.number == stage then
		Rubble.collapse(view.index)
		Aura.sunrise()
		-- 이긴 자리는 잠깐 비운다. 쓰러지던 보스는 마저 쓰러진다. 피해와 골드는 서버가 그대로 센다.
		dropBoss(view)
		-- 여러 성이 함께 무너지면 보스도 조금씩 어긋나 다시 선다. 한 프레임에 여럿을 세우지 않는다.
		local together = 0
		for _, other in views do
			together += if other.fallen > 0 then 1 else 0
		end
		view.fallen = FALLEN_SECONDS + together * 0.1
	end
end

-- 그 성이 방금 무너져 비어 있는가.
function StageView.fallen(stage: number): boolean
	local view = views[Layout.slot(stage)]
	return view ~= nil and view.number == stage and view.fallen > 0
end

-- 그 성이 서 있는가: 무너지지 않았고, 바뀌는 중도 환생 연출 중도 아니다.
function StageView.ready(stage: number): boolean
	local view = views[Layout.slot(stage)]
	return view ~= nil
		and view.number == stage
		and view.fallen <= 0
		and view.rising <= 0
		and view.index ~= rebirthSlot
		and not Rubble.isRuined(view.index)
end

-- 큰 한 방이 떨어지기 시작했다. seconds 초 뒤에 닿을 때까지 그 성의 보스가 놀란다.
function StageView.dread(stage: number, seconds: number)
	local view = views[Layout.slot(stage)]
	local rig = view and view.rig
	if not rig or view.number ~= stage or view.fallen > 0 or view.rising > 0 or view.index == rebirthSlot then
		return
	elseif clock - view.bornAt < DREAD_AGE or (1 - view.emerge) * EMERGE_SECONDS > seconds / 2 then
		return -- 막 나온 보스
	end
	if not view.faces then
		local faces: Faces = {}
		for _, item in rig.parts do
			local what = BossCast.scare(view.number, item.part.Name, item.face)
			if what then
				faces[item.part] = { what = what, size = item.part.Size }
			end
		end
		local mouth, cf = BossCast.gape(view.number, Formulas.stageDef(view.number).bossH)
		if mouth then
			faces[mouth] = { what = BossCast.GAPE, size = mouth.Size, extra = true }
			mouth.CFrame = DebrisPool.PARK
			mouth.Parent = view.boss
			table.insert(rig.parts, { part = mouth, cf = cf, wave = 0, phase = 0, orbit = false, face = nil, side = 1, move = nil })
		end
		view.faces = faces
	end
	view.dreadEnd = clock + seconds + DREAD_LATE
	if dizzy == view then
		hideStars()
	end
end

-- 그 자리에 새 번호의 성을 세운다.
local function raiseCastle(view: View)
	view.rising = 0
	view.fallen = 0
	Rubble.release(view.index)
	SlotSkin.apply(view.index, view.number)
	skyTimer = 0
	local camera = Workspace.CurrentCamera
	if camera and math.abs(camera.CFrame.Position.X - Layout.stageX(view.index)) < Rubble.NEAR then
		-- 새 성은 바닥에서부터 쌓여 올라온다.
		Rubble.raise(view.index)
		ArrowFx.dust(Vector3.new(Layout.stageX(view.index), 2, Layout.WALL_Z + 5), 24, 9)
	end
end

-- slot 자리에 stage 번 성을 세운다(내 화면에서만). 같은 번호면 아무 일도 하지 않는다.
function StageView.setSlotStage(slot: number, stage: number)
	local view = views[slot]
	if not view then
		early[slot] = stage -- 아직 시작하기 전이다. 시작할 때 세운다
	end
	if not view or view.number == stage then
		return
	end
	if not Rubble.isRuined(slot) then
		endCorpse(view, false) -- 환생이나 초기화다. 이긴 자리라면 쓰러지던 보스가 마저 쓰러져 터진다
	end
	view.number = stage
	removeDoor(view)
	dropBoss(view)
	if Rubble.isRuined(slot) then
		-- 방금 옛 성이 무너지기 시작했다. 다 무너지는 것을 보인 뒤에 새 성을 세운다.
		view.rising = FALL_SECONDS
	else
		raiseCastle(view)
	end
end

----------------------------------------------------------------------------------------------------
-- 환생

-- 환생 연출. 끝나거나 건너뛰면 onDone 을 꼭 한 번 부른다. arrow 는 하늘로 올라갈 가장 높은 화살(없으면 이번 판에 든 것).
function StageView.rebirth(onDone: () -> (), arrow: number?)
	StageView.skipRebirth()
	-- 무너질 성은 몸이 선 자리로 고른다(카메라는 아직 옛 성에 있을 수 있다).
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hereX = if root and root:IsA("BasePart") then root.Position.X else Layout.stageX(1)
	local slot, gap = 1, math.huge
	for index in views do
		local away = math.abs(hereX - Layout.stageX(index))
		if away < gap then
			slot, gap = index, away
		end
	end
	local view = views[slot]
	local top = arrow or lastRun
	rebirthSlot = slot
	for _, item in views do
		if item.rising > 0 then
			raiseCastle(item)
		end
	end
	skyStage = -1 -- 연출이 하늘을 쓰는 동안 여기서는 칠하지 않는다
	Rebirth.play(top, {
		snap = function()
			-- 시위가 끊어지는 순간 눈앞의 성이 문짝째 무너진다.
			for _, cell in view.cells do
				Rubble.shatter(cell.home, cell.part.Size, cell.part.Color, cell.part.Material, cell.home.Position, Vector3.new(0, 0, -1), 1)
			end
			removeDoor(view)
			if view.boss then
				shatterBoss(view)
			end
			Rubble.collapse(slot)
		end,
		rebuild = function()
			-- 새 시위가 감기는 동안 성이 다시 쌓여 올라온다.
			Rubble.release(slot)
			Rubble.raise(slot)
		end,
		done = function()
			if Rubble.isRuined(slot) then
				Rubble.release(slot)
			end
			rebirthSlot = 0
			skyStage = -1
			skyTimer = 0
			local state = ClientState.get()
			if state then
				reconcile(state)
			end
			onDone()
		end,
	})
end

function StageView.skipRebirth()
	Rebirth.skip()
end

-- 자동 조준이 겨눌 점. spread는 0~1로, 화살이 한 점에만 꽂히지 않게 흩는 정도.
function StageView.aimPoint(stage: number, spread: number): Vector3
	local state = ClientState.get()
	local slot = Layout.slot(stage) -- 10번보다 높은 성도 마지막 자리에 선다
	local broken = state ~= nil and state.profile.gates[slot] == true
	local box = Layout.targetBox(stage, broken)
	local x, y, z = Layout.targetCenter(stage, broken)
	local view = views[slot]
	local rig = view and view.rig
	local aim = if broken and rig then BeyondBoss.Aims[rig.body] else nil
	if rig and aim then
		-- 한가운데가 빈 몸(회전목마 쌍둥이, 별자리 용): 사이로 새지 않게 몸이 있는 자리를 겨눈다.
		local spot = aim.spots[math.random(#aim.spots)]
		local _, _, feetZ = Layout.bossFeet(stage)
		return Vector3.new(
			x + (spot[1] + aim.dx * spread * (math.random() * 2 - 1)) * rig.wide,
			(spot[2] + aim.dy * spread * (math.random() * 2 - 1)) * rig.tall,
			feetZ + spot[3] * rig.wide
		)
	end
	local dx = (box.maxX - box.minX) * 0.3 * spread * (math.random() * 2 - 1)
	local dy = (box.maxY - box.minY) * 0.25 * spread * (math.random() * 2 - 1)
	return Vector3.new(x + dx, y + dy, if broken then box.maxZ else z)
end

function StageView.folder(): Folder
	return targetFolder()
end

----------------------------------------------------------------------------------------------------
-- 성마다 다른 하늘빛. 내 화면의 조명만 바꾼다.

-- 해의 자리는 늘 바로 바꾼다. 서서히 옮기면 낮과 밤 사이에서 해와 그림자가 한나절을 휙 돈다.
local function paintSky(sky: Theme.SkyLook, now: boolean)
	local quick = TweenInfo.new(0.01)
	local info = if now or ClientState.reduced()
		then quick
		else TweenInfo.new(SKY_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	TweenService:Create(Lighting, quick, { ClockTime = sky.clock or dayClock }):Play()
	TweenService:Create(Lighting, info, {
		Ambient = sky.ambient,
		OutdoorAmbient = sky.outdoor,
		Brightness = sky.brightness,
	}):Play()
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		TweenService:Create(atmosphere, info, { Color = sky.haze, Density = sky.density }):Play()
	end
end

local function stepSky(dt: number, cameraX: number)
	skyTimer -= dt
	if skyTimer > 0 or rebirthSlot > 0 then
		return
	end
	skyTimer = SKY_CHECK
	for place, area in Layout.Fields do
		if cameraX > area.minX - 20 and cameraX < area.maxX + 20 then
			if skyField ~= place then
				skyField = place
				paintSky(Theme.FieldSky[place], skyStage == 0)
			end
			return
		end
	end
	if skyField then
		skyField = nil
		skyStage = -1 -- 성으로 돌아왔으니 다시 칠한다
	end
	local nearest, gap = 0, math.huge
	for index = 1, Config.TIERS do
		local away = math.abs(cameraX - Layout.stageX(index))
		if away < gap then
			nearest, gap = index, away
		end
	end
	nearest = views[nearest].number
	if nearest ~= skyStage then
		local first = skyStage == 0 -- 접속하자마자는 서서히 바꾸지 않고 바로 그 성의 하늘이다
		skyStage = nearest
		paintSky(Theme.skyLook(nearest) or Theme.Day, first)
		Life.sky(nearest)
	end
end

-- 멀리 있는 보스는 그림자를 드리우지 않는다. 성 열 곳의 보스가 어느 섬에서나 함께 서 있기 때문이다.
local SHADE_NEAR, SHADE_FAR = 200, 230
local function shade(cameraX: number)
	for _, view in views do
		local gap = math.abs(cameraX - Layout.stageX(view.index))
		local want = if view.shaded then gap < SHADE_FAR else gap < SHADE_NEAR
		if want ~= view.shaded then
			view.shaded = want
			for _, part in view.shades do
				part.CastShadow = want
			end
		end
	end
end

function StageView.step(dt: number)
	clock += dt
	beat += 1
	SlotSkin.step(dt)
	local camera = Workspace.CurrentCamera
	local cameraX = if camera then camera.CFrame.Position.X else 0
	local calm = ClientState.reduced()
	-- 앞의 보스를 통째로 새로 세우는 프레임에는 휴대전화에서 옆 성의 보스가 한 번 쉰다.
	local rush = false
	for _, view in views do
		rush = rush or (view.due and math.abs(cameraX - Layout.stageX(view.index)) <= ASIDE)
	end
	for _, view in views do
		if view.rising > 0 then
			view.rising -= dt
			if view.rising <= 0 then
				raiseCastle(view)
				local state = ClientState.get()
				if state then
					reconcile(state)
				end
			end
		end
		if view.fallen > 0 then
			view.fallen -= dt
			local state = ClientState.get()
			if view.fallen <= 0 and state then
				view.fallen = 0
				reconcile(state)
				view.emerge = if view.boss then 0 else view.emerge -- 걸어 나온다
			end
		end
		local near = math.abs(cameraX - Layout.stageX(view.index)) < IDLE_RANGE
		if view.boss then
			if view.golden and near and not ClientState.goldenStands(view.index) then
				spawnBoss(view, true, false) -- 시간이 다 되어 황금 보스가 달아난다
			end
			-- 걸어 나오는 중이면 늘 옮기고, 다 나온 뒤의 숨 쉬는 움직임은 가까이 있는 보스만 한다.
			local emerging = view.emerge < 1
			if emerging then
				-- 휴대전화에서 안 보일 만큼 먼 성의 보스는 걸어 나오지 않고 바로 서 있다.
				view.emerge = if near or InputMode.get() ~= "touch" then math.min(1, view.emerge + dt / EMERGE_SECONDS) else 1
			end
			view.drop = math.max(0, view.drop - dt / DROP_SECONDS)
			local weary = if view.share < LAST_SHARE and view.share > 0 then 1 else 0
			view.tired += math.clamp(weary - view.tired, -dt * 4, dt * 2)
			stepDread(view, dt)
			-- 휴대전화에서는 안 보이거나 멀리 있는 것을 덜 옮긴다.
			--   옆 성의 보스: 한 프레임에 몸의 셋 가운데 하나씩. 숨 쉬는 움직임이 작고 멀어 어긋남이 보이지 않는다.
			--   탑이나 성이 무너지는 동안의 앞 보스: 반씩. 눈은 쏟아지는 큰 덩이를 본다.
			--   앞의 보스가 쓰러지는 동안 통로 안에서 기다리는 보스: 가만히 있다.
			local touch = InputMode.get() == "touch"
			local cameraAway = math.abs(cameraX - Layout.stageX(view.index))
			if view.due or ((emerging or near or view.settle > 0) and not (touch and view.emerge <= 0)) then
				local still = touch and not emerging and (view.drop <= 0 or DebrisPool.busy()) and not view.due
				-- 옆 성의 보스가 걸어 나올 때도 셋 가운데 하나씩 옮긴다. 다 나온 뒤 세 번 더 옮겨 모든 조각을 제자리에 맞춘다.
				local walking = touch and not view.due and (cameraAway > ASIDE or DebrisPool.busy()) and (emerging or view.settle > 0)
				view.settle = if walking and emerging then 3 else math.max(0, view.settle - 1)
				local share = if cameraAway > ASIDE and (still or walking)
					then 3
					elseif walking or (still and DebrisPool.busy()) then 2
					else 1
				view.due = false
				if not (rush and still and cameraAway > ASIDE) then
					placeBoss(view, share)
				end
			end
		end
		stepCorpse(view, dt)
		view.recoil = math.max(0, view.recoil - dt * 6)
		local jolted = view.jolted
		if jolted then
			view.jolt = math.max(0, view.jolt - dt * JOLT_FADE)
			if jolted.part.Parent then
				table.insert(parts, jolted.part)
				table.insert(
					frames,
					jolted.home * CFrame.new(0, 0, 0.25 - 0.9 * view.jolt) * CFrame.Angles(0.02 - 0.12 * view.jolt, 0.03, 0.035)
				)
			end
			if view.jolt <= 0 or not jolted.part.Parent then
				view.jolted = nil
			end
		end
		if view.bossFlash > 0 then
			view.bossFlash = math.max(0, view.bossFlash - dt * FLASH_FADE)
			if view.bossGlow then
				view.bossGlow.Enabled = view.bossFlash > 0 and not calm
				view.bossGlow.FillTransparency = if calm then 1 else 1 - FLASH_FILL * view.bossFlash
			end
		end
		if view.doorFlash > 0 then
			view.doorFlash = math.max(0, view.doorFlash - dt * FLASH_FADE)
			if view.doorGlow then
				view.doorGlow.Enabled = view.doorFlash > 0 and not calm
				view.doorGlow.FillTransparency = if calm then 1 else 1 - FLASH_FILL * view.doorFlash
			end
		end
	end
	stepStars(dt)
	flush()
	Life.step(dt, cameraX)
	Rubble.step(dt, cameraX, rebirthSlot)
	CastleToy.step(dt, rebirthSlot)
	shade(cameraX)
	DebrisPool.step(dt)
	stepSky(dt, cameraX)
end

function StageView.start()
	for index = 1, Config.TIERS do
		views[index] = {
			index = index,
			number = index,
			rising = 0,
			fallen = 0,
			door = nil,
			weak = false,
			cells = {},
			bands = {},
			strips = {},
			doorGlow = nil,
			boss = nil,
			rig = nil,
			golden = false,
			bossGlow = nil,
			emerge = 1,
			doorFlash = 0,
			bossFlash = 0,
			recoil = 0,
			bornAt = -math.huge,
			drop = 0,
			share = 1,
			tired = 0,
			flung = 1,
			corpse = nil,
			shades = {},
			shaded = true,
			due = false,
			jolted = nil,
			jolt = 0,
			settle = 0,
			dread = 0,
			dreadEnd = 0,
			faces = nil,
		}
	end
	for slot, stage in early do
		StageView.setSlotStage(slot, stage)
	end
	table.clear(early)
	dayClock = Lighting.ClockTime

	CastleToy.start(mayFlash)
	Rubble.broke:Connect(function(kind: string, stage: number, point: Vector3, pieces: number)
		if kind == "collapse" then
			for step = -1, 1 do
				ArrowFx.dust(point + Vector3.new(step * Config.Stages[stage].castleW * 0.3, 0, 4), 22, 10)
			end
			ArrowFx.shake(1)
		else
			ArrowFx.dust(point + Vector3.new(0, 0, 4), 3, 3)
		end
		if stage <= Config.TIERS then
			stage = SlotSkin.stage(stage)
		end
		StageView.broke:Fire(kind, stage, point, pieces)
	end)

	ClientState.changed:Connect(reconcile)
	local state = ClientState.get()
	if state then
		reconcile(state)
	end

	RunService.RenderStepped:Connect(StageView.step)
end

return StageView
