--!strict
-- 끝없는 성: 서버가 10번 자리에 세운 성을 내 화면에서만 11번, 12번 ... 의 색과 재질로 갈아입힌다.
-- 사람마다 싸우는 번호가 다르므로 남의 화면과 서버의 성은 건드리지 않는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Formulas = require(Shared:WaitForChild("Formulas"))
local Theme = require(Shared:WaitForChild("Theme"))

local SlotSkin = {}

-- 서버가 세운 그대로의 모습
type Original = { color: Color3, material: Enum.Material, shape: Enum.PartType?, cf: CFrame, size: Vector3 }

local originals: { [BasePart]: Original } = {}
local texts: { [TextLabel]: string } = {}
local worn: { [number]: number } = {} -- 자리 번호 -> 지금 입은 성 번호
local sizes: { [number]: number } = {} -- 입힐 때 있던 조각 수
local timer = 0
local quiet = 0 -- 조각이 더 오지 않은 시간(초)

local KEYS = { "wall", "dark", "trim", "roof", "flag", "plaza", "door", "band" }

local function same(a: Color3, b: Color3): boolean
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.012
end

local function remember(part: BasePart): Original
	local known = originals[part]
	if not known then
		known = {
			color = part.Color,
			material = part.Material,
			shape = if part:IsA("Part") then part.Shape else nil,
			cf = part.CFrame,
			size = part.Size,
		}
		originals[part] = known
	end
	return known
end

-- 성 뒤의 커다란 달. 재질마다 다른 것이 떠 있어 멀리서도 몇 번째 성인지 느껴진다.
local function dressMoon(part: Part, original: Original, finish: Theme.Finish)
	if part.Name == "MoonSpot" then
		-- 수정과 얼음에는 얼룩이 없다. 불은 더 밝은 얼룩(흑점이 아니라 불구덩이)으로 남는다.
		part.Color = if finish.id == "fire" then finish.base else finish.glow:Lerp(finish.base, 0.4)
		return
	end
	local halo = part.Name == "MoonHalo"
	part.Color = if halo then finish.base else finish.glow:Lerp(finish.base, 0.15)
	if finish.id == "crystal" or finish.id == "ice" then
		-- 마름모꼴 보석
		local side = original.size.Y * (if finish.id == "crystal" then 0.8 else 0.72)
		part.Shape = Enum.PartType.Block
		part.Size = Vector3.new(original.size.X, side, side)
		part.CFrame = original.cf * CFrame.Angles(math.pi / 4, 0, 0)
	end
end

local function paint(part: BasePart, stage: number)
	local original = remember(part)
	local base = Theme.Stages[math.min(stage, 10)]
	local look = Theme.stageLook(stage)
	local _, finish = Theme.lookOf(stage)
	local block = if part:IsA("Part") then part :: Part else nil
	if block then
		block.Shape = original.shape or block.Shape
		block.Size = original.size
		block.CFrame = original.cf
	end
	if stage <= 10 or not finish then
		part.Color = original.color
		part.Material = original.material
		return
	end
	if block and (part.Name == "GreatMoon" or part.Name == "MoonHalo" or part.Name == "MoonSpot") then
		dressMoon(block, original, finish)
		return
	end
	for _, name in KEYS do
		if same(original.color, (base :: any)[name]) then
			part.Color = (look :: any)[name]
			if original.material == base.wallMaterial then
				part.Material = look.wallMaterial
			end
			return
		end
	end
	if original.material == Enum.Material.Neon then
		part.Color = finish.glow
	else
		part.Color = original.color:Lerp(look.roof, 0.7)
	end
end

local function write(label: TextLabel, stage: number)
	local original = texts[label]
	if not original then
		original = label.Text
		texts[label] = original
	end
	if stage <= 10 then
		label.Text = original
	elseif string.find(original, "^%d+%.") then
		label.Text = string.format("%d. %s", stage, Formulas.stageDef(stage).gateName)
	else
		label.Text = string.format("%s 이상 필요 · %s", Formulas.arrowDef(stage).name, Formulas.stageDef(stage).bossName)
	end
end

local function dress(item: Instance, stage: number)
	if item:IsA("BasePart") then
		paint(item, stage)
	elseif item:IsA("TextLabel") then
		write(item, stage)
	end
end

local function eachOf(slot: number, world: Instance, visit: (Instance) -> ())
	for _, name in { "Castle" .. slot, "Scene" .. slot } do
		local group = world:FindFirstChild(name)
		if group then
			for _, item in group:GetDescendants() do
				visit(item)
			end
		end
	end
	local ground = world:FindFirstChild("Ground")
	local plaza = ground and ground:FindFirstChild("Plaza" .. slot)
	if plaza then
		visit(plaza)
	end
end

local function countOf(slot: number, world: Instance): number
	local count = 0
	eachOf(slot, world, function()
		count += 1
	end)
	return count
end

-- slot 자리의 성을 stage 번의 모습으로 바꾼다. 늦게 도착한 조각은 step 이 마저 입힌다.
function SlotSkin.apply(slot: number, stage: number)
	if (worn[slot] or slot) == stage then
		return
	end
	worn[slot] = stage
	local world = Workspace:FindFirstChild("ArrowWorld")
	if not world then
		sizes[slot] = 0
		return
	end
	eachOf(slot, world, function(item: Instance)
		dress(item, stage)
	end)
	sizes[slot] = countOf(slot, world)
end

-- 접속하자마자는 성의 조각이 아직 다 오지 않았을 수 있다. 1초마다 세어, 늘었으면 다시 입힌다.
function SlotSkin.step(dt: number)
	timer += dt
	if timer < 1 or quiet > 20 then
		return
	end
	timer = 0
	quiet += 1
	local world = Workspace:FindFirstChild("ArrowWorld")
	if not world then
		return
	end
	for slot, stage in worn do
		if stage ~= slot and countOf(slot, world) ~= sizes[slot] then
			worn[slot] = nil
			quiet = 0
			SlotSkin.apply(slot, stage)
		end
	end
end

-- 그 자리에 지금 몇 번 성이 서 있는가.
function SlotSkin.stage(slot: number): number
	return worn[slot] or slot
end

return SlotSkin
