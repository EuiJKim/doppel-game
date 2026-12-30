# roblox-runtime-anim — 업로드 없이 재생하는 애니메이션 런타임 (AnimKit)

`asset-studio/anim` 이 구운 동작 자료(Luau 모듈)를 읽어, 매 프레임 관절의 `Transform` 이나 파트의 `CFrame` 을 직접 쓴다.
애니메이션을 로블록스에 올리지 않아도 된다. 플레이어 R15 와 파트로 조립한 괴물·소품에 모두 쓴다.

표시: 「확인」= 문서 출처나 직접 실행으로 확인. 「미확인」= 확인 못 함.

> **가장 중요한 한계.** 이 폴더의 코드는 **로블록스 엔진에서 한 번도 돌려 보지 못했다**(작업 환경에 스튜디오가 없다).
> 계산부는 lune 으로 시험했고 파이썬과 값이 같다. 엔진을 부르는 `RobloxAdapter`·`RigBuilder` 는 가짜 엔진으로
> "오류 없이 돌고 값이 맞다"까지만 봤다. 스튜디오에서 처음 돌릴 때 아래 "스튜디오에서 확인할 것"을 따라가야 한다.

## 넣는 법

Rojo 프로젝트에 폴더를 그대로 넣는다. 이름은 자유(여기서는 AnimKit).

```json
"ReplicatedStorage": {
  "AnimKit": { "$path": "../../asset-studio/roblox-runtime-anim/src" },
  "Anims":   { "$path": "../../asset-studio/anim/samples" }
}
```

「확인」 `rojo build` 가 된다(`./check.sh`). 견본 폴더를 통째로 넣으면 `.gif`·`.json` 은 Rojo 가 무시하거나 다른 인스턴스로 만든다. 게임에서는 필요한 `.luau` 만 복사해 쓰는 편이 깔끔하다.

## 쓰는 법

### 1) 플레이어 캐릭터(R15) — 클라이언트 스크립트

```lua
local AnimKit = require(ReplicatedStorage.AnimKit)
local Anims = ReplicatedStorage.Anims

local player = AnimKit.AnimPlayer.forModel(character) -- 기본 Animate 스크립트 위에 얹는다
player:Start()                                        -- RunService.PreSimulation 에 잇는다

local shot = player:LoadAnimation(require(Anims.r15_bow_shot))
shot:GetMarkerReachedSignal("Release"):Connect(function()
	-- 화살을 그리는 연출. 실제 판정은 서버가 한다.
end)
shot:Play(0.1)
```

기본 Animate 스크립트를 끄고 전부 직접 재생하려면 `forModel(character, { layerOnAnimator = false })`.

### 2) 파트로 조립한 보스 — 관절(Motor6D)로

```lua
local rig = require(Anims.rigs.biped_creature)
local boss = AnimKit.RigBuilder.build(rig)            -- 상자 몸 + Motor6D. 뿌리 파트는 고정
boss:PivotTo(CFrame.new(0, 0, -40))
boss.Parent = workspace

local player = AnimKit.AnimPlayer.forModel(boss)
player:Start()
player:LoadAnimation(require(Anims.boss_idle)):Play()
player:SetSpring("Tail3", { frequency = 2, damping = 0.4 })   -- 꼬리 끝이 출렁인다
```

### 3) 관절 없이 파트 CFrame 으로 (고정 파트 묶음)

```lua
local boss = AnimKit.RigBuilder.build(rig, { motors = false })   -- 모든 파트 Anchored
local player = AnimKit.AnimPlayer.forModel(boss, { mode = "cframe", rig = rig })
player.Adapter.Origin = CFrame.new(0, 0, -40)   -- 발밑 자리. 안 주면 model:GetPivot()
```

`workspace:BulkMoveTo` 로 한 번에 옮긴다. 물리 조립이 없어 가볍지만 파트가 물리로 밀리지 않는다.

### 4) 여러 사람이 같이 보게 하기

`Transform` 은 **복제되지 않는다**. 서버에서 재생해도 다른 사람 화면에는 안 보인다. 그래서 이렇게 쓴다.

1. 서버는 "누가, 어떤 동작을, 언제 시작했다"만 보낸다(RemoteEvent 나 Attribute). 판정(피해, 활성 구간)은 서버가 구운 자료의 `phases`·`markers` 시각으로 계산한다.
2. 각 클라이언트가 자기 화면의 그 캐릭터에 `AnimPlayer` 를 만들어 재생한다.
3. 늦게 받은 만큼 건너뛴다: `track:Play(0.1, 1, 1, workspace:GetServerTimeNow() - startedAt)`.

서버에서도 `ClipEval.prepare(data)` 로 길이·구간·마커를 읽을 수 있다(엔진 호출 없음).

## 공개 API

### AnimPlayer

| 호출 | 뜻 |
|---|---|
| `AnimPlayer.forModel(model, options?)` | 모델에 붙인다. options: `mode`("joint" 기본·"cframe"), `rig`, `origin`, `layerOnAnimator`, `writeSize`, `event`("PreSimulation" 기본) |
| `AnimPlayer.new(adapter)` | 어댑터를 직접 준다(시험·특수 용도) |
| `player:LoadAnimation(data, opts?)` → Track | opts: `priority`(숫자), `looped`, `additive`, `holdLast`, `joints`(이 관절만) |
| `player:Start()` / `player:Stop()` | 프레임 이벤트에 잇기 / 끊기 |
| `player:Step(dt)` | 한 프레임 진행(직접 부를 때) |
| `player:SetSpring(joint, {frequency, damping}?)` | 관절 회전에 스프링(2차 동작). nil 이면 해제. damping 1 = 임계 감쇠 |
| `player:Impulse(joint, rx, ry, rz)` | 스프링 걸린 관절을 툭 친다(라디안/초) |
| `player:Hitstop(seconds)` | 모든 트랙의 시간을 잠깐 멈춘다 |
| `player:StopAll(fade?)`, `player:GetPlayingTracks()`, `player:GetPose(joint)`, `player:Destroy()` | |
| `player.TimeScale`, `player.PositionScale` | 전체 속도 / 위치 트랙 배율(= 내 엉덩이 높이 ÷ `clip.hipHeight`) |
| `player.MarkerReached` | 신호 `(track, name, value)` |
| `AnimPlayer.Priority` | `Core=0, Idle=1, Movement=2, Action=3, Override=4` |

### Track

| 호출 | 뜻 |
|---|---|
| `track:Play(fade=0.1, weight=1, speed=1, startOffset=0)` | 재생 |
| `track:Stop(fade=0.1)` | 가중치를 0 으로 내리고 멈춘다 |
| `track:AdjustWeight(w, fade?)`, `track:AdjustSpeed(s)` | |
| `track:GetMarkerReachedSignal(name)` | 마커를 지날 때 `(value)` |
| `track:GetTimeOfMarker(name)`, `track:GetPhase(name)` → t0, t1, `track:GetCurrentPhase()` | |
| 값 | `Name, Length, Looped, Priority, Additive, HoldLast, IsPlaying, Speed, TimePosition, WeightCurrent, WeightTarget, MissingJoints` |
| 신호 | `Stopped`(완전히 꺼짐), `Ended`(한 번 재생이 끝에 닿음), `DidLoop` |

이름은 로블록스 `AnimationTrack` 과 비슷하게 맞췄다.

### 그 밖

- `ClipEval.prepare(data)`, `ClipEval.evaluate(clip, t)` — 자료 읽기·평가(엔진 호출 없음, 서버에서도 쓴다)
- `Easing.ease(이름 또는 번호, u)`, `Spring.step(x, v, goal, hz, damping, dt)`, `Quat.*`, `Signal.new()`
- `RigBuilder.build(rig, {anchoredRoot, motors, color…})` → Model
- `RobloxAdapter.new(model, options)`; `adapter:Rescan()` 은 캐릭터의 관절이 바뀌었을 때 다시 찾는다

## 섞는 규칙

관절마다 따로 계산한다.

1. 우선순위가 높은 트랙부터 자기 가중치만큼 차지한다. 같은 우선순위끼리는 가중 평균. 합이 1 을 넘으면 그 단계가 다 차지한다.
2. 남은 몫은 아래 우선순위로 내려간다.
3. 끝까지 남은 몫은 **바탕 자세**가 채운다. 얹기 모드면 Animator 가 쓴 값, 아니면 회전 없음.
4. 덧입히기 트랙을 곱한다: `결과 = (덧입히기)^가중치 · 결과`.
5. 스프링이 걸린 관절은 결과를 스프링으로 따라간다.
6. 크기 트랙은 파트 `Size` 로 따로 쓴다(바탕 1).

트랙이 건드리지 않는 관절은 손대지 않는다. 팔만 움직이는 트랙은 `joints = {...}` 로 만든다.

「확인」 이 규칙을 파이썬 기준 구현(`anim/runtime_ref.py`)과 7가지 조합으로 대조해 1e-9 안에서 같다.

## Transform 을 언제 쓰는가 — 확인한 사실

출처는 Roblox/creator-docs 저장소의 엔진 API 문서(yaml)와 API 덤프다. 요약은 knowledge/character/roblox-rig.md 에 있다.

- 「확인」 `Motor6D.Transform` 은 `RunService.PreSimulation` 뒤, 물리 계산 직전에 한꺼번에 반영된다. Animator 는 `PreAnimation` 과 `PreSimulation` 사이에 Transform 을 덮어쓴다. 그래서 **`PreSimulation` 에서 써야** Animator 에게 지워지지 않는다. (Motor6D.Transform 설명)
- 「확인」 `Motor6D.Transform` 은 복제되지 않는다(API 덤프의 NotReplicated·Hidden). `Bone.Transform` 도 NotReplicated.
- 「확인」 새 아바타 관절은 `AnimationConstraint` 일 수 있다. `Transform` 을 똑같이 쓴다. `IsA("Motor6D")` 는 거짓이다. 그래서 관절을 **이름으로** 찾고 세 종류(`AnimationConstraint`, `Motor6D`, `Bone`)를 모두 받는다. 같은 이름이 둘이면 AnimationConstraint 를 고른다.
- 「확인」 `AnimationConstraint.Part1` 은 API 덤프에 Deprecated·Hidden 으로 표시돼 있다. 파트는 `Attachment1.Parent` 로 찾고, 없으면 `Part1` 을 본다.
- 「확인」 기본 애니메이션 위에 얹는 식은 `joint.Transform = offset * joint.Transform`. 덧입히기 트랙이 이 식이다.
- 「확인」 `Animator.EvaluationThrottled` 가 참인 프레임은 Animator 가 평가를 건너뛴 것이다. 그때 얹으면 지난 값 위에 또 얹힌다. 그런 프레임은 쓰지 않는다(시간은 흐른다).
- 「확인」 `Transform` 은 CFrame 이라 크기를 못 바꾼다. 스쿼시·스트레치는 파트 `Size` 를 따로 바꾼다.
- 「미확인」 Animator 가 **움직이지 않는 관절**의 Transform 을 매 프레임 지우는지는 모른다. 지우지 않는 경우를 대비해, 읽은 값이 지난 프레임에 우리가 쓴 값과 같으면 전에 읽어 둔 바탕을 다시 쓴다(가짜 엔진 시험 있음).

## 시험

```
./check.sh        # stylua --check, selene, lune 시험, rojo build
```

「확인」 lune 시험 1,927개 통과. 내용:

- 파이썬과 교차: 이징 27종 × 21점, slerp 41건, 스프링 4종 × 12걸음, 클립 평가 6개 자료 3,751값(촘촘한 자료·키 줄인 자료·키+이징 자료), 섞기 7조합, cframe 모드의 파트 위치·회전·크기(보스 21파트 × 3시각, 파이썬 FK 와 0.0002 스터드 안)
- 동작: 페이드, 정지와 관절 놓아주기, 반복과 마커 순서, 구간, holdLast, 시작 위치, 히트스톱, 속도, 관절 고르기, 스프링, 크기 트랙, 건너뛰는 프레임
- 가짜 엔진: 세 종류 관절 찾기, PreSimulation 연결, Transform·Size 쓰기와 되돌리기, 얹기 모드에서 덧입히기가 쌓이지 않음

기대값은 `asset-studio` 에서 `python -m anim samples` 가 `tests/expected.json` 과 `tests/fixtures/` 에 다시 만든다.

## 스튜디오에서 확인할 것 (아직 「미확인」)

1. R15 캐릭터에서 `forModel(character)` 가 15개 관절을 모두 찾는가(`track.MissingJoints` 가 비는가). Motor6D 캐릭터와 AnimationConstraint 캐릭터 둘 다.
2. 기본 Animate 위에 얹었을 때 떨림이 없는가. 있으면 `layerOnAnimator = false` 로 하고 Animate 를 끈다.
3. AnimationConstraint 의 `IsKinematic` 이 꺼져 있으면 관절이 힘으로 움직여 자세가 늦게 따라올 수 있다. 플레이어 기본값은 모른다.
4. 크기 트랙: joint 모드에서는 파트가 제 중심을 기준으로 늘고 준다. MeshPart 의 Size 를 매 프레임 바꾸는 비용, 그리고 플레이어 캐릭터에서 Humanoid 가 크기를 되돌리지 않는지 봐야 한다. 문제가 되면 `forModel(character, { writeSize = false })` 로 크기 트랙을 끈다(R15 견본 중 `r15_idle`·`r15_hit`·`r15_jump` 에 크기 트랙이 있다).
5. 서버가 만든 Motor6D 보스에 클라이언트가 Transform 을 쓸 때, 뿌리 파트가 고정이면 네트워크 소유권 문제 없이 보이는가.
6. `RigBuilder` 가 만든 몸의 좌우·앞뒤(−Z 가 앞)가 맞는가.

## 파일

| 파일 | 내용 | 시험 |
|---|---|---|
| `src/AnimPlayer.luau` | 트랙·섞기·마커·스프링 (엔진 호출 없음) | lune |
| `src/ClipEval.luau` | 자료 읽기·평가 | lune + 파이썬 교차 |
| `src/Easing.luau`, `Quat.luau`, `Spring.luau`, `Signal.luau` | 계산 조각 | lune + 파이썬 교차 |
| `src/RobloxAdapter.luau` | 관절 찾기, Transform·Size·CFrame 쓰기, PreSimulation 연결 | 가짜 엔진만 |
| `src/RigBuilder.luau` | 골격 자료로 파트·Motor6D 조립 | **시험 없음**(Instance.new 를 쓴다) |
| `src/init.luau` | 묶음 | rojo build |
