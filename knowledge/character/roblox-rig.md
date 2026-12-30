# 로블록스 캐릭터 리그 (R15 · R6 · 스킨드 메시)

표시: 「확인」= 출처 파일을 직접 읽었거나 직접 실행함. 「미확인」= 기억이나 추정.
출처 줄임말: `[이름]` = `https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/` 아래의 파일.
클래스는 `reference/engine/classes/이름.yaml` 이다. `[API]` = 로블록스 API 목록 사본(API-Dump.json).
이 환경에는 스튜디오가 없다. 엔진 안에서 돌려 본 내용은 하나도 없다.

## 1. 먼저 알아야 할 변화: Motor6D → AnimationConstraint

- 새 경험에서는 R15 플레이어 캐릭터의 관절이 `Motor6D` 가 아니라 `AnimationConstraint` 다. `StarterPlayer.AvatarJointUpgrade` 가 켜져 있을 때이고, 새 경험은 켜진 것이 기본이다. 「확인」 [Motor6D], [AnimationConstraint]
- 이 속성은 스크립트로 읽거나 쓸 수 없다(RobloxScriptSecurity). 스튜디오 설정에서 정한다. 「확인」 [StarterPlayer]
- 그래서 `FindFirstChildOfClass("Motor6D")` 나 `IsA("Motor6D")` 만 쓰는 코드는 새 캐릭터에서 관절을 못 찾는다. 「확인」 [Motor6D]
- `Motor6D` 는 문, 포탑, 탈것처럼 아바타가 아닌 기계 리그에는 여전히 알맞다. 「확인」 [Motor6D]

| 항목 | Motor6D | AnimationConstraint |
|---|---|---|
| 자세를 넣는 곳 | `Transform` | `Transform` (같은 방식) |
| `C0` `C1` `Part0` `Part1` | 쓰기 가능 | **읽기 전용** 별칭. 각각 `Attachment0.CFrame`, `Attachment1.CFrame`, `Attachment0.Parent`, `Attachment1.Parent` |
| 물리 힘으로 따라가기 | 없음 | `IsKinematic=false` 로 켠다. `MaxForce/MaxTorque`, `Linear/AngularStrength`(= 목표 진동수 Hz / 60, 기본 1), `Linear/AngularDamping`(1 = 임계 감쇠) |
| 하지 말 것 | — | `RigAttachment.CFrame` 을 직접 바꾸기. 리타게팅이 깨지고 느려진다 |

표 전체 「확인」 [AnimationConstraint]

**도구 규칙:** 관절은 두 클래스를 모두 찾는다.

```lua
local function isJoint(x: Instance): boolean
	return x:IsA("AnimationConstraint") or x:IsA("Motor6D") or x:IsA("Bone")
end
```

세 클래스 모두 `Transform: CFrame` 을 갖는다. 「확인」 [API]
AnimationConstraint 가 정확히 어느 파트 아래에 어떤 이름으로 들어가는지는 「미확인」. 이름이나 위치에 기대지 말고 자손을 훑어 `Part1.Name` 으로 표를 만든다.

## 2. R15 사양

### 2.1 파트·관절·어태치먼트

관절은 자식 파트 안에 들어 있다. 파트·관절·어태치먼트 이름 「확인」 npm `@rbxts/promise-character` 1.0.3 의 `index.d.ts`(커뮤니티 패키지, 실제 리그의 형 정의).
관절 이름 15개는 공식 문서와도 맞는다. 「확인」 [HumanoidRigDescription] `GetR15JointNames`.

| 관절(자식 파트 안) | 부모 파트 (Part0) | 자식 파트 (Part1) | 양쪽 어태치먼트 |
|---|---|---|---|
| Root | HumanoidRootPart | LowerTorso | RootRigAttachment |
| Waist | LowerTorso | UpperTorso | WaistRigAttachment |
| Neck | UpperTorso | Head | NeckRigAttachment |
| LeftShoulder / RightShoulder | UpperTorso | LeftUpperArm / RightUpperArm | …ShoulderRigAttachment |
| LeftElbow / RightElbow | …UpperArm | …LowerArm | …ElbowRigAttachment |
| LeftWrist / RightWrist | …LowerArm | …Hand | …WristRigAttachment |
| LeftHip / RightHip | LowerTorso | …UpperLeg | …HipRigAttachment |
| LeftKnee / RightKnee | …UpperLeg | …LowerLeg | …KneeRigAttachment |
| LeftAnkle / RightAnkle | …LowerLeg | …Foot | …AnkleRigAttachment |

- 보이는 파트는 15개다. `HumanoidRootPart` 는 따로 센다(보통 투명).
- 액세서리용 어태치먼트 19개는 따로 있다. 모델링 도구에서는 `_Att` 를 붙인다(`Hat_Att`, `LeftGrip_Att`, `Root_Att` …). `Root_Att` 는 반드시 (0,0,0)이다. 「확인」 [avatar/character-bodies/specifications.md]
- 손에 드는 물건은 `RightGripAttachment` / `LeftGripAttachment` 를 쓴다. 이름 「확인」 위 npm 패키지.
- `Humanoid:BuildRigFromAttachments()` 는 루트부터 이름이 `RigAttachment` 로 끝나는 어태치먼트를 모으고, 같은 이름끼리 이어 `Motor6D` 를 만든다. 「확인」 [Humanoid]. 따라서 이름만 맞으면 리그를 코드로 세울 수 있다.

### 2.2 관절 식

```
Part1.CFrame = Part0.CFrame * C0 * Transform * C1:Inverse()
Transform    = C0:Inverse() * Part0.CFrame:Inverse() * Part1.CFrame * C1
```

식은 「미확인」(널리 쓰는 식이고 기억에서 적음. `Transform` 을 뺀 부분은 이음매의 기본 식). 스튜디오에서 첫 시험으로 확인할 것.
우리가 만드는 리그는 C0·C1 의 회전을 항등으로 둔다. 그러면 `Transform` 회전이 곧 "부모에 대한 자식의 회전"이다.
외부 아바타는 어태치먼트에 회전이 들어 있을 수 있다. 공식 사양도 UpperArm 뼈에 회전 값을 담아 내보내도 된다고 한다. 「확인」 [specifications.md]

### 2.3 모델링 파일 규칙 (Blender/Maya → 스튜디오)

뼈 계층 「확인」 [specifications.md]:

```
Root
└ HumanoidRootNode
  └ LowerTorso
    ├ UpperTorso
    │ ├ Head                                  (목 아래쪽 = 목 관절 자리)
    │ ├ LeftUpperArm → LeftLowerArm → LeftHand
    │ └ RightUpperArm → RightLowerArm → RightHand
    ├ LeftUpperLeg → LeftLowerLeg → LeftFoot
    └ RightUpperLeg → RightLowerLeg → RightFoot
```

- 메시 15개 이름은 `UpperTorso_Geo` 처럼 파트 이름 + `_Geo`. 바깥 케이지는 `LeftUpperArm_OuterCage` 처럼 `_OuterCage`.
- 앞은 **+Z**, 위는 +Y. 이동·회전·크기 값은 모두 굳힌다(freeze). 피벗 0,0,0.
- `Root` 와 `LowerTorso` 뼈는 (0,0,0). `Root`·`HumanoidRootNode` 에는 가중치를 주지 않는다(가져올 때 버려진다).
- 자세는 I, A, T 중 하나.
- 메시는 구멍이 없어야 하고 다리·팔의 잘린 면은 막는다.
- 위 항목 모두 「확인」 [specifications.md], [art/modeling/rig-a-humanoid-model.md]
- 엔진 안에서는 캐릭터의 앞이 `CFrame.LookVector` = **−Z** 다. 「미확인」(기억). 파일의 +Z 앞과 반대이므로 데이터를 직접 만들 때 헷갈리지 않는다.

삼각형 한도(마켓용) 「확인」 [specifications.md]: 머리 4000, 몸통 1750, 팔·다리 각각 1248, 합계 10,742. 일반 메시 1개는 20,000 이하 「확인」 [art/modeling/specifications.md].

### 2.4 치수

공식 견본 파일을 bpy 로 열어 잰 값이다. 「확인」 [avatar/resources.md] 의 `ClassicMannequin.fbx`, `RthroMannequin.fbx` (파일은 저장소에 넣지 않음). 단위는 스터드, 순서는 폭(X) × 높이(Y) × 깊이(Z).

| 파트 | Classic | Rthro Normal |
|---|---|---|
| Head | 1.15 × 1.18 × 1.13 | 0.84 × 1.21 × 0.87 |
| UpperTorso | 1.30 × 1.70 × 0.84 | 1.48 × 1.76 × 0.97 |
| LowerTorso | 1.33 × 0.41 × 0.72 | 1.29 × 0.83 × 0.96 |
| UpperArm | 0.75 × 0.89 × 0.58 | 0.48 × 1.01 × 0.52 |
| LowerArm | 0.66 × 0.90 × 0.59 | 0.56 × 1.04 × 0.39 |
| Hand | 0.55 × 0.59 × 0.53 | 0.24 × 0.63 × 0.41 |
| UpperLeg | 0.66 × 1.66 × 0.66 | 0.62 × 1.50 × 0.77 |
| LowerLeg | 0.61 × 1.17 × 0.61 | 0.46 × 1.64 × 0.53 |
| Foot | 0.61 × 0.56 × 0.86 | 0.28 × 0.36 × 0.73 |
| **전체** | **3.51 × 4.98 × 1.13** | **2.81 × 6.27 × 0.99** |

견본의 팔은 비스듬히 내린 자세다. 그래서 팔 폭은 축에 맞춘 상자 값이고 실제 굵기보다 크다. 파트끼리 겹치므로 높이를 더해도 전체 높이가 되지 않는다.

공식 리그 견본(`Rig_and_Attachments_Template.fbx`)의 뼈 시작점. 「확인」(bpy 로 읽음). 엔진 축(왼쪽 −X, 위 +Y, 앞 −Z)으로 바꿔 적었다. 어느 체형에 맞춘 것인지는 파일에 적혀 있지 않다.

| 뼈 | X | Y | Z |
|---|---|---|---|
| LowerTorso | 0 | 0 | 0 |
| UpperTorso | 0 | 0.305 | −0.056 |
| Head | 0 | 1.663 | −0.020 |
| LeftUpperArm | −0.470 | 1.379 | −0.012 |
| LeftLowerArm | −0.885 | 0.809 | −0.012 |
| LeftHand | −1.350 | 0.121 | −0.193 |
| LeftUpperLeg | −0.312 | −0.123 | −0.063 |
| LeftLowerLeg | −0.494 | −1.436 | −0.021 |
| LeftFoot | −0.651 | −2.922 | 0.074 |

오른쪽은 X 부호만 바꾼다.

마켓 검사 범위(폭·길이·깊이) 「확인」 [specifications.md]:

| | 최소 | 최대 |
|---|---|---|
| 머리 | 0.5 · 0.5 · 0.5 | 3 · 3 · 3 |
| 팔 | 0.15 · 0.5 · 0.15 | 2 · 4.5 · 2 |
| 몸통 | 0.4 · 0.65 · 0.4 | 4 · 4 · 4 |
| 다리 | 0.15 · 0.5 · 0.15 | 2 · 4.5 · 2 |
| 전체 | 1 · 4 · 0.5 | 8 · 10 · 4 |

`HumanoidRootPart` 의 기본 크기 2 × 2 × 1 은 「미확인」(기억).

### 2.5 고급 R15: 관절 37개 추가

기본 15개에 더해 선택 관절을 최대 37개 둘 수 있다. 「확인」 [specifications.md]

```
UpperTorso → Spine → Chest ─┬ Head → HeadBase
                            ├ LeftClavicle  → LeftUpperArm
                            └ RightClavicle → RightUpperArm
LeftHand → LeftHandThumb1..3, LeftHandIndex1..3, LeftHandMiddle1..3, LeftHandRing1..3, LeftHandPinky1..3
LeftFoot → LeftToeBase          (오른쪽도 같음)
```

- 셈: 척추 2 + 쇄골 2 + HeadBase 1 + 발가락 2 + 손가락 30 = 37.
- 메시는 그대로 15개다. 추가 관절은 메시 안의 `Bone` 으로 움직이고 스키닝이 필요하다.
- 스튜디오로 가져온 뒤 `HumanoidRigDescription` 과(손가락이 있으면) 손마다 `DigitsRigDescription` 을 넣어야 애니메이션이 제대로 돈다. 「확인」 같은 문서.
- `HumanoidRigDescription` 의 관절 22개: Root, Waist, Spine, Chest, Neck, HeadBase, 좌우 Clavicle·Shoulder·Elbow·Wrist·Hip·Knee·Ankle·ToeBase. 「확인」 [API]. **SMPL-X 몸통 22관절과 하나씩 짝이 맞는다** → [smplx.md](smplx.md).

## 3. R6 사양

이름 「확인」 npm `@rbxts/promise-character`; 관절 6개 「확인」 [HumanoidRigDescription] `GetR6JointNames`.

| 관절 | 들어 있는 곳 | 부모 → 자식 |
|---|---|---|
| RootJoint | HumanoidRootPart | HumanoidRootPart → Torso |
| Neck | Torso | Torso → Head |
| Left Shoulder / Right Shoulder | Torso | Torso → Left Arm / Right Arm |
| Left Hip / Right Hip | Torso | Torso → Left Leg / Right Leg |

- 이름에 빈칸이 있다. 팔꿈치와 무릎이 없다.
- R6 관절의 C0·C1 에는 90도 회전이 들어 있어 축이 R15 와 다르다. 「미확인」(기억). R15 데이터를 그대로 넣지 말 것.
- 이 스튜디오는 R15 를 기본으로 한다. R6 는 옛 느낌이 목적일 때만 쓴다.

## 4. Humanoid 가 요구하는 것

| 조건 | 근거 |
|---|---|
| `HumanoidRootPart` 라는 파트가 있고 어셈블리의 루트여야 한다 | 「확인」 [Humanoid] RootPart |
| R15 는 `Head` 가 `UpperTorso` 에 이어져 있어야 한다. 아니면 바로 죽는다 | 「확인」 [Humanoid] |
| R6 는 `Head` 가 `Torso` 에 이어져 있어야 한다. `RigType` 이 틀려도 죽는다 | 「확인」 [Humanoid] RigType |
| 목 관절이 잠깐이라도 끊기면 죽는다. `RequiresNeck=false` 로 끈다 | 「확인」 [Humanoid] |
| R15 `PrimaryPart` = HumanoidRootPart, R6 = Head | 「확인」 [Humanoid] RootPart |
| R15 높이 = `0.5 × RootPart.Size.Y + HipHeight` | 「확인」 [Humanoid] HipHeight |
| R6 높이 = `LeftLeg.Size.Y + 0.5 × RootPart.Size.Y + HipHeight` | 「확인」 같은 곳 |
| 기본 걷기 속도 16 스터드/초. 기본 Animate 스크립트는 이 속도를 기준으로 재생 속도를 맞춘다 | 「확인」 [Humanoid] WalkSpeed |
| 표준 R15 의 엉덩이 높이 기본값 1.35 (`AuthoredHipHeight`) | 「확인」 [KeyframeSequence] |

여기서 "높이"는 루트 파트 중심이 바닥에서 떠 있는 높이로 읽는 것이 맞다. 문서의 말로는 "overall height" 라 모호하다.
크기 값 `BodyDepthScale`, `BodyHeightScale`, `BodyWidthScale`, `HeadScale` 등을 Humanoid 아래에 두고 `AutomaticScalingEnabled` 가 참이면 크기가 바뀐다. 「확인」 [Humanoid]

### 커스텀 캐릭터 (StarterCharacter)

- `StarterPlayer` 아래에 이름이 `StarterCharacter` 인 `Model` 을 두면 모든 플레이어의 캐릭터가 된다. 「확인」 [StarterPlayer]
- 안에 넣을 것: `Humanoid`(+ `Animator`), `HumanoidRootPart`, RigType 에 맞는 몸통과 머리 연결, `PrimaryPart` 지정, 모든 파트 `Anchored=false`. 앞의 조건은 위 표 「확인」, Anchored 조건은 「미확인」(상식).
- 기본 `Animate` 스크립트가 이 모델에도 자동으로 들어가는지는 「미확인」. 직접 만든 로코모션 스크립트를 넣는 쪽이 안전하다.
- 사람 모양이 아니면 뼈대를 자유롭게 하고, R15 이름의 투명 파트를 억지로 넣기보다 `RequiresNeck=false` 를 쓰는 길을 먼저 시험한다. 「미확인」

### 다른 체형에 같은 애니메이션 쓰기 (Adaptive Animation)

- 가져오기에서 `Rig Type = Custom` → `HumanoidRigDescription` 을 만들고 관절 15개를 짝짓고 T 자세를 잡는다. 그러면 모든 R15 애니메이션을 재생할 수 있다. 「확인」 [characters/adaptive-animation.md]
- 켜고 끄기: `Workspace.Retargeting` = Default / Disabled / Enabled. 「확인」 [Workspace], [AnimatorRetargetingMode]
- 스크립트에서 쓸 수 있는 함수: `SetJoint`, `SetTposeAdjustment`, `GetJoint`. `AutoRig` 은 막혀 있다. 「확인」 [API]

## 5. 스킨드 메시와 Bone

- 정점 하나에 뼈는 **최대 4개**. 뼈의 회전은 0, 크기는 1로 굳힌다. 「확인」 [art/modeling/specifications.md]
- `Bone` 은 `Attachment` 를 물려받는다. `CFrame` 이 기준 자세, `Transform` 이 움직인 양이다. `WorldCFrame` 은 움직이기 **전** 위치를 돌려준다. 움직인 위치는 `TransformedWorldCFrame` 으로 읽는다. 「확인」 [Bone]
- `Bone.Transform` 은 복제되지 않고 저장되지 않는다. 「확인」 [Bone]
- 뼈로 움직여도 충돌 모양은 바뀌지 않는다. 「확인」 [art/modeling/rigging.md]
- 가중치가 없는 뼈는 가져올 때 지워진다. 남기려면 `Keep Zero Influence Bones` 를 켠다. 「확인」 [studio/importer.md]
- 가져올 수 있는 형식: `.fbx`, `.gltf/.glb`, `.obj`. 리그와 애니메이션은 fbx·gltf 만. 파일 하나에 애니메이션 하나. 「확인」 같은 문서와 [art/modeling/specifications.md]
- `Transform` 은 CFrame 이라 **크기 변화를 담을 수 없다**(이동과 회전만). 스쿼시-스트레치는 다른 방법이 필요하다 → [animation-principles.md](animation-principles.md) 1번.
- NPC 나 괴물은 메시 하나 + 뼈(R1)가 간단하다. 갈아입히기·부위별 파괴가 필요하면 R15 처럼 나눈다.

## 6. AnimationController 와 Animator

- 재생과 복제를 맡는 것은 `Animator` 다. `Humanoid` 나 `AnimationController` 아래에 둔다. `AnimationController` 는 빈 껍데기와 같다. 「확인」 [AnimationController]
- `Animator` 는 **서버에서 만들어** 복제해야 애니메이션이 복제된다. 플레이어 자기 캐릭터는 그 클라이언트가 재생하면 모두에게 보인다. NPC 는 서버가 재생해야 보인다. 「확인」 [Animator] LoadAnimation
- `LoadAnimation` 은 부를 때마다 새 트랙을 만든다. 한 번만 부르고 보관한다. 「확인」 [Animator]
- 먼 캐릭터는 애니메이션 계산을 건너뛸 수 있다. `Animator.EvaluationThrottled` 가 참이면 이번 프레임은 건너뛴 것이다. 중요한 NPC 는 `PreferLodEnabled=false`. 「확인」 [Animator]

## 7. Transform 을 스크립트로 움직이기

### 한 프레임의 순서 「확인」 [RunService], [Motor6D]

```
PreRender (그리기 직전, 클라이언트만)
  ↓ 그리기
PreAnimation            ← 재생 속도·우선순위를 바꾸는 곳
  ↓ Animator 가 모든 관절의 Transform 을 덮어쓴다
PreSimulation           ← ★ 우리 절차적 자세를 넣는 곳
  ↓ 모든 Transform 을 한꺼번에 파트 위치로 반영 → 물리
PostSimulation → Heartbeat
```

### 규칙

1. **`PreSimulation` 에서 쓴다.** 다른 곳에서 쓰면 Animator 가 덮어쓰거나 한 프레임 늦는다.
2. **더할 때:** `joint.Transform = offset * joint.Transform`. 애니메이션 위에 얹힌다. 공식 예제가 이 모양이다. 「확인」 [AnimationConstraint]
3. **통째로 바꿀 때:** `joint.Transform = pose`. 이때는 스스로 매 프레임 값을 넣어야 한다.
4. 더할 때 `animator.EvaluationThrottled` 가 참이면 건너뛴다. 아니면 지난 프레임 값에 또 더해져 쌓인다. 「확인」 [Animator], [AnimationConstraint]
   재생 중인 트랙이 없거나 그 관절을 움직이는 트랙이 없을 때도 덮어쓰기가 안 되어 쌓일 수 있다(문서는 "보통" 덮어쓴다고만 한다). 「미확인」. 그런 관절은 3번처럼 통째로 바꾼다.
5. `Transform` 은 **복제되지 않는다.** 「확인」 [API]. 각 클라이언트에서 계산하고, 서버는 상태(목표, 시드, 시작 시각)만 Attribute 나 `UnreliableRemoteEvent` 로 보낸다.
6. `Transform` 을 넣은 직후에는 파트 위치가 아직 그대로다. 바뀐 위치는 PostSimulation 뒤에 읽거나 순운동학으로 직접 계산한다. 근거: 일괄 반영 「확인」 [Motor6D].
7. `C0`/`C1` 로 움직이지 않는다. 즉시 갱신이라 느리고, 새 캐릭터에서는 읽기 전용이다. 「확인」

```lua
-- 예: 머리가 목표를 부드럽게 따라 본다 (LocalScript). 스튜디오에서 실행해 보지 않음.
RunService.PreSimulation:Connect(function(dt)
	if animator.EvaluationThrottled then
		return
	end
	neck.Transform = lookOffset(dt) * neck.Transform
end)
```

서버 권위 모델에서 `Transform` 은 시뮬레이션 접근이 허용된 속성으로 적혀 있다(`simulationAccess: true`). 「확인」 [Motor6D]. 되감기 때의 동작은 「미확인」.

## 8. IKControl

- `Humanoid` 또는 `AnimationController` 의 자식으로 둔다. `Animator` 가 있어야 한다. 「확인」 [IKControl]
- 꼭 정할 것: `Type`, `EndEffector`, `Target`, `ChainRoot`. 하나라도 비면 아무 일도 없다. 「확인」

| 속성 | 뜻 |
|---|---|
| Type | Transform(위치+회전) · Position · Rotation · LookAt |
| ChainRoot / EndEffector | 사슬의 시작과 끝. 예: LeftUpperArm → LeftHand. 캐릭터 루트를 ChainRoot 로 두지 않는다 |
| Pole | 팔꿈치·무릎이 굽을 쪽. 비워 두면 팔(LeftHand↔LeftUpperArm)과 다리(LeftFoot↔LeftUpperLeg) 조합만 알맞게 굽힌다 |
| SmoothTime | 임계 감쇠 스프링 시간. 기본 0.05초. 0 이면 끔 |
| Weight | 0~1. 0 이어도 완전히 꺼지지 않는다. 끄려면 `Enabled=false` |
| Priority | 큰 값이 나중에 풀려서 이긴다 |

표 전체 「확인」 [IKControl]

- 관절 각도 제한은 `HingeConstraint`(팔꿈치·무릎)와 `BallSocketConstraint`(손목, 예: UpperAngle 80)로 건다. 제한의 어태치먼트 위치가 관절의 C0/C1 과 같아야 한다. 「확인」 [animation/inverse-kinematics.md]
- 기본 용도: 발 붙이기, 무기 두 손 잡기, 시선. 자세를 통째로 만드는 데 쓰지 않는다.
- 스크립트가 `PreSimulation` 에서 넣은 `Transform` 과 IK 중 어느 것이 나중인지는 「미확인」. 같은 사슬에 둘을 함께 쓰지 않는다.

## 9. 스튜디오에서 처음 확인할 목록

1. 2.2 의 관절 식 (임의의 C0/C1/Transform 으로 파트 위치 비교).
2. AnimationConstraint 가 들어 있는 위치와 이름.
3. 외부 아바타 어태치먼트의 회전이 항등인지.
4. `HumanoidRootPart.Anchored=true` 인 NPC 에서도 `Transform` 이 반영되는지.
5. IKControl 과 PreSimulation 쓰기의 순서.
