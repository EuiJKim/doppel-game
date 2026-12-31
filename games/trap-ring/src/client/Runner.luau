--!strict
-- 내 캐릭터. 움직임은 로블록스 기본 조작 그대로다(PC·터치·게임패드). 여기서는
--   1) 어느 칸에 들어섰는지 서버에 알리고(문을 지날 때는 고른 문도),
--   2) 함정에 맞았는지 매 프레임 위치 계산으로 판정해, 맞으면 직접 날려 보내고,
--   3) 0.8초 구른 뒤 그 칸 끝의 안전 발판에 세운다.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Rules = require(Shared:WaitForChild("Rules"))
local Track = require(Shared:WaitForChild("Track"))
local Traps = require(Shared:WaitForChild("Traps"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local TrapView = require(script.Parent:WaitForChild("TrapView"))

local Runner = {}

local player = Players.LocalPlayer

-- 지금 지나는 칸
local cur: number? = nil
local enterT = 0
local resolved = false
local immune = false
local trapId: number? = nil -- 이 칸에 들어설 때 있던 함정
-- 떨어짐
local mode = "run" -- run | tumble | glide
local fallT = 0
local releaseT = 0
local glideFrom: CFrame? = nil
local glideTo: CFrame? = nil
local pendingPad: number? = nil -- 이 칸의 끝 발판으로 옮긴다
local pendingSpawn: number? = nil -- 새 판: 이 문 앞으로 옮긴다
local tookSide = false -- 이 칸에서 옆길로 들어갔다(끝에서 길로 돌아와도 건넌 것이 아니다)
local sideWasOpen = false
local lostAt = 0 -- 길이 아닌 칸에 있기 시작한 시각

local listeners: { (string, any) -> () } = {}

-- 화면의 다른 부분이 듣는 것: "fling"(맞아서 날아감), "land"(발판에 섬), "enter"(칸에 들어섬),
-- "clear"(함정을 건넘), "ride"(옆길로 감), "lost"(길을 벗어남)
function Runner.listen(fn: (string, any) -> ())
	table.insert(listeners, fn)
end

local function tell(what: string, info: any)
	for _, fn in listeners do
		fn(what, info)
	end
end

local function parts(): (Part?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return if root and root:IsA("Part") then root else nil, humanoid
end

-- 몸 가운데에서 발바닥까지의 거리(아바타마다 다르다).
local function footOffset(root: Part, humanoid: Humanoid): number
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		return 3
	end
	return humanoid.HipHeight + root.Size.Y / 2
end

function Runner.cell(): number?
	return cur
end

function Runner.mode(): string
	return mode
end

-- 내 함정까지 남은 거리(스터드, 길을 따라). 내 함정이 없거나 내가 길 위에 없으면 nil.
function Runner.distanceToMine(): number?
	local me = ClientState.me()
	local trap = ClientState.myTrap()
	local root = parts()
	if not me or not trap or not root or cur == nil then
		return nil
	end
	local here, x = Track.locate(root.Position.X, root.Position.Z)
	if here == nil and cur % Config.SIDE_CELLS == Config.SIDE_CELLS - 1 then
		-- 끝을 도는 길: 칸의 끝을 지나 얼마나 돌았는가(안 넣으면 도는 동안 거리가 48 만큼 늘어 박동이 끊긴다)
		x = Config.CELL_LEN + math.clamp(Config.LANE_Z - root.Position.Z * Track.dir(cur), 0, 2 * Config.LANE_Z)
	end
	local cells = (me.mine - cur) % Config.CELLS
	if cells == 0 and resolved then
		return nil
	end
	local distance = cells * Config.CELL_LEN - x + Traps.ZONE0
	-- 끝을 도는 길이 사이에 있으면 더한다
	local at = cur
	for _ = 1, cells do
		if at % Config.SIDE_CELLS == Config.SIDE_CELLS - 1 then
			distance += 2 * Config.LANE_Z
		end
		at = Track.nextCell(at)
	end
	return distance
end

local function report(what: string, cell: number, arg: any)
	Net.Report:FireServer(what, cell, arg)
end

-- 맞았다(또는 빠졌다): 날려 보내고, 서버에 알린다.
local function fling(root: Part, humanoid: Humanoid, now: number, cause: string, z: number)
	local trap = if cur then ClientState.get().traps[cur] else nil
	local counts = trap ~= nil and trap.id == trapId and not immune and not resolved and not Traps.rising(trap.motion, now)
	local own = counts and trap ~= nil and trap.owner == ClientState.get().you
	if cur and not resolved then
		report("trap", cur, if counts then "hit" else "fall")
	end
	resolved = true
	mode = "tumble"
	fallT = now
	releaseT = Rules.releaseTime(enterT, now)
	humanoid.PlatformStand = true
	if cause == "hit" then
		local frame = CFrame.new(root.Position) * CFrame.Angles(0, -(select(3, Track.along(cur or 0, 0, 0))), 0)
		local out = if z >= 0 then 1 else -1
		root.AssemblyLinearVelocity = frame:VectorToWorldSpace(Vector3.new(12, 46, out * 26))
		root.AssemblyAngularVelocity = Vector3.new(9, 4, -11 * out)
	else
		root.AssemblyAngularVelocity = Vector3.new(7, 0, 5)
	end
	tell("fling", { cause = cause, own = own, counts = counts, pot = if trap then trap.pot else 0, cell = cur })
end

local function enter(cell: number, now: number, z: number)
	local me = ClientState.me()
	local door: number? = nil
	if me and cell == me.gate then
		door = math.clamp(math.floor((z + Config.DOOR_W * 1.5) / Config.DOOR_W) + 1, 1, 3)
	end
	cur = cell
	enterT = now
	resolved = false
	tookSide = false
	local trap = ClientState.get().traps[cell]
	trapId = if trap then trap.id else nil
	immune = trap ~= nil and Rules.immuneAt(trap.motion.born, now)
	sideWasOpen = trap ~= nil and me ~= nil and trap.owner == me.id and Rules.rideOpen(trap.rides, me.noRide, ClientState.timeLeft())
	TrapView.setImmune(if immune then cell else nil)
	TrapView.setNear(cell)
	report("cell", cell, door)
	tell("enter", { cell = cell, door = door })
end

-- 새 판이 시작됐다: 내 문 앞 들어오는 길로 옮긴다.
function Runner.onEvent(event: any)
	if event.e == "state" then
		local me = ClientState.me()
		cur = nil
		resolved = false
		immune = false
		TrapView.setImmune(nil)
		TrapView.setNear(nil)
		if event.fresh and me and ClientState.get().phase == "run" then
			pendingSpawn = me.gate
		end
	elseif event.e == "lay" then
		-- 내가 있는 칸에 함정이 솟으면 해가 없다.
		if cur == event.trap.cell then
			immune = true
			trapId = event.trap.id
			TrapView.setImmune(cur)
		end
	elseif event.e == "reject" then
		-- 지금 있다고 믿는 칸을 서버가 받지 않았다: 서버가 아는 칸의 끝 발판으로 돌아간다(안 그러면 끝까지 어긋난다).
		if event.what == "cell" and event.cell == cur and ClientState.get().phase == "run" then
			local me = ClientState.me()
			if event.pos ~= nil then
				cur = event.pos
				resolved = true
				immune = false
				pendingPad = event.pos
				TrapView.setImmune(nil)
				TrapView.setNear(event.pos)
			elseif me then
				cur = nil
				pendingSpawn = me.gate
			end
		end
	end
end

local function release(root: Part, humanoid: Humanoid)
	mode = "run"
	root.Anchored = false
	humanoid.PlatformStand = false
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	tell("land", { cell = cur })
end

function Runner.update(now: number)
	local root, humanoid = parts()
	if not root or not humanoid then
		return
	end
	local state = ClientState.get()
	local me = ClientState.me()
	local offset = footOffset(root, humanoid)

	if pendingSpawn ~= nil and me then
		local gate = pendingSpawn
		pendingSpawn, pendingPad = nil, nil
		if mode ~= "run" then
			release(root, humanoid)
		end
		local wx, wz, heading = Track.spawnPoint(gate, me.id % 4 + 1)
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(wx, Config.TOP_Y + offset + 0.2, wz) * CFrame.Angles(0, -heading - math.pi / 2, 0)
		tell("spawn", { gate = gate })
		return
	end

	if pendingPad ~= nil then
		local wx, wz, heading = Track.along(pendingPad, Config.CELL_LEN - Config.PAD / 2, 0)
		pendingPad = nil
		if mode ~= "run" then
			release(root, humanoid)
		end
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(wx, Config.TOP_Y + offset + 0.2, wz) * CFrame.Angles(0, -heading - math.pi / 2, 0)
		return
	end

	local position = root.Position
	local feet = position.Y - offset - Config.TOP_Y

	if mode == "tumble" then
		if now - fallT >= Config.TUMBLE then
			-- 구르기가 끝났다: 붙잡아서 그 칸 끝의 발판으로 실어 간다.
			mode = "glide"
			root.Anchored = true
			glideFrom = root.CFrame
			local cell = cur or (me and me.gate) or 0
			local wx, wz, heading = Track.along(cell, Config.CELL_LEN - Config.PAD / 2, 0)
			glideTo = CFrame.new(wx, Config.TOP_Y + offset + 0.2, wz) * CFrame.Angles(0, -heading - math.pi / 2, 0)
		end
		return
	elseif mode == "glide" then
		local from, to = glideFrom, glideTo
		if from and to then
			local span = math.max(0.05, releaseT - fallT - Config.TUMBLE)
			local u = math.clamp((now - fallT - Config.TUMBLE) / span, 0, 1)
			local v = u * u * (3 - 2 * u)
			root.CFrame = from:Lerp(to, v) * CFrame.new(0, 3 * math.sin(math.pi * v), 0)
			if u >= 1 then
				root.CFrame = to
				release(root, humanoid)
			end
		else
			release(root, humanoid)
		end
		return
	end

	if state.phase ~= "run" or not me then
		-- 판 밖(구경, 결과 화면): 떨어지면 기다리는 발판으로 돌려보낸다.
		if feet < -30 then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.new(0, Config.TOP_Y + Config.WAIT_Y + offset + 1, 0)
		end
		return
	end

	-- 기다리는 발판 위에 있다(캐릭터가 다시 생겼다, 또는 처음 옮긴 자리를 엔진이 되돌렸다): 길로 돌려보낸다.
	if feet > 15 then
		if cur == nil then
			pendingSpawn = me.gate
		else
			fling(root, humanoid, now, "void", 0)
		end
		return
	end

	local cell, x, z = Track.locate(position.X, position.Z)

	-- 칸에 들어섬: 순서대로만 알린다.
	if cell ~= nil and feet > -3 then
		local expected = if cur == nil then me.gate else Track.nextCell(cur)
		if cell == expected and (cur ~= nil or x < Config.CELL_LEN / 2) then
			enter(cell, now, z)
			lostAt = 0
		elseif cell ~= cur then
			if lostAt == 0 then
				lostAt = now
			elseif now - lostAt > 1.5 then
				lostAt = now
				tell("lost", { expected = expected })
			end
		else
			lostAt = 0
		end
	end

	-- 길 아래로 떨어졌다
	if feet < -7 then
		if cur == nil then
			-- 아직 문도 지나지 않았다: 들어오는 길로 돌려보낸다.
			pendingSpawn = me.gate
			return
		end
		fling(root, humanoid, now, "void", z)
		return
	end

	if cur == nil or cell ~= cur then
		return
	end
	local trap = state.traps[cur]
	if not trap or resolved or immune or trap.id ~= trapId then
		return
	end
	local mine = trap.owner == me.id
	-- 움직이는 것에 맞았는가(같은 식으로 계산한다)
	if Traps.hit(trap.motion, now, x, feet, z) then
		fling(root, humanoid, now, "hit", z)
		return
	end
	if sideWasOpen and x > Config.SIDE_RAMP and x < Config.CELL_LEN - Config.SIDE_RAMP and z > Config.LANE_HALF + 2 then
		tookSide = true
	end
	-- 구역을 벗어났다: 건넜거나(가운데 길), 옆길로 갔다(내 함정만)
	if x >= Traps.ZONE1 and feet > -1.5 and not Traps.rising(trap.motion, now) then
		resolved = true
		if mine and tookSide then
			report("trap", cur, "ride")
			tell("ride", { pot = trap.pot, cell = cur })
		else
			report("trap", cur, "clear")
			tell("clear", { own = mine, pot = trap.pot, cell = cur, kind = trap.motion.kind })
		end
	end
end

return Runner
