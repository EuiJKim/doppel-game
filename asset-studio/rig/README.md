# rig — 골격(뼈대) 도구

캐릭터·괴물·소품의 뼈대를 자료로 정의한다. 다른 뼈대로 동작을 옮기고(리타게팅), IK 를 풀고, FBX·BVH 로 내보낸다.
로블록스 스튜디오 없이 파이썬만으로 돈다.

표시: 「확인」= 출처 문서나 직접 실행으로 확인함. 「미확인」= 기억·어림값.

## 빨리 써 보기

`asset-studio` 폴더에서 실행한다.

```
.venv/bin/python -m rig list                       # 내장 골격 목록
.venv/bin/python -m rig info r15                   # 관절 표
.venv/bin/python -m rig preview biped-creature -o rig/out/boss.png
.venv/bin/python -m rig luau biped-creature -o out/boss_rig.luau   # 런타임용 골격 자료
.venv/bin/python -m rig fbx r15 -o rig/out/r15.fbx                 # 뼈대만 FBX 로
.venv/bin/python -m rig retarget 동작.bvh --src smplx --dst r15 -o rig/out/r15.bvh   # .npz(SMPL-X 형식)도 받는다
.venv/bin/python -m pytest rig/tests -q            # 시험 24개
```

## 좌표 약속

- 단위는 스터드. 위는 +Y.
- 쿼터니언은 `[x, y, z, w]`.
- 관절의 세계 자세 = 부모의 세계 자세 · (휴지 위치·휴지 회전) · (움직임 위치·움직임 회전).
  "움직임"이 로블록스의 `Transform` 과 같은 자리다. 클립은 이 값만 담는다. 「확인」 Motor6D 식과 같은지 시험으로 대조(`test_fk_matches_motor6d_formula`)
- "의미 회전": 차렷 자세(중립)를 기준으로 캐릭터 축에서 본 회전. x=앞으로 굽힘, y=왼쪽으로 돌림, z=옆으로 벌림. 골격이 달라도 같은 숫자가 같은 동작이 된다. `Skeleton.sem_to_local` / `local_to_sem`.

### 앞 방향 약속

**앞은 골격마다 정한다.** 전체 약속(어느 폴더가 어느 쪽을 쓰는지)은 `../mesh/README.md` 의 "앞 방향 약속"에 있다.

- 내장 골격은 모두 −Z 를 본다. 이때 캐릭터의 오른쪽이 +X. 「확인」 로블록스 CFrame 의 LookVector 가 −Z (knowledge/character/roblox-rig.md)
- 이 폴더의 뜻풀이("x=앞으로 굽힘", BVH 의 `basis`)와 `anim` 의 생성기·검사기는 −Z 를 앞으로 본다.
- +Z 를 보는 골격도 만들 수 있다(예: `games/popup-book` 의 종이 용). 그때는 의미 회전의 x·z 부호가 반대로 느껴진다.
  자료에 앞을 적으려면 `rig_to_luau(skel, extra={"rig": {"forward": "+Z"}})`. 미리보기는 `front="+z"` 를 준다.

## 골격 파일 형식 (`doppel-rig` 1판, JSON)

| 칸 | 뜻 |
|---|---|
| `name`, `units`, `forward`, `up` | 이름과 좌표 약속 |
| `joints[]` | 관절 목록. 부모가 자식보다 먼저 올 필요는 없다(읽을 때 정렬한다) |
| `joints[].name` / `parent` | 관절 이름 / 부모 관절 이름(뿌리는 null) |
| `joints[].offset` | 부모 관절에서 본 휴지 위치 |
| `joints[].rest_rot` | 휴지 회전(없으면 회전 없음) |
| `joints[].neutral` | 차렷 자세가 휴지 자세와 다를 때의 회전(예: T 자세로 저장된 SMPL-X 의 어깨) |
| `joints[].role` / `side` | 역할 꼬리표(hips, spine, chest, neck, head, upper_arm, lower_arm, hand, upper_leg, lower_leg, foot, tail, jaw …) / L·R·C |
| `joints[].mirror` | 좌우 짝 관절 이름 |
| `joints[].part` | 이 관절이 움직이는 파트 이름(Motor6D.Part1) |
| `joints[].limits` | 의미 회전의 한계 `{x:[최소,최대], y:…, z:…}` (도) |
| `joints[].box` | 미리보기·임시 몸에 쓰는 상자 `{size, center}` |
| `joints[].tip` | 끝 관절의 뼈 끝점(FBX·BVH 의 End Site) |

동작 생성기는 관절 이름이 아니라 역할 꼬리표를 본다. 그래서 같은 생성기가 R15, SMPL-X, 괴물에 모두 돈다.

## 내장 골격 (`rig/builtin/*.json`, `python -m rig.make_builtin` 이 만든다)

| 이름 | 관절 | 내용 | 근거 |
|---|---|---|---|
| `r15` | 15 | Root, Waist, Neck, 좌우 Shoulder·Elbow·Wrist·Hip·Knee·Ankle | 이름·계층 「확인」 knowledge/character/roblox-rig.md 2.1. 치수는 블록 아바타 어림값 「미확인」 |
| `smplx` | 55 | SMPL-X 관절 이름·순서 | 이름 「확인」 github.com/vchoutas/smplx 의 `smplx/joint_names.py`. 부모 배열·뼈 길이 「미확인」(아래) |
| `biped-creature` | 21 | 큰 두 발 괴물(척추 3, 턱, 꼬리 3). 키 약 16 스터드 | 직접 만듦 |
| `quadruped` | 21 | 네 발 짐승(늑대 꼴) | 직접 만듦 |
| `prop-door`, `prop-lever`, `prop-chest` | 2 | 경첩 하나짜리 소품 | 직접 만듦 |

### SMPL-X 에 대해 꼭 알아야 할 것

- **SMPL-X 는 비상업 연구용 라이선스다.** 모델 파일(체형·스키닝 자료)과 AMASS 같은 동작 자료는 상업 게임에 쓸 수 없다. 「확인」 vchoutas/smplx 저장소의 LICENSE 를 직접 읽음(“non-commercial scientific research purposes”)
- 이 저장소에는 **SMPL-X 모델 파일도 체형 자료도 없다.** 내려받지도 않았다. 넣은 것은 공개 코드에 적힌 관절 이름 55개와 계층뿐이다.
- 부모 배열은 모델 파일 안에 있어서 읽지 않았다. 널리 알려진 값을 기억으로 적었다 「미확인」. 뼈 길이는 어른 몸을 어림해 직접 정했다(1 m = 3 스터드) 「미확인」.
- 쓸모: 누군가 **자기 권리가 있는** SMPL-X 형식 동작(.npz)을 가져왔을 때 R15 로 옮기는 통로. 그 동작 자료의 라이선스는 가져온 사람이 확인해야 한다.

## 리타게팅 (`retarget.py`)

```python
import rig
from rig import retarget
src, dst = rig.load("smplx"), rig.load("r15")
rot, pos, fps = retarget.load_smplx_npz("motion.npz")      # 축-각 → 쿼터니언, 로블록스 축으로
out_rot, out_pos = retarget.retarget(src, dst, rot, pos)   # 내장 대응표 smplx→r15
```

- 방법: 관절마다 "중립 자세에서 세계 회전이 얼마나 달라졌나"를 그대로 옮긴다. `W목표 = (W원본 · F원본⁻¹) · F목표` (F 는 중립 자세의 세계 회전).
- 중간 관절이 빠져도 세계 회전을 옮기므로 저절로 합쳐진다. SMPL-X 의 spine1·2·3 은 R15 의 Waist 하나가 된다. 반대로 갈 때는 `spread` 로 회전을 고르게 나눈다.
- 뿌리 이동은 엉덩이 높이 비율로 줄이거나 늘린다.
- 「확인」 knowledge/character/smplx.md 4절의 식(`W = M·G·Mᵀ·A`, `Transform = W부모ᵀ·W자식`, `M = diag(−1,1,−1)`, 팔의 A 는 왼쪽 Rz(−90°)·오른쪽 Rz(+90°), 척추 셋의 곱 = Waist)과 15관절 모두 1e-7 안에서 같다 (`test_retarget_matches_knowledge_formula`).
- 「확인」 r15 → smplx → r15 왕복 오차 0.0001° 미만 (`test_retarget_roundtrip_and_root`).
- 대응표가 없는 골격끼리는 역할 꼬리표로 짝을 짓는다(`role_map`). r15 → biped-creature 로 확인.
- T 자세로 저장된 BVH 처럼 중립 정보가 없으면 `estimate_neutral(src, dst, mapping)` 이 뼈 방향을 비교해 중립을 어림한다.
- `.npz` 열쇠: `poses`(N×165) + `trans` + `mocap_frame_rate`, 또는 `global_orient`·`body_pose`·… + `transl`. `up="z"` 는 Z 가 위인 자료용. 「미확인」 실제 SMPL-X·AMASS 파일로는 시험하지 않았다(라이선스 때문에 내려받지 않음). 같은 열쇠로 직접 만든 파일로만 시험했다.

## IK (`ik.py`)

- `two_bone(skel, rot, pos, upper, lower, end, target, pole)`: 2관절 해석 풀이(코사인 법칙). `pole` 은 무릎·팔꿈치가 향할 쪽.
- `limb(skel, "leg"|"arm"|"front_leg", side)`: 역할 꼬리표로 사슬을 찾는다.
- `pin(...)`: 끝을 한 점에 고정하고 끝의 방향도 지킨다(발바닥 수평). `pin_frames` 는 여러 프레임.
- `look_at(...)`: 머리가 한 점을 보게 한다(한계 각 있음).
- 「확인」 목표 30곳에서 오차 1e-6 미만, 무릎이 pole 쪽을 향함, 닿지 않는 목표는 팔을 다 뻗음.

## 내보내기

- `bvh.write` / `bvh.read`: BVH 쓰기·읽기(회전 ZXY, 뿌리만 위치 포함). `basis="zforward"` 는 +Z 를 보는 파일용. 「확인」 쓰고 읽어 0.01° 안에서 같음.
- `fbx_export.export_fbx`: bpy 로 아마추어와 동작을 FBX 로. 「확인」 다시 읽어 뼈 15개·부모 관계·뼈 방향(0.02° 안)이 맞음. 「미확인」 로블록스 스튜디오의 애니메이션 가져오기에 넣어 보지는 못했다. 축·배율 설정은 스튜디오에서 한 번 확인해야 한다.
- `luau_export.rig_to_luau`: 런타임(RigBuilder, cframe 모드)이 읽는 골격 자료 `doppel-rig-rt`. 머리에 `-- stylua: ignore` 가 들어간다.
  - 게임이 쓸 필드는 `extra` 로 더한다: `rig_to_luau(skel, extra={"rig": {"forward": "+Z"}, "joints": {"Head": {"piece": "DragonHead"}}})`.
    값은 글자·수·불·목록·사전. 기본 필드를 덮어쓰거나 없는 관절을 적으면 오류다. 「확인」 시험 `test_rig_luau_extra_fields`
- `preview.py`: 상자 인형 그림(PNG 장면표, GIF). 파랑=왼쪽, 빨강=오른쪽. `front="-z"`(기본) | `"+z"`.

## 한계

- R15 치수는 어림값이다. 실제 아바타는 몸마다 관절 위치가 다르다. 런타임은 회전만 쓰고 위치는 엉덩이 높이 비율로 맞추므로 큰 문제는 없지만, IK 로 손을 정확한 점에 대는 동작은 몸에 따라 조금 어긋난다.
- 손가락·얼굴 관절은 이름만 있고 동작 생성기는 쓰지 않는다.
