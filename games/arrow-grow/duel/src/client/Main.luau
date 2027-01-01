--!strict
-- 결투 시험판의 흐름: 바로 시작 -> 진다/이긴다 -> 한 번 누르면 다시.
-- 한 프레임에 하는 일은 모두 여기서 차례대로 부른다(조작 -> 규칙 -> 몸 -> 그림 -> 카메라).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local DuelConfig = require(Shared:WaitForChild("DuelConfig"))
local DuelRules = require(Shared:WaitForChild("DuelRules"))
local Theme = require(Shared:WaitForChild("Theme"))

local Client = script.Parent
local Comfort = require(Client:WaitForChild("Comfort"))
local ArrowFx = require(Client:WaitForChild("ArrowFx"))
local DebrisPool = require(Client:WaitForChild("DebrisPool"))
local DuelBody = require(Client:WaitForChild("DuelBody"))
local DuelCamera = require(Client:WaitForChild("DuelCamera"))
local DuelHud = require(Client:WaitForChild("DuelHud"))
local DuelInput = require(Client:WaitForChild("DuelInput"))
local DuelView = require(Client:WaitForChild("DuelView"))
local InputMode = require(Client:WaitForChild("InputMode"))
local Sfx = require(Client:WaitForChild("Sfx"))

local Main = {}

type Screen = "wait" | "fight" | "lost" | "won"

local STEP = "ArrowDuel"
local FLIGHT = 0.16 -- 쏘기 시작하고 첫 화살이 닿을 때까지. 그동안은 피해가 없다

local state: DuelRules.State = DuelRules.new({ seed = 1 })
local screen: Screen = "wait"
local screenAge = 0
local seen: { [DuelConfig.Kind]: number } = {}
local lost = 0
local best = 100
local cause = ""
local tier = Config.Trial[1]
local paused = false
local resumeIn = 0
local fired = 0 -- 쉬지 않고 쏜 시간
local volley = 0
local freeze = 0 -- 무기가 부서진 순간의 짧은 멈춤(그림과 규칙만. 걷기는 그대로)
local firstShot: number? = nil -- 이 판에서 첫 화살이 나간 때(시험용)
local seedBase = 0
local started = false
local landings: { { at: number, point: Vector3, damage: number } } = {}

local numbers: DuelHud.Numbers = {
	tries = 0,
	wins = 0,
	hits = { train = 0, boulder = 0, arm = 0, steam = 0 },
	lastSeconds = 0,
	lastWait = nil,
	waits = {},
}

local function now(): number
	return os.clock()
end

local lostAt = 0

local function begin()
	local root = DuelBody.parts()
	if not root then
		return
	end
	numbers.tries += 1
	state = DuelRules.new({ seed = seedBase + numbers.tries * 101, seen = seen, lost = lost })
	screen = "fight"
	screenAge = 0
	fired = 0
	freeze = 0
	volley = 1 -- 누르고 있으면 첫 프레임에 바로 나간다
	firstShot = nil
	cause = ""
	table.clear(landings)
	DuelBody.stand(root)
	DuelView.reset()
	DuelHud.fight(state.lives)
	DuelHud.numbers(numbers)
end

local function finish()
	numbers.lastSeconds = state.t
	screenAge = 0
	if state.over == "win" then
		screen = "won"
		numbers.wins += 1
		best = 0
		DuelHud.toast("", Theme.Duel.gold, 0)
	else
		screen = "lost"
		lostAt = now()
		lost += 1
		local percent = DuelRules.percent(state)
		local record = percent < best
		best = math.min(best, percent)
		DuelHud.lost(percent, best, record and numbers.tries > 1, cause, DuelConfig.livesFor(lost), state.maxLives)
		Sfx.play("lose")
	end
	DuelHud.numbers(numbers)
end

-- 지금 "다시"를 받을 수 있는가.
local function canRestart(): boolean
	if screen == "lost" then
		return screenAge >= DuelConfig.Flow.restartDelay
	end
	return screen == "won" and screenAge >= DuelConfig.Flow.winSeconds
end

local function again()
	if paused or not canRestart() or not DuelBody.parts() then
		return
	end
	if screen == "lost" then
		local wait = now() - lostAt
		numbers.lastWait = wait
		table.insert(numbers.waits, wait)
	end
	Sfx.play("click")
	begin()
end

local function roll()
	if screen ~= "fight" then
		again()
		return
	end
	local root, humanoid = DuelBody.parts()
	if paused or not root or not humanoid then
		return
	end
	local dx, dz = DuelBody.heading(humanoid)
	DuelRules.pressRoll(state, dx, dz)
end

-- 일어난 일을 그림과 소리와 글로.
local function handle(event: DuelRules.Event, root: BasePart)
	DuelView.event(event)
	local kind = event.kind
	local attack = event.attack
	if kind == "call" and attack then
		if attack == "arm" then
			Sfx.bell()
		else
			Sfx.play(attack)
		end
		if event.first then
			DuelHud.call(attack, 1.5)
		end
	elseif kind == "roll" then
		Sfx.play("roll")
		ArrowFx.dust(root.Position - Vector3.new(0, 2.4, 0), 5, 2.5)
	elseif kind == "slip" then
		DuelBody.slip()
		ArrowFx.number(root.Position + Vector3.new(0, 4, 0), "아슬!", Theme.Duel.gold, true)
		ArrowFx.burst(root.Position, Theme.Duel.gold, 22)
		Sfx.play("slip")
	elseif kind == "hit" and attack then
		numbers.hits[attack] += 1
		cause = DuelConfig.Words[attack].lost
		DuelHud.hurt(attack, event.practice == true)
		DuelHud.lives(state.lives, state.maxLives)
		DuelHud.numbers(numbers)
		ArrowFx.number(root.Position + Vector3.new(0, 4.5, 0), DuelConfig.Words[attack].cause .. "!", Theme.Duel.train, true)
		ArrowFx.burst(root.Position, (Theme.Duel :: any)[attack], 24)
		ArrowFx.shake(0.9)
		Sfx.play("hurt")
		Sfx.play("hurt2")
	elseif kind == "weapon" then
		freeze = if Comfort.calm() then 0 else 0.08
		DuelHud.pour(DuelConfig.Boss.stagger)
	elseif kind == "storm" then
		DuelHud.toast("폭풍!", Theme.Duel.gold, 1)
		Sfx.play("stormStart")
	elseif kind == "finale" then
		ArrowFx.finale(root.Position, DuelView.pointOf({ kind = "body", id = 0 }), tier, 0.5)
		Sfx.play("finale")
	elseif kind == "phase" then
		DuelHud.toast(if event.count == 2 then "화가 났다!" else "마지막 힘!", Theme.Duel.fire, 1.2)
	end
end

-- 화살을 쏟는다. 그림일 뿐이고 피해는 규칙이 센다.
local function pour(dt: number, root: BasePart, target: DuelRules.Target, spot: Vector3?)
	local pourConfig = Config.Pour
	local wild = state.storm > 0 or state.stagger > 0
	local rate = pourConfig.perSecond * (if wild then pourConfig.storm else 1)
	volley = math.min(2, volley + dt * rate)
	if volley < 1 then
		return
	end
	volley -= 1
	firstShot = firstShot or state.t
	local def = Config.Arrows[tier]
	local touch = InputMode.get() == "touch"
	local forks = math.max(if touch then 3 else def.forks, math.ceil(pourConfig.least / pourConfig.perSecond))
	if wild then
		forks += 1
	end
	local from = root.Position + Vector3.new(0, 0.4, 0) + root.CFrame.LookVector * 2
	local function aim(index: number): Vector3
		if target.kind == "body" then
			return DuelView.bodySpot(spot, if index == 0 then 0 else 7)
		end
		local at = DuelView.pointOf(target, state)
		return if index == 0 then at else at + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 3
	end
	local first = aim(0)
	local flight = ArrowFx.volley(from, function(index: number): Vector3
		return if index == 0 then first else aim(index)
	end, tier, forks, if wild then 0.5 else 0)
	Sfx.play("shoot")
	table.insert(landings, { at = state.t + flight, point = aim(1), damage = if target.kind == "body" then def.damage * forks else 0 })
end

-- 화살이 닿는 때에 맞춰 숫자와 소리, 맞은 자리.
local function land()
	while landings[1] and landings[1].at <= state.t do
		local item = table.remove(landings, 1)
		if item then
			DuelView.struck(item.point)
			if item.damage > 0 then
				local big = state.storm > 0 or state.stagger > 0
				ArrowFx.showDamage(DuelView.numberSpot(), item.damage * (if big then 2 else 1), big)
			end
			Sfx.play("hit")
		end
	end
end

-- 다른 사람이 같은 서버에 있어도 내 결투에는 보이지 않고 부딪히지 않는다.
local function hideOthers()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if player == Players.LocalPlayer or not character then
			continue
		end
		for _, item in character:GetDescendants() do
			if item:IsA("BasePart") then
				item.LocalTransparencyModifier = 1
				item.CanCollide = false
			end
		end
	end
end

function Main.step(dt: number)
	local root, humanoid = DuelBody.parts()
	if paused and resumeIn > 0 then
		resumeIn -= dt
		if resumeIn <= 0 then
			paused = false
			DuelHud.pause(false)
		end
	end
	if not root or not humanoid then
		-- 죽음, 캐릭터 초기화: 이 판은 진 것으로 끝낸다.
		if screen == "fight" then
			cause = "캐릭터가 쓰러졌다"
			state.over = "lose"
			finish()
		end
		DuelView.step(dt, state)
		ArrowFx.step(dt, tier)
		DebrisPool.step(dt)
		DuelHud.step(dt, state, true, false)
		DuelCamera.step(dt, state.x, Vector3.zero)
		return
	end
	if screen == "wait" and Workspace:FindFirstChild("DuelArena") then
		begin()
	end
	if not paused then
		screenAge += dt
	end

	if freeze > 0 and not paused then
		freeze -= dt
		DuelHud.step(dt, state, true, false)
		DuelCamera.step(dt, root.Position.X - DuelConfig.Origin.X, ArrowFx.shakeOffset())
		return
	end

	local fighting = screen == "fight" and not paused
	local firing = fighting and DuelInput.firing()
	local target: DuelRules.Target = { kind = "body", id = 0 }
	local toward: Vector3? = DuelView.pointOf(target)
	if fighting then
		local wish, spot = DuelInput.aim(state)
		fired = if firing then fired + dt else 0
		local x, z = DuelBody.place(root)
		DuelRules.step(state, dt, x, z, if fired > FLIGHT then DuelConfig.Player.aim else 0, wish)
		target = DuelRules.resolve(state, wish)
		toward = DuelView.pointOf(target, state)
		for _, event in DuelRules.drain(state) do
			handle(event, root)
		end
		if state.over then
			finish()
		elseif firing then
			pour(dt, root, target, spot)
		end
		land()
	end
	-- 이긴 장면이 끝나면 이긴 화면
	if screen == "won" and screenAge >= DuelConfig.Flow.winSeconds and screenAge - dt < DuelConfig.Flow.winSeconds then
		local hits = 0
		for _, count in state.stats.hits do
			hits += count
		end
		DuelHud.won(state.t, hits)
	end

	DuelBody.step(dt, state, root, humanoid, screen ~= "lost" and not paused, toward)
	if not paused then
		DuelView.step(dt, state)
		ArrowFx.step(dt, tier)
		DebrisPool.step(dt)
	end
	DuelHud.step(dt, state, firing or not fighting, canRestart())
	hideOthers()
	DuelCamera.step(dt, root.Position.X - DuelConfig.Origin.X, ArrowFx.shakeOffset())
end

function Main.pickArrow(which: number)
	if Config.Arrows[which] then
		tier = which
		DuelHud.pickArrow(which)
	end
end

-- 시험과 미리보기가 들여다보는 값.
function Main.peek()
	return {
		state = state,
		screen = screen,
		numbers = numbers,
		tier = tier,
		paused = paused,
		firstShot = firstShot,
		lost = lost,
		best = best,
	}
end

function Main.start()
	if started then
		return
	end
	started = true
	-- 판마다 다른 차례. 같은 차례를 다시 보고 싶으면 Workspace 에 DuelSeed 속성(숫자)을 넣는다.
	local fixed = Workspace:GetAttribute("DuelSeed")
	seedBase = if type(fixed) == "number" then fixed else math.floor(Workspace:GetServerTimeNow()) % 100000 * 1000 + math.random(1, 999)
	DuelInput.start()
	ArrowFx.start()
	DuelView.start()
	DuelBody.start()
	DuelHud.start()
	DuelInput.rolled:Connect(roll)
	DuelHud.rolled:Connect(roll)
	DuelHud.again:Connect(again)
	DuelInput.tapped:Connect(function(at: Vector3?)
		if not (at and DuelHud.onTrial(at)) then
			again()
		end
	end)
	DuelHud.arrowPicked:Connect(Main.pickArrow)
	DuelInput.away:Connect(function(away: boolean)
		if away then
			paused = true
			resumeIn = 0
			DuelHud.pause(true)
		elseif paused then
			resumeIn = 0.5 -- 돌아오자마자 맞지 않게 잠깐 둔다
		end
	end)
	-- 기본 조작(100)과 기본 카메라(200)가 끝난 뒤에 돈다.
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 1, Main.step)
end

return Main
