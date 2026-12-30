# mesh — 스튜디오 없이 3D 모델 만들기

로블록스 스튜디오 없이 3D 모델을 **만들고, 검사하고, 미리 그려 보고, 내보내는** 파이썬 도구다.
블렌더(bpy 5.3)를 화면 없이 돌린다. 게임 쪽 짝은 `../roblox-runtime/`(Luau)이다.

근거 표시: 「확인」은 문서나 직접 실행으로 본 것, 「미확인」은 기억이나 추정이다.
문서 출처는 모두 `Roblox/creator-docs` 저장소(main, 2026-12-30)의 `content/en-us/` 아래 파일이다.

## 세 갈래 출력

이 환경에는 로블록스 업로드 키가 없다. 그래서 모델 하나를 세 가지로 내보낸다.

| | 무엇 | 어떻게 게임에 들어가나 | 필요한 것 |
|---|---|---|---|
| (A) | FBX · GLB · OBJ 파일 | 사람이 나중에 스튜디오 3D Importer 나 Open Cloud 로 올린다 | 업로드 권한 |
| (B) | `meshkit` Luau 자료 모듈 | 게임이 실행 중에 `EditableMesh` 로 만든다 (`MeshKit`) | 게임 설정 "Allow Mesh / Image APIs", 클라이언트에서 만들 것 |
| (C) | `partkit` Luau/JSON 자료 | 기본 파트(상자·쐐기·모서리쐐기·원기둥·구)를 조립한다 (`PartKit`) | 없음 |

**기본은 (C)다.** (B)는 조건이 붙고 실제 엔진에서 확인하지 못했다. 그래서 (B) 자료에는 늘 (C) 대체물을 함께 넣고,
`MeshKit` 은 실패하면 조용히 대체물로 넘어간다. (B)의 조건은 `../roblox-runtime/README.md` 에 정리했다.

## 빨리 써 보기

`asset-studio` 폴더에서 실행한다.

```bash
.venv/bin/python -m mesh list                         # 만들 수 있는 종류
.venv/bin/python -m mesh make rock --seed 3 --preview # mesh/out/rock_3/ 에 6가지 파일 + 미리보기
.venv/bin/python -m mesh make pine --tris 120 --set height=20 tiers=4
.venv/bin/python -m mesh make hut --atlas             # 면 색을 팔레트 텍스처로 옮겨서 내보내기
.venv/bin/python -m mesh preview pine --turntable     # 한 바퀴 돌려 본 그림
.venv/bin/python -m mesh preview pine --front=+z      # 모델의 앞을 +Z 로 보고 그리기 (등호로 붙여 쓴다)
.venv/bin/python -m mesh approx creature --cells 18   # 메시를 상자 파트로 어림
.venv/bin/python -m mesh check mesh/samples/partkit/hut.partkit.json
.venv/bin/python -m mesh samples                      # 견본 11종 전부 다시 만들기 (약 40초)
.venv/bin/python -W ignore -m unittest discover -s mesh/tests -t .   # 자동 시험 37개
```

블렌더가 찍는 진행 글자는 숨긴다. 보고 싶으면 `MESH_VERBOSE=1` 을 앞에 붙인다.

파이썬에서:

```python
from mesh import build, export, ops, preview, validate
from mesh.parts import Kit, orient

asset = build.make("tree", seed=4, tris=320)      # asset.mesh (삼각형 메시), asset.kit (파트 조합)
print(validate.check_mesh(asset.mesh).text())
export.export_all(asset, "mesh/out/tree")          # fbx, glb, obj, TreeMesh.luau, TreeParts.luau, tree.partkit.json
preview.compare(asset.mesh, asset.kit, "mesh/out/tree/preview.png")

# 파트로 직접 설계하기
k = Kit("lamp")
k.cylinder(0.6, 2.4, (0, 0.3, 0), color="#44464c", material="Metal", name="Base")
k.cylinder(7, 0.5, (0, 3.8, 0), color="#44464c", material="Metal", name="Pole")
k.ball(1.6, (0, 7.8, 0), color="#ffe9a8", material="Neon", name="Bulb")
k.pyramid((2.6, 2.6), 1.0, (0, 8.2, 0), color="#2c2e33", material="Metal", name="Hat")
k.attach("Light", (0, 7.8, 0))
export.write_kit_module(k, "mesh/out/LampParts.luau")
preview.three_view(k, "mesh/out/lamp.png")
```

## 좌표 약속

- 패키지 안의 모든 좌표는 **로블록스 기준**: 스터드 단위, Y 가 위, 오른손 좌표계.
- 모델 원점은 **바닥 가운데**(가장 낮은 점이 y=0, XZ 가운데가 0)로 맞춘다. `ops.normalize`, `Kit.ground()`.
- 블렌더(Z 가 위)와 오갈 때만 `core.py` 가 축을 바꾼다: 로블록스 (x, y, z) ↔ 블렌더 (x, -z, y).
  둘 다 오른손 좌표계라 면이 뒤집히지 않는다. 「확인」 시험 `test_axis_roundtrip_keeps_handedness`
- 내보낸 GLB · OBJ 를 다시 읽으면 경계 상자가 로블록스 좌표 그대로다. FBX 도 블렌더로 다시 들여와 같음을 본다.
  「확인」 시험 `test_files_reload_with_same_bounds`, `test_fbx_reimport_matches`
- 삼각형은 바깥에서 볼 때 반시계 방향이다. 「확인」 `reference/engine/classes/EditableMesh.yaml` "Winding"

### 앞 방향 약속

**"앞"이 어느 쪽인지는 모델이나 게임마다 정한다. 이 도구는 어느 쪽도 강요하지 않는다.** 대신 어느 쪽을 골랐는지 꼭 적어 둔다.

| 쓰는 곳 | 앞 |
|---|---|
| 로블록스 엔진의 `CFrame.LookVector` | -Z |
| 이 폴더의 생성기·견본, `preview` 의 기본값, `../rig` 의 내장 골격 | -Z |
| `games/popup-book` 의 조각과 종이 용(보는 사람 쪽) | +Z |

- 자료(partkit·meshkit)에는 앞 방향이 들어 있지 않다. 어느 쪽으로 만들든 좌표는 그대로 나간다.
- 미리보기만 앞을 알아야 한다. `preview` 의 함수에 `front="-z"`(기본) 나 `front="+z"` 를 준다. 명령줄은 `--front=+z`.
  `front="+z"` 는 카메라를 Y 축으로 180° 돌린다. 이름으로 준 보기(`"front"` …)와 `(방위각, 고도각, 직교)` 로 준 보기 모두에 적용한다.
- `Kit` 의 `tri`·`strip` 은 (x, y) 점을 xy 평면에 그린다. `lay()` 는 그림의 +Z 쪽 면이 위(+Y)를 보게 눕힌다.
- 앞이 +Z 인 모델을 `LookVector` 를 쓰는 코드(`CFrame.lookAt` 등)로 돌릴 때는 Y 축 180° 를 더한다.

## 파일 구성

| 파일 | 하는 일 |
|---|---|
| `core.py` | `MeshData`(삼각형 메시 자료형), 블렌더와 주고받기, 모서리 노멀 계산 |
| `parts.py` | 파트 조합 DSL `Kit`. 상자·쐐기·모서리쐐기·원기둥·구·사각뿔·삼각형 판·띠. 메시로 바꾸기, `partkit` 자료로 내보내기 |
| `build/` | 절차적 생성기 11종. 모두 `seed`(난수 씨앗)와 `tris`(삼각형 예산)를 받는다 |
| `ops.py` | 꼭짓점 합치기, 데시메이트(예산 맞추기), 원점·축척 정리, 높이별 색, AO 굽기, UV 자동 펼치기, 팔레트 텍스처, 텍스처 굽기 |
| `validate.py` | 로블록스 한도 검사. 숫자마다 출처 주석 |
| `export.py` | FBX/GLB/OBJ, `meshkit`/`imagekit`/`partkit` 자료 쓰기. 이진 형식 설명은 이 파일 머리말 |
| `preview.py` | Cycles(CPU)로 미리보기. 3면도, 턴테이블, 메시와 파트 조합 나란히 |
| `approx.py` | 아무 메시나 상자 파트로 어림(복셀). 마지막 수단 |
| `samples.py`, `samples/` | 견본 11종과 표 |
| `tests/` | 자동 시험 |

### 생성기 (`build/`)

| 종류 | 만드는 법 | 주요 매개변수 |
|---|---|---|
| `rock` | 흩뿌린 점의 볼록 껍질, 바닥 자르기, 위쪽 면에 이끼 | `size`, `flat`, `moss`, `color` |
| `crate`, `barrel` | 파트 조합으로 설계 → 메시 | `size` / `height`, `diameter` |
| `pine` | 줄기(관) + 층층이 원뿔. 파트 쪽은 사각뿔 | `height`, `tiers`, `leaf` |
| `tree` | 굽은 줄기 + 볼록 껍질 나뭇잎 덩어리. 파트 쪽은 구 | `height`, `blobs`, `leaf` |
| `sword`, `axe` | 파트 조합으로 설계. 붙임점 `Grip` | `length` |
| `hut`, `tower` | 파트 조합으로 설계(문·창문 구멍, 박공지붕, 톱니 난간) | `width`, `depth`, `wall_height` / `diameter`, `height` |
| `terrain` | 값 잡음 높이밭, 옆면·밑면을 막은 닫힌 판. 파트 쪽은 기둥 격자 | `size`, `relief`, `island`, `cells` |
| `creature` | 뼈대에 블렌더 Skin + Subdivision 모디파이어, 그다음 데시메이트. 파트 쪽은 상자 동물 | `length`, `leg`, `neck`, `head`, `tail` |

예산을 넘으면 `build.make` 가 데시메이트로 줄인다. 「확인」 시험 `test_budget_is_respected`, `test_all_generators_valid_and_within_budget`

임의의 메시를 파트로 "잘" 바꾸는 것은 어렵다. 그래서 생성기마다 **파트 쪽을 따로 설계**했다.
`approx.voxel_kit` 은 계단처럼 각진 어림만 준다(칸보다 얇은 부분은 사라진다).

## 한도 (validate.py)

| 항목 | 값 | 근거 |
|---|---|---|
| 메시 하나의 삼각형 | 20,000 | 「확인」 `art/modeling/specifications.md`, `reference/engine/classes/EditableMesh.yaml` |
| EditableMesh 꼭짓점 | 60,000 | 「확인」 `EditableMesh.yaml` "Limitations" |
| 닫힌 모양, 두께 0 금지 | 구멍 모서리 0개 | 「확인」 `specifications.md` ("watertight", "cannot be 0 thickness"). Importer 가 거절하는지는 「미확인」이라 경고로만 둔다 |
| 파트·메시 한 변 | 0.001 ~ 2048 스터드. 0.05 미만은 물리가 0.05 로 계산 | 「확인」 `reference/engine/classes/BasePart.yaml` Size |
| EditableImage 크기 | 1024×1024 (기본 512×512) | 「확인」 `EditableImage.yaml`, `AssetService.yaml` |
| 올리는 텍스처 크기 | 1024 초과는 경고, 4096 초과는 오류 | 「확인」 `art/modeling/texture-specifications.md` 가 한 곳은 4096, 다른 곳은 1024 가 최대라고 적는다. 서로 어긋난다 |
| Luau 자료 모듈 길이 | 18만 자 넘으면 경고 | 「미확인」 스크립트 Source 에 20만 자 근처 한도가 있다고 기억한다 |
| 같은 평면에 겹친 면 | 0.001 스터드 안, 0.001 제곱스터드 이상이면 경고 `coplanar` | 우리가 정한 값. 아래 설명 |
| meshkit 색인 | 값 종류마다 65,535개 | 이 패키지의 이진 형식이 u16 을 쓴다 |

### 같은 평면에 겹친 면 (`coplanar`)

두 파트의 면이 같은 평면에서 같은 쪽을 보며 겹치면 어느 쪽이 앞인지 정해지지 않는다. 미리보기에서는 검게 나온다.
게임에서는 깜빡일 수 있다(「미확인」 엔진에서 보지 못했다). `check_kit` 이 어느 파트끼리인지와 넓이를 알려 준다.
한쪽을 0.002 스터드 넘게 밀면 없어진다. 목록이 필요하면 `validate.coplanar_overlaps(kit)` 를 쓴다.

- 세지 않는 것: 마주 보고 맞닿은 면, 불투명한 다른 파트 속에 묻힌 곳, 모델 맨 아래의 바닥 면, 완전히 투명한 파트.
- 못 찾는 것: 굽은 면끼리 겹친 것(같은 축의 원기둥 옆면, 같은 자리의 구).
- 「확인」 견본 가운데 `crate`(모서리 나무끼리)와 `creature`(다리와 발굽)에서 실제로 나온다. 모양은 아직 고치지 않았다.

## partkit 형식 (C) — 다른 도구가 쓰는 사양

JSON 과 Luau 표가 같은 모양이다. `Kit.to_dict()` 가 만들고 `PartKit.build()` 가 읽는다.

```jsonc
{
  "format": "partkit",          // 꼭 이 글자
  "version": 1,
  "name": "hut",
  "units": "studs",
  "boundsMin": [x, y, z],       // 모델 원점 기준 경계 상자
  "boundsMax": [x, y, z],
  "parts": [
    {
      "name": "Core",                         // 파트 이름 (겹쳐도 된다)
      "shape": "Block",                       // Block | Wedge | CornerWedge | Cylinder | Ball
      "size": [sx, sy, sz],                   // 스터드
      "cframe": [x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22],
      "color": [r, g, b],                     // 0~255
      "material": "WoodPlanks",               // Enum.Material 이름. 없으면 Plastic
      "transparency": 0.45,                   // 없으면 0
      "canCollide": false                     // 없으면 true
    }
  ],
  "attachments": [                            // 없어도 된다. 첫 파트(뿌리)에 붙는다
    { "name": "Grip", "cframe": [12개 숫자] }
  ]
}
```

- `cframe` 은 **모델 원점 기준**이고, 숫자 12개의 순서는 `CFrame:GetComponents()` / `CFrame.new(12개)` 와 같다.
  회전 부분은 반드시 뒤집힘 없는 회전이어야 한다(`validate.check_kit` 이 검사한다).
- 도형의 방향 (크기의 가운데가 파트 원점):
  - `Wedge`: 빗면이 위와 -Z 를 본다. 세로 벽은 +Z 쪽. 「확인」 삼각형을 쐐기 둘로 채우는 글의 수식과 맞는다
    (`github.com/EgoMoose/Articles` "3D triangles"). 엔진에서 다시 재 보지는 못했다.
  - `CornerWedge`: 바닥은 사각형, 꼭대기는 한 점 (+X, +Y, -Z) 모서리. **「미확인」** 엔진에서 재 보지 못했다.
    다르면 `PartKit.config.cornerWedgeYaw` 하나로 바로잡는다. 확인하는 법은 `../roblox-runtime/README.md`.
  - `Cylinder`: 축이 X. 길이 = size.X, 지름 = size.Y = size.Z. 「확인」 `reference/engine/enums/PartType.yaml`
  - `Ball`: 지름 = size.X = size.Y = size.Z.
- 첫 파트가 모델의 `PrimaryPart` 가 된다. 모델의 피벗은 자료의 원점이다.
- 파트 수 권장: 모델 하나에 400개 이하(한도가 아니라 권장). 견본은 5~36개다.

### DSL (`parts.Kit`)

```python
k.block(size, pos, rot, color, material, name, transparency, collide)
k.wedge(...)   k.corner(...)                 # 같은 인자
k.cylinder(length, diameter, pos, axis="y")  # axis: 서는 방향
k.ball(diameter, pos)
k.pyramid(base=(x, z), height, pos, yaw)     # 모서리쐐기 4개로 사각뿔. pos 는 바닥 가운데
k.attach(name, pos, rot)                     # 붙임점
k.tri(a, b, c, thickness)                    # 아무 삼각형이나 얇은 판으로 (쐐기 하나나 둘). 점은 (x, y) 나 (x, y, z)
k.strip(p, q, width, thickness, normal)      # 두 점을 잇는 띠. normal: 넓은 면이 볼 방향 (기본 +Z)
k.add(other_kit, pos, rot)                   # 다른 Kit 의 파트를 옮겨 붙이기 (붙임점은 안 옮긴다)
k.ground(); k.scale(s); k.move(offset); k.rotate(rot)
k.lay()                                      # xy 평면에 그린 것을 눕히기: (x, y, z) -> (x, z, -y)
k.side()                                     # xy 평면에 그린 것을 옆으로: (x, y, z) -> (-z, y, x)
k.to_dict(); k.to_mesh(); Kit.from_dict(d)
```

`rot` 은 `(rx, ry, rz)` 도 단위로, `CFrame.Angles(rx, ry, rz)` 와 같다(R = Rx·Ry·Rz).
또는 `orient(up="+z", back="-x")` 처럼 "도형의 위와 뒤가 어디를 보는지"로 줄 수 있다.
3x3 행렬이나 행 순서로 늘어놓은 수 9개(`cframe` 의 뒤 9개와 같은 순서)도 받는다. `add`·`attach`·`rotate` 도 같다. 눕히기 행렬은 `parts.LAY`, `parts.SIDE` 다.
「확인」 시험 `test_euler_matches_cframe_angles`, `test_pyramid_apex_at_centre`

## meshkit / imagekit 형식 (B)

```lua
return {
	format = "meshkit", version = 1, name = "rock", units = "studs",
	triangles = 112,
	boundsMin = { x, y, z }, boundsMax = { x, y, z },
	collision = "Hull",            -- Enum.CollisionFidelity 이름
	bytes = 3061,                  -- 이진 자료의 길이
	encoding = "base64",
	data = "TUtCMQ...",            -- "MKB1" 덩어리
	texture = { format = "imagekit", version = 1, name = ..., width = 16, height = 16, bytes = ..., encoding = "base64", data = "SUtCMQ..." },  -- 없을 수 있다
	fallback = { format = "partkit", ... },   -- (C) 대체물. 없을 수 있다
}
```

이진 덩어리의 바이트 배치는 `export.py` 머리말에 있다. 요점:

- 위치는 경계 상자 안에서 16비트로 줄인다(오차는 변 길이의 1/65535). 노멀은 8비트 3개, 색은 RGBA 8비트, UV 는 16비트.
- 위치·노멀·색·UV 를 각각 "값 목록"으로 모으고, 삼각형이 모서리마다 색인으로 가리킨다. EditableMesh 의 구조(위치는 꼭짓점에,
  노멀·색·UV 는 면 모서리에)와 같다. 「확인」 `EditableMesh.yaml` "Split vertex attributes"
- 그림은 256색 이하면 팔레트 + 연속 길이 압축을 쓴다(더 작을 때만). 아니면 RGBA 그대로.
- UV 원점은 왼쪽 위로 썼다. EditableImage 의 좌표가 왼쪽 위 기준인 것은 「확인」(`EditableImage.yaml`)이지만,
  EditableMesh 의 UV 가 같은 방향인지는 **「미확인」**이다. 엔진에서 위아래가 뒤집혀 보이면 `export.encode_mesh` 에서 v 를 1-v 로 바꾼다.
  팔레트 텍스처는 칸 가운데를 가리키므로 뒤집히면 색이 바뀌어 보인다(바로 알아챌 수 있다).
- Luau 자료 모듈(meshkit·imagekit·partkit) 머리에는 `-- stylua: ignore` 가 한 번 들어간다. `stylua --check` 에 걸리지 않는다. 「확인」 시험 `test_modules_carry_one_stylua_mark`
- 파이썬 인코더와 Luau 디코더가 같은 값을 내는지 시험한다. 「확인」 `../roblox-runtime/tests/run.luau`

## (A) 파일을 올릴 때

- FBX 는 블렌더 내보내기에 `Apply Scalings = FBX Unit Scale`, 앞 -Z, 위 Y 로 맞췄다. 「확인」 `art/modeling/export-requirements.md` 의 권장 설정
- 스튜디오 Importer 의 **File Geometry ⟩ Scale Unit 을 Stud** 로 두면 블렌더 1 단위가 1 스터드가 된다. 「확인」 `art/blender.md`.
  실제로 그렇게 들어오는지는 **「미확인」**(스튜디오가 없다).
- 색은 꼭짓점 색에 있다. `--atlas` 를 주면 작은 팔레트 텍스처(파일에 포함)와 UV 로 바꾼다.
- GLB 를 Importer 가 어떤 축척으로 읽는지는 **「미확인」**.

## 미리보기

- 엔진은 Cycles(CPU), 샘플 12, 잡음 제거 켬. 224픽셀 타일 8장에 약 2~3초. 「확인」 직접 실행
- EEVEE 는 이 환경에서 못 쓴다. 블렌더 5.3 에는 엔진이 EEVEE 와 Cycles 둘인데, EEVEE 는 `libEGL` 이 없어 멈춘다. 「확인」 직접 실행
- 재질은 색·거칠기·금속성·빛남·투명도만 어림한다. 로블록스 재질의 무늬는 그리지 않는다. 실제 게임 모습과 다르다.
- 견본을 만들 때마다 PNG 를 직접 열어 모양을 확인했다(바위·상자·통·침엽수·둥근 나무·검·도끼·오두막·탑·지형·네발짐승).

## 확인하지 못한 것

1. 로블록스 엔진 안에서의 모습 전부. 스튜디오가 없다.
2. CornerWedge 의 꼭대기 방향, EditableMesh UV 의 위아래, MeshPart 의 중심 위치 가정.
3. Importer 로 FBX/GLB/OBJ 를 넣었을 때의 축척과 꼭짓점 색 처리.
4. Luau 자료 모듈의 길이 한도.

## 바깥 자료와 라이선스

저장소에 넣은 바깥 자료는 없다. 모든 모델은 이 코드가 만든다. 쓰는 도구: Blender(bpy, GPL), numpy, scipy, trimesh, Pillow.
