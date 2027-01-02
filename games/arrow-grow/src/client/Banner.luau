--!strict
-- 큰 글씨의 차례. 큰 소식이 작은 소식에 덮이지 않게 줄을 세운다.
-- 큰 글씨는 30초에 둘까지다. 새 화살과 별난 화살이 그 둘째 자리를 쓸 수 있고, 다른 소식은 하나가 이미 떴으면 작은 글씨가 된다.
-- 여러 단계 뛰기만은 이 한도를 받지 않고 언제나 크게 뜬다(뒤의 소식을 작게 만드는 수에는 들어간다).
-- 성문 돌파는 30초 안에 아무것도 없었을 때만 나온다.
--   여러 단계 뛰기 > 새 화살 > 별난 화살 > 빛과 도감의 줄 > 황금 보스와 조각 비 > 성문 > 폭풍. 높은 것은 낮은 것을 바로 밀어내고, 낮은 것은 기다린다.

local TweenService = game:GetService("TweenService")

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Banner = {}

Banner.LEAP = 6 -- 여러 단계를 뛰었다
Banner.ARROW = 5
Banner.RARE = 4
Banner.LIGHT = 3
Banner.GOLDEN = 2.5 -- 황금 보스와 한 번뿐인 상. 환생한 뒤 30초 동안에도 나온다
Banner.PRIZE = 2
Banner.GATE = 1
Banner.STORM = 0 -- 작은 글씨. 다른 글씨가 떠 있으면 나오지 않는다

Banner.LEAST = 1.5 -- 뒤에 기다리는 것이 있어도 이만큼은 보인다(초)
Banner.MOST = 1 -- 기다리는 줄의 길이. 떠 있는 것까지 더해 같은 때의 글씨는 둘까지다
local STAY, FADE = 2.4, 0.8
local POP, POP_SECONDS = 1.35, 0.18
local SIZE = 52
local STORM_SIZE, STORM_STAY = 34, 0.6

Banner.WINDOW = 30
Banner.size = 1 -- 글자 크기의 배율. 좁은 화면에서 Hud 가 줄인다

type Item = { title: string, sub: string, color: Color3, rank: number }
local shown: { number } = {} -- 그동안 큰 글씨가 뜬 때

local title: TextLabel
local sub: TextLabel
local scale: UIScale
local queue: { Item } = {}
local shownAt = -math.huge
local shownRank = -1
local fades: { Tween } = {} -- 지금 떠 있는 글씨가 커졌다 사라지는 움직임
local heldUntil = -math.huge -- 이때까지는 여러 단계 뛰기 말고는 띄우지 않는다
local turn = 0 -- 지금 떠 있는 글씨의 번호. 바뀌면 걸어 둔 차례는 버린다

-- 지난 30초에 뜬 큰 글씨의 수.
local function recent(): number
	while shown[1] and os.clock() - shown[1] >= Banner.WINDOW do
		table.remove(shown, 1)
	end
	return #shown
end

-- 30초 동안 큰 글씨가 없었고 기다리는 것도 없는가.
function Banner.quiet(): boolean
	return recent() == 0 and #queue == 0 and os.clock() >= heldUntil
end

-- 사라짐은 2.4초를 기다렸다 시작한다. 그동안 글씨를 바꾸거나 지우면 기다리던 것이 글씨를 다시 켤 수 있으므로 먼저 멈춘다.
local function still()
	for _, tween in fades do
		tween:Cancel()
	end
	table.clear(fades)
end

local function run(item: Instance, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(item, info, goal)
	table.insert(fades, tween)
	tween:Play()
end

local function draw(item: Item)
	still()
	turn += 1
	shownAt = os.clock()
	shownRank = item.rank
	local flash = item.rank == Banner.STORM
	local small = flash or (item.rank < Banner.LEAP and recent() >= (if item.rank >= Banner.RARE then 2 else 1))
	if not small then
		table.insert(shown, shownAt)
	end
	title.TextSize = math.floor((if small then STORM_SIZE else SIZE) * Banner.size)
	title.Text = item.title
	title.TextColor3 = item.color
	sub.Text = item.sub
	title.TextTransparency = 0
	title.TextStrokeTransparency = 0.2
	sub.TextTransparency = 0
	sub.TextStrokeTransparency = 0.4
	local info = TweenInfo.new(
		if flash then 0.3 else FADE,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In,
		0,
		false,
		if flash then STORM_STAY else STAY
	)
	run(title, info, { TextTransparency = 1, TextStrokeTransparency = 1 })
	run(sub, info, { TextTransparency = 1, TextStrokeTransparency = 1 })
	if ClientState.reduced() or small then
		scale.Scale = 1
	else
		scale.Scale = POP
		run(scale, TweenInfo.new(POP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
	end
end

-- 기다리는 것이 있으면, 지금 것이 제 시간을 채운 뒤에 다음 것을 띄운다.
local function wait()
	if #queue == 0 then
		return
	end
	local mine = turn
	task.delay(math.max(0, math.max(shownAt + Banner.LEAST, heldUntil) - os.clock()), function()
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
	if rank == Banner.GATE and not Banner.quiet() then
		return
	end
	local held = os.clock() < heldUntil and rank < Banner.LEAP
	local busy = held or (age < Banner.LEAST and shownRank > Banner.STORM)
	if rank == Banner.STORM then
		if held or (shownRank > Banner.STORM and age < STAY) or #queue > 0 then
			return
		end
		draw(item)
	elseif (not busy and #queue == 0) or (rank > shownRank and not held) then
		draw(item)
		wait()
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

-- 떠 있는 글씨를 바로 지운다. 기다리는 것은 남는다.
local function wipe()
	still()
	turn += 1
	shownAt = -math.huge
	shownRank = -1
	title.TextTransparency, title.TextStrokeTransparency = 1, 1
	sub.TextTransparency, sub.TextStrokeTransparency = 1, 1
end

-- 뛰기의 쉼: 떠 있던 글씨를 지우고, seconds 동안 온 것은 그 뒤에 띄운다. 0 이면 바로 푼다.
function Banner.hold(seconds: number)
	if seconds > 0 then
		wipe()
	end
	heldUntil = os.clock() + seconds
	wait()
end

-- 모두 치운다(환생 연출을 시작할 때).
function Banner.clear()
	heldUntil = -math.huge
	table.clear(queue)
	wipe()
end

function Banner.start(big: TextLabel, small: TextLabel)
	title, sub = big, small
	scale = Instance.new("UIScale")
	scale.Parent = title
end

return Banner
