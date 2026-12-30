--!strict
-- 씨앗으로 정해지는 난수. 같은 씨앗이면 어디서 돌려도 같은 수열이 나온다(엔진의 Random 을 쓰지 않는다).

local Rng = {}

export type Rng = { s: number }

local M = 4294967296

function Rng.new(seed: number): Rng
	return { s = (math.floor(seed) % 2147483648 * 40503 + 12345) % M }
end

local function step(rng: Rng): number
	-- 32비트 선형 합동. 곱이 2^53 을 넘지 않는다.
	rng.s = (rng.s * 1664525 + 1013904223) % M
	return rng.s
end

-- 0 이상 1 미만
function Rng.unit(rng: Rng): number
	step(rng)
	return (rng.s // 256) / 16777216
end

-- 1 이상 n 이하의 정수
function Rng.int(rng: Rng, n: number): number
	return math.floor(Rng.unit(rng) * n) + 1
end

function Rng.pick<T>(rng: Rng, list: { T }): T
	return list[Rng.int(rng, #list)]
end

function Rng.shuffle<T>(rng: Rng, list: { T })
	for i = #list, 2, -1 do
		local j = Rng.int(rng, i)
		list[i], list[j] = list[j], list[i]
	end
end

return Rng
