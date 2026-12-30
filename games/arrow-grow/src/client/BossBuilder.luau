--!strict
-- 보스 모형을 블록으로 조립한다. 모든 치수는 보스 키(H)에 대한 비율이라, 키만 바꾸면 전체가 같이 커진다.
-- 보스는 +Z(플레이어 쪽)를 보고 서 있다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(Shared:WaitForChild("Theme"))

local BossBuilder = {}

-- 조각 하나: 이름, 가운데 위치(x, y, z), 크기(x, y, z), 색 종류.
-- 색 종류: "body" 몸, "accent" 장식, "dark" 어두운 부분, "eye" 빛나는 부분, "steel" 쇠, "red" 붉은 천
-- ball이 true면 공 모양(크기는 x값을 지름으로 쓴다).
type Spec = { n: string, p: { number }, s: { number }, c: string, ball: boolean? }

local COMMON: { Spec } = {
	{ n = "LegL", p = { -0.1, 0.19, 0 }, s = { 0.15, 0.38, 0.2 }, c = "body" },
	{ n = "LegR", p = { 0.1, 0.19, 0 }, s = { 0.15, 0.38, 0.2 }, c = "body" },
	{ n = "Hips", p = { 0, 0.41, 0 }, s = { 0.38, 0.08, 0.24 }, c = "dark" },
	{ n = "Torso", p = { 0, 0.59, 0 }, s = { 0.38, 0.3, 0.26 }, c = "body" },
	{ n = "ShoulderL", p = { -0.235, 0.7, 0 }, s = { 0.15, 0.12, 0.28 }, c = "accent" },
	{ n = "ShoulderR", p = { 0.235, 0.7, 0 }, s = { 0.15, 0.12, 0.28 }, c = "accent" },
	{ n = "ArmL", p = { -0.25, 0.47, 0 }, s = { 0.12, 0.34, 0.16 }, c = "body" },
	{ n = "ArmR", p = { 0.25, 0.47, 0 }, s = { 0.12, 0.34, 0.16 }, c = "body" },
	{ n = "Head", p = { 0, 0.86, 0 }, s = { 0.22, 0.22, 0.22 }, c = "body" },
	{ n = "EyeL", p = { -0.055, 0.875, 0.113 }, s = { 0.045, 0.03, 0.014 }, c = "eye" },
	{ n = "EyeR", p = { 0.055, 0.875, 0.113 }, s = { 0.045, 0.03, 0.014 }, c = "eye" },
}

local EXTRAS: { { Spec } } = {
	-- 1. 통나무 대장: 머리에 새싹, 허리에 나무 테, 손에 몽둥이
	{
		{ n = "Sprout", p = { 0, 1.0, 0 }, s = { 0.1, 0.1, 0.1 }, c = "accent", ball = true },
		{ n = "Leaf", p = { 0.06, 0.985, 0.03 }, s = { 0.07, 0.07, 0.07 }, c = "accent", ball = true },
		{ n = "Ring", p = { 0, 0.52, 0 }, s = { 0.39, 0.03, 0.27 }, c = "dark" },
		{ n = "Emblem", p = { 0, 0.62, 0.131 }, s = { 0.14, 0.1, 0.012 }, c = "accent" },
		{ n = "Club", p = { 0.31, 0.2, 0.06 }, s = { 0.08, 0.38, 0.08 }, c = "dark" },
	},
	-- 2. 철갑 기사: 투구 깃, 눈가리개, 방패와 칼
	{
		{ n = "Plume", p = { 0, 1.02, -0.02 }, s = { 0.05, 0.12, 0.18 }, c = "accent" },
		{ n = "Visor", p = { 0, 0.875, 0.108 }, s = { 0.2, 0.06, 0.012 }, c = "dark" },
		{ n = "Shield", p = { -0.31, 0.47, 0.1 }, s = { 0.04, 0.3, 0.24 }, c = "accent" },
		{ n = "Sword", p = { 0.31, 0.5, 0.12 }, s = { 0.04, 0.5, 0.02 }, c = "steel" },
		{ n = "Emblem", p = { 0, 0.62, 0.131 }, s = { 0.12, 0.12, 0.012 }, c = "accent" },
	},
	-- 3. 황금 골렘: 큰 주먹, 가슴의 보석, 머리의 뿔 장식
	{
		{ n = "FistL", p = { -0.25, 0.27, 0 }, s = { 0.19, 0.19, 0.19 }, c = "body", ball = true },
		{ n = "FistR", p = { 0.25, 0.27, 0 }, s = { 0.19, 0.19, 0.19 }, c = "body", ball = true },
		{ n = "Gem", p = { 0, 0.6, 0.134 }, s = { 0.11, 0.11, 0.02 }, c = "eye" },
		{ n = "StudL", p = { -0.08, 0.985, 0 }, s = { 0.05, 0.05, 0.05 }, c = "accent" },
		{ n = "StudR", p = { 0.08, 0.985, 0 }, s = { 0.05, 0.05, 0.05 }, c = "accent" },
		{ n = "StudTop", p = { 0, 1.0, 0 }, s = { 0.06, 0.08, 0.06 }, c = "accent" },
	},
	-- 4. 수정 거인: 어깨와 머리의 수정 기둥, 가슴 속의 빛나는 핵
	{
		{ n = "CrystalL", p = { -0.235, 0.85, 0 }, s = { 0.07, 0.2, 0.07 }, c = "accent" },
		{ n = "CrystalR", p = { 0.235, 0.85, 0 }, s = { 0.07, 0.2, 0.07 }, c = "accent" },
		{ n = "CrystalL2", p = { -0.3, 0.81, -0.04 }, s = { 0.05, 0.14, 0.05 }, c = "accent" },
		{ n = "CrystalR2", p = { 0.3, 0.81, -0.04 }, s = { 0.05, 0.14, 0.05 }, c = "accent" },
		{ n = "CrystalTop", p = { 0, 1.04, 0 }, s = { 0.07, 0.16, 0.07 }, c = "accent" },
		{ n = "Core", p = { 0, 0.6, 0 }, s = { 0.16, 0.16, 0.16 }, c = "eye", ball = true },
	},
	-- 5. 성의 왕: 왕관, 뿔, 망토, 앞에 세운 큰 칼
	{
		{ n = "CrownBand", p = { 0, 0.985, 0 }, s = { 0.24, 0.035, 0.24 }, c = "accent" },
		{ n = "CrownA", p = { -0.09, 1.03, 0.09 }, s = { 0.04, 0.07, 0.04 }, c = "accent" },
		{ n = "CrownB", p = { 0.09, 1.03, 0.09 }, s = { 0.04, 0.07, 0.04 }, c = "accent" },
		{ n = "CrownC", p = { -0.09, 1.03, -0.09 }, s = { 0.04, 0.07, 0.04 }, c = "accent" },
		{ n = "CrownD", p = { 0.09, 1.03, -0.09 }, s = { 0.04, 0.07, 0.04 }, c = "accent" },
		{ n = "HornL", p = { -0.135, 0.93, 0 }, s = { 0.05, 0.14, 0.05 }, c = "dark" },
		{ n = "HornR", p = { 0.135, 0.93, 0 }, s = { 0.05, 0.14, 0.05 }, c = "dark" },
		{ n = "Cape", p = { 0, 0.5, -0.15 }, s = { 0.42, 0.56, 0.03 }, c = "red" },
		{ n = "Blade", p = { 0.25, 0.4, 0.17 }, s = { 0.06, 0.72, 0.03 }, c = "steel" },
		{ n = "Hilt", p = { 0.25, 0.78, 0.17 }, s = { 0.17, 0.03, 0.05 }, c = "accent" },
		{ n = "Emblem", p = { 0, 0.62, 0.131 }, s = { 0.12, 0.14, 0.012 }, c = "eye" },
	},
}

local function darker(color: Color3): Color3
	return color:Lerp(Color3.new(0, 0, 0), 0.45)
end

-- n번 성의 보스를 만든다. 모형과, 발 가운데에 있는 보이지 않는 기준 조각을 돌려준다.
-- 모형은 원점(발이 0,0,0)에 만들어지므로 model:PivotTo로 옮겨 쓴다.
function BossBuilder.build(stage: number): (Model, Part)
	local look = Theme.Stages[stage]
	local height = Config.Stages[stage].bossH

	local model = Instance.new("Model")
	model.Name = "Boss" .. stage

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new(0, 0, 0)
	root.Parent = model
	model.PrimaryPart = root

	local function add(spec: Spec)
		local part = Instance.new("Part")
		part.Name = spec.n
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		if spec.ball then
			part.Shape = Enum.PartType.Ball
			part.Size = Vector3.new(spec.s[1], spec.s[1], spec.s[1]) * height
		else
			part.Size = Vector3.new(spec.s[1], spec.s[2], spec.s[3]) * height
		end
		part.Position = Vector3.new(spec.p[1], spec.p[2], spec.p[3]) * height

		if spec.c == "eye" then
			part.Color = look.eye
			part.Material = Enum.Material.Neon
		elseif spec.c == "accent" then
			part.Color = look.accent
			part.Material = look.bodyMaterial
		elseif spec.c == "dark" then
			part.Color = darker(look.body)
			part.Material = look.bodyMaterial
		elseif spec.c == "steel" then
			part.Color = Color3.fromRGB(220, 225, 235)
			part.Material = Enum.Material.Metal
		elseif spec.c == "red" then
			part.Color = Color3.fromRGB(170, 30, 44)
			part.Material = Enum.Material.Fabric
		else
			part.Color = look.body
			part.Material = look.bodyMaterial
			part.Transparency = look.bodyTransparency
		end
		part.Parent = model
	end

	for _, spec in COMMON do
		add(spec)
	end
	local extras: { Spec } = EXTRAS[stage] or {}
	for _, spec in extras do
		add(spec)
	end

	return model, root
end

return BossBuilder
