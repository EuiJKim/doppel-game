--!strict
-- RigBuilder: 골격 자료("doppel-rig-rt")로 파트와 Motor6D 를 조립해 Model 을 만든다.
-- 메시가 아직 없을 때의 임시 몸, 보스·몬스터의 상자 몸, 소품(문·레버)에 쓴다.
--
-- ※ 로블록스 스튜디오에서 실행해 확인하지 못했다. 관절 식(Part1.CFrame = Part0.CFrame * C0 * Transform * C1⁻¹)에
--    맞춰 C0·C1 을 계산했다는 것까지만 확인했다.

local RigBuilder = {}

export type Options = {
	anchoredRoot: boolean?, -- 뿌리 파트를 고정할지(기본 true. 게임이 뿌리 파트의 CFrame 을 옮긴다)
	motors: boolean?, -- false 면 Motor6D 없이 고정 파트만 만든다(cframe 모드 재생용). 기본 true
	color: any?, -- 가운데 파트 색(Color3)
	colorLeft: any?,
	colorRight: any?,
	material: any?,
	canCollide: boolean?,
}

-- 골격 자료로 Model 을 만든다. 모델의 원점(PrimaryPart = RootPart)은 발밑이다.
function RigBuilder.build(rig: any, options: Options?): any
	local opts: Options = options or {}
	local motors = opts.motors ~= false
	local model = Instance.new("Model")
	model.Name = rig.name
	local root = Instance.new("Part")
	root.Name = "RootPart"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.CanCollide = false
	root.Anchored = opts.anchoredRoot ~= false
	root.Parent = model
	model.PrimaryPart = root

	local parts = {} :: { [string]: any }
	local centers = {} :: { [string]: any }
	local worlds = {} :: { [string]: any }
	for _, j in rig.joints do
		local size = j.size or { 0.2, 0.2, 0.2 }
		local center = j.center or { 0, 0, 0 }
		local part = Instance.new("Part")
		part.Name = j.part
		part.Size = Vector3.new(size[1], size[2], size[3])
		part.Transparency = if j.size then 0 else 1
		part.CanCollide = opts.canCollide == true
		part.Massless = true
		part.Anchored = not motors
		if j.side == "L" then
			part.Color = opts.colorLeft or opts.color or Color3.fromRGB(70, 120, 220)
		elseif j.side == "R" then
			part.Color = opts.colorRight or opts.color or Color3.fromRGB(220, 90, 70)
		else
			part.Color = opts.color or Color3.fromRGB(150, 150, 160)
		end
		if opts.material then
			part.Material = opts.material
		end
		local rest = CFrame.new(j.offset[1], j.offset[2], j.offset[3])
		if j.rot then
			rest = CFrame.new(j.offset[1], j.offset[2], j.offset[3], j.rot[1], j.rot[2], j.rot[3], j.rot[4])
		end
		local parentWorld = if j.parent then worlds[j.parent] else CFrame.new()
		local world = parentWorld * rest
		worlds[j.name] = world
		local c = Vector3.new(center[1], center[2], center[3])
		part.CFrame = world * CFrame.new(c)
		part.Parent = model
		parts[j.name] = part
		centers[j.name] = c
		if motors then
			local motor = Instance.new("Motor6D")
			motor.Name = j.name
			motor.Part0 = if j.parent then parts[j.parent] else root
			motor.Part1 = part
			local parentCenter = if j.parent then centers[j.parent] else Vector3.zero
			-- C0: 부모 파트 중심에서 본 관절 자리, C1: 자식 파트 중심에서 본 관절 자리
			motor.C0 = CFrame.new(-parentCenter) * rest
			motor.C1 = CFrame.new(-c)
			motor.Parent = part
		end
	end
	return model
end

return RigBuilder
