--!strict
-- 움직이는 발판(배) 위에 선 내 캐릭터를 발판과 함께 옮긴다.
-- 까닭: 로블록스에서 고정된(Anchored) 파트의 CFrame 을 직접 바꾸면 그 위의 캐릭터는 따라가지 않는다
-- (발판이 발밑에서 미끄러져 나간다). 그래서 발판이 이번 프레임에 움직인 만큼을 내 캐릭터에 더한다.
-- 발판 위에 있는지는 물리에 묻지 않고 쪽 자료의 사각형과 높이로 판단한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Body = require(Shared:WaitForChild("Body"))
local Rules = require(Shared:WaitForChild("Rules"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Rider = {}

local lastKey = ""
local lastOffset: { [string]: Vector3 } = {}

function Rider.update()
	local book = ClientState.book()
	local snap, page = ClientState.snap()
	if not book or not snap or not page or book.phase ~= "play" then
		lastKey = ""
		return
	end
	local key = book.run .. ":" .. book.page
	if key ~= lastKey then
		lastKey = key
		table.clear(lastOffset)
	end
	local character = Players.LocalPlayer.Character
	local x, feet, z = Body.feet(character)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	for _, platform in page.platforms do
		if platform.drive then
			local dx, dy, dz = Rules.slide(platform.drive, snap)
			local offset = Vector3.new(dx, dy, dz)
			local before = lastOffset[platform.id]
			lastOffset[platform.id] = offset
			if before and before ~= offset and x and root and root:IsA("BasePart") and Rules.holds(platform.when, snap) then
				-- 움직이기 전의 자리에서 그 위에 서 있었는가.
				local r = platform.rect
				local onTop = x >= r[1] + before.X - 0.5
					and x <= r[3] + before.X + 0.5
					and z >= r[2] + before.Z - 0.5
					and z <= r[4] + before.Z + 0.5
					and feet >= platform.y + before.Y - 1
					and feet <= platform.y + before.Y + 2.5
				if onTop then
					root.CFrame = root.CFrame + (offset - before)
				end
			end
		end
	end
end

return Rider
