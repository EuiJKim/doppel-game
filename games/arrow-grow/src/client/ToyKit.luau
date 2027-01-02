--!strict
-- 성의 장치 하나를 파일 하나로 만드는 약속과 공용 도구(docs/toy-contract.md).
--   2, 4, 6, 7, 8, 9, 10번은 Toy02, Toy04 ... 파일이 Def 하나를 돌려준다. 1, 3, 5번은 CastleToy 와 ToyLook 안에 그대로 있다.
--   언제 서고 터지고 쉬는지는 CastleToy 가 정한다. 파일은 무엇을 세우고 어떻게 터지는지만 안다.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local SlotSkin = require(script.Parent:WaitForChild("SlotSkin"))
local ToyLook = require(script.Parent:WaitForChild("ToyLook"))

local ToyKit = {}

export type Piece = ToyLook.Piece
export type Body = ToyLook.Body
export type Throw = ToyLook.Throw
export type Taken = Rubble.Taken

export type Phase = "none" | "stand" | "rise" | "wait" | "burst" | "rest"
export type Toy = {
	slot: number,
	x: number, -- 성 가운데의 x
	def: Def?, -- 1, 3, 5번은 nil
	phase: Phase,
	age: number, -- 지금 때가 시작된 뒤 지난 시간
	backAt: number, -- 다시 설 수 있는 때(clock)
	bodies: { Body },
	gone: { boolean }, -- 이미 터져 치운 덩이
	sources: { BasePart }, -- 감춘 서버 파트
	fill: number,
	shown: number, -- 마지막으로 그린 찬 정도(8단계). 아직이면 -1
	side: number, -- 터지는 쪽(-1, 1). 파일로 만든 장치는 맞은 쪽, 저절로 터지면 번갈아
	from: number, -- 맞은 자리에서 가장 가까운 덩이의 번호. 저절로 터지면 0
	point: Vector3?, -- 장치를 직접 맞힌 자리. 저절로 터지면 nil
	way: Vector3, -- 그 화살이 날아온 방향
	round: number, -- 몇 번째 터지는가(0부터). 볼 때마다 다르게 하는 데 쓴다
	memo: { [any]: any }, -- 터지는 동안 적어 둘 것. 터질 때마다 비운다
	done: number, -- 터지는 도중에 어디까지 했는가
	mendAt: number, -- 벽을 다시 세우라고 할 수 있는 때(clock)
	hold: number, -- 터지기까지 기다릴 시간
	after: ((side: number) -> ())?, -- 이어서 부를 것. 장치가 넘어간 쪽(-1, 1)을 넘겨준다
	afterAt: number, -- 뒤이을 때(clock)
	later: ((side: number) -> ())?, -- 쌍둥이 한 방의 둘째. after 를 부르고 조금 뒤에 부른다
	laterAt: number,
	big: boolean?, -- 이번에 터뜨린 것이 큰 한 방이다
	quiet: boolean, -- 벽을 부수지 않고 내려앉는가
	still: boolean, -- 이번 프레임에 옮길 것이 없다
	leaned: number, -- 마지막으로 그린 기운 정도
}

-- 순간 하나의 모습과 소리. light 가 true 일 때만 밝은 빛을 낸다. power 의 뜻은 장치가 정한다.
export type Moment = (slot: number, at: CFrame, light: boolean, power: number) -> ()

export type Def = {
	blank: boolean?, -- 아직 안 만든 자리
	omen: string, -- 터질 때 가장 먼저 부르는 순간의 이름(조짐)
	finish: string, -- 가장 나중에 부르는 순간의 이름(가장 크다)
	hides: ((part: BasePart) -> boolean)?, -- 장치가 서 있는 동안 감출 서버 파트
	needs: number?, -- 감출 파트가 이만큼 와 있어야 선다
	depth: number?, -- 설 때와 내려앉을 때 땅속으로 내려가는 깊이. 없으면 장치의 키만큼
	after: number?, -- 큰 한 방과 겹치면 터진 뒤 이만큼 있다가 벽 줄과 탑이 이어진다(초). 없으면 1.2. 마지막 순간보다 늦게 둔다
	always: boolean?, -- stand 를 매 프레임 부른다
	both: ((round: number) -> boolean)?, -- 그 차례에는 맞은 쪽만이 아니라 양쪽이 함께 터지는가. 없으면 늘 한쪽이다
	make: (toy: Toy, folder: Instance) -> { Body }, -- 세운다. 파트는 24개까지
	fill: (toy: Toy, share: number) -> (), -- 찬 정도가 바뀌었다(0~1, 8단계). 터지는 첫 프레임에도 1로 부른다
	stand: ((toy: Toy, tease: number, jolt: number, fill: number) -> ())?, -- 서 있는 모습. 없으면 통째로 조금 흔들린다
	hit: (toy: Toy, point: Vector3, fill: number) -> (), -- 직접 맞았다(아직 안 터진다)
	step: (toy: Toy, dt: number) -> boolean, -- 터지는 동안 매 프레임. 다 끝나면 true
	wreck: (toy: Toy) -> (), -- 움직임 줄이기: step 대신 벽만 같은 만큼 떨군다
	stop: ((toy: Toy) -> ())?, -- 덩이를 지우기 바로 앞. 따로 만든 것이 있으면 치운다
	moments: { [string]: Moment },
}

-- 아직 안 만든 자리의 파일이 돌려주는 것. 그 성에는 장치가 없는 것과 같다.
ToyKit.blank = {
	blank = true,
	omen = "",
	finish = "",
	make = function()
		return {}
	end,
	fill = function() end,
	hit = function() end,
	step = function()
		return true
	end,
	wreck = function() end,
	moments = {},
} :: Def

-- 이번 프레임에 옮길 것. CastleToy 가 한꺼번에 옮기고 비운다.
ToyKit.parts = {} :: { BasePart }
ToyKit.frames = {} :: { CFrame }

local flash: () -> boolean = function()
	return false
end
function ToyKit.setFlash(ask: () -> boolean)
	flash = ask
end

----------------------------------------------------------------------------------------------------
-- 덩이

-- 덩이를 그 자리로 옮긴다. cf 는 home 을 옮기고 돌린 것.
function ToyKit.place(body: Body, cf: CFrame)
	for _, piece in body.pieces do
		table.insert(ToyKit.parts, piece.part)
		table.insert(ToyKit.frames, cf * piece.offset)
	end
end

-- 덩이를 치운다(파트는 다음에 설 때 지운다).
function ToyKit.park(toy: Toy, index: number)
	if toy.gone[index] then
		return
	end
	toy.gone[index] = true
	for _, piece in toy.bodies[index].pieces do
		table.insert(ToyKit.parts, piece.part)
		table.insert(ToyKit.frames, DebrisPool.PARK)
	end
end

-- 덩이에서 그 이름의 파트를 떼어 없앤다. 그 자리를 돌려준다.
function ToyKit.shed(body: Body, name: string): CFrame?
	local where: CFrame? = nil
	for index = #body.pieces, 1, -1 do
		local part = body.pieces[index].part
		if part.Name == name then
			where = part.CFrame
			part:Destroy()
			table.remove(body.pieces, index)
		end
	end
	return where
end

-- 파트 하나. offset 은 덩이의 home 에서 어긋난 만큼. shape 가 없으면 둥글넓적한 덩이(늘인 공)다.
function ToyKit.piece(
	folder: Instance,
	name: string,
	shape: Enum.PartType?,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	offset: CFrame?
): Piece
	local made = ToyLook.piece(folder, name, shape or Enum.PartType.Block, size, color, material, offset or CFrame.identity)
	if not shape then
		ToyLook.rounded(made.part)
	end
	return made
end

-- Rubble.take 로 빼낸 벽 칸과 똑같은 덩이를 만들어 장치에 더한다. 번호를 돌려준다.
function ToyKit.lift(toy: Toy, cell: Taken): number
	local body: Body = {
		home = cell.cf,
		pieces = { ToyKit.piece(ToyLook.folder(), "Lifted", Enum.PartType.Block, cell.size, cell.color, cell.material) },
	}
	table.insert(toy.bodies, body)
	ToyKit.place(body, cell.cf)
	return #toy.bodies
end

----------------------------------------------------------------------------------------------------
-- 때와 순간

-- 터지고 at 초가 지난 첫 프레임에 한 번만 true. key 는 한 번 터지는 동안 겹치지 않는 이름.
function ToyKit.due(toy: Toy, key: any, at: number): boolean
	if toy.memo[key] or toy.age < at then
		return false
	end
	toy.memo[key] = true
	return true
end

-- from 초에서 to 초 사이를 얼마나 지났는가(0~1).
function ToyKit.share(toy: Toy, from: number, to: number): number
	return math.clamp((toy.age - from) / math.max(1e-6, to - from), 0, 1)
end

-- moments 의 순간 하나를 부른다. bright 면 번쩍여도 되는지 묻고 light 로 넘긴다(0.5초에 한 번만 된다).
function ToyKit.moment(toy: Toy, kind: string, at: CFrame, bright: boolean?, power: number?)
	ToyLook.moment(toy.slot, kind, at, bright == true and flash(), power or 0)
end

function ToyKit.calm(): boolean
	return ClientState.reduced()
end

----------------------------------------------------------------------------------------------------
-- 벽

local AWAY = Vector3.new(0, 0, -1)

-- point 에서 가까운 칸부터 count 칸이 두 조각으로 깨져 쏟아진다.
function ToyKit.chip(toy: Toy, point: Vector3, count: number): number
	return Rubble.chip(toy.slot, point, AWAY, count)
end

-- 가로 fromX~toX, 높이 low 위의 칸이 통째로 밀려 나온다(파편 한도를 아낀다).
function ToyKit.sweep(toy: Toy, fromX: number, toX: number, low: number): number
	return Rubble.sweep(toy.slot, fromX, toX, low)
end

-- 가로 fromX~toX, 높이 low~high 에서 near 에 가까운 칸부터 most 칸을 파편 없이 빼낸다. 빼낸 칸의 모습을 돌려준다.
function ToyKit.take(toy: Toy, fromX: number, toX: number, low: number, high: number, near: Vector3, most: number): { Taken }
	return Rubble.take(toy.slot, fromX, toX, low, high, near, most)
end

-- 그 성의 지금 색(10번 자리는 깊은 성의 색).
function ToyKit.look(slot: number): Theme.StageLook
	return Theme.stageLook(SlotSkin.stage(slot))
end

-- 장치를 세울 벽의 자리(Layout.toyPanel). x 는 성 가운데에서 바깥쪽으로, 양쪽이 같다.
ToyKit.panel = Layout.toyPanel

----------------------------------------------------------------------------------------------------
-- 튀고 쌓이는 것. 남은 것은 CastleToy 가 때맞춰 치운다.

ToyKit.throw = ToyLook.throw -- (slot, Throw) 떨어질 자리를 정해 던지는 큰 조각
ToyKit.puff = ToyLook.puff -- (slot, 자리, 크기, 색, 불덩이인가, 기다림?) 커졌다가 사라지는 연기
ToyKit.stone = ToyLook.stone -- (slot, 자리, 옆으로, 기다림?) 벽 색의 큰 돌
ToyKit.shade = ToyLook.shade -- (slot, 자리?, 폭, 깊이, 0~1) 떨어질 자리의 그림자. 자리가 nil 이면 지운다
ToyKit.grown = ToyLook.grown -- 환생할수록 커지는 크기
ToyKit.tilt = ToyLook.tilt -- 아무렇게나 기운 모습
ToyKit.spread = ToyLook.spread -- -n ~ n
ToyKit.shower = DebrisPool.shower -- (자리, 수, 크기, 색, 재질, 빠르기, 모양?) 작은 파편
ToyKit.dust = ArrowFx.dust -- (자리, 수, 크기)
ToyKit.sparkle = ArrowFx.burst -- (자리, 색, 수) 밝은 빛. light 일 때만
ToyKit.shake = ArrowFx.shake -- (0~1.1) 화면 흔들림

-- Sfx 의 소리. pitch 와 volume 은 파일 본래의 몇 배가 아니라 그 값 그대로다.
function ToyKit.sound(name: string, pitch: number?, volume: number?)
	Sfx.play(name, pitch, volume)
end

ToyKit.rest = Config.Toy.rest

return ToyKit
