--!strict
-- 격자와 길 찾기. 적은 위·아래·왼쪽·오른쪽으로만 걷는다.
-- "거리 장"은 칸마다 성까지 남은 걸음 수다. 적은 거리 장이 작아지는 쪽으로 걷는다.
-- 서버의 규칙과 화면이 같은 코드를 쓴다. 그래서 화면은 판의 모양만 알면 적의 길을 스스로 안다.

local Data = require(script.Parent:WaitForChild("Data"))

local Grid = {}

Grid.FAR = 1e9

export type Grid = {
	cols: number,
	rows: number,
	cells: number,
	neigh: { { { number } } }, -- 이웃 칸. 둘째 표는 위·아래 순서만 바꾼 것
	gate: { number },
	castle: { number },
	reserved: { [number]: string }, -- "gate" | "castle" | "post"
	post: { [number]: boolean },
	base: number, -- 아무것도 없는 판의 길 길이
}

local cache: { [string]: Grid } = {}

function Grid.index(g: Grid, col: number, row: number): number
	return (row - 1) * g.cols + col
end

function Grid.colRow(g: Grid, index: number): (number, number)
	local row = (index - 1) // g.cols + 1
	return index - (row - 1) * g.cols, row
end

function Grid.inside(g: Grid, index: any): boolean
	return type(index) == "number" and index >= 1 and index <= g.cells and index % 1 == 0
end

-- 문·성·그 기둥이 있는 칸인가(지을 수 없다).
function Grid.reserved(g: Grid, index: number): string?
	return g.reserved[index]
end

-- 칸 가운데의 자리(칸 단위. 왼쪽 위 모서리가 0,0).
function Grid.center(g: Grid, index: number): (number, number)
	local col, row = Grid.colRow(g, index)
	return col - 0.5, row - 0.5
end

-- 거리 장. blocked[칸] 이 있으면 못 지나간다.
function Grid.field(g: Grid, blocked: { [number]: any }): { number }
	local dist = table.create(g.cells, Grid.FAR)
	local queue = table.create(g.cells)
	local head, tail = 1, 0
	for _, index in g.castle do
		dist[index] = 0
		tail += 1
		queue[tail] = index
	end
	local neigh = g.neigh[1]
	local post = g.post
	while head <= tail do
		local at = queue[head]
		head += 1
		local d = dist[at] + 1
		for _, n in neigh[at] do
			if dist[n] == Grid.FAR and not blocked[n] and not post[n] then
				dist[n] = d
				tail += 1
				queue[tail] = n
			end
		end
	end
	return dist
end

-- 파괴병이 지나갈 수도 부술 수도 없는 칸인가. 탑, 기둥, 그리고 처음부터 있던 벽 뼈대가 그렇다.
local function solid(g: Grid, grid: { [number]: any }, n: number): boolean
	local s = grid[n]
	return (s ~= nil and (s.kind ~= "wall" or s.start == true)) or g.post[n] == true
end

-- 파괴병의 거리 장. 벽은 wallCost 걸음을 더 치르고 지나갈 수 있다(부수는 시간). 탑은 못 지나간다.
-- grid[칸] = { kind = ... } 또는 nil.
function Grid.breakField(g: Grid, grid: { [number]: any }, wallCost: number): { number }
	local dist = table.create(g.cells, Grid.FAR)
	local queue = {}
	local head = 1
	local queued = {}
	for _, index in g.castle do
		dist[index] = 0
		table.insert(queue, index)
	end
	local neigh = g.neigh[1]
	-- 칸이 몇백 개뿐이라 "나아지면 다시 넣기"로 충분하다.
	while head <= #queue do
		local at = queue[head]
		head += 1
		queued[at] = nil
		-- dist[n] = dist[at] + (at 에 들어가는 값). at 이 벽이면 더 비싸다.
		local structure = grid[at]
		local d = dist[at] + (if structure and structure.kind == "wall" then 1 + wallCost else 1)
		for _, n in neigh[at] do
			if solid(g, grid, n) then
				continue
			end
			if d < dist[n] then
				dist[n] = d
				if not queued[n] then
					queued[n] = true
					table.insert(queue, n)
				end
			end
		end
	end
	return dist
end

-- 다음에 밟을 칸. 갈 곳이 없으면 nil.
function Grid.next(g: Grid, field: { number }, index: number, variant: number?): number?
	local best: number? = nil
	local bestDist = field[index]
	for _, n in g.neigh[if variant == 1 then 2 else 1][index] do
		if field[n] < bestDist then
			bestDist = field[n]
			best = n
		end
	end
	return best
end

-- 파괴병이 다음에 밟을 칸(벽일 수 있다). 값이 같으면 벽이 없는 쪽을 고른다.
function Grid.nextBreak(g: Grid, field: { number }, grid: { [number]: any }, index: number, wallCost: number, variant: number?): number?
	local best: number? = nil
	local bestDist = Grid.FAR
	for _, n in g.neigh[if variant == 1 then 2 else 1][index] do
		local s = grid[n]
		if solid(g, grid, n) then
			continue
		end
		local d = field[n] + (if s then 1 + wallCost + 1e-3 else 1)
		if d < bestDist then
			bestDist = d
			best = n
		end
	end
	return best
end

-- 한 칸에서 성까지의 길(그 칸 포함).
function Grid.path(g: Grid, field: { number }, index: number, variant: number?): { number }
	local path = { index }
	local at = index
	while field[at] > 0 and field[at] < Grid.FAR do
		local n = Grid.next(g, field, at, variant)
		if not n then
			break
		end
		table.insert(path, n)
		at = n
	end
	return path
end

-- 문에서 성까지 가장 짧은 길의 걸음 수. 막혔으면 FAR.
function Grid.pathLength(g: Grid, field: { number }): number
	local best = Grid.FAR
	for _, index in g.gate do
		best = math.min(best, field[index])
	end
	return best
end

-- 판의 방식에 맞는 격자. 같은 방식이면 같은 표를 돌려준다(고치지 않는다).
function Grid.new(modeId: string): Grid
	local existing = cache[modeId]
	if existing then
		return existing
	end
	local mode = Data.Modes[modeId]
	local cols, rows = mode.cols, mode.rows
	local g: Grid = {
		cols = cols,
		rows = rows,
		cells = cols * rows,
		neigh = { {}, {} },
		gate = {},
		castle = {},
		reserved = {},
		post = {},
		base = 0,
	}
	for index = 1, g.cells do
		local col, row = Grid.colRow(g, index)
		local right = if col < cols then index + 1 else nil
		local left = if col > 1 then index - 1 else nil
		local up = if row > 1 then index - cols else nil
		local down = if row < rows then index + cols else nil
		local a, b = {}, {}
		for _, n in { right, up, down, left } :: { any } do
			table.insert(a, n)
		end
		for _, n in { right, down, up, left } :: { any } do
			table.insert(b, n)
		end
		g.neigh[1][index] = a
		g.neigh[2][index] = b
	end
	for _, at in mode.gate do
		local index = Grid.index(g, at[1], at[2])
		table.insert(g.gate, index)
		g.reserved[index] = "gate"
	end
	for _, at in mode.castle do
		local index = Grid.index(g, at[1], at[2])
		table.insert(g.castle, index)
		g.reserved[index] = "castle"
	end
	for _, at in mode.posts do
		local index = Grid.index(g, at[1], at[2])
		g.reserved[index] = "post"
		g.post[index] = true
	end
	g.base = Grid.pathLength(g, Grid.field(g, {}))
	cache[modeId] = g
	return g
end

return Grid
