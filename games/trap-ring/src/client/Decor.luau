--!strict
-- 길 위의 표시: 칸마다 주인의 색 띠와 얼굴, 내 문 셋에 걸린 함정 이름, 칸 끝의 동전.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("Rules"))

local Build = require(script.Parent:WaitForChild("Build"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Faces = require(script.Parent:WaitForChild("Faces"))

local Decor = {}

local folder: Folder? = nil
local doorLabels: { TextLabel } = {}
local doorParts: { Part } = {}
local coins: { [number]: Part } = {}
local coinBack: { [number]: number } = {}
local shownOffer = ""
local icons: Folder? = nil

local DOOR_COLORS = { bar = { 230, 90, 60 }, hammer = { 200, 70, 160 }, bridge = { 214, 180, 110 }, stones = { 150, 156, 170 } }

-- 문 위의 작은 모양: 함정의 실제 움직이는 부분을 줄여 놓은 것(글을 읽지 않아도 알게).
local function doorIcon(parent: Folder, kind: string, at: CFrame)
	local rgb = Build.color(DOOR_COLORS[kind])
	local function block(size: Vector3, x: number, y: number, z: number, tilt: number?)
		local part = Build.part(parent, "Icon", size, rgb)
		part.CFrame = at * CFrame.new(x, y, z) * CFrame.Angles(tilt or 0, 0, 0)
	end
	if kind == "bar" then
		block(Vector3.new(0.6, 1.4, 0.6), 0, 0, 0)
		block(Vector3.new(0.5, 0.5, 4), 0, 0, 0)
	elseif kind == "hammer" then
		block(Vector3.new(0.3, 2, 0.3), 0, 0.5, -0.45, 0.45)
		block(Vector3.new(1.2, 1.2, 1.2), 0, -0.6, 0.1, 0.45)
	elseif kind == "bridge" then
		for index = -1, 1 do
			block(Vector3.new(0.5, 0.3, 1.1), 0, 0, index * 1.4)
		end
	else
		block(Vector3.new(1, 1, 1.2), 0, 0, -1.1)
		block(Vector3.new(1, 1, 1.2), 0, 0, 1.1)
	end
end

local function rebuild()
	if folder then
		folder:Destroy()
	end
	doorLabels, doorParts, coins, coinBack = {}, {}, {}, {}
	shownOffer = ""
	icons = nil
	local state = ClientState.get()
	local root = Build.folder("Decor")
	folder = root
	for cell = 0, Config.CELLS - 1 do
		local coin = Build.part(root, "Coin" .. cell, Vector3.new(0.3, 1.6, 1.6), Color3.fromRGB(255, 220, 90))
		coin.Shape = Enum.PartType.Cylinder
		coin.Material = Enum.Material.Neon
		coin.CFrame = Build.cellFrame(cell) * CFrame.new(Config.CELL_LEN - 2, 2.2, 0) * CFrame.Angles(0, math.pi / 2, 0)
		coins[cell] = coin
	end
	for _, seat in state.seats do
		local f = Build.cellFrame(seat.mine)
		local color = Build.seatColor(seat.id)
		local mine = seat.id == state.you
		-- 칸 시작의 색 띠(누구의 칸인가)
		local strip = Build.part(root, "Owner" .. seat.id, Vector3.new(1, 0.14, Config.LANE_HALF * 2), color)
		strip.CFrame = f * CFrame.new(Config.PAD - 0.5, 0.07, 0)
		-- 깃대와 얼굴(길의 안쪽, 맞은편에서 보이는 쪽)
		local pole = Build.part(root, "Pole" .. seat.id, Vector3.new(0.5, 9, 0.5), color)
		pole.CFrame = f * CFrame.new(2, 4.5, -Config.LANE_HALF - 0.6)
		local face = Instance.new("BillboardGui")
		face.Name = "Face"
		face.Size = if mine then UDim2.fromOffset(46, 46) else UDim2.fromScale(3.4, 3.4)
		face.StudsOffset = Vector3.new(0, 6, 0)
		face.AlwaysOnTop = mine
		face.Parent = pole
		Faces.badge(face, seat).Size = UDim2.fromScale(1, 1)
		if mine then
			local sign = Build.sign(pole, "내 칸", color, Vector2.new(5, 2), Vector2.new(70, 26))
			sign.StudsOffset = Vector3.new(0, 9, 0)
			sign.AlwaysOnTop = true
		end
	end
	-- 내 문 셋: 문마다 함정 이름과 색
	local me = ClientState.me()
	if me then
		local f = Build.cellFrame(me.gate)
		for door = 1, 3 do
			local z = (door - 2) * Config.DOOR_W
			local mat = Build.part(root, "Door" .. door, Vector3.new(5, 0.12, Config.DOOR_W - 1), Color3.new(1, 1, 1))
			mat.CFrame = f * CFrame.new(-3, 0.06, z)
			local holder = Build.part(root, "DoorSign" .. door, Vector3.new(0.2, 0.2, 0.2), Color3.new(1, 1, 1))
			holder.Transparency = 1
			holder.CFrame = f * CFrame.new(0.5, 8.2, z)
			local _, label = Build.sign(holder, "", Color3.new(1, 1, 1), Vector2.new(Config.DOOR_W - 0.4, 2.2))
			doorLabels[door] = label
			doorParts[door] = mat
		end
	end
end

function Decor.update(now: number)
	local state = ClientState.get()
	local me = ClientState.me()
	if me and #doorLabels == 3 then
		-- 이미 함정이 있거나 깔 시간이 모자라면 문은 비어 있다.
		local open = ClientState.myTrap() == nil
			and state.traps[me.mine] == nil
			and state.phase == "run"
			and (state.endT - now) > Rules.layMin(me :: any)
		local key = if open then table.concat(me.offer, ",") else "-"
		if key ~= shownOffer then
			shownOffer = key
			if icons then
				icons:Destroy()
				icons = nil
			end
			local holder: Folder? = nil
			if open and folder then
				local made = Instance.new("Folder")
				made.Name = "Icons"
				made.Parent = folder
				icons, holder = made, made
			end
			for door = 1, 3 do
				local kind = me.offer[door]
				doorLabels[door].Text = if open and kind then Config.KIND_NAMES[kind] else ""
				if holder and kind then
					doorIcon(holder, kind, Build.cellFrame(me.gate) * CFrame.new(0.5, 6, (door - 2) * Config.DOOR_W))
				end
				local rgb = if open and kind then DOOR_COLORS[kind] else { 70, 72, 80 }
				doorParts[door].Color = Build.color(rgb)
			end
		end
	end
	for cell, back in coinBack do
		if now >= back then
			coinBack[cell] = nil
			coins[cell].Transparency = 0
		end
	end
end

-- 칸을 지나며 동전을 먹는다(보이는 것만. 점수는 서버가 칸마다 준다).
function Decor.takeCoin(cell: number)
	local coin = coins[cell]
	if coin then
		coin.Transparency = 1
		coinBack[cell] = ClientState.now() + 6
	end
end

function Decor.onEvent(event: any)
	if event.e == "state" or event.e == "seat" then
		rebuild()
	end
end

return Decor
