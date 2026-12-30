# 공개 모션 자료와 도구

표시: 「확인」 = 원문을 직접 읽음. 「검색」 = 웹 검색 요약으로만 봄(원문 접근 불가). 「미확인」 = 기억.
이 문서는 법률 자문이 아니다. 출시 전에 사람이 원문 허가서를 다시 읽는다.

## 1. 요약

| 자료 | 상업 이용 | 형식 · 골격 | 분량 | 우리 판정 |
|---|---|---|---|---|
| **CMU mocap** | **가능** 「확인」 | BVH 변환판, 31관절. 원본은 ASF/AMC | 2,500개 남짓 「검색」 | **쓴다** |
| **100STYLE** | **가능** (CC BY 4.0, 출처 표시) 「검색」 | BVH 60fps, 28뼈 「검색」 | 400만 프레임 이상 「검색」 | **쓴다** (받을 수 있게 되면) |
| Mixamo | 게임에 넣기 가능, **원본 파일 배포 금지** 「검색」 | FBX, `mixamorig:` 골격 「미확인」 | — | 공개 저장소에 못 넣는다. 사람이 직접 받아 쓸 때만 |
| Rokoko 무료 팩 | 가능하다고 소개됨. 재배포 조건은 모름 「검색」 | FBX·BVH·CSV 「검색」 | 150개 「검색」 | 약관을 읽기 전에는 보류 |
| LAFAN1 | **불가** (CC BY-**NC-ND** 4.0) 「확인」 | BVH 30fps | 77개, 496,672 프레임, 약 4.6시간 「확인」 | 쓰지 않는다 |
| LAFAN1 re-solved | **불가** (원본과 같음) 「확인」 | BVH·FBX 60fps | 같음 | 쓰지 않는다 |
| ZeroEGGS | **불가** (CC BY-NC-ND) 「확인」 | BVH 「미확인」 | — | 쓰지 않는다 |
| Bandai Namco Research | **불가** (CC BY-**NC** 4.0) 「확인」 | BVH | 36,673 + 384,931 프레임 「확인」 | 쓰지 않는다 |
| AI4Animation 자료 | **불가** (CC BY-NC 4.0) 「확인」 | — | — | 쓰지 않는다 |
| AMASS | **불가** (비상업 연구만) 「확인」 | SMPL 계열 매개변수 | — | 쓰지 않는다 |
| HumanML3D | 코드는 MIT, **모션은 AMASS 등에서 옴** 「확인」 | 22관절, 20fps, 2~10초 「확인」 | — | 쓰지 않는다 |
| Motion-X | **불가** (신청서, 비상업) 「확인」 | SMPL-X, 30fps | 81.1K 클립, 15.6M 자세 「확인」 | 쓰지 않는다 |

**읽는 법**
- NC(비상업)와 ND(변경 금지)는 게임에 치명적이다. ND 는 리타게팅한 결과를 나누는 것까지 막는다.
- "논문이 공개", "GitHub 에 있음"은 "마음대로 써도 됨"이 아니다. HumanML3D 저장소는 MIT 지만, 모션 원본은 AMASS 라 묶인다.
- 비상업 자료로 학습한 모델(모션 생성 AI 포함)의 결과물도 같은 문제를 안는다.

## 2. 쓸 자료

### CMU Graphics Lab Motion Capture Database

- 허가 「확인」 `una-dinosauria/cmu-mocap` 의 `READMEFIRST.txt` 에 옮겨진 CMU 글: *"This data is free for use in research and commercial projects worldwide."* 변환한 이도 추가 제한을 두지 않는다고 적었다.
- CMU 누리집의 요즘 문구에는 **"자료 자체를 (변환한 형태라도) 되팔 수 없다"** 가 있다고 한다. 「검색」. 누리집 `mocap.cs.cmu.edu` 는 막혀 있어 직접 못 봤다.
- 그래서 우리 규칙: 게임 안에 넣는 것은 한다. 모션 묶음을 상품이나 마켓 자산으로 파는 것은 하지 않는다.
- 감사 글(부탁 사항): "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217." 「확인」. 게임 크레딧에 넣는다.
- 형식 「확인」 파일 앞부분을 읽음: 루트 `Hips`(이동 3 + 회전 Z Y X), 나머지는 회전 Z Y X.

```
Hips ─ LHipJoint ─ LeftUpLeg ─ LeftLeg ─ LeftFoot ─ LeftToeBase
     ─ RHipJoint ─ RightUpLeg ─ …
     ─ LowerBack ─ Spine ─ Spine1 ─┬ Neck ─ Neck1 ─ Head
                                   ├ LeftShoulder ─ LeftArm ─ LeftForeArm ─ LeftHand ─ LeftFingerBase ─ LeftHandIndex1 / LThumb
                                   └ RightShoulder ─ …
```

- 0번 프레임에 T 자세가 들어 있고 **+Z 를 본다.** 「확인」 `READMEFIRST.txt`. 재생할 때는 0번 프레임을 빼고, 리타게팅의 기준 자세로만 쓴다.
- 품질: 오래된 자료라 손가락이 없다시피 하고 어깨가 거칠다. 쇄골 관절이 실제로는 없다. 「확인」 같은 글.
- R15 대응: Hips→LowerTorso, Spine1→UpperTorso, Head→Head, LeftArm→LeftUpperArm, LeftForeArm→LeftLowerArm, LeftHand→LeftHand, LeftUpLeg→LeftUpperLeg, LeftLeg→LeftLowerLeg, LeftFoot→LeftFoot. (우리 제안. 식은 [smplx.md](smplx.md) 4절)

### 100STYLE

- 걷기·달리기를 100가지 느낌으로 찍은 자료다. 앞·뒤·옆 이동이 모두 있다. 「미확인」
- CC BY 4.0, 상업 작업도 출처를 적으면 된다. 「검색」 만든이 누리집(ianxmason.github.io/100style).
- 크레딧 예: "The 100STYLE Dataset – Ian Mason (CC BY 4.0)".
- 우리에게 가장 좋은 로코모션 원천이다. 스타일별 매개변수(보폭, 팔 흔들기, 상체 기울기)를 재서 절차적 걷기에 넣는 데도 알맞다.

## 3. 이 환경에서 받을 수 있는가 (한 번씩 확인, 2026-12-30)

| 주소 | 결과 |
|---|---|
| `raw.githubusercontent.com/una-dinosauria/cmu-mocap/master/data/001/01_01.bvh` | **200**, 약 2.0MB. 파일 단위로 받을 수 있다 |
| `raw.githubusercontent.com/ubisoft/…/lafan1.zip` | 200 이지만 134바이트(LFS 표시 파일). 어차피 허가 때문에 쓰지 않는다 |
| `zenodo.org` (100STYLE) | 막힘(403) |
| `mocap.cs.cmu.edu` · `mixamo.com` · `rokoko.com` · `amass.is.tue.mpg.de` · `smpl-x.is.tue.mpg.de` | 막힘(403) |

모션 파일은 받지 않았다. CMU 파일 하나의 앞 6KB(뼈 이름 부분)만 읽었다.
100STYLE 을 쓰려면 환경 설정에서 `zenodo.org` 를 열거나 사람이 받아 넣어야 한다.

## 4. 도구

| 도구 | 쓰임 | 비고 |
|---|---|---|
| bpy 5.3.1 (이 저장소 venv 에 있음) | BVH·FBX 읽기, 리타게팅, 견본 그림 | FBX 읽기는 직접 해 봄 「확인」. BVH 읽기는 안 해 봄 |
| numpy / scipy | 우리 리타게팅 식 | [verify_math.py](verify_math.py) |
| `orangeduck/Motion-Matching` | 모션 매칭·스프링·관성 보간의 참고 코드 | 코드 MIT, 딸린 자료는 비상업 「확인」 |
| 로블록스 Animation Capture | 영상에서 동작 뽑기 | 공식 기능 [animation/capture.md]. 스튜디오에서만. 직접 찍은 영상이면 권리가 깨끗하다 |
| 로블록스 카탈로그 동작 | 달리기·점프 등 묶음의 ID 목록 | 공식 문서가 바꿔 끼우기를 안내한다 「확인」 [animation/using.md]. **자료를 꺼내 고쳐 쓰는 권리는 다른 문제다** |

## 5. 저장소에 넣을 때 규칙

1. 원본 BVH 를 통째로 넣지 않는다. 필요한 구간만 우리 형식으로 바꿔 작은 견본으로 넣는다.
2. 파일마다 출처, 원본 번호(예: CMU 01_01), 허가, 바꾼 내용을 적는다.
3. NC·ND·연구용 자료는 **시험용으로도** 저장소에 넣지 않는다. 나중에 섞이면 골라낼 수 없다.
4. 허가가 「검색」이나 「미확인」인 자료는 원문을 읽기 전까지 쓰지 않는다.
