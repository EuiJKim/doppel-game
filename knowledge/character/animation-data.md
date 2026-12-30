# 로블록스 애니메이션 자료 형식

표시와 출처 줄임말은 [roblox-rig.md](roblox-rig.md) 와 같다. 스튜디오에서 돌려 본 내용은 없다.

## 1. 한눈에

```
Animation (AnimationId) ──Animator:LoadAnimation──▶ AnimationTrack ──Play──▶ 관절의 Transform
        │ 가리킴
        ▼
AnimationClip (추상)
 ├ KeyframeSequence : 시각마다 전체 자세
 └ CurveAnimation   : 관절·채널마다 곡선
```

`AnimationClip` 공통: `Length`(읽기 전용, 다 불러오기 전에는 0), `Loop`, `Priority`. 트랙에서 `Looped`, `Priority` 로 덮어쓸 수 있다. 「확인」 [AnimationClip]

## 2. KeyframeSequence

```
KeyframeSequence            Loop, Priority, AuthoredHipHeight(1.35, 플러그인만)
└ Keyframe                  Time (초)
  ├ KeyframeMarker          Name, Value(문자열)
  └ Pose "HumanoidRootPart"
    └ Pose "LowerTorso"     CFrame, EasingStyle, EasingDirection
      ├ Pose "UpperTorso"
      │ ├ Pose "Head"
      │ └ Pose "LeftUpperArm" → "LeftLowerArm" → "LeftHand" …
      └ Pose "LeftUpperLeg" …
```

- `Pose` 이름은 **관절 이름이 아니라 파트 이름**이다. `LowerTorso` 포즈는 `Root` 관절에 들어간다. 「확인」 [Pose]
- `Pose.CFrame` = 그 관절의 `Transform`. C0/C1 은 바뀌지 않는다. 「확인」 [Pose]
- 포즈는 관절 계층대로 자식으로 넣는다. 같은 이름의 파트가 둘 있으면 안 된다. 「확인」 [Keyframe]
- 길이는 시각이 가장 큰 Keyframe 이 정한다. 「확인」 [KeyframeSequence]
- 이징은 **그 포즈에서 다음 포즈까지** 적용된다. 「확인」 [PoseBase]
- `Pose.Weight` 와 `MaskWeight` 는 폐기되었다. 「확인」. 일부 관절만 움직이려면 그 관절의 포즈를 만들지 않는다. 계층을 잇기 위한 빈 포즈가 "움직이지 않음"으로 처리되는지는 「미확인」(기억으로는 `Weight=0` 을 넣어 구분했다).

### 이징

| PoseEasingStyle | 값 | 주의 |
|---|---|---|
| Linear | 0 | 같은 빠르기 |
| Constant | 1 | 끊김. 다음 키까지 멈춤 |
| Elastic | 2 | 넘쳤다 돌아옴 |
| Cubic | 3 | **쓰지 말 것.** 편집기와 실행 때 방향이 반대인 버그가 있다 |
| Bounce | 4 | 튕김 |
| CubicV2 | 5 | Cubic 대신 쓴다 |

「확인」 [enums/PoseEasingStyle.yaml], 값은 [API].
방향 `In`(0) / `Out`(1) / `InOut`(2). 편집기 설명: In = 처음이 느림, Out = 끝이 느림. 「확인」 [animation/curve-editor.md]. 그런데 열거형 문서의 말("In 은 다음 키로 갈수록 직선에 가까워진다")은 읽기에 따라 다르다. 정확한 식은 공개되지 않았다.

**도구 결정:** 파이프라인에서 만드는 동작은 이징을 우리 쪽에서 계산하고 30fps 로 구워 `Linear` 키로 내보낸다. 엔진의 이징 식에 기대지 않는다. 그 뒤 쓸모없는 키를 줄인다(아래 6절).

## 3. CurveAnimation

```
CurveAnimation
└ Folder "LowerTorso"
  ├ Vector3Curve "Position"        → FloatCurve X, Y, Z
  ├ EulerRotationCurve 또는 RotationCurve "Rotation"
  └ Folder "UpperTorso" …
└ Folder "FaceControls" → FloatCurve (이름 = 얼굴 속성)
```

- 폴더 계층이 관절 계층이다. 전체를 다 넣지 않아도 된다. 첫 폴더가 `UpperTorso` 여도 맞는 곳을 찾아 붙는다. 「확인」 [CurveAnimation]
- 키: `FloatCurveKey.new(time, value, interpolation)`, `RotationCurveKey.new(time, cframe, interpolation)`. `KeyInterpolationMode` = Constant · Linear · Cubic. Cubic 만 접선(`LeftTangent`, `RightTangent`)을 쓴다. 「확인」 [FloatCurveKey], [RotationCurveKey], [KeyInterpolationMode]
- Elastic 과 Bounce 는 곡선에 없다. 바꿀 때 스튜디오가 키를 늘려 흉내 낸다. 「확인」 [animation/curve-editor.md]
- `FloatCurve:GetValueAtTime`, `RotationCurve:GetValueAtTime` 으로 스크립트가 값을 읽을 수 있다. 「확인」 [FloatCurve], [RotationCurve]

| 고를 때 | KeyframeSequence | CurveAnimation |
|---|---|---|
| 구운 모션캡처 | ○ 간단 | ○ 채널마다 키 수를 달리해 줄일 수 있음 |
| 얼굴 | — | ○ 문서가 권하는 방식 |
| 손으로 다듬기 | 자세 단위 | 곡선 단위 |

## 4. 우선순위·섞기·반복

- 우선순위(낮음 → 높음): Core < Idle < Movement < Action < Action2 < Action3 < Action4. **숫자 값은 Core=1000 이라 숫자로 비교하면 틀린다.** 「확인」 [AnimationTrack], [AnimationPriority]
- 같은 관절을 두 트랙이 움직이면 우선순위가 높은 쪽이 보인다. 같으면 무게로 섞는다. 「확인」 [AnimationTrack]
- `Play(fadeTime=0.1, weight=1, speed=1)`, `Stop(fadeTime=0.1)`. 「확인」 [API]
- `Stopped` 는 재생 끝, `Ended` 는 사라지는 섞기까지 끝난 때다. 「확인」 [AnimationTrack]
- 반복 동작은 마지막 키와 첫 키 사이를 **보간하지 않는다.** 첫 자세를 마지막 키에 그대로 복사해야 매끄럽다. 「확인」 [animation/editor.md]
- 기본 재생 속도와 편집기는 30fps. 「확인」 [animation/editor.md]. 실제 재생은 프레임마다 보간된다.
- 기본 동작(달리기·점프 등)을 바꾸는 애니메이션은 마지막 키프레임 이름을 `End` 로 한다. 「확인」 [animation/editor.md]

권장 배정:

| 동작 | 우선순위 |
|---|---|
| 대기 | Idle |
| 걷기·달리기·점프 | Movement |
| 공격·상호작용 | Action |
| 맞음·구르기 | Action2 |
| 쓰러짐·연출 | Action3~4 |

## 5. 이벤트(마커)

- `Keyframe:AddMarker(KeyframeMarker)`. 받는 쪽은 `track:GetMarkerReachedSignal("이름"):Connect(function(value) … end)`. `Value` 문자열이 넘어온다. 「확인」 [KeyframeMarker], [animation/events.md]
- 곡선 쪽은 `MarkerCurve` 가 있다. 「확인」 [MarkerCurve]
- 이름 약속(제안): `Hit`(활성 시작), `HitEnd`, `FootL`, `FootR`, `Cancel`(다른 행동으로 넘어갈 수 있는 때), `Sfx:이름`, `Vfx:이름`.
- 마커는 화면과 소리에만 쓴다. **맞음 판정은 서버가 시간으로 계산한다.** 트랙은 클라이언트가 재생하고 섞이거나 건너뛸 수 있기 때문이다(설계 제안).

## 6. 올리지 않고 재생할 수 있는가

| 방법 | 스튜디오 | 공개된 게임 | 근거 |
|---|---|---|---|
| `rbxassetid://` 애니메이션 | ○ | ○ | 「확인」 [animation/using.md] |
| `AnimationClipProvider:RegisterAnimationClip` / `RegisterActiveAnimationClip` 의 임시 ID | ○ | **×** "스튜디오 밖에서는 쓸 수 없다" | 「확인」 [AnimationClipProvider] |
| `KeyframeSequenceProvider:Register…` | ○ | × 같은 제한. 서비스 자체가 폐기됨 | 「확인」 [KeyframeSequenceProvider] |
| `GetClipEvaluatorAsync` 로 자세를 직접 읽기 | ○ | ○ 하지만 **올린 애니메이션 ID 가 필요** | 「확인」 [AnimationClipProvider] |
| **관절 `Transform` 을 스크립트로 매 프레임 쓰기** | ○ | **○** | 「확인」 [Motor6D] "직접 설정할 수 있다", 보안 제한 없음 [API] |

즉 **업로드 없이 공개 게임에서 움직이려면 우리 재생기가 필요하다.** 방법은 둘이다.

1. **ModuleScript 자료**: 우리 형식을 그대로 읽는다. Rojo 로 관리되고 git 에서 차이가 보인다. ← 권장
2. **`ReplicatedStorage` 의 KeyframeSequence/곡선 인스턴스**를 읽어 계산한다. 엔진의 `RotationCurve:GetValueAtTime` 을 빌려 쓸 수 있다. 공개 게임에서의 동작 「미확인」.

직접 재생기가 잃는 것: 자동 복제, 먼 캐릭터 건너뛰기, 우선순위 섞기, 마커, 체형 자동 리타게팅. 모두 직접 만들어야 한다. 그래서 다음처럼 나눈다.

| 경우 | 방법 |
|---|---|
| 프로토타입, NPC, 절차적 동작, 2차 동작 | 우리 재생기 (`Transform`) |
| 출시할 때 플레이어의 긴 동작, 상점용 감정 표현 | 올린 애니메이션 + Animator |

### 올리는 길

- 스튜디오 편집기 → Publish to Roblox. 그룹 게임이면 만든이(Creator)를 그 그룹으로 고른다. 「확인」 [animation/editor.md]
- Open Cloud Assets API 도 Animation 을 받는다. 형식은 `.rbxm` / `.rbxmx`. 단 "스튜디오 밖에서 고친 파일은 올라가지 않거나 동작하지 않을 수 있다." 「확인」 [cloud/guides/usage-assets.md]
- 따라서 "파이썬 → rbxmx(KeyframeSequence) → Open Cloud" 는 시험할 값이 있지만 보장되지 않는다. 시험 전까지 「미확인」.
- FBX 로 가져오는 길도 있다. 파일 하나에 애니메이션 하나. 「확인」 [art/modeling/specifications.md]

## 7. 제안: 스튜디오 공용 중간 형식

도구끼리 주고받을 JSON/Luau 표. 이 모양이면 위의 세 출력(우리 재생기, KeyframeSequence, CurveAnimation)으로 모두 바꿀 수 있다.

```lua
return {
	version = 1,
	name = "slash_light",
	fps = 30,
	length = 0.5,               -- 초
	loop = false,
	priority = "Action",
	rig = "R15",                -- 또는 "R15Advanced", "Custom"
	hipHeight = 1.35,           -- 만든 리그의 엉덩이 높이. 이동 채널 비율 조정에 쓴다
	joints = {                  -- 열쇠는 자식 파트 이름 (Pose 이름과 같게)
		LowerTorso = { q = { {x,y,z,w}, … }, p = { {x,y,z}, … } }, -- 이동은 여기만
		UpperTorso = { q = { … } },
	},
	markers = { { t = 0.2, name = "Hit", value = "" } },
}
```

- 회전은 사원수, 순서는 x, y, z, w. 이웃한 키의 내적이 음수면 부호를 뒤집어 저장한다.
- `q`, `p` 는 관절 `Transform` 값이다. C0/C1 회전이 항등인 리그가 기준이다.
- 이동은 `LowerTorso` 에만 둔다. 다른 체형에서는 `p × (대상 hipHeight / hipHeight)`.
- 키 줄이기: 키를 하나 뺐을 때 이웃으로 보간한 값과의 각도 차가 허용치보다 작으면 지운다. 시작값 0.5°, 0.01 스터드 — 「미확인(경험칙)」. 발이 미끄러지는지로 다시 맞춘다.
- 스튜디오 편집기도 같은 값이 3개 이상 이어지면 가운데를 지운다. 「확인」 [animation/editor.md]

## 8. 참고: Animation Graph Editor

클립을 노드로 섞는 공식 도구다. 그래프도 자산으로 올려야 하고, `track:SetParameter("이름", 값)` 으로 몬다. 섞는 곡선은 Linear 와 CubicV2 만 된다. 「확인」 [animation/graph-editor.md]. 코드로 만들 수 없으면 우리 자동화에 맞지 않으므로 지금은 쓰지 않는다.
