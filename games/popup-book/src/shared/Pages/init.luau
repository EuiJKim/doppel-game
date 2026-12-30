--!strict
-- 다섯 쪽의 자료를 모으고, 장치 손잡이·스티커·넘김 탭처럼 자료에서 저절로 정해지는 조각을 덧붙인다.
-- 책장 넘기기의 시간표도 여기서 계산한다(서버와 화면이 같은 값을 쓴다).

local Config = require(script.Parent:WaitForChild("Config"))
local Fold = require(script.Parent:WaitForChild("Fold"))
local PieceInfo = require(script.Parent:WaitForChild("PieceInfo"))
local Pose = require(script.Parent:WaitForChild("Pose"))
local Types = require(script.Parent:WaitForChild("Types"))
local Ground = require(script:WaitForChild("Ground"))

type Page = Types.Page
type PieceDef = Types.PieceDef
type Cond = Types.Cond

local Pages = {}

local function mergeMax(cond: Cond?, id: string, value: number): Cond
	local max: { [string]: number } = {}
	if cond and cond.max then
		for key, item in cond.max do
			max[key] = item
		end
	end
	max[id] = value
	return {
		night = if cond then cond.night else nil,
		min = if cond then cond.min else nil,
		max = max,
		rest = if cond then cond.rest else nil,
		tabs = if cond then cond.tabs else nil,
	}
end

-- 장치마다 손잡이 조각을 만든다.
local function handlePieces(def: Types.MechDef): { PieceDef }
	local at = def.at
	local yaw = def.yaw or 0
	local id = def.id
	if def.kind == "pull" then
		-- 탭은 자기 앞쪽(+Z, yaw 만큼 돌린 방향)으로 3 스터드 당겨져 나온다.
		local rad = math.rad(yaw)
		local reach = 3 * (def.scale or 1)
		return {
			{
				id = "mech:" .. id,
				piece = def.piece or "PullTab",
				at = at,
				yaw = yaw,
				scale = def.scale,
				flat = true,
				when = def.when,
				drive = { mech = id, kind = "slide", from = { 0, 0, 0 }, to = { math.sin(rad) * reach, 0, math.cos(rad) * reach } },
			},
		}
	elseif def.kind == "string" then
		return {
			{
				id = "mech:" .. id,
				piece = def.piece or "StringHandle",
				at = at,
				yaw = yaw,
				scale = def.scale,
				when = def.when,
				drive = { mech = id, kind = "slide", from = { 0, 0, 0 }, to = { 0, -2.5, 0 } },
			},
		}
	elseif def.kind == "flap" then
		-- 덮개는 앞으로(카메라 쪽으로) 눕는다. 뒤에 숨긴 것이 보이게.
		return {
			{
				id = "mech:" .. id,
				piece = def.piece or "FlapLid",
				at = at,
				yaw = yaw,
				scale = def.scale,
				when = def.when,
				drive = { mech = id, kind = "fold", a0 = 0, a1 = -85 },
			},
		}
	elseif def.kind == "lamp" then
		return {
			{
				id = "mech:" .. id,
				piece = def.piece or "WindowFlap",
				at = at,
				yaw = yaw,
				scale = def.scale,
				when = def.when,
				drive = { mech = id, kind = "fold", a0 = 0, a1 = -85 },
			},
			{
				id = "lamp:" .. id,
				piece = "Lantern",
				at = { at[1], at[2], at[3] - 1.5 },
				yaw = yaw,
				when = { min = { [id] = 0.5 } },
				vanish = true,
			},
		}
	elseif def.kind == "wheel" then
		return {
			{
				id = "mech:" .. id,
				piece = def.piece or "DayNightWheel",
				at = at,
				yaw = yaw,
				scale = def.scale,
				flat = true,
				when = def.when,
				drive = { mech = "@night", kind = "hinge", pivot = at, axis = "y", a0 = 0, a1 = 180 },
			},
		}
	elseif def.kind == "pickup" then
		return {
			{
				id = "mech:" .. id,
				piece = def.piece or "Key",
				at = at,
				yaw = yaw,
				scale = def.scale,
				when = mergeMax(def.when, id, 0.05),
				vanish = true,
			},
		}
	end
	return {}
end

local function prepare(page: Page): Page
	for _, def in page.mechs do
		for _, piece in handlePieces(def) do
			-- 발판에 달린 장치의 손잡이는 발판과 함께 움직인다.
			if def.on then
				for _, platform in page.platforms do
					if platform.id == def.on and platform.drive then
						piece.drive = platform.drive
					end
				end
			end
			table.insert(page.pieces, piece)
		end
	end
	for slot, sticker in page.stickers do
		table.insert(
			page.pieces,
			{ id = "sticker:" .. slot, piece = "StickerStar", at = sticker.at, when = sticker.when, sticker = slot, vanish = true }
		)
	end
	local tab = page.tab
	if tab then
		table.insert(
			page.pieces,
			{ id = "turntab", piece = "TurnTab", at = { (tab[1] + tab[3]) / 2, 0, (tab[2] + tab[4]) / 2 }, flat = true }
		)
	end
	Pose.assignLayers(page.pieces)
	return page
end

local list: { Page } = {
	prepare(require(script:WaitForChild("Page1"))),
	prepare(require(script:WaitForChild("Page2"))),
	prepare(require(script:WaitForChild("Page3"))),
	prepare(require(script:WaitForChild("Page4"))),
	prepare(require(script:WaitForChild("Page5"))),
}

Pages.list = list
Pages.count = #list

function Pages.get(index: number): Page?
	return list[index]
end

-- 바닥 색종이를 파트 목록으로 푼 것.
function Pages.groundParts(index: number): { Types.GroundPart }
	local page = list[index]
	return Ground.parts(if page then page.ground else nil)
end

-- 책등에서의 거리 비율(0~1). 접히는 차례를 정한다.
function Pages.pieceU(def: PieceDef): number
	return math.clamp(math.abs(def.at[1]) / (Config.Page.width / 2), 0, 1)
end

function Pages.isFlat(def: PieceDef): boolean
	return def.flat == true or PieceInfo.get(def.piece).flat
end

-- 접힘·솟음 계산에 쓰는 조각 높이.
function Pages.pieceHeight(def: PieceDef): number
	local info = PieceInfo.get(def.piece)
	local height = info.size[2] * (def.scale or 1)
	return if info.center then height / 2 else height
end

function Pages.foldItems(index: number): { Fold.Item }
	local items: { Fold.Item } = {}
	local page = list[index]
	if page then
		for _, def in page.pieces do
			if not Pages.isFlat(def) then
				table.insert(items, { h = Pages.pieceHeight(def), u = Pages.pieceU(def) })
			end
		end
	end
	return items
end

function Pages.fallTime(index: number): number
	return Fold.fallTotal(Pages.foldItems(index))
end

function Pages.riseTime(index: number): number
	return Fold.riseTotal(Pages.foldItems(index))
end

export type Schedule = {
	foldAt: number, -- 옛 쪽이 접히기 시작
	turnAt: number, -- 쪽이 넘어가기 시작(옛 조각은 다 누웠다)
	riseAt: number, -- 새 쪽이 솟기 시작
	landAt: number, -- 종이비행기가 내려오기 시작
	playAt: number, -- 놀이 시작
}

-- 책장 넘기기의 시간표: 태움 → 접힘 → 넘김 → 솟음 → 내려 줌.
function Pages.schedule(prev: number, page: number, flipAt: number): Schedule
	local foldAt = flipAt + Config.Flip.board
	local turnAt = foldAt + Pages.fallTime(prev)
	local riseAt = turnAt + Config.Flip.turn
	local landAt = riseAt + Pages.riseTime(page)
	return { foldAt = foldAt, turnAt = turnAt, riseAt = riseAt, landAt = landAt, playAt = landAt + Config.Flip.land }
end

-- 종이비행기가 떠 있는 자리(사람 순서대로 옆으로 늘어선다).
function Pages.seat(order: number): (number, number, number)
	local flip = Config.Flip
	local column = (order - 1) % 4
	local row = math.floor((order - 1) / 4)
	return (column - 1.5) * flip.seatGap, flip.seatY + row * 6, flip.seatZ + row * 8
end

-- 시작점 둘레에 사람 순서대로 서는 자리.
function Pages.spot(page: Page, order: number): (number, number)
	local column = (order - 1) % 4
	local row = math.floor((order - 1) / 4)
	return page.start[1] + (column - 1.5) * 4, page.start[2] + row * 4
end

-- 자료가 올바른지 본다. 문제를 글로 적은 목록을 돌려준다(시험이 0개인지 확인한다).
function Pages.validate(page: Page): { string }
	local problems: { string } = {}
	local function bad(text: string)
		table.insert(problems, string.format("%d쪽: %s", page.index, text))
	end
	local mechIds: { [string]: boolean } = { ["@night"] = true }
	for _, def in page.mechs do
		if mechIds[def.id] then
			bad("장치 id 가 겹친다: " .. def.id)
		end
		mechIds[def.id] = true
	end
	local platformIds: { [string]: boolean } = {}
	for _, platform in page.platforms do
		if platformIds[platform.id] then
			bad("발판 id 가 겹친다: " .. platform.id)
		end
		platformIds[platform.id] = true
		local r = platform.rect
		if r[3] <= r[1] or r[4] <= r[2] then
			bad("발판 사각형이 뒤집혔다: " .. platform.id)
		end
	end
	local function checkCond(cond: Cond?, where: string)
		if not cond then
			return
		end
		for _, part in { cond.min, cond.max } do
			if part then
				for id in part :: { [string]: number } do
					if not mechIds[id] then
						bad(where .. " 의 조건이 없는 장치를 가리킨다: " .. id)
					end
				end
			end
		end
	end
	for _, def in page.pieces do
		if not PieceInfo.has(def.piece) then
			bad("목록에 없는 조각: " .. def.piece)
		end
		checkCond(def.when, "조각 " .. def.piece)
		if def.drive and not mechIds[def.drive.mech] then
			bad("조각 " .. def.piece .. " 이 없는 장치로 움직인다: " .. def.drive.mech)
		end
	end
	for _, platform in page.platforms do
		checkCond(platform.when, "발판 " .. platform.id)
		if platform.drive and (not mechIds[platform.drive.mech] or platform.drive.kind ~= "slide") then
			bad("발판 " .. platform.id .. " 의 움직임이 잘못됐다")
		end
	end
	for _, def in page.mechs do
		checkCond(def.when, "장치 " .. def.id)
		checkCond(def.gate, "장치 " .. def.id)
		if def.on and not platformIds[def.on] then
			bad("장치 " .. def.id .. " 이 없는 발판에 달렸다: " .. def.on)
		end
	end
	for slot, sticker in page.stickers do
		checkCond(sticker.when, "스티커 " .. slot)
		if sticker.from and not platformIds[sticker.from] then
			bad("스티커 " .. slot .. " 이 없는 발판을 가리킨다")
		end
	end
	if #page.stickers ~= Config.STICKERS_PER_PAGE then
		bad("스티커 수가 다르다")
	end
	-- 땅 발판과 위험 구역이 쪽을 빈틈없이, 겹치지 않게 덮는가.
	local rects: { { number } } = {}
	local area = 0
	for _, platform in page.platforms do
		if platform.ground then
			table.insert(rects, platform.rect)
		end
	end
	for _, hazard in page.hazards do
		table.insert(rects, hazard.rect)
	end
	local halfW, halfD = Config.Page.width / 2, Config.Page.depth / 2
	for i, r in rects do
		area += (r[3] - r[1]) * (r[4] - r[2])
		if r[1] < -halfW or r[3] > halfW or r[2] < -halfD or r[4] > halfD then
			bad("쪽 밖으로 나간 땅/위험 구역")
		end
		for j = i + 1, #rects do
			local o = rects[j]
			if math.min(r[3], o[3]) - math.max(r[1], o[1]) > 1e-6 and math.min(r[4], o[4]) - math.max(r[2], o[2]) > 1e-6 then
				bad("땅/위험 구역이 겹친다")
			end
		end
	end
	if math.abs(area - Config.Page.width * Config.Page.depth) > 1e-6 then
		bad(string.format("땅과 위험 구역의 넓이 합이 쪽과 다르다(%.1f)", area))
	end
	return problems
end

return Pages
