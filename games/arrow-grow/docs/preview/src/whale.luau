-- 미리보기용: 큰 한 방이 떨어지는 장면과 보스의 놀란 얼굴을 JSON 으로 뽑는다. render.py 가 그리고, marks.py 가 글과 단추 자리를 얹는다.
--   게임 폴더에서: rojo build default.project.json -o <장소 파일>
--     lune run docs/preview/src/whale.luau <장소 파일> <결과 폴더> fall     진짜 서버와 화면으로 쏜 큰 한 방
--        환경 변수 STAGE(성), TURN(몇 번째 큰 한 방), TOUCH(있으면 568x320), HP(닿을 때의 보스 체력), TIMES(떨어지기 시작한 뒤의 초)
--     lune run docs/preview/src/whale.luau <장소 파일> <결과 폴더> faces    1~10번 보스: 보통 얼굴과 놀란 얼굴(FROM=11 이면 11~20번, NEAR 가 있으면 머리만)
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Bot = require("../../../tests/harness/Bot")
local Sim = require("../../../tests/harness/Sim")
local Tweens = require("../../../tests/harness/Tweens")
local R = Sim.R
local Vector3, CFrame = R.Vector3, R.CFrame

local PLACE, OUT, WHAT = process.args[1], process.args[2], process.args[3]

local t = {
	ok = function() end,
	sim = function(options)
		options.place = PLACE
		return Sim.new(options)
	end,
}

local function part(item, cf, scale)
	return {
		n = item.Name,
		cf = { cf:GetComponents() },
		s = { item.Size.X * scale, item.Size.Y * scale, item.Size.Z * scale },
		c = { item.Color.R, item.Color.G, item.Color.B },
		m = item.Material.Name,
		t = item.Transparency,
		k = if item:FindFirstChildOfClass("SpecialMesh") then "Egg" elseif item.ClassName == "Part" then item.Shape.Name else "Block",
	}
end

local function write(name, out)
	fs.writeFile(OUT .. "/" .. name .. ".json", serde.encode("json", out))
	print(name, #out.parts .. " parts")
end

if WHAT == "fall" then
	local stage, turn, touch = tonumber(process.env.STAGE) or 1, tonumber(process.env.TURN) or 1, process.env.TOUCH ~= nil
	local sim, client = Bot.start(t, {
		client = { touch = touch, viewport = if touch then R.Vector2.new(568, 320) else R.Vector2.new(1280, 720) },
	})
	local entry = Bot.entryOf(sim, client)
	local Layout = client:require("ReplicatedStorage.Shared.Layout")
	local Theme = client:require("ReplicatedStorage.Shared.Theme")
	local Main = client:require("ReplicatedStorage.Client.ArrowFx")
	local workspace = client.world.dm:GetService("Workspace")
	local camera = workspace.CurrentCamera
	for n = 1, stage do
		entry.profile.gates[n], entry.profile.owned[n] = true, true
		entry.session.gateHp[n] = 0
	end
	entry.profile.equipped = stage
	entry.session.bossHp[stage] = 1e15
	sim.sched:spawn(function()
		Bot.serverModule(sim, "PlayerService").changed(entry)
	end)
	client:moveTo(Layout.startPoint(stage))
	sim:run(2)
	client:aimAt(Vector3.new(Layout.targetCenter(stage, true)))

	local now = Tweens.watch(sim) -- 글의 투명도와 떠오름을 시간으로 셈한다
	local began = nil
	local finale = Main.finale
	Main.finale = function(...)
		began = sim.sched.now
		return finale(...)
	end
	for n = 1, turn do
		began = nil
		entry.session.charge, entry.session.stormEnd = 0, 1
		client:mouseDown()
		sim:runUntil(function()
			return began ~= nil
		end, 5)
		client:mouseUp()
		if n < turn then
			sim:run(3)
		end
	end
	entry.session.bossHp[stage] = tonumber(process.env.HP) or 1

	local function shot(name)
		camera.CFrame = Layout.startView(client:position())
		local eye, view = camera.CFrame.Position, camera.CFrame
		local parts, marks = {}, {}
		for _, item in workspace:GetDescendants() do
			if item:IsA("BasePart") and item.Transparency < 1 and item.Name ~= "RightHand" then
				local p = item.CFrame.Position
				if p.Y > -30 and math.abs(p.X - Layout.stageX(stage)) < 300 + item.Size.X / 2 then
					table.insert(parts, part(item, item.CFrame, 1))
				end
			end
		end
		-- 떠오르는 글
		local _, high = 0, if touch then 320 else 720
		local unit = high / 2 / math.tan(math.rad(35))
		for _, board in Main.folder():GetDescendants() do
			if board.ClassName == "BillboardGui" then
				local label = board:FindFirstChildOfClass("TextLabel")
				if label and label.Text ~= "" and now(label, "TextTransparency") < 0.95 then
					local at = view:PointToObjectSpace(board.Parent.CFrame.Position) + now(board, "StudsOffset")
					if at.Z < 0 then
						table.insert(marks, {
							x = at.X / -at.Z * unit,
							y = -at.Y / -at.Z * unit,
							text = label.Text,
							size = label.TextSize,
							clear = now(label, "TextTransparency"),
							c = { label.TextColor3.R, label.TextColor3.G, label.TextColor3.B },
						})
					end
				end
			end
		end
		-- 화면의 단추와 글 자리
		local boxes = {}
		for _, gui in client:gui():GetDescendants() do
			if
				gui:IsA("GuiObject")
				and gui.Visible
				and (gui.ClassName == "TextLabel" or gui.ClassName == "TextButton")
				and gui.Text ~= ""
			then
				local up, shown = gui.Parent, true
				while up do
					if up:IsA("GuiObject") and not up.Visible or up.ClassName == "ScreenGui" and not up.Enabled then
						shown = false
					end
					up = up.Parent
				end
				local real = sim.engine:wrap(gui)
				local at, long = real.AbsolutePosition, real.AbsoluteSize
				if shown and gui.TextTransparency < 0.9 then
					table.insert(boxes, { at.X, at.Y, long.X, long.Y, gui.Text })
				end
			end
		end
		local sky = Theme.skyLook(stage) or Theme.Day
		local look = eye + view.LookVector * 30
		local here = client:position()
		write(name, {
			parts = parts,
			marks = marks,
			boxes = boxes,
			high = high,
			eye = { eye.X, eye.Y, eye.Z },
			look = { look.X, look.Y, look.Z },
			root = { here.X, 3, here.Z },
			haze = { sky.haze.R, sky.haze.G, sky.haze.B },
			outdoor = { sky.outdoor.R, sky.outdoor.G, sky.outdoor.B },
			night = sky.clock ~= nil,
			stage = stage,
			fov = 70,
		})
	end
	for index, word in string.split(process.env.TIMES or "0.3,0.5,0.66,0.8", ",") do
		local goal = began + tonumber(word)
		while sim.sched.now < goal - 1e-6 do
			sim:run(1 / 60)
		end
		shot(string.format("fall%d_%d_%s%d", stage, turn, if touch then "phone" else "pc", index))
	end
	print("오류", #sim:errors(), sim:errors()[1] or "")
else
	local from = tonumber(process.env.FROM) or 1
	local sim, client = Bot.start(t, {})
	local entry = Bot.entryOf(sim, client)
	local StageView = client:require("ReplicatedStorage.Client.StageView")
	local Layout = client:require("ReplicatedStorage.Shared.Layout")
	local Formulas = client:require("ReplicatedStorage.Shared.Formulas")
	entry.profile.rebirths = 1
	local parts, labels = {}, {}
	local near = process.env.NEAR ~= nil
	local function place(stage, column, row)
		local slot = Layout.slot(stage)
		local tall = Formulas.stageDef(stage).bossH
		local size = (if near then 18 else 8) / tall -- 가까이: 머리만 크게
		local foot = Vector3.new(Layout.bossFeet(slot))
		local base = CFrame.new((column - 2) * 9.6, (if near then 3 else 11.5) - row * 10.6, 0) * CFrame.Angles(0.05, -0.28, 0)
		for _, item in StageView.folder():FindFirstChild("Boss" .. slot):GetChildren() do
			local cf = item:IsA("BasePart") and item.CFrame - foot
			if cf and item.Transparency < 1 and (not near or (cf.Y > tall * 0.66 and math.abs(cf.X) < tall * 0.3)) then
				table.insert(parts, part(item, base * (cf - cf.Position + cf.Position * size), size))
			end
		end
	end
	local calm = process.env.CALM ~= nil
	for n = 0, 9 do
		local stage = from + n
		local slot = Layout.slot(stage)
		for k = 1, slot do
			entry.profile.gates[k], entry.profile.owned[k] = true, true
		end
		entry.profile.equipped = slot
		if stage > 10 then
			entry.profile.tier, entry.profile.equipped = stage, stage
			entry.session.deep = stage
		end
		entry.session.bossHp[slot] = 1e15
		sim.sched:spawn(function()
			Bot.serverModule(sim, "PlayerService").changed(entry)
		end)
		client:moveTo(Layout.startPoint(slot))
		client.world.dm:GetService("Workspace").CurrentCamera.CFrame = Layout.startView(client:position())
		sim:run(if n == 0 then 20 else 5)
		place(stage, n % 5, n // 5 * 2)
		table.insert(labels, { x = (n % 5 - 2) * 9.6, y = 11 - n // 5 * 21.2, text = stage .. ". " .. Formulas.stageDef(stage).bossName })
		StageView.dread(stage, 0.7)
		sim:run(0.4)
		place(stage, n % 5, n // 5 * 2 + 1)
		if calm then
			sim:run(1.2)
		end
	end
	write("faces" .. from, { parts = parts, labels = labels, eye = { 0, 0, 62 }, look = { 0, 0, 0 }, board = true, fov = 39, stage = 0 })
	print("오류", #sim:errors(), sim:errors()[1] or "")
end
