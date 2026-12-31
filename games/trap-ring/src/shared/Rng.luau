--!strict
-- 결정적 난수(xorshift32). 서버·시험·화면이 같은 씨앗에서 같은 수열을 얻는다.

local Rng = {}
Rng.__index = Rng

export type Rng = typeof(setmetatable({} :: { state: number }, Rng))

function Rng.new(seed: number): Rng
	local state = bit32.bxor(math.floor(seed) % 4294967296, 0x9E3779B9)
	if state == 0 then
		state = 0x1234567
	end
	local self = setmetatable({ state = state }, Rng)
	for _ = 1, 4 do
		self:next()
	end
	return self
end

function Rng.next(self: Rng): number
	local x = self.state
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	self.state = x
	return x / 4294967296
end

-- 1..n 의 정수
function Rng.int(self: Rng, n: number): number
	return math.min(n, 1 + math.floor(self:next() * n))
end

function Rng.range(self: Rng, low: number, high: number): number
	return low + (high - low) * self:next()
end

function Rng.shuffle<T>(self: Rng, list: { T }): { T }
	for i = #list, 2, -1 do
		local j = self:int(i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

return Rng
