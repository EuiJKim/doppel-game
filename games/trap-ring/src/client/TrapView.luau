--!strict
-- 함정과 항아리, 옆길을 이 화면에 만들고 움직인다. 움직임은 서버 시각의 함수다(Traps).
-- 고정 파트를 CFrame 으로 옮기는 것이라 닿음·밀림은 믿지 않는다. 맞았는지는 Runner 가 같은 식으로 계산한다.

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("Rules"))
local Traps = require(Shared:WaitForChild("Traps"))

local Build = require(script.Parent:WaitForChild("Build"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Faces = require(script.Parent:WaitForChild("Faces"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local TrapView = {}

type View = {
	id: number,
	cell: number,
	owner: number,
	kind: string,
	folder: Folder,
	frame: CFrame,
	moving: { Part },
	extra: { Part },
	jar: Part,
	jarLabel: TextLabel,
	stars: TextLabel,
	side: { Part }?,
	gate: Part?,
	sideOpen: boolean?,
	shownPot: number,
	potAt: number,
	lastSwing: { number },
	lastWarn: { boolean },
	dying: number?, -- 사라지기 시작한 시각
	dyingWhy: string?,
	zone: Part?,
	zoneHidden: boolean,
	ghost: boolean,
}

local views: { [number]: View } = {} -- [칸]
local dying: { View } = {}
local immuneCell: number? = nil -- 내가 해 없이 지나는 칸(Runner 가 알려 준다)
local nearCell: number? = nil -- 내가 있는 칸(가까운 함정의 소리만 낸다)

local DANGER = Build.color(Config.COLOR_DANGER)
local WARN = Build.color(Config.COLOR_WARN)
local SIDE = Build.color(Config.COLOR_SIDE)
local PLANK = Color3.fromRGB(214, 180, 110)
local STONE = Color3.fromRGB(150, 156, 170)
local DARK = Color3.fromRGB(40, 42, 50)

local B, H, BR = Traps.BAR, Traps.HAMMER, Traps.BRIDGE
local ZONE_MID = (Traps.ZONE0 + Traps.ZONE1) / 2

function TrapView.setImmune(cell: number?)
	immuneCell = cell
end

function TrapView.setNear(cell: number?)
	nearCell = cell
end

local function zonePart(cell: number): Part?
	local world = Workspace:FindFirstChild("RingWorld")
	local zone = world and world:FindFirstChild("Zone" .. cell)
	return if zone and zone:IsA("Part") then zone else nil
end

local function build(trap: ClientState.Trap): View
	local kind = trap.motion.kind
	local folder = Build.folder("Trap" .. trap.cell)
	local frame = Build.cellFrame(trap.cell)
	local moving, extra = {}, {}
	if kind == "bar" then
		for index in B.pillars do
			local hub = Build.part(folder, "Hub", Vector3.new(B.top + 0.6, 2.4, 2.4), DARK)
			hub.Shape = Enum.PartType.Cylinder
			table.insert(extra, hub)
			local ring = Build.part(folder, "Sweep", Vector3.new(0.2, B.radius * 2, B.radius * 2), DANGER)
			ring.Shape = Enum.PartType.Cylinder
			ring.Transparency = 0.8
			table.insert(extra, ring)
			moving[index] = Build.part(folder, "Bar", Vector3.new(B.radius, B.top - 0.3, B.half * 2), DANGER)
		end
	elseif kind == "hammer" then
		local beam = Build.part(folder, "Beam", Vector3.new(H.xs[#H.xs] - H.xs[1] + 4, 1, 1), DARK)
		table.insert(extra, beam)
		for index in H.xs do
			moving[index * 3 - 2] = Build.part(folder, "Arm", Vector3.new(0.6, H.arm, 0.6), DARK)
			moving[index * 3 - 1] = Build.part(folder, "Head", Vector3.new(H.head * 2, H.head * 2, H.head * 2), DANGER)
			local shadow = Build.part(folder, "Shadow", Vector3.new(0.2, H.head * 2.4, H.head * 2.4), Color3.fromRGB(15, 15, 20))
			shadow.Shape = Enum.PartType.Cylinder
			shadow.Transparency = 0.45
			moving[index * 3] = shadow
		end
	elseif kind == "bridge" then
		for index = 1, BR.planks do
			moving[index] = Build.part(folder, "Plank", Vector3.new(BR.len - 0.3, 1, Config.LANE_HALF * 2), PLANK, true)
		end
	elseif kind == "stones" then
		for index = 1, Traps.STONES.gaps - 1 do
			moving[index] = Build.part(folder, "Stone", Vector3.new(4, 2, 4), STONE, true)
		end
	end
	-- 항아리: 함정 위에 크게. 숫자가 클수록 커지고 흔들린다.
	local color = Build.seatColor(trap.owner)
	local jar = Build.part(folder, "Jar", Vector3.new(3, 3, 3), color)
	jar.Shape = Enum.PartType.Ball
	jar.Material = Enum.Material.Neon
	local mine = trap.owner == ClientState.get().you
	local gui, label =
		Build.sign(jar, tostring(trap.pot), Color3.new(1, 1, 1), Vector2.new(7, 4), if mine then Vector2.new(110, 64) else nil)
	gui.AlwaysOnTop = mine
	gui.StudsOffset = Vector3.new(0, 0.5, 0)
	local starGui, stars = Build.sign(jar, "", WARN, Vector2.new(6, 1.6), if mine then Vector2.new(90, 26) else nil)
	starGui.Name = "Stars"
	starGui.AlwaysOnTop = mine
	starGui.StudsOffset = Vector3.new(0, 3.6, 0)
	local faceGui = Instance.new("BillboardGui")
	faceGui.Name = "Face"
	faceGui.Size = if mine then UDim2.fromOffset(44, 44) else UDim2.fromScale(3, 3)
	faceGui.StudsOffset = Vector3.new(0, -3.4, 0)
	faceGui.AlwaysOnTop = mine
	faceGui.Parent = jar
	local seat = ClientState.get().seats[trap.owner]
	if seat then
		Faces.badge(faceGui, seat).Size = UDim2.fromScale(1, 1)
	end
	local view: View = {
		id = trap.id,
		cell = trap.cell,
		owner = trap.owner,
		kind = kind,
		folder = folder,
		frame = frame,
		moving = moving,
		extra = extra,
		jar = jar,
		jarLabel = label,
		stars = stars,
		side = nil,
		gate = nil,
		sideOpen = nil,
		shownPot = trap.pot,
		potAt = 0,
		lastSwing = {},
		lastWarn = {},
		dying = nil,
		dyingWhy = nil,
		zone = zonePart(trap.cell),
		zoneHidden = false,
		ghost = false,
	}
	return view
end

local function setZone(view: View, hidden: boolean)
	local zone = view.zone
	if zone and view.zoneHidden ~= hidden then
		view.zoneHidden = hidden
		zone.CanCollide = not hidden
		zone.Transparency = if hidden then 1 else 0
	end
end

-- 옆길(내 함정에만). 열려 있으면 파란 길, 닫혀 있으면 막대기 하나.
local function setSide(view: View, open: boolean, mine: boolean)
	if view.sideOpen == open then
		return
	end
	view.sideOpen = open
	if view.side then
		for _, part in view.side do
			part:Destroy()
		end
	end
	local parts = {}
	local f = view.frame
	local z0, z1 = Config.LANE_HALF, Config.SIDE_Z + Config.SIDE_HALF
	local function box(
		name: string,
		x0: number,
		x1: number,
		za: number,
		zb: number,
		color: Color3,
		y: number,
		height: number,
		collide: boolean
	): Part
		local part = Build.part(view.folder, name, Vector3.new(x1 - x0, height, zb - za), color, collide)
		part.CFrame = f * CFrame.new((x0 + x1) / 2, y, (za + zb) / 2)
		table.insert(parts, part)
		return part
	end
	if open then
		local ramp = Config.SIDE_RAMP
		box("SideIn", 0, ramp, z0, z1, SIDE, -1, 2, true)
		box("SideLane", ramp, Config.CELL_LEN - ramp, Config.SIDE_Z - Config.SIDE_HALF, z1, SIDE, -1, 2, true)
		box("SideOut", Config.CELL_LEN - ramp, Config.CELL_LEN, z0, z1, SIDE, -1, 2, true)
		-- 갈림길의 바닥 표시: 곧장은 빨강(건넌다), 오른쪽은 파랑(옆길)
		box("ForkCross", 1, 5, -4, 4, DANGER, 0.06, 0.12, false)
		local cross = box("ForkCrossSign", 4, 4.2, -5.1, -4.9, DANGER, 2.2, 0.2, false) -- 가운데에 두면 뒤의 함정을 가린다
		cross.Transparency = 1
		Build.sign(cross, "건넌다", Color3.new(1, 1, 1), Vector2.new(5, 2))
		local sideSign = box("ForkSideSign", 6, 6.2, Config.SIDE_Z - 4.1, Config.SIDE_Z - 3.9, SIDE, 2.2, 0.2, false)
		sideSign.Transparency = 1
		Build.sign(sideSign, "옆길 +1바퀴", Color3.new(1, 1, 1), Vector2.new(8, 2.4))
	else
		local bar = box("SideClosed", 1, 5, z0 + 0.2, z0 + 0.8, if mine then DANGER else DARK, 1.5, 3, false)
		if mine then
			Build.sign(bar, "건너야 한다", Color3.new(1, 1, 1), Vector2.new(8, 2.2)).StudsOffset = Vector3.new(0, 3, 0)
			box("ForkCross", 1, 5, -4, 4, DANGER, 0.06, 0.12, false)
		end
	end
	view.side = parts
end

local function updateView(view: View, trap: ClientState.Trap, now: number)
	local motion = trap.motion
	local f = view.frame
	local alpha = Traps.riseAlpha(motion, now)
	local sink = -(1 - alpha) * (1 - alpha) * 14 -- 솟는 동안 아래에서 올라온다
	local you = ClientState.get().you
	local mine = trap.owner == you
	local ghost = alpha < 1 or immuneCell == view.cell
	local near = nearCell == view.cell
	local fade = if ghost then 0.55 else 0
	if view.kind == "bar" then
		for index, px in B.pillars do
			local a = Traps.barAngle(motion, index, now)
			local center = f * CFrame.new(px, sink, 0)
			view.moving[index].CFrame = center * CFrame.Angles(0, -a, 0) * CFrame.new(B.radius / 2, (B.top + 0.3) / 2, 0)
			view.moving[index].Transparency = fade
			view.extra[index * 2 - 1].CFrame = center * CFrame.new(0, (B.top + 0.6) / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
			view.extra[index * 2].CFrame = center * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2)
		end
	elseif view.kind == "hammer" then
		view.extra[1].CFrame = f * CFrame.new((H.xs[1] + H.xs[#H.xs]) / 2, H.pivot + sink, 0)
		for index, hx in H.xs do
			local hz, _, angle = Traps.hammerHead(motion, index, now)
			local pivot = f * CFrame.new(hx, H.pivot + sink, 0) * CFrame.Angles(-angle, 0, 0)
			view.moving[index * 3 - 2].CFrame = pivot * CFrame.new(0, -H.arm / 2, 0)
			local head = view.moving[index * 3 - 1]
			head.CFrame = pivot * CFrame.new(0, -H.arm, 0)
			head.Transparency = fade
			view.moving[index * 3].CFrame = f * CFrame.new(hx, 0.1 + sink, hz) * CFrame.Angles(0, 0, math.pi / 2)
			-- 가장 높이 올라갔을 때 "휙"
			local swing = math.cos(Traps.phase(motion, index, now))
			local last = view.lastSwing[index]
			if last and near and not ghost and (last > 0) ~= (swing > 0) then
				Sfx.play("whoosh")
			end
			view.lastSwing[index] = swing
		end
	elseif view.kind == "bridge" then
		for index = 1, BR.planks do
			local state = Traps.plank(motion, index, now)
			local plank = view.moving[index]
			plank.CFrame = f * CFrame.new(Traps.ZONE0 + (index - 0.5) * BR.len, -0.5 + sink, 0)
			local off = state == "off" and not ghost
			plank.CanCollide = not off and alpha >= 1
			plank.Transparency = if off then 0.88 else fade
			local warn = state ~= "on"
			-- 사라지기 0.6초 전부터 깜박이고 색이 바뀐다
			plank.Color = if warn and (off or math.floor(now * 10) % 2 == 0) then DANGER elseif warn then WARN else PLANK
			if warn and not view.lastWarn[index] and near and not ghost then
				Sfx.play("blink")
			end
			view.lastWarn[index] = warn
		end
	elseif view.kind == "stones" then
		local gap, width, len = Traps.stones(motion, now)
		for index = 1, Traps.STONES.gaps - 1 do
			local stone = view.moving[index]
			stone.Size = Vector3.new(len, 2, width)
			stone.CFrame = f * CFrame.new(Traps.stoneStart(gap, len, index) + len / 2, -1 + sink, 0)
			stone.CanCollide = alpha >= 1
			stone.Transparency = fade
		end
	end
	-- 바닥을 따로 그리는 함정은, 다 솟으면 이 칸의 평평한 바닥을 치운다(해 없이 지나는 동안은 둔다).
	setZone(view, Traps.ownsFloor(view.kind) and alpha >= 1 and immuneCell ~= view.cell)
	view.ghost = ghost

	-- 항아리
	local pot = trap.pot
	if pot ~= view.shownPot then
		view.shownPot = pot
		view.potAt = now
		view.jarLabel.Text = if pot % 1 == 0 then tostring(pot) else string.format("%.1f", pot)
	end
	local punch = math.max(0, 1 - (now - view.potAt) / 0.4)
	local size = (3 + math.min(pot, 20) * 0.4) * (1 + 0.35 * punch) * (0.3 + 0.7 * alpha)
	local wobble = math.sin(now * (3 + pot * 0.4)) * math.min(2, pot * 0.14) -- 공이라 돌리면 안 보인다. 옆으로 흔든다
	view.jar.Size = Vector3.new(size, size, size)
	view.jar.CFrame = f * CFrame.new(ZONE_MID, 13 + size / 2 + sink * 0.5 + math.abs(wobble) * 0.4, wobble)
	view.stars.Text = string.rep("★", motion.level + 1)

	local me = ClientState.me()
	if mine and view.sideOpen ~= nil and near then
		-- 내가 이 칸을 지나는 동안에는 옆길을 바꾸지 않는다(발밑에서 사라지면 억울하게 자폭한다).
		return
	end
	if mine and me then
		setSide(view, Rules.rideOpen(trap.rides, me.noRide, ClientState.timeLeft()), true)
	else
		setSide(view, false, false)
	end
end

local function kill(view: View, why: string, now: number)
	view.dying = now
	view.dyingWhy = why
	setZone(view, false)
	if view.side then
		for _, part in view.side do
			part:Destroy()
		end
		view.side = nil
	end
	for _, part in view.moving do
		part.CanCollide = false
	end
	table.insert(dying, view)
end

-- 사라지는 연출: 거뒀으면 항아리가 솟구치고, 자폭이면 엎어져 떨어진다. 함정은 아래로 가라앉는다.
local function updateDying(view: View, now: number): boolean
	local u = (now - (view.dying :: number)) / 0.7
	if u >= 1 then
		view.folder:Destroy()
		return false
	end
	for _, part in view.moving do
		part.CFrame = part.CFrame * CFrame.new(0, -0.5, 0)
		part.Transparency = math.max(part.Transparency, u)
	end
	for _, part in view.extra do
		part.Transparency = math.max(part.Transparency, u)
	end
	local jar = view.jar
	if view.dyingWhy == "boom" then
		jar.CFrame = view.frame * CFrame.new(ZONE_MID, 13 - 14 * u * u, 0) * CFrame.Angles(math.pi * math.min(1, u * 2.5), 0, 0)
	elseif view.dyingWhy == "collect" then
		local size = jar.Size.X * 0.9
		jar.Size = Vector3.new(size, size, size)
		jar.CFrame = jar.CFrame * CFrame.new(0, 1.2, 0)
	else
		jar.Transparency = u
	end
	return true
end

function TrapView.update(now: number)
	local traps = ClientState.get().traps
	for cell, view in views do
		local trap = traps[cell]
		if not trap or trap.id ~= view.id then
			views[cell] = nil
			kill(view, "gone", now)
		end
	end
	for cell, trap in traps do
		local view = views[cell]
		if not view then
			view = build(trap)
			views[cell] = view
		end
		updateView(view, trap, now)
	end
	for index = #dying, 1, -1 do
		if not updateDying(dying[index], now) then
			table.remove(dying, index)
		end
	end
end

-- 사건에 맞춰 사라지는 모양을 정한다.
function TrapView.onEvent(event: any)
	if event.e == "gone" then
		local view = views[event.cell]
		if view and view.id == event.id then
			views[event.cell] = nil
			kill(view, event.why, ClientState.now())
		end
	elseif event.e == "state" then
		for cell, view in views do
			setZone(view, false)
			view.folder:Destroy()
			views[cell] = nil
		end
		for _, view in dying do
			view.folder:Destroy()
		end
		table.clear(dying)
	end
end

-- 시험용
function TrapView.views(): { [number]: View }
	return views
end

return TrapView
