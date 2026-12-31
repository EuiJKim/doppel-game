-- 미리보기 그림에 쓸 장면을 뽑는다: 흉내 엔진에서 실제 서버·화면 코드를 돌리고, 그때 세계에 놓인 파트를 적는다.
--   lune run tools/preview.luau <나올 파일.json>     (그림은 tools/preview.py 가 그린다)

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Pilot = require("../tests/harness/Pilot")
local Sim = require("../tests/harness/Sim")

local function dump(sim, client)
	local parts, signs = {}, {}
	local workspace = client.world.dm:GetService("Workspace")
	for _, item in workspace:GetDescendants() do
		if Sim.Engine.isA(item.ClassName, "BasePart") then
			if item.Transparency < 0.95 and not item:FindFirstAncestorOfClass("Model") then
				local c, s = item.CFrame, item.Size
				table.insert(parts, {
					name = item.Name,
					cf = { c:GetComponents() },
					size = { s.X, s.Y, s.Z },
					color = { item.Color.R, item.Color.G, item.Color.B },
					alpha = 1 - item.Transparency,
					shape = if item.ClassName == "Part" then item.Shape.Name else "Block",
				})
			end
		elseif item.ClassName == "BillboardGui" then
			local label = item:FindFirstChild("Text")
			local part = item.Parent
			local face = item:FindFirstChild("Face")
			local letter = face and face:FindFirstChild("Letter")
			local p = part.CFrame.Position + item.StudsOffset
			local color = if face then face.BackgroundColor3 elseif label then label.TextColor3 else nil
			local text = if label then label.Text elseif letter then letter.Text else ""
			if color and text ~= "" then
				table.insert(signs, {
					at = { p.X, p.Y, p.Z },
					text = text,
					color = { color.R, color.G, color.B },
					studs = { item.Size.X.Scale, item.Size.Y.Scale },
					pixels = { item.Size.X.Offset, item.Size.Y.Offset },
					face = face ~= nil,
					top = item.AlwaysOnTop,
				})
			end
		end
	end
	local st = client:state()
	local texts = {}
	for _, path in { "Timer", "Hint", "Score", "Jar.Circle.Number", "Jar.Info", "Banner", "BannerSub" } do
		local object = client:find("RingHud.Root." .. path)
		local shown = object.Visible
		if shown and object.Text ~= "" then
			local size, pos, k = sim.engine:absolute(object)
			table.insert(texts, {
				name = path,
				text = object.Text,
				rect = { pos.X, pos.Y, size.X, size.Y },
				px = object.TextSize * k,
				color = { object.TextColor3.R, object.TextColor3.G, object.TextColor3.B },
			})
		end
	end
	local circle = client:find("RingHud.Root.Jar.Circle")
	local size, pos = sim.engine:absolute(circle)
	local root = client:root().CFrame
	return {
		parts = parts,
		signs = signs,
		texts = texts,
		jar = {
			rect = { pos.X, pos.Y, size.X, size.Y },
			color = { circle.BackgroundColor3.R, circle.BackgroundColor3.G, circle.BackgroundColor3.B },
		},
		tension = client:require("ReplicatedStorage.Client.Juice").tension(),
		me = { cf = { root:GetComponents() }, seat = st.you, name = client.name },
	}
end

-- 장면: 두 번째 내 함정이 갈림길이 열린 채, 항아리가 찬 채로 코앞에 왔을 때
local best
for seed = 1, 12 do
	local sim = Sim.new({})
	sim.dt = 1 / 30
	sim.sched.now = seed * 6.1
	sim:startServer()
	local client = sim:addClient({})
	local pilot = Pilot.new(sim, client, { policy = "safe", ride = 1 })
	local Runner = client:require("ReplicatedStorage.Client.Runner")
	local TrapView = client:require("ReplicatedStorage.Client.TrapView")
	for _ = 1, 110 * 30 do
		sim.sched:step(sim.dt)
		local st = client:state()
		local me = st.you and st.seats[st.you]
		local trap = me and st.traps[me.mine]
		local d = Runner.distanceToMine()
		if trap and trap.owner == st.you and d and d > 14 and d < 15.5 and trap.motion.kind == "hammer" then
			local view = TrapView.views()[me.mine]
			if view and view.sideOpen and (not best or trap.pot > best.pot) then
				best = { pot = trap.pot, scene = dump(sim, client), seed = seed }
			end
		end
	end
	local _ = pilot
end
assert(best, "장면을 찾지 못했다")
print("씨앗", best.seed, "항아리", best.pot, "파트", #best.scene.parts, "글", #best.scene.signs)
fs.writeFile(process.args[1], serde.encode("json", best.scene))
