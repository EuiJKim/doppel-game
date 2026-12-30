--!strict
-- 책장이 넘어가는 동안 모두를 종이비행기에 태운다.
-- 내 캐릭터는 내 화면이 옮긴다(몸을 고정하고 자리로 띄운다). 다른 사람의 캐릭터는 그 사람 화면이 옮긴다.
-- 종이비행기는 모든 사람의 발밑에 그린다. 내려 준 뒤 자리가 어긋난 캐릭터는 서버가 시작점으로 옮긴다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Body = require(Shared:WaitForChild("Body"))
local Config = require(Shared:WaitForChild("Config"))
local Pages = require(Shared:WaitForChild("Pages"))
local PieceFactory = require(Shared:WaitForChild("PieceFactory"))
local PieceInfo = require(Shared:WaitForChild("PieceInfo"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Flight = {}

local folder: Folder
local planes: { [Player]: Model } = {}
local holding = false -- 내 캐릭터를 고정해 두었는가
local fromPosition: Vector3? = nil
local flightKey = -1

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- 지금 있는 사람들 가운데 번호 순서로 몇 번째인가(모든 화면에서 같은 답이 나온다).
local function orderOf(player: Player): number
	local order = 1
	for _, other in Players:GetPlayers() do
		if other.UserId < player.UserId then
			order += 1
		end
	end
	return order
end

function Flight.isHolding(): boolean
	return holding
end

function Flight.planeCount(): number
	local count = 0
	for _ in planes do
		count += 1
	end
	return count
end

local function releaseCharacter()
	if not holding then
		return
	end
	holding = false
	fromPosition = nil
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = false
	end
end

local function moveMine(now: number)
	local book = ClientState.book()
	local player = Players.LocalPlayer
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not book or not character or not root or not root:IsA("BasePart") or not character:IsDescendantOf(Workspace) then
		holding = false
		return
	end
	if flightKey ~= book.flipAt then
		flightKey = book.flipAt
		fromPosition = nil
	end
	if not holding or not root.Anchored then
		holding = true
		root.Anchored = true
	end
	local from: Vector3 = fromPosition or root.Position
	fromPosition = from
	local order = orderOf(player)
	local sx, sy, sz = Pages.seat(order)
	local offset = Body.feetOffset(character)
	local seat = Vector3.new(sx, sy + offset + math.sin(now * 2 + order) * 0.6, sz)
	local position = seat
	if book.phase == "flip" then
		local times = Pages.schedule(book.prev, book.page, book.flipAt)
		if now < times.foldAt then
			-- 타는 중: 서 있던 자리에서 떠오른다.
			position = from:Lerp(seat, smooth((now - book.flipAt) / Config.Flip.board))
		elseif now >= times.landAt and book.page ~= 0 then
			-- 내리는 중: 새 쪽의 시작점으로 내려간다.
			local page = Pages.get(book.page)
			if page then
				local x, z = Pages.spot(page, order)
				local ground = Vector3.new(x, offset + 0.1, z)
				position = seat:Lerp(ground, smooth((now - times.landAt) / Config.Flip.land))
			end
		end
	end
	root.CFrame = CFrame.new(position) * CFrame.Angles(0, -math.pi / 2, 0)
end

local function updatePlanes(flying: boolean)
	for player, model in planes do
		if not flying or not player:IsDescendantOf(Players) then
			model:Destroy()
			planes[player] = nil
		end
	end
	if not flying then
		return
	end
	local height = PieceInfo.get("PaperPlane").size[2]
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local x, feet, z = Body.feet(character)
		if x then
			local model = planes[player]
			if not model then
				local built = PieceFactory.build("PaperPlane")
				built.Parent = folder
				planes[player] = built
				model = built
			end
			-- 종이비행기의 코는 -Z. 넘김 탭 쪽(+X)을 보게 돌린다.
			model:PivotTo(CFrame.new(x, feet - height, z) * CFrame.Angles(0, -math.pi / 2, 0))
		end
	end
end

function Flight.update()
	local flying = ClientState.flying()
	if flying then
		moveMine(ClientState.now())
	else
		releaseCharacter()
	end
	updatePlanes(flying)
end

function Flight.start()
	folder = Instance.new("Folder")
	folder.Name = "PopupPlanes"
	folder.Parent = Workspace
	Players.LocalPlayer.CharacterAdded:Connect(function()
		holding = false
		fromPosition = nil
	end)
end

return Flight
