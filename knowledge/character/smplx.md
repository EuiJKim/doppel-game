# SMPL-X 공개 사양과 R15 리타게팅

SMPL-X 는 몸·손·얼굴을 한 번에 다루는 사람 몸 모델이다. 이 문서는 **공개된 사양만** 적는다. 모델 파일은 받지 않았고 저장소에도 없다.

표시: 「확인」 = 직접 읽음. 「미확인」 = 기억·추정.
출처: `[README]` `[LICENSE]` `[joint_names.py]` `[body_models.py]` `[lbs.py]` = `https://raw.githubusercontent.com/vchoutas/smplx/main/` 아래(뒤 세 개는 `smplx/` 폴더).
공식 사이트 `smpl-x.is.tue.mpg.de`, `smpl.is.tue.mpg.de`, `meshcapade.com`, `amass.is.tue.mpg.de` 는 이 환경에서 **막혀 있다**(프록시 403). 읽지 못했다.

---

## 1. 결론부터: 우리 게임에 쓸 수 있는가

**SMPL-X 본체는 게임에 쓰지 않는다. 관절 이름과 계층만 참고한다.**

허가서가 말하는 것 「확인」 [LICENSE]:

| 항목 | 내용 |
|---|---|
| 허용 | 비상업 과학 연구, 비상업 교육, 비상업 예술 프로젝트 |
| 금지 | 그 밖의 모든 사용. 특히 상업·음란·군사·감시. "상업 제품에 넣기, 상업 서비스에 쓰기, **상업 목적의 다른 산출물 만들기**" 를 콕 집어 금지한다 |
| 재배포 | 전체든 일부든 복사·공유·배포·재판매·양도 금지. 보관용 사본 하나만 허용. 사전 서면 허락 없이 제3자에게 줄 수 없다 |
| 학습 | 상업용 알고리즘·신경망을 학습시키는 데 쓰는 것도 금지 |
| 범위 | 메시, 가중치, 블렌드 셰이프, 텍스처, 소프트웨어, 스크립트, **애니메이션** 까지 "Model & Software" 에 들어간다 |
| 저장소 코드 | GitHub 코드를 복제·설치하는 것도 이 허가서에 동의한 것으로 본다([README]). 파이썬 패키지 `smplx` 도 같은 조건으로 보아야 한다 |
| 상업용 | 따로 계약. 문의처는 LICENSE 에 `ps-license@tue.mpg.de`, README 에 `ps-licensing@tue.mpg.de` 로 다르게 적혀 있다 |
| 만든 곳 | 막스 플랑크 협회(MPG). 준거법은 독일법 |

검색 요약으로만 본 것(원문을 못 읽음): 상업 이용권은 Meshcapade 가 판다. 연 2,000유로(아주 작은 회사)부터라는 글이 있다. 「미확인」

### 우리에게 생기는 위험

1. **로블록스 게임은 상업물이 될 수 있다.** 게임패스나 개발자 상품이 있으면 특히 그렇다. 비상업 조건과 부딪친다.
2. **결과물도 위험하다.** SMPL-X 메시·가중치로 만든 캐릭터, SMPL-X 자료로 만든 애니메이션은 "상업 목적의 산출물"로 볼 수 있다.
3. **저장소가 공개다.** 파일을 하나라도 올리면 재배포 금지를 어긴다.
4. **딸려 오는 자료도 묶인다.** AMASS, Motion-X, HumanML3D 처럼 SMPL 계열 자료는 각자 비상업 조건이 따로 붙는다 → [motion-sources.md](motion-sources.md).

이름과 계층("left_hip 의 부모는 pelvis")은 사실에 가까운 정보라서 참고해도 위험이 낮다고 본다. 법률 판단은 아니다. 「미확인」

### 대안

| 필요한 것 | 대안 |
|---|---|
| 몸 메시 | 직접 모델링, 공식 로블록스 견본을 참고한 자체 메시 |
| 고급 관절 구조 | **R15 고급 리그**. 22관절 + 손가락 30으로 SMPL-X 와 거의 같은 표현력이다 |
| 체형 바꾸기 | R15 크기 값, `HumanoidRigDescription` |
| 정점 보정(팔꿈치 부풀림 등) | 보정용 뼈를 직접 추가(정점당 뼈 4개 안에서) |
| 모션 | CMU, 100STYLE, 직접 만든 절차적 동작 |
| 표정 | 로블록스 `FaceControls` (FACS) |

사용자가 SMPL-X 를 원한 뜻("관절 표현력이 높은 리그")은 고급 R15 로 채운다. 본체를 꼭 쓰려면 **상업 계약이 먼저**이고, 그것은 사람이 결정할 일이다.

---

## 2. 사양

| 항목 | 값 | 근거 |
|---|---|---|
| 정점 | 10,475 | 「확인」 [README] |
| 관절 | 문서는 K = **54**. 여기에 pelvis(전역 회전)를 더해 **55** | 「확인」 [body_models.py]: 몸 21 + 손 15×2 + 얼굴 3 = 54 |
| 자세 매개변수 | 55 × 3 = **165** 차원, 축-각 | 「확인」 [body_models.py] `reshape(-1, 165)` |
| 형태 `betas` | 기본 10, 최대 **300** | 「확인」 `SHAPE_SPACE_DIM = 300`, `num_betas=10` |
| 표정 `expression` | 기본 10, 최대 **100** | 「확인」 `EXPRESSION_SPACE_DIM = 100` |
| 이동 `transl` | 3 | 「확인」 |
| 손 PCA | 기본 6개 성분으로 줄여 씀. 다 쓰면 45(=15×3) | 「확인」 `num_pca_comps=6` |
| 스키닝 | 선형 블렌드 스키닝 + 자세 보정 블렌드 셰이프 | 「확인」 [README] |
| 모델 파일 | `SMPLX_{NEUTRAL,MALE,FEMALE}.{npz,pkl}` | 「확인」 [README] |

형태·표정이 300+100 이 아닌 파일을 읽으면 코드가 10+10 으로 줄여 읽는다. 「확인」 [body_models.py]
"v1.1" 은 내려받는 모델 파일의 판 번호다. v1.0 과 무엇이 다른지는 공식 사이트에 있을 텐데 읽지 못했다. 「미확인」. 관절 구조가 같다고 기억하지만 「미확인」.

### 자세 벡터의 순서 「확인」 [body_models.py]

`global_orient(1) · body_pose(21) · jaw(1) · leye(1) · reye(1) · left_hand(15) · right_hand(15)`

손은 기본으로 "평균 손 자세"가 더해진다(`flat_hand_mean=False`). 손 자료를 읽을 때 평균이 이미 더해졌는지 꼭 확인한다. 「확인」

### 관절 55개

이름과 번호 「확인」 [joint_names.py].
몸 0~21 과 손의 부모 「확인」: HumanML3D `paramUtil.py` 의 `t2m_kinematic_chain`, EasyMocap `config.py` 의 `smplh` 트리(번호는 SMPL-H 기준이라 손은 3씩 밀어 읽음).
22~24 의 부모가 head 인 것은 「미확인」(실제 표는 모델 파일 안에 있다).

| # | 이름 | 부모 | | # | 이름 | 부모 |
|---|---|---|---|---|---|---|
| 0 | pelvis | — | | 11 | right_foot | 8 |
| 1 | left_hip | 0 | | 12 | neck | 9 |
| 2 | right_hip | 0 | | 13 | left_collar | 9 |
| 3 | spine1 | 0 | | 14 | right_collar | 9 |
| 4 | left_knee | 1 | | 15 | head | 12 |
| 5 | right_knee | 2 | | 16 | left_shoulder | 13 |
| 6 | spine2 | 3 | | 17 | right_shoulder | 14 |
| 7 | left_ankle | 4 | | 18 | left_elbow | 16 |
| 8 | right_ankle | 5 | | 19 | right_elbow | 17 |
| 9 | spine3 | 6 | | 20 | left_wrist | 18 |
| 10 | left_foot | 7 | | 21 | right_wrist | 19 |

| # | 이름 | 부모 |
|---|---|---|
| 22 / 23 / 24 | jaw / left_eye_smplhf / right_eye_smplhf | 15 |
| 25-27, 28-30, 31-33, 34-36, 37-39 | left_ index, middle, **pinky, ring**, thumb 의 1→2→3 | 각 1번의 부모는 20 |
| 40-42, 43-45, 46-48, 49-51, 52-54 | right_ 같은 순서 | 각 1번의 부모는 21 |

새끼(pinky)가 약지(ring)보다 앞이다. 자주 틀리는 곳이다.
`joint_names.py` 의 55번 뒤(코, 귀, 발가락, 얼굴 점들)는 관절이 아니라 정점에서 뽑은 표시점이다.

### 축·단위·회전

- 축-각 벡터 `v`: 방향 = 축, 길이 = 각도(라디안). `R = I + sinθ·K + (1−cosθ)·K²`. 「확인」 [lbs.py] `batch_rodrigues`
- 회전은 **부모에 대한 지역 회전**이고, 기본 자세에서 모든 관절의 회전은 항등이다(관절마다 다른 축이 없다). 「확인」 [lbs.py] `batch_rigid_transform` 주석과 계산.
- 축: **+Y 위, +Z 앞, +X 가 몸의 왼쪽.** 「확인」 HumanML3D `t2m_raw_offsets`: left_hip [1,0,0], 척추 [0,1,0], 발 [0,0,1]. 같은 뼈대를 쓰는 자료의 표이고, SMPL-X 원문으로는 확인하지 못했다.
- 단위 미터, 기본 자세 T 자세(팔을 옆으로). 「미확인」(널리 알려진 내용. 원문 접근 불가).
- 전역 회전의 중심은 원점이 아니라 **pelvis** 다. 좌표계를 바꿀 때 이동 값에 이 차이를 넣어야 한다. 「확인」 [README] "Modifying the global pose".
- AMASS 자료는 Z 가 위다. 「미확인」(검색 요약).

---

## 3. SMPL-X → R15 대응표

### 표준 R15 (15파트)

"회전 원천"은 그 파트의 **전역 방향**을 가져올 SMPL-X 관절이다.

| R15 파트 | 관절 | 회전 원천 | 합쳐지거나 버려지는 것 |
|---|---|---|---|
| LowerTorso | Root | pelvis | — (이동도 여기) |
| UpperTorso | Waist | **spine3** | spine1·spine2·spine3 를 곱해 하나로 |
| Head | Neck | head | neck·head 를 곱해 하나로 |
| Left/RightUpperArm | Shoulder | left/right_shoulder | collar 를 어깨에 곱함 |
| Left/RightLowerArm | Elbow | left/right_elbow | — |
| Left/RightHand | Wrist | left/right_wrist | 손가락 30개 버림 |
| Left/RightUpperLeg | Hip | left/right_hip | — |
| Left/RightLowerLeg | Knee | left/right_knee | — |
| Left/RightFoot | Ankle | left/right_ankle | left/right_foot(발가락) 버림 |
| — | — | — | jaw, 눈 버림 (필요하면 FaceControls) |

### 고급 R15 (22관절 + 손가락): 버리는 것이 거의 없다

| HumanoidRigDescription 이름 (뼈 이름) | SMPL-X |
|---|---|
| Root (LowerTorso) · Waist (UpperTorso) · Spine · Chest | pelvis · spine1 · spine2 · spine3 |
| Neck (Head) · HeadBase | neck · head |
| Clavicle · Shoulder · Elbow · Wrist | collar · shoulder · elbow · wrist |
| Hip · Knee · Ankle · ToeBase | hip · knee · ankle · foot |
| …Hand{Thumb,Index,Middle,Ring,Pinky}1~3 | …_{thumb,index,middle,ring,pinky}1~3 |

R15 이름 「확인」 [roblox-rig.md](roblox-rig.md) 2.5. 짝짓기는 우리 제안이다.

---

## 4. 리타게팅 방법

식은 [verify_math.py](verify_math.py) 로 확인했다. 무작위 자세에서 팔·다리의 방향이 원본과 일치한다. 「확인」(파이썬 계산. 엔진에서는 아님)

### 4.1 회전

1. 원본의 전역 회전: `G[0]=R(global_orient)`, `G[j] = G[parent(j)] · R(pose[j])`
2. 축 바꾸기: `M = diag(−1, 1, −1)` (Y축 180° 회전. +Z 앞·+X 왼쪽 → 로블록스 −Z 앞·−X 왼쪽). `G' = M·G·Mᵀ`. 축-각이면 그냥 `v' = M·v`. **거울 뒤집기가 아니므로 왼쪽·오른쪽을 바꾸지 않는다.**
3. 기본 자세 차이: R15 의 기본은 팔을 내린 자세, SMPL-X 는 T 자세다. 파트마다 고정 회전 `A` 를 오른쪽에 곱한다.
   - 왼쪽 팔 세 파트: `A = Rz(−90°)`, 오른쪽 팔 세 파트: `A = Rz(+90°)`, 나머지: `I`
   - `W[part] = G'[원천 관절] · A[part]`
4. 관절 값: `Transform.회전 = W[부모 파트]ᵀ · W[파트]`, `Root` 는 루트 파트 방향 기준.

`C0`, `C1` 의 회전이 항등일 때의 식이다. 아니면 `Transform = C0⁻¹ · W[부모]ᵀ · W[파트] · C1` (회전만).
원본이 T 자세가 아니거나 대상의 기본 팔이 비스듬하면 `A` 를 "대상 기본 뼈 방향 → 원본 기본 뼈 방향"의 최단 회전으로 다시 구한다. 이때 뼈 축을 도는 비틀림은 정해지지 않으므로 손등 방향이나 팔꿈치 축을 하나 더 써서 고정한다.

### 4.2 척추 셋 → 하나 또는 둘

- 회전만 보면 합치기는 정확하다. `R(spine1)·R(spine2)·R(spine3)` 가 그대로 Waist 다. 「확인」(계산)
- 문제는 **위치**다. 굽힘이 허리 한 곳에 몰려서 가슴이 원본과 다른 곳에 간다. 줄이는 방법:
  - (가) 회전 우선: 위 식 그대로. 시선과 가슴 방향이 맞다. 기본값.
  - (나) 위치 우선: "허리 → 목" 방향이 원본과 같아지도록 UpperTorso 의 기울기를 정하고, 비틀림만 spine3 에서 가져온다. 많이 숙이는 동작에 쓴다.
  - (다) 섞기: 굽힘 각이 30°를 넘으면 (가)에서 (나)로 옮겨 간다. 30°는 「미확인(경험칙)」.
- 두 마디로 나눌 때(UpperTorso + Chest 만 있는 리그): 합친 회전의 축-각을 반으로 나눠 양쪽에 준다. 두 번 곱하면 원래 회전이다. 「확인」(계산)
- 목과 머리도 같다. 쇄골은 어깨에 곱하면 팔 방향은 맞지만 어깨가 으쓱하는 느낌은 사라진다. 표준 R15 에서는 LeftShoulder 의 **이동**을 최대 0.1~0.15 스터드 써서 흉내 낼 수 있다. 「미확인(경험칙)」

### 4.3 이동과 비율

1. 크기: `s = 대상 엉덩이~바닥 높이 / 원본 엉덩이~바닥 높이` (기본 자세에서). 이동은 모두 `s` 를 곱한다. 미터→스터드 환산값은 필요 없다.
2. 수직: `Root` 의 Y 이동 = `s × (pelvis 높이 − 기본 자세 pelvis 높이)`.
3. 수평: 제자리 동작으로 만들 때는 pelvis 의 수평 이동을 뽑아 따로 저장한다(이동 속도 곡선). 게임에서는 Humanoid 의 실제 속도에 재생 속도를 맞춘다.
4. 발 고정: 허벅지·종아리 비율이 달라서 발이 미끄러진다. 접지 구간을 찾고(발 높이 낮음 그리고 발 속도 작음), 그동안 발 목표를 고정한 뒤 두 뼈 IK 로 다리를 다시 푼다.
   - 두 뼈 IK: `cos(무릎 안쪽 각) = (a² + b² − d²) / (2ab)`, `d` 는 `|a−b| ~ a+b` 로 자르되 `0.999(a+b)` 를 넘지 않게 해서 무릎이 튀는 것을 막는다.
5. 손 목표(무기 잡기, 손뼉)가 있으면 팔도 같은 방법으로 푼다. 없으면 회전만 옮긴다. 회전을 옮긴 쪽이 자연스럽다.
6. 살 겹침: R15 는 몸통이 넓다. 팔을 내린 동작은 어깨를 바깥으로 5~10° 벌린다. 「미확인(경험칙)」. CMU 변환판을 만든 이도 같은 이유로 팔 8°, 다리 21° 를 보정했다. 「확인」 cmu-mocap `READMEFIRST.txt`

### 4.4 검사 값 (도구가 자동으로 잴 것)

| 검사 | 식 | 시작 기준 「미확인(경험칙)」 |
|---|---|---|
| 뼈 방향 오차 | 원본과 대상의 뼈 방향 사이 각 | 팔·다리 1° 이하(발 고정 전) |
| 발 미끄러짐 | 접지 중 발의 수평 이동 거리 | 한 걸음에 0.05 스터드 이하 |
| 바닥 뚫림 | 발바닥 최저 높이 | −0.03 스터드 이상 |
| 관절 튐 | 이웃 프레임의 회전 차 | 30fps 에서 40° 이하 |
| 역방향 굽힘 | 팔꿈치·무릎의 굽힘 부호 | 0 프레임 |

같은 도구를 CMU, 100STYLE 의 BVH 에도 쓴다. 바뀌는 것은 관절 이름표, 축 `M`, 기본 자세 `A` 뿐이다.
