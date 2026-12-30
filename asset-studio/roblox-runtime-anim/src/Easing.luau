--!strict
-- 이징 모음. 번호(1부터)는 asset-studio/anim/curves.py 의 EASINGS 순서 + 1 이다.
-- 구운 자료의 e 배열은 0부터 세는 번호를 적는다 → Easing.byId[e + 1].

local C1 = 1.70158
local C2 = C1 * 1.525
local C3 = C1 + 1

local function outBounce(t: number): number
	local n1, d1 = 7.5625, 2.75
	if t < 1 / d1 then
		return n1 * t * t
	elseif t < 2 / d1 then
		t -= 1.5 / d1
		return n1 * t * t + 0.75
	elseif t < 2.5 / d1 then
		t -= 2.25 / d1
		return n1 * t * t + 0.9375
	end
	t -= 2.625 / d1
	return n1 * t * t + 0.984375
end

local function inOut(p: number): (number) -> number
	return function(t: number): number
		if t < 0.5 then
			return (2 ^ (p - 1)) * t ^ p
		end
		return 1 - ((-2 * t + 2) ^ p) / 2
	end
end

type Fn = (number) -> number

local list: { { name: string, fn: Fn } } = {
	{
		name = "linear",
		fn = function(t)
			return t
		end,
	},
	{
		name = "inQuad",
		fn = function(t)
			return t * t
		end,
	},
	{
		name = "outQuad",
		fn = function(t)
			return 1 - (1 - t) * (1 - t)
		end,
	},
	{ name = "inOutQuad", fn = inOut(2) },
	{
		name = "inCubic",
		fn = function(t)
			return t ^ 3
		end,
	},
	{
		name = "outCubic",
		fn = function(t)
			return 1 - (1 - t) ^ 3
		end,
	},
	{ name = "inOutCubic", fn = inOut(3) },
	{
		name = "inQuart",
		fn = function(t)
			return t ^ 4
		end,
	},
	{
		name = "outQuart",
		fn = function(t)
			return 1 - (1 - t) ^ 4
		end,
	},
	{ name = "inOutQuart", fn = inOut(4) },
	{
		name = "inSine",
		fn = function(t)
			return 1 - math.cos(t * math.pi / 2)
		end,
	},
	{
		name = "outSine",
		fn = function(t)
			return math.sin(t * math.pi / 2)
		end,
	},
	{
		name = "inOutSine",
		fn = function(t)
			return -(math.cos(math.pi * t) - 1) / 2
		end,
	},
	{
		name = "inExpo",
		fn = function(t)
			return if t <= 0 then 0 else 2 ^ (10 * t - 10)
		end,
	},
	{
		name = "outExpo",
		fn = function(t)
			return if t >= 1 then 1 else 1 - 2 ^ (-10 * t)
		end,
	},
	{
		name = "inOutExpo",
		fn = function(t)
			if t <= 0 then
				return 0
			elseif t >= 1 then
				return 1
			elseif t < 0.5 then
				return (2 ^ (20 * t - 10)) / 2
			end
			return (2 - 2 ^ (-20 * t + 10)) / 2
		end,
	},
	{
		name = "inBack",
		fn = function(t)
			return C3 * t ^ 3 - C1 * t * t
		end,
	},
	{
		name = "outBack",
		fn = function(t)
			return 1 + C3 * (t - 1) ^ 3 + C1 * (t - 1) ^ 2
		end,
	},
	{
		name = "inOutBack",
		fn = function(t)
			if t < 0.5 then
				return ((2 * t) ^ 2 * ((C2 + 1) * 2 * t - C2)) / 2
			end
			return ((2 * t - 2) ^ 2 * ((C2 + 1) * (t * 2 - 2) + C2) + 2) / 2
		end,
	},
	{
		name = "outElastic",
		fn = function(t)
			if t <= 0 then
				return 0
			elseif t >= 1 then
				return 1
			end
			return 2 ^ (-10 * t) * math.sin((t * 10 - 0.75) * (2 * math.pi / 3)) + 1
		end,
	},
	{ name = "outBounce", fn = outBounce },
	{
		name = "hold",
		fn = function(t)
			return if t >= 1 then 1 else 0
		end,
	},
	{
		name = "smoothstep",
		fn = function(t)
			return t * t * (3 - 2 * t)
		end,
	},
	{
		name = "smootherstep",
		fn = function(t)
			return t * t * t * (t * (t * 6 - 15) + 10)
		end,
	},
	{
		name = "inQuint",
		fn = function(t)
			return t ^ 5
		end,
	},
	{
		name = "outQuint",
		fn = function(t)
			return 1 - (1 - t) ^ 5
		end,
	},
	{ name = "inOutQuint", fn = inOut(5) },
}

local Easing = {
	byId = {} :: { Fn },
	byName = {} :: { [string]: Fn },
	names = {} :: { string },
}

for i, e in list do
	Easing.byId[i] = e.fn
	Easing.byName[e.name] = e.fn
	Easing.names[i] = e.name
end

-- 이름이나 번호(0부터)로 이징 값을 구한다. t 는 0~1 로 자른다.
function Easing.ease(nameOrId: string | number, t: number): number
	t = math.clamp(t, 0, 1)
	local fn = if type(nameOrId) == "number" then Easing.byId[nameOrId + 1] else Easing.byName[nameOrId]
	if not fn then
		error(`모르는 이징: {nameOrId}`)
	end
	return fn(t)
end

return Easing
