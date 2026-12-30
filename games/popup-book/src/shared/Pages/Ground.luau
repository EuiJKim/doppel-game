--!strict
-- 바닥 색종이: 쪽 위에 얇게 깐 풀밭, 길, 모래, 물결 따위. 보이기만 한다(부딪히지 않고, 규칙과 상관없다).
-- 겹(layer)마다 윗면 높이가 다르고, 같은 겹 안에서도 장마다 아주 조금씩 다르다.
-- 그래서 두 장의 윗면이 같은 높이에서 겹쳐 깜빡거리는 일이 없다.
--   겹 0, 1  : 물·골짜기 칠(윗면 0.1) 아래에 깔린다. 땅, 풀 무늬, 모래 띠.
--   겹 2 이상: 물·골짜기 칠 위에 놓인다. 물결 무늬, 길, 디딤돌.

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

type GroundShape = Types.GroundShape
type GroundPart = Types.GroundPart

local Ground = {}

Ground.Colors = {
	grass = { 122, 172, 104 },
	grassDark = { 96, 150, 92 },
	grassLight = { 156, 194, 118 },
	path = { 240, 226, 190 },
	sand = { 236, 212, 158 },
	sandDark = { 216, 188, 132 },
	water = { 70, 170, 190 },
	waterLight = { 128, 204, 216 },
	waterDeep = { 44, 140, 166 },
	foam = { 252, 248, 240 },
	stone = { 172, 172, 182 },
	stoneDark = { 132, 132, 146 },
	night = { 58, 70, 116 },
	nightDark = { 44, 54, 96 },
	nightLight = { 84, 98, 148 },
	cobble = { 150, 158, 196 },
	glow = { 240, 200, 110 },
	scorch = { 134, 62, 56 },
	scorchDark = { 96, 46, 50 },
	scorchLight = { 170, 84, 66 },
	ember = { 232, 90, 70 },
	lava = { 240, 185, 60 },
	gapEdge = { 150, 124, 96 },
	plank = { 196, 152, 104 },
}

export type Builder = {
	list: { GroundShape },
	rect: (self: Builder, color: string, layer: number, x0: number, z0: number, x1: number, z1: number) -> Builder,
	disc: (self: Builder, color: string, layer: number, x: number, z: number, r: number) -> Builder,
	discs: (self: Builder, color: string, layer: number, spots: { { number } }) -> Builder,
	blob: (
		self: Builder,
		color: string,
		layer: number,
		x0: number,
		z0: number,
		x1: number,
		z1: number,
		r: number,
		sides: string?
	) -> Builder,
	path: (self: Builder, color: string, layer: number, width: number, points: { { number } }) -> Builder,
	bars: (self: Builder, color: string, layer: number, width: number, bars: { { number } }) -> Builder,
}

local Builder = {}
Builder.__index = Builder

local function color(name: string): { number }
	local c = (Ground.Colors :: { [string]: { number } })[name]
	assert(c, "바닥 색 이름이 없다: " .. name)
	return c
end

function Builder.rect(self: Builder, name: string, layer: number, x0: number, z0: number, x1: number, z1: number): Builder
	table.insert(self.list, {
		disc = false,
		x = (x0 + x1) / 2,
		z = (z0 + z1) / 2,
		w = math.abs(x1 - x0),
		d = math.abs(z1 - z0),
		yaw = 0,
		layer = layer,
		color = color(name),
	})
	return self
end

function Builder.disc(self: Builder, name: string, layer: number, x: number, z: number, r: number): Builder
	table.insert(self.list, { disc = true, x = x, z = z, w = r * 2, d = r * 2, yaw = 0, layer = layer, color = color(name) })
	return self
end

-- 원판 여러 장. spots 의 한 줄은 {x, z, r}.
function Builder.discs(self: Builder, name: string, layer: number, spots: { { number } }): Builder
	for _, spot in spots do
		self:disc(name, layer, spot[1], spot[2], spot[3])
	end
	return self
end

-- 가장자리를 둥글게 오려 낸 네모: 네모 한 장 + 변을 따라 놓은 원판들.
-- sides 는 둥글게 할 변("n" 뒤 -Z, "s" 앞 +Z, "w" 왼쪽 -X, "e" 오른쪽 +X). 없으면 네 변 모두.
function Builder.blob(
	self: Builder,
	name: string,
	layer: number,
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	r: number,
	sides: string?
): Builder
	self:rect(name, layer, x0, z0, x1, z1)
	local which = sides or "nsew"
	local function edge(ax: number, az: number, bx: number, bz: number)
		local length = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
		local count = math.max(2, math.ceil(length / (r * 1.5)))
		for index = 0, count do
			local t = index / count
			-- 큰 원판과 작은 원판을 번갈아 놓아 손으로 오린 듯 울퉁불퉁하게 한다.
			local radius = if index % 2 == 0 then r else r * 0.72
			self:disc(name, layer, ax + (bx - ax) * t, az + (bz - az) * t, radius)
		end
	end
	if string.find(which, "n", 1, true) then
		edge(x0, z0, x1, z0)
	end
	if string.find(which, "s", 1, true) then
		edge(x0, z1, x1, z1)
	end
	if string.find(which, "w", 1, true) then
		edge(x0, z0, x0, z1)
	end
	if string.find(which, "e", 1, true) then
		edge(x1, z0, x1, z1)
	end
	return self
end

-- 길: 점을 잇는 띠. 꺾이는 곳과 끝에는 원판을 놓아 둥글게 한다.
function Builder.path(self: Builder, name: string, layer: number, width: number, points: { { number } }): Builder
	for index, point in points do
		self:disc(name, layer, point[1], point[2], width / 2)
		local nextPoint = points[index + 1]
		if nextPoint then
			local dx, dz = nextPoint[1] - point[1], nextPoint[2] - point[2]
			table.insert(self.list, {
				disc = false,
				x = (point[1] + nextPoint[1]) / 2,
				z = (point[2] + nextPoint[2]) / 2,
				w = math.sqrt(dx * dx + dz * dz),
				d = width,
				yaw = math.deg(math.atan2(-dz, dx)),
				layer = layer,
				color = color(name),
			})
		end
	end
	return self
end

-- 짧은 띠 여러 장(물결, 갈라진 금). bars 의 한 줄은 {x, z, 길이, yaw(도)}.
function Builder.bars(self: Builder, name: string, layer: number, width: number, bars: { { number } }): Builder
	for _, bar in bars do
		table.insert(
			self.list,
			{ disc = false, x = bar[1], z = bar[2], w = bar[3], d = width, yaw = bar[4] or 0, layer = layer, color = color(name) }
		)
	end
	return self
end

function Ground.new(): Builder
	return (setmetatable({ list = {} }, Builder) :: any) :: Builder
end

local HAZARD_TOP = 0.1 -- 물·골짜기 칠의 윗면(PageView)

-- 겹과 차례로 윗면 높이를 정한다. 모든 장의 높이가 서로 다르다.
function Ground.top(layer: number, index: number): number
	local base = if layer < 2 then 0.03 + 0.03 * layer else HAZARD_TOP + 0.02 + 0.025 * (layer - 2)
	return base + 0.0001 * index
end

-- 색종이를 파트 목록으로 푼다. 모두 쪽 표면(y=0)에서 윗면까지 차 있는 얇은 판이다.
function Ground.parts(shapes: { GroundShape }?): { GroundPart }
	local parts: { GroundPart } = {}
	local list: { GroundShape } = if shapes then shapes else {}
	for index, shape in list do
		local top = Ground.top(shape.layer, index)
		if shape.disc then
			table.insert(
				parts,
				{ disc = true, size = { top, shape.w, shape.w }, at = { shape.x, top / 2, shape.z }, yaw = 0, color = shape.color }
			)
		else
			table.insert(
				parts,
				{ disc = false, size = { shape.w, top, shape.d }, at = { shape.x, top / 2, shape.z }, yaw = shape.yaw, color = shape.color }
			)
		end
	end
	return parts
end

return Ground
