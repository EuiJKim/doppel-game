--!strict
-- 처음 온 사람이 어디까지 갔는지를 로블록스 분석(온보딩 퍼널)에 적는다.
-- 한 사람에게 한 단계는 한 번만 적는다. 첫 판을 하는 사람만 적는다(일곱째 단계는 첫 판 뒤의 강화 구매).
-- 기록에 실패해도 게임에는 영향이 없다.

local AnalyticsService = game:GetService("AnalyticsService")

local Funnel = {}

Funnel.STEPS = {
	"조작 가능",
	"첫 놓기",
	"첫 처치",
	"첫 카드",
	"첫 선언 봄",
	"첫 받아침",
	"판 끝 강화 구매",
}

local done: { [Player]: { [number]: boolean } } = {}
local fresh: { [Player]: boolean } = {}

-- 이 사람을 따라갈지 정한다(처음 온 사람만).
function Funnel.watch(player: Player, runs: number)
	if fresh[player] == nil then
		fresh[player] = runs == 0
		done[player] = {}
	end
end

function Funnel.forget(player: Player)
	fresh[player] = nil
	done[player] = nil
end

function Funnel.step(player: Player, index: number)
	local seen = done[player]
	if not fresh[player] or not seen or seen[index] or not Funnel.STEPS[index] then
		return
	end
	seen[index] = true
	task.spawn(function()
		pcall(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, index, Funnel.STEPS[index])
		end)
	end)
end

return Funnel
