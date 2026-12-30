--!strict
-- 종이 용을 그린다(5쪽).
-- 서버가 알려 준 용의 상태(무엇을, 언제부터)에 맞춰 동작 자료를 재생한다. 재생은 vendor/AnimKit 의 AnimPlayer 가 맡는다.
--   보이지 않는 골격(RigBuilder, cframe 모드)을 AnimPlayer 가 움직이고, 종이 조각 묶음이 관절마다 그 골격을 따라간다.
--   접힌 마디는 골격 파트의 크기 배율을 읽어 조각 묶음 안의 파트 위치와 크기에 곱한다.
-- 골격·동작 자료나 재생 모듈이 없으면 상자 대역이 자체 곡선으로 움직인다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Dragon = require(Shared:WaitForChild("Dragon"))
local DragonClips = require(Shared:WaitForChild("DragonClips"))
local PieceFactory = require(Shared:WaitForChild("PieceFactory"))
local Pages = require(Shared:WaitForChild("Pages"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local DragonView = {}

type Skin = {
	proxy: BasePart, -- 골격의 파트(보이지 않는다)
	baseSize: Vector3,
	center: Vector3,
	offset: CFrame, -- 관절 틀에서 본 조각 원점
	parts: { BasePart },
	locals: { CFrame }, -- 조각 원점에서 본 파트의 자리
	sizes: { Vector3 },
	axes: { { number }? }, -- 파트의 X·Y·Z 축이 조각의 어느 축(1~3)과 나란한가. 비스듬한 파트는 nil
}

local D = Config.Dragon
local HOME = CFrame.new(D.at[1], D.at[2], D.at[3])

local folder: Folder? = nil
local player: any = nil
local tracks: { [string]: any } = {}
local skins: { Skin } = {}
local moveParts: { BasePart } = {}
local moveCFrames: { CFrame } = {}
local standIn: Model? = nil -- 자료가 없을 때의 대역
local shadow: Model? = nil
local windStrip: Part? = nil

local shownKey = ""
local foldsShown = 0
local yaw = 0
local visible = false
local mode = "none" -- "rig" | "standin" | "none"

function DragonView.mode(): string
	return mode
end

function DragonView.isVisible(): boolean
	return visible
end

function DragonView.playing(): { string }
	local names: { string } = {}
	for name, track in tracks do
		if track.IsPlaying then
			table.insert(names, name)
		end
	end
	table.sort(names)
	return names
end

-- 골격 파트 하나의 지금 크기 배율(접힌 마디는 y 가 0.15).
function DragonView.jointScale(partName: string): Vector3?
	for _, skin in skins do
		if skin.proxy.Name == partName then
			return skin.proxy.Size / skin.baseSize
		end
	end
	return nil
end

-- 파트의 세 축이 조각의 축과 나란하면 어느 축인지 돌려준다(비스듬하면 nil).
local function alignedAxes(l: CFrame): { number }?
	local result: { number } = {}
	for _, v in { l.XVector, l.YVector, l.ZVector } do
		local ax, ay, az = math.abs(v.X), math.abs(v.Y), math.abs(v.Z)
		if ax > 0.999 then
			table.insert(result, 1)
		elseif ay > 0.999 then
			table.insert(result, 2)
		elseif az > 0.999 then
			table.insert(result, 3)
		else
			return nil
		end
	end
	return result
end

local function pick(scale: Vector3, axis: number): number
	return if axis == 1 then scale.X elseif axis == 2 then scale.Y else scale.Z
end

local function destroy()
	if player then
		player:Destroy()
		player = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(tracks)
	table.clear(skins)
	standIn = nil
	shadow = nil
	windStrip = nil
	shownKey = ""
	foldsShown = 0
	visible = false
	mode = "none"
end

local function buildRig(parent: Folder): boolean
	local kit = DragonClips.kit()
	local rig = DragonClips.rig()
	if not kit or not rig or Config.FORCE_STAND_IN then
		return false
	end
	local model = kit.RigBuilder.build(rig, { motors = false }) :: Model
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Transparency = 1
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
			item.CastShadow = false
		end
	end
	model.Parent = parent
	-- 재생기는 직접 돌린다(Start 를 부르지 않고 매 프레임 Step).
	player = kit.AnimPlayer.forModel(model, { mode = "cframe", rig = rig, origin = HOME })
	for _, name in DragonClips.NAMES do
		local data = DragonClips.data(name)
		if data then
			local options: any = {}
			if name == "Idle" then
				options = { looped = true, additive = true }
			elseif string.sub(name, 1, 4) == "Fold" then
				options = { holdLast = true }
			end
			tracks[name] = player:LoadAnimation(data, options)
		end
	end
	for _, joint in rig.joints do
		local proxy = model:FindFirstChild(joint.part, true)
		if proxy and proxy:IsA("BasePart") and type(joint.piece) == "string" then
			local piece = PieceFactory.buildRaw(joint.piece, joint.pieceScale or 1)
			piece.Name = joint.part .. "Skin"
			local origin = piece:GetPivot()
			local c = joint.pieceCFrame
			local offset = CFrame.new()
			if type(c) == "table" and #c == 12 then
				offset = CFrame.new(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12])
			end
			local center = joint.center or { 0, 0, 0 }
			local skin: Skin = {
				proxy = proxy,
				baseSize = proxy.Size,
				center = Vector3.new(center[1], center[2], center[3]),
				offset = offset,
				parts = {},
				locals = {},
				sizes = {},
				axes = {},
			}
			for _, item in piece:GetDescendants() do
				if item:IsA("BasePart") then
					table.insert(skin.parts, item)
					local l = origin:ToObjectSpace(item.CFrame)
					table.insert(skin.locals, l)
					table.insert(skin.sizes, item.Size)
					skin.axes[#skin.parts] = alignedAxes(l)
				end
			end
			piece.Parent = parent
			table.insert(skins, skin)
		end
	end
	return true
end

local function build()
	destroy()
	local parent = Instance.new("Folder")
	parent.Name = "PopupDragon"
	folder = parent
	if buildRig(parent) then
		mode = "rig"
	else
		-- 대역: 몸통과 머리 상자.
		local model = Instance.new("Model")
		model.Name = "DragonStandIn"
		for _, spec in { { "Body", 12, 12, 12, 6 }, { "Head", 10, 8, 14, 26 } } :: { { any } } do
			local part = Instance.new("Part")
			part.Name = spec[1]
			part.Size = Vector3.new(spec[2], spec[3], spec[4])
			part.CFrame = HOME * CFrame.new(0, spec[5], 0)
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Color = Theme.Paper.coral
			part.Material = Enum.Material.SmoothPlastic
			part.Parent = model
		end
		model.Parent = parent
		standIn = model
		mode = "standin"
	end
	local shadowModel = PieceFactory.build("SlamShadow")
	shadow = shadowModel
	local strip = Instance.new("Part")
	strip.Name = "WindWarning"
	strip.Size = Vector3.new(D.windSpan, 0.12, Config.Page.depth)
	strip.Anchored = true
	strip.CanCollide = false
	strip.CanTouch = false
	strip.CanQuery = false
	strip.CastShadow = false
	strip.Material = Enum.Material.SmoothPlastic
	strip.Color = Theme.Paper.white
	strip.Transparency = 0.55
	windStrip = strip
	parent.Parent = Workspace
end

-- 조각 묶음을 골격에 맞춘다.
local function applySkins()
	table.clear(moveParts)
	table.clear(moveCFrames)
	for _, skin in skins do
		local scale = skin.proxy.Size / skin.baseSize
		local scaled = math.abs(scale.X - 1) + math.abs(scale.Y - 1) + math.abs(scale.Z - 1) > 1e-3
		-- 골격 파트는 관절 틀 * 중심(배율이 곱해진 값)에 놓인다. 거꾸로 풀어 관절 틀을 얻는다.
		local jointFrame = skin.proxy.CFrame * CFrame.new(-(skin.center * scale))
		local o = skin.offset
		local origin = jointFrame * (o.Rotation + o.Position * scale)
		for index, part in skin.parts do
			local l = skin.locals[index]
			if scaled then
				table.insert(moveCFrames, origin * (l.Rotation + l.Position * scale))
				-- 축에 나란한 상자만 크기를 바꾼다(비스듬한 파트는 자리만 옮긴다).
				local axes = skin.axes[index]
				local size = skin.sizes[index]
				if axes then
					size = Vector3.new(size.X * pick(scale, axes[1]), size.Y * pick(scale, axes[2]), size.Z * pick(scale, axes[3]))
				end
				if part.Size ~= size then
					part.Size = size
				end
			else
				table.insert(moveCFrames, origin * l)
				if part.Size ~= skin.sizes[index] then
					part.Size = skin.sizes[index]
				end
			end
			table.insert(moveParts, part)
		end
	end
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function play(name: string, offset: number, fade: number)
	local track = tracks[name]
	if track then
		track:Play(fade, 1, 1, math.max(0, offset))
	end
end

local function stop(name: string, fade: number)
	local track = tracks[name]
	if track and track.IsPlaying then
		track:Stop(fade)
	end
end

-- 공격 동작이 시작한 시각(예고가 시작한 때).
local function attackStart(dragon: Types.DragonState): number?
	local warn = DragonClips.hitTime(dragon.attack)
	if dragon.phase == "warn" then
		return dragon.at + DragonClips.lead(dragon.attack)
	elseif dragon.phase == "strike" then
		return dragon.at - warn
	elseif dragon.phase == "rest" then
		return dragon.at - warn - D.strike
	end
	return nil
end

local function syncTracks(dragon: Types.DragonState, now: number, away: number?)
	local started = attackStart(dragon)
	local begun = started ~= nil and now >= started
	local key = dragon.phase
		.. ":"
		.. dragon.attack
		.. ":"
		.. tostring(started or 0)
		.. ":"
		.. tostring(begun)
		.. ":"
		.. dragon.tabs
		.. ":"
		.. tostring(away ~= nil)
	if key == shownKey then
		return
	end
	local first = shownKey == ""
	shownKey = key
	if not tracks.Idle or not tracks.Idle.IsPlaying then
		play("Idle", now % 4, 0)
	end
	-- 접힌 마디: 이미 접혀 있던 것은 끝 자세로, 방금 접힌 것은 처음부터.
	while foldsShown < dragon.tabs and foldsShown < D.tabs do
		foldsShown += 1
		local name = "FoldSegment" .. foldsShown
		local fresh = not first and foldsShown == dragon.tabs and dragon.phase == "hurt"
		play(name, if fresh then now - dragon.at else 10, if fresh then 0.05 else 0)
	end
	if away then
		stop("Slam", 0.1)
		stop("Wind", 0.1)
		play("FoldAway", now - away, 0.1)
		return
	end
	local clip = if dragon.attack == "slam" then "Slam" else "Wind"
	local other = if clip == "Slam" then "Wind" else "Slam"
	stop(other, 0.15)
	local length = DragonClips.length(clip) or 0
	if started and now >= started and now - started < length then
		play(clip, now - started, 0.1)
	else
		stop(clip, 0.2)
	end
end

local function updateWarnings(dragon: Types.DragonState, now: number, parent: Folder)
	local slam = shadow
	local strip = windStrip
	local warning = dragon.phase == "warn" or dragon.phase == "strike"
	if slam then
		if warning and dragon.attack == "slam" then
			-- 그림자가 점점 또렷해진다(작게 시작해 판정 크기까지).
			local k = if dragon.phase == "strike"
				then 1
				else math.clamp((now - dragon.at) / math.max(0.1, dragon.untilAt - dragon.at), 0, 1)
			-- 바닥 색종이(윗면이 0.2 아래)보다 위에 둔다. 같은 높이에서 겹치면 깜빡거린다.
			slam:ScaleTo(math.max(0.05, (0.35 + 0.65 * k) * (D.slamRadius * 2 / 14)))
			slam:PivotTo(CFrame.new(dragon.tx, 0.24, dragon.tz))
			slam.Parent = parent
		else
			slam.Parent = nil
		end
	end
	if strip then
		if warning and dragon.attack ~= "slam" then
			local side = if dragon.attack == "windL" then -1 else 1
			strip.CFrame = CFrame.new(side * D.windSpan / 2, 0.32, 0)
			strip.Transparency = if dragon.phase == "strike" then 0.25 else 0.45 + 0.25 * math.sin(now * 14)
			strip.Parent = parent
		else
			strip.Parent = nil
		end
	end
end

function DragonView.update(dt: number)
	local book = ClientState.book()
	if not book then
		return
	end
	local now = ClientState.now()
	local last = Config.PAGES
	-- 용이 보이는 때: 5쪽에서 놀 때, 5쪽이 솟은 뒤, 5쪽에서 책이 덮이며 용이 접혀 들어갈 때.
	local away: number? = nil
	local show = false
	local riseT = 10
	if book.page == last then
		show = book.phase == "play" or now >= book.riseAt
		riseT = now - book.riseAt
	elseif book.phase == "flip" and book.prev == last then
		local times = Pages.schedule(book.prev, book.page, book.flipAt)
		away = book.flipAt
		show = now < times.turnAt
	end
	if not show then
		if folder then
			destroy()
		end
		return
	end
	if not folder then
		build()
	end
	local parent = folder :: Folder
	visible = true
	local dragon = book.dragon

	-- 몸의 방향: 내려찍기는 겨냥한 쪽, 바람은 부는 쪽으로 조금 돈다.
	local wantYaw = 0
	if away == nil and (dragon.phase == "warn" or dragon.phase == "strike") then
		if dragon.attack == "slam" then
			wantYaw = Dragon.yawTo(dragon.tx, dragon.tz)
		else
			wantYaw = if dragon.attack == "windL" then -35 else 35
		end
	end
	yaw += (wantYaw - yaw) * math.min(1, dt * 6)
	-- 쪽이 솟을 때 용도 아래에서 올라온다.
	local lift = if riseT < 1 then -40 * (1 - math.clamp(riseT, 0, 1)) ^ 2 else 0
	local origin = HOME * CFrame.new(0, lift, 0) * CFrame.Angles(0, math.rad(yaw), 0)

	if mode == "rig" then
		syncTracks(dragon, now, away)
		player.Adapter.Origin = origin
		player:Step(dt)
		applySkins()
		if away and now - away >= (DragonClips.marker("FoldAway", "Hidden") or 2.4) then
			for _, skin in skins do
				for _, part in skin.parts do
					part.Transparency = 1
				end
			end
		end
	elseif standIn then
		-- 대역의 자체 곡선: 숨쉬기, 머리 내려찍기, 마디만큼 낮아지기.
		local body = standIn:FindFirstChild("Body")
		local head = standIn:FindFirstChild("Head")
		local neck = 20 * (1 - 0.28 * math.min(dragon.tabs, D.tabs)) + math.sin(now * 1.6) * 0.6
		local reach, drop = 4, 0
		local started = attackStart(dragon)
		if started and dragon.attack == "slam" then
			local t = now - started
			local warn = DragonClips.hitTime("slam")
			if t < warn then
				drop = -3 * math.sin(math.clamp(t / warn, 0, 1) * math.pi / 2) -- 움찔: 반대로 든다
			else
				local k = math.clamp(1 - (t - warn - D.strike) / 0.8, 0, 1)
				drop = (neck + 2) * k
				reach = 4 + (DragonClips.slamReach() - 4) * k
			end
		end
		if away then
			neck = math.max(0, neck * (1 - (now - away) / 1.5))
		end
		if body and body:IsA("BasePart") then
			body.CFrame = origin * CFrame.new(0, 6, 0)
		end
		if head and head:IsA("BasePart") then
			head.CFrame = origin * CFrame.new(0, math.max(4, 6 + neck - drop), reach)
		end
	end
	if away then
		updateWarnings(Dragon.new(now, false), now, parent)
	else
		updateWarnings(dragon, now, parent)
	end
end

function DragonView.start() end

return DragonView
