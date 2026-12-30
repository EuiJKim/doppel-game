# roblox-runtime — AssetKit (Luau 공용 라이브러리)

`../mesh/` 가 만든 자료를 게임 안에서 인스턴스로 바꾼다. Rojo 로 게임에 넣어 쓴다.

| 모듈 | 받는 자료 | 만드는 것 | 필요한 권한 |
|---|---|---|---|
| `PartKit` | `partkit` (C) | 기본 파트로 조립한 `Model` | 없음. 서버·클라이언트 어디서든 |
| `MeshKit` | `meshkit` (B) | `EditableMesh` → `MeshPart`. 실패하면 조용히 `PartKit` 대체물 | 아래 조건 |
| `ImageKit` | `imagekit` | `EditableImage`. 실패하면 단색으로 대신 | 아래 조건 |
| `Codec`, `Xform` | - | 자료 풀기, 좌표 계산 (순수 Luau) | 없음 |

근거 표시: 「확인」은 문서나 직접 실행으로 본 것, 「미확인」은 기억이나 추정이다.
문서 출처는 `Roblox/creator-docs` 저장소(main, 2026-12-30)의 `content/en-us/reference/engine/` 아래 파일이다.

## 게임에 넣기

게임의 `default.project.json` 에 두 줄을 더한다(경로는 게임 폴더 기준으로 고친다).

```json
"ReplicatedStorage": {
	"AssetKit": { "$path": "../../asset-studio/roblox-runtime/src" },
	"Assets": { "$path": "assets" }
}
```

`assets/` 에는 `mesh` 도구가 만든 `*Parts.luau`, `*Mesh.luau` 를 넣는다.

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetKit = require(ReplicatedStorage.AssetKit)

-- (C) 파트 조합: 어디서든 된다
local crate = AssetKit.PartKit.build(require(ReplicatedStorage.Assets.CrateParts), {
	cframe = CFrame.new(0, 0, -20), -- 자료의 원점(바닥 가운데)이 놓일 곳
	anchored = true,
	parent = workspace,
})
crate:PivotTo(CFrame.new(10, 0, -20)) -- 피벗이 자료의 원점이다

-- (B) 메시: 클라이언트(LocalScript)에서. 안 되면 자동으로 파트 조합이 나온다
local thing, kind = AssetKit.MeshKit.build(require(ReplicatedStorage.Assets.RockMesh), {
	cframe = CFrame.new(0, 0, -30),
	parent = workspace,
})
print(kind) -- "mesh" | "parts" | "none"
```

견본 장소: `rojo build example.project.json -o out/AssetKitDemo.rbxl` 을 스튜디오에서 열면,
서버가 파트 조합 11종을 한 줄로, 클라이언트가 메시 11종을 둘째 줄로 세운다. 「확인」 빌드는 된다. 「미확인」 스튜디오에서 열어 보지 못했다.

## EditableMesh / EditableImage 를 쓸 수 있는 조건 (B)

| 조건 | 내용 | 근거 |
|---|---|---|
| 게임 설정 | **게시된 게임에서는 기본으로 실패한다.** Creator Dashboard ⟩ 게임 ⟩ Configure ⟩ Settings 의 "Enable Mesh / Image APIs", 또는 스튜디오 Experience Settings ⟩ Security ⟩ "Allow Mesh / Image APIs" 를 켜야 한다. 켜기 전에 이용 약관을 읽으라고 적혀 있다 | 「확인」 `classes/EditableMesh.yaml`, `classes/EditableImage.yaml` "Enabling for published…" |
| 에셋 권한 | 주인·공유 조건은 **기존 에셋을 불러오는** `CreateEditableMeshAsync` / `CreateEditableImageAsync` 에 붙는다. 우리는 빈 것(`CreateEditableMesh()` / `CreateEditableImage()`)에 자료를 채우므로 불러올 에셋이 없다 | 「확인」 같은 문서 "Permissions". 빈 것에는 이 조건이 걸리지 않는다는 해석은 문서 문장에서 읽은 것이다 |
| 클라이언트 전용인가 | API 자체는 서버에서도 부를 수 있다(보안 등급 None). 하지만 **`Content.fromObject` 로 붙인 EditableMesh/EditableImage 는 서버에서 클라이언트로 복제되지 않고**, 청록·자홍 체크무늬로 보인다. 문서가 "서버에서 복제될 인스턴스에 쓰지 말라"고 한다. 그러니 **보이려면 클라이언트에서 만들어야 한다** | 「확인」 `datatypes/Content.yaml` Warning, `classes/AssetService.yaml`(CreateSurfaceAppearanceAsync), API-Dump.json |
| 메모리 | 클라이언트에 기기별 엄격한 예산이 있다. 서버·스튜디오·플러그인은 제한 없음. 예산이 차면 `CreateEditableMesh` / `CreateEditableImage` 가 **`nil`** 을 돌려준다. 숫자는 문서에 없다 | 「확인」 `EditableMesh.yaml` "Memory limits", `AssetService.yaml` |
| 메모리 아끼기 | EditableMesh 하나를 여러 MeshPart 가 같이 가리키게 한다(`MeshKit` 이 자료마다 하나만 만든다). 더 바꾸지 않을 메시는 `AssetService:CreateDataModelContentAsync` 로 Opaque 콘텐츠로 바꾸면 예산을 크게 아낀다(`MeshKit` 은 아직 하지 않는다) | 「확인」 같은 문서 |
| 고정 크기 | 빈 EditableMesh 는 늘 `FixedSize = false` (꼭짓점을 더할 수 있다). 기존 에셋에서 만든 것은 기본이 고정 크기다 | 「확인」 `AssetService.yaml` CreateEditableMesh, `EditableMesh.yaml` "Fixed-size meshes" |
| 삼각형 한도 | 꼭짓점 60,000, 삼각형 20,000. 사각면은 삼각형 2개로 센다. 넘으면 오류 | 「확인」 `EditableMesh.yaml` "Limitations" |
| 그림 한도 | 1024×1024 까지, 기본 512×512. 화면에 보이는 EditableImage 는 **프레임당 한 장만** 갱신된다 | 「확인」 `EditableImage.yaml` |
| 기다림 | `CreateMeshPartAsync` 는 기다린다(Yields). 실패하면 오류를 던진다. 그래서 `MeshKit.build` 도 기다릴 수 있다 | 「확인」 `AssetService.yaml` |
| 저장 | 장소를 Open Cloud 로 게시해도 EditableMesh/EditableImage 는 갱신되지 않는다. 실행 중에 만든 것은 그 실행 동안만 있다 | 다른 조사 문서 `knowledge/platform/asset-ingest.md` 에서 읽음. 직접 확인하지 않음 |

정리: (B)는 **설정을 켠 게임의 클라이언트에서, 메모리가 허락할 때만** 된다. 켜는 화면에 나이·인증 조건이 있는지는 「미확인」.
그래서 기본은 (C)다. `MeshKit` 은 다음 순서로 판단한다.

1. `forceFallback` 이거나 이미 한 번 엔진이 거절했다 → 대체물.
2. 서버에서 불렀다(`allowServer` 없음) → 대체물. 엔진을 건드리지 않는다.
3. 자료가 깨졌거나 한도를 넘는다 → 그 자료만 대체물.
4. `CreateEditableMesh` 가 오류 또는 `nil` → 대체물. 그 뒤로는 다시 시도하지 않는다(`MeshKit.reset()` 으로 풀 수 있다).
5. 대체물도 없으면 `nil, "none"`.

까닭은 `MeshKit.lastError` 와 `onFallback(reason)` 으로 알 수 있다. 오류를 던지지 않는다.

## PartKit

```lua
PartKit.build(data, {
	cframe = CFrame,        -- 모델 원점이 놓일 곳 (기본: 원점)
	scale = 1,              -- 전체 배율
	anchored = true,        -- 기본 true
	weld = nil,             -- 기본: anchored 가 아니면 뿌리 파트에 WeldConstraint
	canCollide = nil,       -- 주면 모든 파트에 덮어쓴다 (자료의 canCollide 대신)
	castShadow = nil, massless = nil, collisionGroup = nil,
	name = nil, parent = nil,
	pool = false,           -- true 면 release() 로 돌려받은 파트를 다시 쓴다
}) --> Model

PartKit.plan(data, scale)   --> 만들 파트 목록 (순수 계산, 엔진을 부르지 않는다)
PartKit.validate(data)      --> true 또는 false, 까닭
PartKit.release(model)      -- 해체해서 파트를 창고에 넣는다
PartKit.stamper(data, opts) --> function(cframe, parent) : 한 번 조립하고 Clone 으로 찍어 낸다
PartKit.config.cornerWedgeYaw = 0
```

- 첫 파트가 `PrimaryPart`. `PivotOffset` 을 맞춰 두어 `model:PivotTo(cf)` 가 자료의 원점을 `cf` 로 옮긴다.
- 표면은 모두 `Smooth`. 붙임점(`attachments`)은 뿌리 파트 아래 `Attachment` 로 생긴다.
- 자료 형식은 `../mesh/README.md` 의 "partkit 형식" 을 본다.

### CornerWedge 방향 확인하기 (스튜디오에서 한 번)

자료는 CornerWedgePart 의 꼭대기가 (+X, +Y, -Z) 모서리 위라고 본다. **「미확인」** 이다. 스튜디오 명령 줄에서:

```lua
local p = Instance.new("CornerWedgePart"); p.Size = Vector3.new(4, 4, 4); p.Anchored = true; p.CFrame = CFrame.new(0, 10, 0); p.Parent = workspace
for _, s in { {1, -1}, {-1, -1}, {-1, 1}, {1, 1} } do
	local hit = workspace:Raycast(Vector3.new(s[1] * 1.9, 20, s[2] * 1.9), Vector3.new(0, -20, 0))
	print(s[1], s[2], hit and hit.Position.Y)   -- Y 가 가장 높은(12 에 가까운) 줄이 꼭대기 모서리
end
```

꼭대기가 `(1, -1)` 이면 그대로 둔다. `(-1, -1)` 이면 `PartKit.config.cornerWedgeYaw = 90`, `(-1, 1)` 이면 180, `(1, 1)` 이면 270.
이 보정이 꼭대기를 같은 자리에 놓는다는 것은 시험으로 확인했다(계산만). 견본 중 `pine`, `rock`, `tower` 가 CornerWedge 를 쓴다.

## MeshKit, ImageKit

```lua
MeshKit.build(data, {
	cframe, scale, anchored, canCollide, material, color, doubleSided, castShadow, collisionGroup, name, parent,
	forceFallback = false, allowServer = false, onFallback = function(reason) end, pool = false,
}) --> (MeshPart, "mesh") | (Model, "parts") | (nil, "none")
MeshKit.decode(data)    --> 숫자 배열 (순수 계산)
MeshKit.unload(data)    -- 자료에 묶인 EditableMesh 를 놓아 준다
MeshKit.reset()         -- 실패 뒤 다시 시도하게 한다
MeshKit.enabled = true  -- false 면 늘 대체물

ImageKit.create(data)                   --> EditableImage 또는 nil
ImageKit.apply(target, data, fallback)  --> true(그림을 입힘) 또는 false(단색으로 대신함)
ImageKit.decode(data)                   --> width, height, buffer (RGBA)
ImageKit.averageColor(data)             --> r, g, b (0~255)
```

- `apply` 의 `target`: `MeshPart`(TextureContent), `ImageLabel`·`ImageButton`(ImageContent), `Decal`·`Texture`(TextureContent). 속성 이름은 「확인」 API-Dump.json
- 꼭짓점을 `AddVertex` / `AddNormal` / `AddColor` / `AddUV` / `AddTriangle` / `SetFace…` 로 하나씩 넣는다.
  `BatchAdd` 가 더 빠르다고 문서에 있지만 쓰지 않았다(새 함수라 모든 클라이언트에 있는지 「미확인」). 견본 크기(삼각형 900개 이하)에서는 문제없을 것으로 본다.
- MeshPart 의 중심이 메시 경계 상자의 가운데라고 보고 자리를 잡는다. **「미확인」**. 어긋나 보이면 `MeshKit.luau` 의 `buildMeshPart` 를 고친다.
- 꼭짓점 색이 MeshPart 에 그대로 보이는지도 엔진에서 확인하지 못했다. **「미확인」**

## 검사와 시험

```bash
bash check.sh          # stylua, selene, lune 시험, rojo 빌드
lune run tests/run.luau
../.venv/bin/python tests/make_fixtures.py   # (asset-studio 에서) 시험용 견본 자료 다시 만들기
```

Lune 시험 30개가 보는 것:

- **순수 계산**: base64 풀기, `MKB1`/`IKB1` 풀기가 파이썬 쪽 결과와 같은지, 깨진 자료를 거르는지, 좌표 곱셈·역변환·Y 회전,
  조립 계획(파트 수, 경계 상자가 파이썬 계산과 같은지, 배율, CornerWedge 보정), 견본 22개 자료가 모두 읽히는지.
- **흉내 엔진**(`tests/MockEngine.luau`) 위에서: 조립·용접·피벗·붙임점·창고 재사용·복제, MeshKit 의 성공 경로와 네 가지 대체 경로, ImageKit 의 대체.

흉내 엔진은 진짜 엔진이 아니다. "어떤 순서로 무엇을 부르는지"만 본다. **실제 엔진 호출부는 시험하지 못했다.**
타입 검사(luau-analyze)도 돌리지 않았다. selene 은 Roblox 표준 목록 대신 전역 이름만 적은 `rbx.yml` 을 쓴다.

## 파일

```
src/            init.luau(AssetKit), PartKit, MeshKit, ImageKit, Codec, Xform, Engine
tests/          run.luau, MockEngine.luau, make_fixtures.py, fixtures/
example/        견본 장소용 스크립트 두 개
default.project.json   라이브러리만 (rbxm 으로 빌드)
example.project.json   견본 장소
check.sh, selene.toml, rbx.yml, stylua.toml
```

`require` 는 로블록스에서는 `script.Parent.X`, Lune 에서는 `"./X"` 로 갈라 쓴다(`if script then … else …`).
