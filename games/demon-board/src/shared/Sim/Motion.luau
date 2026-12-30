--!strict
-- 적 한 마리의 걸음. 서버의 규칙과 화면이 같은 함수를 쓴다.
-- 적은 늘 "from 칸의 가운데에서 to 칸의 가운데로 가는 중이고, 그 사이의 frac(0~1) 만큼 왔다".

local Grid = require(script.Parent:WaitForChild("Grid"))

local Motion = {}

export type Mover = {
	from: number,
	to: number?,
	frac: number,
	variant: number,
	breaker: boolean,
	blocked: number?, -- 파괴병이 부수고 있는 벽의 칸
}

export type Ctx = {
	g: Grid.Grid,
	field: { number },
	bfield: { number },
	grid: { [number]: any },
	wallCost: number,
}

local function choose(m: Mover, ctx: Ctx): number?
	if m.breaker then
		return Grid.nextBreak(ctx.g, ctx.bfield, ctx.grid, m.from, ctx.wallCost, m.variant)
	end
	return Grid.next(ctx.g, ctx.field, m.from, m.variant)
end

-- dist 칸만큼 걷는다. 돌려주는 값: nil(걷는 중), "leak"(성에 닿음), "wall"(벽 앞에 섬), "stuck"(갈 곳 없음)
function Motion.advance(m: Mover, dist: number, ctx: Ctx): string?
	local guard = 0
	while true do
		guard += 1
		if guard > 16 then
			return nil
		end
		if m.blocked then
			local s = ctx.grid[m.blocked]
			if s and s.kind == "wall" then
				return "wall"
			end
			m.blocked = nil
			m.to = nil
		end
		if not m.to then
			local to = choose(m, ctx)
			if not to then
				return "stuck"
			end
			if ctx.grid[to] then
				-- 파괴병만 여기에 온다(벽). 벽이 없어질 때까지 from 에 서 있는다.
				m.blocked = to
				m.frac = 0
				return "wall"
			end
			m.to = to
		end
		if m.frac + dist < 1 then
			m.frac += dist
			return nil
		end
		dist -= 1 - m.frac
		m.from = m.to :: number
		m.to = nil
		m.frac = 0
		if ctx.field[m.from] == 0 then
			return "leak"
		end
	end
end

-- 지금 자리(칸 단위).
function Motion.position(g: Grid.Grid, m: Mover): (number, number)
	local x, y = Grid.center(g, m.from)
	if m.to and m.frac > 0 then
		local tx, ty = Grid.center(g, m.to)
		return x + (tx - x) * m.frac, y + (ty - y) * m.frac
	end
	return x, y
end

-- 성까지 남은 걸음(조준 순서에 쓴다).
function Motion.remaining(m: Mover, field: { number }): number
	if m.to then
		return field[m.to] + 1 - m.frac
	end
	return field[m.from]
end

return Motion
