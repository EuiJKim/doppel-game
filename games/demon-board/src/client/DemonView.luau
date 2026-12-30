--!strict
-- 3D 왕좌의 방에 선 마왕. 골격(Pieces/DemonRig)과 동작 자료(DemonAnims)를 AnimKit 재생기로 돌린다.
-- 서버는 마왕의 몸을 만들지 않는다. 화면마다 따로 만들고, 판의 사건에 맞춰 동작만 고른다(판정과 무관한 연출).
-- 골격이나 재생 모듈이 없으면 상자 두 개로 세우고, 동작 자료가 없으면 그 동작은 건너뛴다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PieceFactory = require(Shared:WaitForChild("PieceFactory"))
local Theme = require(Shared:WaitForChild("Theme"))

local Client = script.Parent
local ClientState = require(Client:WaitForChild("ClientState"))

local DemonView = {}

DemonView.NAMES = { "Idle", "Declare", "Laugh", "Rage", "Defeated", "Flinch", "Slam" }

type Skin = { proxy: BasePart, center: Vector3, offset: CFrame, parts: { BasePart }, locals: { CFrame } }

local mode = "none" -- "rig" | "standin" | "none"
local player: any = nil
local tracks: { [string]: any } = {}
local skins: { Skin } = {}
local moveParts: { BasePart } = {}
local moveCFrames: { CFrame } = {}
local current = ""
local busyUntil = 0
local played: { [string]: number } = {}

local function home(): CFrame
	local d = Config.Room.demon
	return CFrame.new(d[1], d[2], d[3])
end

local function module(folderName: string, name: string, format: string): any
	local holder = Shared:FindFirstChild(folderName)
	local found = holder and holder:FindFirstChild(name)
	if found and found:IsA("ModuleScript") then
		local ok, data = pcall(require, found)
		if ok and type(data) == "table" and data.format == format then
			return data
		end
	end
	return nil
end

local function kit(): any
	local vendor = Shared:FindFirstChild("vendor")
	local found = vendor and vendor:FindFirstChild("AnimKit")
	if found and found:IsA("ModuleScript") then
		local ok, result = pcall(require, found)
		if ok then
			return result
		end
		warn("[마왕의 판] 애니메이션 모듈을 읽지 못했습니다: " .. tostring(result))
	end
	return nil
end

local function buildRig(parent: Folder): boolean
	local animKit = kit()
	local rig = module("Pieces", "DemonRig", "doppel-rig-rt")
	if not animKit or not rig or Config.FORCE_STAND_IN then
		return false
	end
	local model = animKit.RigBuilder.build(rig, { motors = false }) :: Model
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
	-- 재생기는 직접 돌린다(Start 를 부르지 않고 프레임마다 Step).
	player = animKit.AnimPlayer.forModel(model, { mode = "cframe", rig = rig, origin = home() })
	for _, name in DemonView.NAMES do
		local data = module("DemonAnims", name, "doppel-anim")
		if data then
			local options: any = {}
			if name == "Idle" then
				options = { looped = true }
			elseif name == "Defeated" then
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
			local skin: Skin =
				{ proxy = proxy, center = Vector3.new(center[1], center[2], center[3]), offset = offset, parts = {}, locals = {} }
			for _, item in piece:GetDescendants() do
				if item:IsA("BasePart") then
					item.Anchored = true
					item.CanCollide = false
					item.CanTouch = false
					item.CanQuery = false
					table.insert(skin.parts, item)
					table.insert(skin.locals, origin:ToObjectSpace(item.CFrame))
				end
			end
			piece.Parent = parent
			table.insert(skins, skin)
		end
	end
	return true
end

-- 조각 묶음을 골격에 맞춘다(한 번의 BulkMoveTo).
local function applySkins()
	table.clear(moveParts)
	table.clear(moveCFrames)
	for _, skin in skins do
		-- 골격 파트는 관절 틀 * 중심에 놓인다. 거꾸로 풀어 관절 틀을 얻는다.
		local origin = skin.proxy.CFrame * CFrame.new(-skin.center) * skin.offset
		for index, part in skin.parts do
			table.insert(moveParts, part)
			table.insert(moveCFrames, origin * skin.locals[index])
		end
	end
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function build()
	local parent = Instance.new("Folder")
	parent.Name = "DemonKing"
	local ok, result = pcall(buildRig, parent)
	if ok and result then
		mode = "rig"
	else
		if not ok then
			warn("[마왕의 판] 마왕의 골격을 만들지 못해 대역으로 세웁니다: " .. tostring(result))
		end
		player = nil
		table.clear(tracks)
		table.clear(skins)
		parent:ClearAllChildren()
		for _, spec in { { "Body", 8, 12, 5, 6 }, { "Head", 4, 4, 4, 14 } } :: { { any } } do
			local part = Instance.new("Part")
			part.Name = spec[1]
			part.Size = Vector3.new(spec[2], spec[3], spec[4])
			part.CFrame = home() * CFrame.new(0, spec[5], 0)
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Color = Theme.StandIn.Demon
			part.Material = Enum.Material.SmoothPlastic
			part.Parent = parent
		end
		mode = "standin"
	end
	parent.Parent = Workspace
end

function DemonView.mode(): string
	return mode
end

-- 지금 틀고 있는 동작과, 동작마다 튼 횟수(시험이 본다).
function DemonView.current(): string
	return current
end

function DemonView.count(name: string): number
	return played[name] or 0
end

-- 한 번 트는 동작. force 가 아니면 다른 동작이 도는 동안에는 건너뛴다.
function DemonView.play(name: string, force: boolean?)
	local now = os.clock()
	if not force and now < busyUntil then
		return
	end
	played[name] = (played[name] or 0) + 1
	current = name
	local track = tracks[name]
	if not track then
		busyUntil = now + 0.5
		return
	end
	for other, item in tracks do
		if other ~= "Idle" and other ~= name and item.IsPlaying then
			item:Stop(0.15)
		end
	end
	track:Play(0.15, 1, 1)
	busyUntil = now + (if name == "Defeated" then math.huge else math.max(0.3, (track.Length or 1) - 0.15))
end

local function calm()
	busyUntil = 0
	current = "Idle"
	for name, item in tracks do
		if name ~= "Idle" and item.IsPlaying then
			item:Stop(0.3)
		end
	end
end

local function onEvent(event: { any })
	local name = event[1]
	local state = ClientState.get()
	if name == "phase" then
		if event[2] == "declare" then
			DemonView.play(if state.plan and state.plan.mood == "angry" then "Rage" else "Declare", true)
		elseif event[2] == "raid" and state.wave > 0 then
			DemonView.play("Slam", true)
		end
	elseif name == "leak" then
		DemonView.play("Laugh")
	elseif name == "kill" and event[6] == true then
		DemonView.play("Flinch")
	elseif name == "perfect" then
		DemonView.play("Rage", true)
	elseif name == "result" then
		DemonView.play(if event[2] == true then "Defeated" else "Laugh", true)
	end
end

function DemonView.update(dt: number)
	if mode ~= "rig" or not player then
		return
	end
	if current ~= "Idle" and current ~= "Defeated" and os.clock() >= busyUntil then
		current = "Idle"
	end
	player:Step(dt)
	applySkins()
end

function DemonView.start()
	build()
	local idle = tracks.Idle
	if idle then
		idle:Play(0, 1, 1)
	end
	current = "Idle"
	ClientState.event:Connect(onEvent)
	ClientState.reset:Connect(calm)
end

return DemonView
