--!strict
-- 책장이 넘어가는 동안 모두를 종이비행기에 태운다.
-- 서버가 모든 캐릭터의 몸(HumanoidRootPart)을 고정한다. 고정된 파트는 서버의 것이라 화면이 옮겨도
-- 다른 화면으로 전해지지 않는다. 그래서 각 화면이 "모든 사람"을 같은 식(자리 번호, 시간표, 서버 시각)으로 옮겨 그린다.
-- 다 넘어가면 서버가 모두를 새 쪽의 시작점에 놓고 고정을 푼다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Body = require(Shared:WaitForChild("Body"))
local Config = require(Shared:WaitForChild("Config"))
local Pages = require(Shared:WaitForChild("Pages"))
local PieceFactory = require(Shared:WaitForChild("PieceFactory"))
local PieceInfo = require(Shared:WaitForChild("PieceInfo"))

local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local schedule: Pages.Schedule? = nil
local scheduleKey = -1

local Flight = {}

local folder: Folder
local planes: { [Player]: Model } = {}
local holding = false -- 지금 내 캐릭터를 실어 나르고 있는가
local fromPositions: { [Player]: Vector3 } = {}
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

-- 한 사람의 캐릭터를 비행 자리로 옮긴다(이 화면에서만). 옮겼으면 true.
local function moveOne(player: Player, book: Types.BookState, times: Pages.Schedule?, now: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") or not character:IsDescendantOf(Workspace) then
		fromPositions[player] = nil
		return false
	end
	local from: Vector3 = fromPositions[player] or root.Position
	fromPositions[player] = from
	local order = orderOf(player)
	local sx, sy, sz = Pages.seat(order)
	local offset = Body.feetOffset(character)
	local seat = Vector3.new(sx, sy + offset + math.sin(now * 2 + order) * 0.6, sz)
	local position = seat
	if times then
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
	return true
end

-- 모든 사람을 같은 식으로 옮긴다. 서버가 몸을 고정해 두었으므로 물리와 다투지 않는다.
local function moveAll(now: number)
	local book = ClientState.book()
	if not book then
		holding = false
		return
	end
	if flightKey ~= book.flipAt then
		flightKey = book.flipAt
		table.clear(fromPositions)
	end
	if scheduleKey ~= book.flipAt or not schedule then
		scheduleKey = book.flipAt
		schedule = Pages.schedule(book.prev, book.page, book.flipAt)
	end
	local times = if book.phase == "flip" then schedule else nil
	local mine = false
	for _, player in Players:GetPlayers() do
		local moved = moveOne(player, book, times, now)
		if player == Players.LocalPlayer then
			mine = moved
		end
	end
	holding = mine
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
		moveAll(ClientState.now())
	elseif holding or next(fromPositions) ~= nil then
		holding = false
		table.clear(fromPositions)
	end
	updatePlanes(flying)
end

function Flight.start()
	folder = Instance.new("Folder")
	folder.Name = "PopupPlanes"
	folder.Parent = Workspace
	Players.PlayerRemoving:Connect(function(player: Player)
		fromPositions[player] = nil
	end)
end

return Flight
