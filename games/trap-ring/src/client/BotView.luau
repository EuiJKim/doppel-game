--!strict
-- 로봇을 그린다(간단한 블록 캐릭터). 자리는 서버가 보낸 계획에서 같은 식(Bots.pose)으로 계산한다.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Bots = require(Shared:WaitForChild("Bots"))
local Config = require(Shared:WaitForChild("Config"))

local Build = require(script.Parent:WaitForChild("Build"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))

local BotView = {}

type Body = {
	folder: Folder,
	torso: Part,
	head: Part,
	legA: Part,
	legB: Part,
	record: any,
	offset: Vector3, -- 계획이 바뀔 때의 어긋남(차츰 0 으로)
	offsetAt: number,
	last: Vector3?,
	state: string,
}

local bodies: { [number]: Body } = {}

local function build(seatId: number): Body
	local seat = ClientState.get().seats[seatId]
	local color = Build.seatColor(seatId)
	local folder = Build.folder("Bot" .. seatId)
	local torso = Build.part(folder, "Torso", Vector3.new(1.2, 2, 2), color)
	local head = Build.part(folder, "Head", Vector3.new(1.3, 1.3, 1.3), Color3.fromRGB(235, 235, 240))
	local legA = Build.part(folder, "LegA", Vector3.new(0.9, 2, 0.9), color:Lerp(Color3.new(0, 0, 0), 0.35))
	local legB = Build.part(folder, "LegB", Vector3.new(0.9, 2, 0.9), color:Lerp(Color3.new(0, 0, 0), 0.35))
	local gui = Build.sign(head, "[로봇] " .. (if seat then seat.name else "?"), color, Vector2.new(9, 1.6))
	gui.StudsOffset = Vector3.new(0, 2, 0)
	return {
		folder = folder,
		torso = torso,
		head = head,
		legA = legA,
		legB = legB,
		record = nil,
		offset = Vector3.zero,
		offsetAt = 0,
		last = nil,
		state = "run",
	}
end

local listeners: { (number, string, Vector3) -> () } = {}

-- 로봇의 상태가 바뀔 때(달림 -> 구름 등) 듣는다: (자리, 새 상태, 자리의 위치)
function BotView.listen(fn: (number, string, Vector3) -> ())
	table.insert(listeners, fn)
end

function BotView.update(now: number)
	local state = ClientState.get()
	for seatId, body in bodies do
		if not state.bots[seatId] or state.phase == "idle" then
			body.folder:Destroy()
			bodies[seatId] = nil
		end
	end
	if state.phase ~= "run" then
		return
	end
	for seatId, record in state.bots do
		local body = bodies[seatId]
		if not body then
			body = build(seatId)
			bodies[seatId] = body
		end
		local pose = Bots.pose(record, now)
		local target = Vector3.new(pose.wx, Config.TOP_Y + pose.y, pose.wz)
		if body.record ~= record then
			-- 새 계획: 직전에 그리던 자리와 어긋나면 0.25초에 걸쳐 따라붙는다.
			local last = body.last
			if body.record ~= nil and last then
				local gap = last - target
				body.offset = if gap.Magnitude < 12 then gap else Vector3.zero
				body.offsetAt = now
			end
			body.record = record
		end
		local fade = math.max(0, 1 - (now - body.offsetAt) / 0.25)
		local feet = target + body.offset * fade
		body.last = feet
		local base = CFrame.new(feet) * CFrame.Angles(0, -pose.heading, 0)
		if pose.state == "tumble" then
			base = base * CFrame.new(0, 2, 0) * CFrame.Angles(pose.spin * 5, 0, pose.spin * 7) * CFrame.new(0, -2, 0)
		end
		local stride = if pose.state == "run" then math.sin(pose.x * 0.9) * 0.7 elseif pose.state == "air" then 0.9 else 0
		body.torso.CFrame = base * CFrame.new(0, 3, 0)
		body.head.CFrame = base * CFrame.new(0, 4.65, 0)
		body.legA.CFrame = base * CFrame.new(0, 2, 0) * CFrame.Angles(0, 0, stride) * CFrame.new(0, -1, -0.5)
		body.legB.CFrame = base * CFrame.new(0, 2, 0) * CFrame.Angles(0, 0, -stride) * CFrame.new(0, -1, 0.5)
		if pose.state ~= body.state then
			body.state = pose.state
			for _, fn in listeners do
				fn(seatId, pose.state, feet)
			end
		end
	end
end

function BotView.onEvent(event: any)
	if event.e == "state" then
		for seatId, body in bodies do
			body.folder:Destroy()
			bodies[seatId] = nil
		end
	end
end

-- 시험용
function BotView.bodies(): { [number]: Body }
	return bodies
end

return BotView
