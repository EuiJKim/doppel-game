--!strict
-- 큰 글씨의 차례. 큰 소식이 작은 소식에 덮이지 않게 줄을 세운다.
--   새 화살 > 빛 > 황금 보스와 조각 비 > 성문 > 폭풍. 높은 것은 낮은 것을 바로 밀어내고, 낮은 것은 기다린다.

local TweenService = game:GetService("TweenService")

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Banner = {}

Banner.ARROW = 4
Banner.LIGHT = 3
Banner.PRIZE = 2
Banner.GATE = 1
Banner.STORM = 0 -- 작은 글씨. 다른 글씨가 떠 있으면 나오지 않는다

Banner.LEAST = 1.5 -- 뒤에 기다리는 것이 있어도 이만큼은 보인다(초)
Banner.MOST = 2 -- 기다리는 줄의 길이
local STAY, FADE = 2.4, 0.8
local POP, POP_SECONDS = 1.35, 0.18
local SIZE = 52
local STORM_SIZE, STORM_STAY = 34, 0.6

type Item = { title: string, sub: string, color: Color3, rank: number }

local title: TextLabel
local sub: TextLabel
local scale: UIScale
local queue: { Item } = {}
local shownAt = -math.huge
local shownRank = -1
local turn = 0 -- 지금 떠 있는 글씨의 번호. 바뀌면 걸어 둔 차례는 버린다

local function draw(item: Item)
	turn += 1
	shownAt = os.clock()
	shownRank = item.rank
	local small = item.rank == Banner.STORM
	title.TextSize = if small then STORM_SIZE else SIZE
	title.Text = item.title
	title.TextColor3 = item.color
	sub.Text = item.sub
	title.TextTransparency = 0
	title.TextStrokeTransparency = 0.2
	sub.TextTransparency = 0
	sub.TextStrokeTransparency = 0.4
	local info = TweenInfo.new(
		if small then 0.3 else FADE,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In,
		0,
		false,
		if small then STORM_STAY else STAY
	)
	TweenService:Create(title, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(sub, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	if ClientState.reduced() or small then
		scale.Scale = 1
	else
		scale.Scale = POP
		TweenService:Create(scale, TweenInfo.new(POP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

-- 기다리는 것이 있으면, 지금 것이 제 시간을 채운 뒤에 다음 것을 띄운다.
local function wait()
	if #queue == 0 then
		return
	end
	local mine = turn
	task.delay(math.max(0, shownAt + Banner.LEAST - os.clock()), function()
		if mine ~= turn then
			return
		end
		local item = table.remove(queue, 1)
		if item then
			draw(item)
			wait()
		end
	end)
end

function Banner.show(text: string, under: string, color: Color3, rank: number)
	local item: Item = { title = text, sub = under, color = color, rank = rank }
	local age = os.clock() - shownAt
	local busy = age < Banner.LEAST and shownRank > Banner.STORM
	if rank == Banner.STORM then
		if (shownRank > Banner.STORM and age < STAY) or #queue > 0 then
			return
		end
		draw(item)
	elseif (not busy and #queue == 0) or rank > shownRank then
		draw(item)
		wait()
	elseif rank == Banner.GATE and shownRank == Banner.ARROW then
		return -- 새 화살이 떠 있으면 성문 소식은 건너뛴다
	else
		local at = #queue + 1
		for index, other in queue do
			if rank > other.rank then
				at = index
				break
			end
		end
		table.insert(queue, at, item)
		if #queue > Banner.MOST then
			table.remove(queue)
		end
		wait()
	end
end

-- 기다리는 글씨의 수.
function Banner.waiting(): number
	return #queue
end

-- 모두 치운다(환생 연출을 시작할 때).
function Banner.clear()
	turn += 1
	table.clear(queue)
	shownAt = -math.huge
	shownRank = -1
	title.TextTransparency, title.TextStrokeTransparency = 1, 1
	sub.TextTransparency, sub.TextStrokeTransparency = 1, 1
end

function Banner.start(big: TextLabel, small: TextLabel)
	title, sub = big, small
	scale = Instance.new("UIScale")
	scale.Parent = title
end

return Banner
