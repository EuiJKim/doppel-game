--!strict
-- 환생을 거듭할수록 부서지는 모습이 커진다. 화살과 파편의 수는 이미 한도에 닿았으므로 늘리지 않고 크기와 모습만 바꾼다.
--   환생 10번: 파편이 커지고, 큰 한 방에 벽 한 줄이 통째로 날아간다.
--   환생 20번: 큰 한 방이 탑 하나를 넘어뜨린다.
--   환생 40번: 벽 두 줄과 탑 하나. 환생 80번: 벽 전체와 두 탑.
-- 그림만 바뀐다. 피해와 골드는 서버가 그대로 센다. 실제 부수는 일은 Rubble 이 한다.

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Might = {}

Might.AT = { 10, 20, 40, 80 }

export type Look = {
	chip: number, -- 파편의 크기(몇 배)
	rows: number, -- 큰 한 방에 날아가는 벽의 줄 수
	towers: number, -- 큰 한 방에 넘어지는 탑
	gap: number, -- 여느 화살이 벽 한 줄을 날리는 사이(초). 0이면 그런 일이 없다
	spread: number, -- 성이 무너질 때 덩이가 흩어지는 폭(몇 배)
}
Might.LOOKS = {
	{ chip = 1.25, rows = 1, towers = 0, gap = 8, spread = 1.3 },
	{ chip = 1.5, rows = 1, towers = 1, gap = 6, spread = 1.6 },
	{ chip = 1.75, rows = 2, towers = 1, gap = 4, spread = 1.9 },
	{ chip = 2, rows = 99, towers = 2, gap = 3, spread = 2.2 },
} :: { Look }
local PLAIN: Look = { chip = 1, rows = 0, towers = 0, gap = 0, spread = 1 }

-- 환생 수로 정하는 단계(0~4)
function Might.levelAt(rebirths: number): number
	local level = 0
	for index, at in Might.AT do
		if rebirths >= at then
			level = index
		end
	end
	return level
end

function Might.look(): Look
	local state = ClientState.get()
	return Might.LOOKS[if state then Might.levelAt(state.profile.rebirths) else 0] or PLAIN
end

return Might
