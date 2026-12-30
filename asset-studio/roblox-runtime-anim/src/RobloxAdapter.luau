--!strict
-- RobloxAdapter: AnimPlayer 가 계산한 값을 실제 관절에 쓴다. 엔진을 부르는 곳은 이 파일과 RigBuilder 뿐이다.
--
-- ※ 이 파일은 로블록스 스튜디오에서 실행해 확인하지 못했다(이 저장소의 작업 환경에 스튜디오가 없다).
--    가짜 엔진으로 "오류 없이 돈다"까지만 시험했다(tests/run.luau 의 adapter 묶음).
--
-- 두 가지 모드
--   mode = "joint"  (기본) 관절의 Transform 을 쓴다. Motor6D · AnimationConstraint · Bone 모두 받는다.
--                   Transform 은 복제되지 않으므로 클라이언트마다 재생해야 한다.
--   mode = "cframe" 관절 없이 파트의 CFrame 을 직접 쓴다(고정된 파트로 조립한 생물·소품). rig 자료가 필요하다.
--
-- 쓰는 시점: RunService.PreSimulation. Animator 는 PreAnimation 과 PreSimulation 사이에 Transform 을
-- 덮어쓰고, Transform 은 PreSimulation 뒤에 한꺼번에 반영된다(출처: creator-docs 의 Motor6D.Transform 설명).

local RobloxAdapter = {}
RobloxAdapter.__index = RobloxAdapter

export type Options = {
	mode: ("joint" | "cframe")?,
	rig: any?, -- cframe 모드: rig 도구가 만든 골격 자료("doppel-rig-rt")
	origin: any?, -- cframe 모드: 골격 원점(발밑)의 CFrame. 기본은 model:GetPivot()
	writeSize: boolean?, -- false 면 크기 트랙을 무시한다(기본 true)
	layerOnAnimator: boolean?, -- 남은 몫을 Animator 가 쓴 값으로 채울지. 기본: Animator 가 있으면 true
	event: string?, -- RunService 이벤트 이름. 기본 "PreSimulation"
	env: any?, -- 시험용: { CFrame, Vector3, RunService, workspace, BulkMoveMode } 를 바꿔 끼운다
}

local JOINT_CLASSES = { "AnimationConstraint", "Motor6D", "Bone" }

local function isJoint(inst: any): boolean
	for _, c in JOINT_CLASSES do
		if inst:IsA(c) then
			return true
		end
	end
	return false
end

-- 관절이 움직이는 파트. AnimationConstraint 는 Attachment1 의 부모(Part1 은 쓰지 말라고 표시돼 있다), Motor6D 는 Part1.
local function partOf(joint: any): any
	if joint:IsA("Bone") then
		return nil
	end
	if joint:IsA("AnimationConstraint") then
		local att = joint.Attachment1
		if att and att.Parent then
			return att.Parent
		end
	end
	return joint.Part1
end

function RobloxAdapter.new(model: any, options: Options?)
	local opts: Options = options or {}
	local env = opts.env or {}
	local self = setmetatable({}, RobloxAdapter)
	self.Model = model
	self.Mode = opts.mode or "joint"
	self._CFrame = env.CFrame or CFrame
	self._Vector3 = env.Vector3 or Vector3
	self._RunService = env.RunService or game:GetService("RunService")
	self._workspace = env.workspace or workspace
	self._event = opts.event or "PreSimulation"
	self._bulkMode = env.BulkMoveMode -- nil 이면 Flush 에서 Enum.BulkMoveMode.FireCFrameChanged 를 쓴다
	self._byName = {} :: { [string]: any }
	self._writeSize = opts.writeSize ~= false
	self._byPart = {} :: { [string]: any }
	self._animator = nil :: any
	self.Origin = opts.origin
	if self.Mode == "joint" then
		self:Rescan()
		if opts.layerOnAnimator ~= nil then
			self.LayerOnAnimator = opts.layerOnAnimator
		else
			self.LayerOnAnimator = self._animator ~= nil
		end
	else
		if not opts.rig then
			error("cframe 모드에는 rig 자료가 필요하다")
		end
		self.LayerOnAnimator = false
		self:_setupRig(opts.rig)
	end
	return self
end

-- 모델에서 관절을 다시 찾는다(캐릭터의 옷·몸이 바뀌어 관절이 새로 생겼을 때 부른다).
function RobloxAdapter:Rescan()
	table.clear(self._byName)
	table.clear(self._byPart)
	self._animator = nil
	for _, inst in self.Model:GetDescendants() do
		if isJoint(inst) then
			-- 같은 이름이 둘이면 AnimationConstraint 를 먼저 쓴다(새 캐릭터의 기본 관절)
			local old = self._byName[inst.Name]
			if not old or (inst:IsA("AnimationConstraint") and not old:IsA("AnimationConstraint")) then
				self._byName[inst.Name] = inst
			end
			local part = partOf(inst)
			if part then
				local was = self._byPart[part.Name]
				if not was or (inst:IsA("AnimationConstraint") and not was:IsA("AnimationConstraint")) then
					self._byPart[part.Name] = inst
				end
			end
		elseif inst:IsA("Animator") then
			self._animator = inst
		end
	end
end

function RobloxAdapter:_setupRig(rig: any)
	local CF = self._CFrame
	local joints = {}
	local index = {}
	for i, j in rig.joints do
		local part = self.Model:FindFirstChild(j.part, true)
		local rest = CF.new(j.offset[1], j.offset[2], j.offset[3])
		if j.rot then
			rest = CF.new(j.offset[1], j.offset[2], j.offset[3], j.rot[1], j.rot[2], j.rot[3], j.rot[4])
		end
		local center = j.center or { 0, 0, 0 }
		joints[i] = {
			name = j.name,
			parent = if j.parent then index[j.parent] else nil,
			rest = rest,
			pose = CF.new(),
			part = part,
			center = self._Vector3.new(center[1], center[2], center[3]),
			baseSize = if part then part.Size else nil,
			scale = nil :: any,
		}
		index[j.name] = i
		self._byName[j.name] = joints[i]
	end
	self._rigJoints = joints
	self._world = table.create(#joints)
	self._moveParts = {}
	self._moveCFrames = {}
end

function RobloxAdapter:Resolve(jointName: string, partName: string): any?
	if self.Mode == "cframe" then
		return self._byName[jointName]
	end
	local joint = self._byName[jointName] or self._byPart[partName] or self._byName[partName]
	if not joint then
		return nil
	end
	local part = partOf(joint)
	return { joint = joint, part = part, baseSize = if part then part.Size else nil, sized = false }
end

-- Animator 가 이번 프레임에 쓴 값(바탕 자세)을 읽는다.
-- Animator 가 이 관절을 움직이지 않으면 Transform 에는 우리가 지난 프레임에 쓴 값이 그대로 남아 있다.
-- 그 값을 다시 바탕으로 삼으면 덧입히기가 프레임마다 쌓이므로, 그럴 때는 지난번에 읽어 둔 바탕을 다시 쓴다.
function RobloxAdapter:ReadBase(handle: any): (number, number, number, number, number, number, number)
	local cf = handle.joint.Transform
	local base = handle.base
	if base and handle.lastWrite ~= nil and cf == handle.lastWrite then
		return base[1], base[2], base[3], base[4], base[5], base[6], base[7]
	end
	local p = cf.Position
	local axis, angle = cf:ToAxisAngle()
	local s = math.sin(angle / 2)
	base = { p.X, p.Y, p.Z, axis.X * s, axis.Y * s, axis.Z * s, math.cos(angle / 2) }
	handle.base = base
	return base[1], base[2], base[3], base[4], base[5], base[6], base[7]
end

function RobloxAdapter:Write(handle: any, px: number, py: number, pz: number, qx: number, qy: number, qz: number, qw: number)
	local cf = self._CFrame.new(px, py, pz, qx, qy, qz, qw)
	if self.Mode == "cframe" then
		handle.pose = cf
	else
		handle.joint.Transform = cf
		handle.lastWrite = cf
	end
end

-- 스쿼시·스트레치: Transform(CFrame)은 크기를 못 바꾸므로 파트의 Size 를 바꾼다.
-- joint 모드에서는 파트가 제 중심을 기준으로 늘고 준다(관절 위치는 그대로다).
function RobloxAdapter:WriteSize(handle: any, sx: number, sy: number, sz: number)
	if not self._writeSize then
		return
	end
	local V3 = self._Vector3
	if self.Mode == "cframe" then
		handle.scale = V3.new(sx, sy, sz)
		if handle.part then
			handle.part.Size = handle.baseSize * handle.scale
		end
	elseif handle.part then
		handle.part.Size = handle.baseSize * V3.new(sx, sy, sz)
		handle.sized = true
	end
end

function RobloxAdapter:Release(handle: any)
	if self.Mode == "cframe" then
		handle.pose = self._CFrame.new()
		if handle.part and handle.scale then
			handle.part.Size = handle.baseSize
			handle.scale = nil
		end
		return
	end
	if not self.LayerOnAnimator then
		handle.joint.Transform = self._CFrame.new()
	elseif handle.base and handle.lastWrite ~= nil and handle.joint.Transform == handle.lastWrite then
		-- Animator 가 덮어쓰지 않는 관절이면 우리가 쓴 값이 남는다. 읽어 둔 바탕으로 되돌린다.
		local b = handle.base
		handle.joint.Transform = self._CFrame.new(b[1], b[2], b[3], b[4], b[5], b[6], b[7])
	end
	handle.lastWrite = nil
	handle.base = nil
	if handle.sized and handle.part then
		handle.part.Size = handle.baseSize
		handle.sized = false
	end
end

function RobloxAdapter:Flush()
	if self.Mode ~= "cframe" then
		return
	end
	-- 정기구학: 세계(관절) = 세계(부모) * 휴지 * 자세.  파트 = 세계(관절) * 상자 중심
	local CF = self._CFrame
	local origin = self.Origin or self.Model:GetPivot()
	local world = self._world
	local parts, cfs = self._moveParts, self._moveCFrames
	table.clear(parts)
	table.clear(cfs)
	for i, j in self._rigJoints do
		local parent = if j.parent then world[j.parent] else origin
		local w = parent * j.rest * j.pose
		world[i] = w
		if j.part then
			local c = j.center
			if j.scale then
				c = c * j.scale
			end
			table.insert(parts, j.part)
			table.insert(cfs, w * CF.new(c.X, c.Y, c.Z))
		end
	end
	local mode = self._bulkMode
	if mode == nil then
		mode = Enum.BulkMoveMode.FireCFrameChanged
	end
	self._workspace:BulkMoveTo(parts, cfs, mode)
end

-- Animator 가 이번 프레임 평가를 건너뛰었으면 얹기를 하지 않는다(지난 값 위에 또 얹히는 것을 막는다).
function RobloxAdapter:ShouldSkip(): boolean
	if self.LayerOnAnimator and self._animator then
		return self._animator.EvaluationThrottled == true
	end
	return false
end

function RobloxAdapter:Bind(fn: (number) -> ()): () -> ()
	local conn = self._RunService[self._event]:Connect(fn)
	return function()
		conn:Disconnect()
	end
end

function RobloxAdapter:Destroy()
	table.clear(self._byName)
	table.clear(self._byPart)
end

return RobloxAdapter
