--!strict
-- 회귀 = 환생: 판이 끝나면 받는 기억 조각과, 조각으로 찍는 영구 강화("기억의 나무", 1단계는 12칸).
-- 값과 효과는 docs/design-review.md 3.4 의 시작값에서 가져와 1단계 크기로 줄였다.

local Mods = require(script.Parent:WaitForChild("Mods"))

local Meta = {}

export type Node = {
	id: string,
	name: string,
	text: string,
	levels: number,
	costs: { number }, -- 칸마다의 값
	icon: number, -- 그림 번호(TreeIconNN)
}

-- 가지 다섯, 모두 15칸.
Meta.NODES = {
	-- 값은 한 판에 버는 조각(로봇 평균 160쯤)으로 한 칸쯤 살 수 있게 고르게 올렸다. 열다섯 칸을 다 사려면 열 판쯤 걸린다.
	-- 그래야 판이 끝날 때마다 "지금 찍을 것"이 있다. 가장 싼 칸(20)은 진 첫 판의 조각으로도 산다.
	{ id = "gold", name = "시작 골드", text = "칸마다 시작 골드 +10", levels = 3, costs = { 20, 80, 130 }, icon = 1 },
	{ id = "dmg", name = "탑 피해", text = "칸마다 모든 탑 피해 +3%", levels = 3, costs = { 40, 100, 150 }, icon = 4 },
	{ id = "castle", name = "성 체력", text = "칸마다 성 체력 +2", levels = 3, costs = { 110, 150, 170 }, icon = 7 },
	{ id = "shards", name = "조각 수입", text = "칸마다 기억 조각 +5%", levels = 3, costs = { 90, 130, 160 }, icon = 9 },
	{
		id = "counter",
		name = "받아침 골드",
		text = "칸마다 받아침 골드 +10%p",
		levels = 3,
		costs = { 60, 120, 150 },
		icon = 11,
	},
} :: { Node }

Meta.SLOTS = 0
local byId: { [string]: Node } = {}
for _, node in Meta.NODES do
	byId[node.id] = node
	Meta.SLOTS += node.levels
end

-- 조각 표.
Meta.PER_WAVE = 8
Meta.PER_COUNTER = 2
Meta.COUNTER_CAP = 10 -- 습격마다 조각으로 세는 받아침의 한도
Meta.PER_PERFECT = 5
Meta.WIN = 30
Meta.MIN = 20 -- 지더라도 이만큼은 받는다

export type Tree = { [string]: number }

function Meta.node(id: any): Node?
	return if type(id) == "string" then byId[id] else nil
end

function Meta.level(tree: Tree?, id: string): number
	local node = byId[id]
	local value = tree and tree[id]
	if not node or type(value) ~= "number" then
		return 0
	end
	return math.clamp(math.floor(value), 0, node.levels)
end

-- 다음 칸의 값. 다 찍었으면 nil.
function Meta.cost(tree: Tree?, id: string): number?
	local node = byId[id]
	if not node then
		return nil
	end
	local level = Meta.level(tree, id)
	if level >= node.levels then
		return nil
	end
	return node.costs[level + 1]
end

-- 살 수 있는 가장 싼 칸과, 아직 못 사는 것 가운데 가장 가까운 칸(다음 목표).
function Meta.next(tree: Tree?, shards: number): (Node?, Node?, number?)
	local buy: Node? = nil
	local buyCost = math.huge
	local goal: Node? = nil
	local goalCost = math.huge
	for _, node in Meta.NODES do
		local cost = Meta.cost(tree, node.id)
		if cost then
			if cost <= shards and cost < buyCost then
				buy, buyCost = node, cost
			elseif cost > shards and cost < goalCost then
				goal, goalCost = node, cost
			end
		end
	end
	return buy, goal, if goal then goalCost - shards else nil
end

-- 나무가 판에 주는 수정자. 여럿이면 사람마다의 나무에서 칸마다 가장 높은 단계를 쓴다(서버가 합쳐서 넘긴다).
function Meta.mods(tree: Tree?): { Mods.Mod }
	local mods: { Mods.Mod } = {}
	local gold = Meta.level(tree, "gold")
	if gold > 0 then
		table.insert(mods, { target = "econ", stat = "startGold", op = "add", value = 10 * gold })
	end
	local dmg = Meta.level(tree, "dmg")
	if dmg > 0 then
		table.insert(mods, { target = "flag", stat = "dmgAll", op = "add", value = 0.03 * dmg })
	end
	local castle = Meta.level(tree, "castle")
	if castle > 0 then
		table.insert(mods, { target = "board", stat = "castleHp", op = "add", value = 2 * castle })
	end
	local counter = Meta.level(tree, "counter")
	if counter > 0 then
		table.insert(mods, { target = "econ", stat = "counterMul", op = "add", value = 0.1 * counter })
	end
	return mods
end

-- 여러 사람의 나무를 칸마다 가장 높은 단계로 합친다.
function Meta.merge(trees: { Tree }): Tree
	local out: Tree = {}
	for _, tree in trees do
		for _, node in Meta.NODES do
			out[node.id] = math.max(out[node.id] or 0, Meta.level(tree, node.id))
		end
	end
	return out
end

export type Tally = { cleared: number, counters: number, perfects: number, won: boolean }

-- 판이 끝났을 때 받는 조각. counters 는 습격마다 한도를 적용해 센 수다.
function Meta.shards(tally: Tally, tree: Tree?): number
	local sum = Meta.PER_WAVE * tally.cleared + Meta.PER_COUNTER * tally.counters + Meta.PER_PERFECT * tally.perfects
	if tally.won then
		sum += Meta.WIN
	end
	sum = math.max(Meta.MIN, sum)
	return math.floor(sum * (1 + 0.05 * Meta.level(tree, "shards")) + 0.5)
end

-- 한 사람이 받는 조각. 그 판에 한 번도 누르지 않은 사람은 받지 못한다(켜 두기만 해서는 쌓이지 않는다).
function Meta.award(tally: Tally, inputs: number, tree: Tree?): number
	if inputs <= 0 then
		return 0
	end
	return Meta.shards(tally, tree)
end

return Meta
