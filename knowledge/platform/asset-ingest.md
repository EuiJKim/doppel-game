# 에셋 반입 경로

스튜디오 밖에서 만든 이미지, 메시, 소리, 애니메이션을 게임에 넣는 길을 모두 비교한다.

- 조사일: 2026-12-30. 자료: `Roblox/creator-docs` main 가지, 로블록스 API 덤프(`API-Dump.json`).
- 출처 표기: `D:경로` = creator-docs 의 `content/en-us/경로`. `API` = API 덤프에서 멤버와 보안 등급을 대조함. `실행` = 이 환경에서 직접 돌려 봄.
- 「확인」은 문서·덤프에 적혀 있다는 뜻이다. **실제 엔진에서 돌려 본 것은 없다.** 스튜디오가 이 환경에 없다.
- 「추론」은 확인된 사실을 이어 붙인 결론이다. 시험 전에는 믿지 않는다.

## 1. 한눈에 비교

| 종류 | (a) Open Cloud 업로드 | (b) 스튜디오 손 업로드 | (c) 올리지 않고 실행 중 생성 | (e) 파일에 바로 넣기 |
| --- | --- | --- | --- | --- |
| 이미지 | 됨 (`Image`) | 됨 | 됨 (`EditableImage`, 최대 1024×1024) | 픽셀은 안 됨. ID 만 |
| 3D 메시 | `Model` 로 됨 (fbx/gltf/glb). `Mesh` 로는 사실상 안 됨 | 됨 (Importer) | 됨 (`EditableMesh`, 최대 2만 삼각형) | 모양은 안 됨. ID 만 |
| PBR 재질 | 이미지로 올린 뒤 ID 연결 | 됨 | 됨 (`CreateSurfaceAppearanceAsync`) | 속성은 써짐. 게시할 때 함정 있음(6장) |
| 소리 | 됨 (`Audio`) | 됨 | **안 됨** (파일을 소리로 바꾸는 API 를 찾지 못함) | ID 만 |
| 애니메이션 | 됨 (`Animation`, rbxm). 외부에서 만든 rbxm 은 보장 없음 | 됨 | 클립 등록은 **스튜디오 시험용만**. 관절을 스크립트로 직접 움직이는 것은 됨 | 데이터는 써짐. 재생에는 업로드 필요 |
| 파트·CSG 모형 | `Model` (rbxm) | 됨 | 됨 | 파트는 됨. CSG 결과는 6장 |

## 2. (a) Open Cloud 로 올리기

### 2.1 엔드포인트

기본 주소는 `https://apis.roblox.com`. 머리말은 `x-api-key`. 「확인」 `D:cloud/guides/usage-assets.md`, `D:reference/cloud/openapi.json`

| 일 | 요청 | 필요한 권한(scope) | 속도 제한 (키 소유자당, 분당) |
| --- | --- | --- | --- |
| 새로 올리기 | `POST /assets/v1/assets` | `asset:write` (아래 주의) | 120 |
| 고치기 | `PATCH /assets/v1/assets/{assetId}` | 에셋은 `asset:write` | 120 |
| 결과 확인 | `GET /assets/v1/operations/{operationId}` | 에셋은 `asset:write` (아래 주의) | 300 |
| 정보 읽기 | `GET /assets/v1/assets/{assetId}` | `asset:read` | 600 |
| 되돌리기 | `POST /assets/v1/assets/{assetId}/versions:rollback` | `asset:write` | 100 |
| 보관 | `POST /assets/v1/assets/{assetId}:archive` | `asset:write` | 100 |
| 다른 게임에 사용권 주기 | `PATCH /asset-permissions-api/v1/assets/permissions` (한 번에 50개까지) | `asset-permissions:write` | 100 |
| 장소 파일 게시 | `PATCH /assets/v1/assets/{placeId}` (`assetType: Place`, `published: true`) | `universe:publish` | 120 |

- 권한 주의: `openapi.json` 은 새로 올리기에 `asset:write` 만 적는다. `D:reference/cloud/assets/v1.json` 은 `asset:read` 와 `asset:write` 를 둘 다 적고, 결과 확인에는 `asset:read` 를 적는다. **키에 둘 다 주면 안전하다.**
- 키 만들기: Creator Dashboard 의 API Keys 에서 **assets** 를 더하고 **Read, Write** 를 켠다. 「확인」 `D:cloud/guides/usage-assets.md`
- 그룹 소유로 올리려면 키 주인이 그룹에서 그 권한을 가져야 한다. 자동화 전용 계정을 따로 만들라고 권한다. 「확인」 `D:cloud/auth/api-keys.md`
- `universe:publish` 는 **개인 소유 키만** 받을 수 있다. 그룹 소유 키는 안 된다. 「확인」 `D:cloud/guides/usage-place-publishing.md`
- 속도 제한은 한 소유자의 모든 키를 합쳐서 센다. 429 가 오면 `retry-after` 를 보고, 없으면 간격을 늘려 다시 한다. 「확인」 `D:cloud/reference/rate-limits.md`
- 이 API 는 아직 BETA 표시다. 「확인」 `openapi.json`

### 2.2 요청 모양

`multipart/form-data` 이고 부분은 두 개다. 「확인」

- `request`: JSON. `assetType`, `displayName`, `description`(1000자까지), `creationContext.creator.userId` 또는 `groupId`.
- `fileContent`: 파일. `type=` 으로 내용 종류를 적는다.

추가로 쓸 만한 필드:

- `creationContext.expectedPrice`: 예상 업로드 비용(로벅스). 실제 값이 더 크면 400 으로 멈춘다. 뜻밖의 지출을 막는 데 쓴다.
- `creationContext.assetPrivacy`: 지원하는 종류에 한해 공개 범위를 정한다. 예: `OpenUse`.

응답은 `{ "path": "operations/{id}" }` 다. `done: true` 가 될 때까지 묻는다. 성공하면 `response.assetId` 와 `moderationResult.moderationState`(`Reviewing`, `Rejected`, `Approved`)가 온다.

### 2.3 올릴 수 있는 종류

한 번에 하나, 파일은 20 MB 까지. 「확인」 `D:cloud/guides/usage-assets.md`

| `assetType` | 형식 | 내용 종류 | 메모 |
| --- | --- | --- | --- |
| `Image` | png, jpeg, bmp, tga | `image/png` 등 | 8000×8000 픽셀보다 작아야 함. 내용 고치기 안 됨 |
| `Decal` | 위와 같음 | 위와 같음 | 이미지 에셋이 따로 하나 더 생긴다. 스크립트에는 그 이미지 ID 가 필요하다. **`Image` 로 올려라** |
| `Model` | fbx, gltf, glb, rbxm, rbxmx | `model/fbx`, `model/gltf+json`, `model/gltf-binary`, `model/x-rbxm` | `MeshPart` 가 든 `Model` 이 됨. 패키지로 올라감 |
| `Mesh` | 로블록스 전용 | `model/x-file-mesh-data` | Asset delivery API 로 내려받은 내용만 받는다. **직접 만든 메시는 이 길로 못 올린다** |
| `Animation` | rbxm, rbxmx | `model/x-rbxm` | 스튜디오 밖에서 편집한 파일은 "안 올라가거나 작동하지 않을 수 있음" |
| `Audio` | mp3, ogg, wav, flac | `audio/mpeg` 등 | 7분까지. 내용 고치기 안 됨 |
| `Video` | mp4, mov | `video/mp4`, `video/mov` | 5분, 4096×2160, 3.75 GB 까지. 하루 20개. 개당 2,000 로벅스(`D:ui/video-frames.md`) |

내용 고치기(새 버전):

- 안내 문서는 "지금은 `.fbx` 만"이라 하고, `openapi.json` 은 "`Model` 과 `Place`"라 한다. 둘 다 맞는 안전한 길은 **`Model` 을 fbx 로 고치는 것**이다. glb 로 고치기는 미확인.
- 이미지와 소리는 늘 새 ID 가 나온다. 이름→ID 목록 파일이 꼭 필요하다.

### 2.4 심사와 사용권

- 사람과 자동 심사를 함께 한다. 보통 올린 뒤 몇 시간 안에 끝난다. 통과 전에는 게임 이용자에게 보이지 않는다. 「확인」 `D:projects/assets/index.md`
- 악의적으로 어기면 게임이나 계정이 정지될 수 있다. 「확인」 같은 문서
- `Image`, `Decal`, `Mesh` 는 기본이 Open Use(누구나 사용)다. Asset Privacy 를 켜면 새 에셋이 Restricted 로 시작한다. Open Use 로 바꾸면 되돌릴 수 없다. 「확인」 `D:projects/assets/privacy.md`
- 소리·동영상은 별도 규칙이다. 같은 주인의 게임에서는 자기 에셋을 쓸 수 있다. **게임과 에셋의 주인을 같게 하라.** 「확인」 같은 문서

### 2.5 스튜디오 없이 메시 ID 를 얻는 길: Luau 실행 작업

Open Cloud 는 로블록스 서버에서 Luau 를 돌려 준다. 파이프라인에 가장 쓸모 있는 부분이다.

- `POST /cloud/v2/universes/{universe}/places/{place}/luau-execution-session-tasks`, 권한 `universe.place.luau-execution-session:write`. 분당 5번. 장소당 끝나지 않은 작업은 10개까지. 실행 5분, 스크립트 4 MB, 반환값 4 MB. 「확인」 `openapi.json`
- 이진 입력: `POST /cloud/v2/universes/{universe}/luau-execution-session-task-binary-inputs`. 100 MiB 까지, 만든 뒤 15분 유효. 스크립트에서 `({...})[1].BinaryInput` 이라는 `buffer` 로 받는다. 「확인」 같은 파일
- 이 안에서 부를 수 있는 것 「확인」 `D:reference/engine/classes/AssetService.yaml`, `API`
  - `AssetService:CreateAssetAsync(object, assetType, params)`: `EditableMesh`→`Mesh`, `EditableImage`→`Image`, 인스턴스→`Model`. `CreatorId` 가 꼭 필요하다. 결과로 `Enum.CreateAssetResult` 와 에셋 ID 를 준다. 문서는 새 코드에 아래 함수를 권한다.
  - `AssetService:CreatePlatformContentAsync(...)`: 위의 새 판이다. `AnimationClip`→`Animation` 도 된다. 한 번에 20 MiB 미만. **다만 문서 글귀("Once ... is released")로 보아 아직 정식 배포 전일 수 있다.** 게임 안에서는 못 부른다(`UnsupportedContext`).
  - `SerializationService:DeserializeInstancesAsync(buffer)`: rbxm 을 인스턴스로 푼다. 외부 도구가 만든 rbxm 은 보장하지 않는다.
- 작업 안에서도 `EditableMesh`/`EditableImage` 를 만들려면 4.1 의 스위치를 켜야 한다. 「확인」 같은 문서
- 이 업로드에 Luau 실행 권한 말고 `asset:write` 도 필요한지: **찾지 못함.** 문서는 "작업 자신의 자격으로 올린다"고만 한다.

따라서 메시 ID 를 얻는 길은 두 가지다. 「추론」

1. glb/fbx 를 `Model` 로 올린다 → 작업에서 `AssetService:LoadAssetAsync(modelId)` 로 읽는다 → 안의 `MeshPart.MeshId` 를 돌려받는다.
2. 메시 데이터를 이진 입력으로 넣는다 → `EditableMesh` 를 만든다 → `CreateAssetAsync(..., Enum.AssetType.Mesh)` 로 ID 를 받는다.

## 3. (b) 스튜디오에서 손으로 올리기

「확인」 `D:studio/importer.md`, `D:parts/meshes.md`, `D:projects/assets/manager.md`

- **Importer** (File ⟩ Import): fbx, gltf(glb), obj. 재질, PBR, 뼈대, 스키닝, 애니메이션, 버텍스 색을 읽는다. 미리보기와 오류 검사가 있다. 여러 파일을 줄 세워 한꺼번에 넣을 수 있다.
  - 애니메이션은 파일당 트랙 하나뿐이다. 여러 동작은 파일을 나눈다. `D:art/modeling/specifications.md`
  - `Upload to Roblox` 는 기본으로 켜져 있다. 끄면 모델이 내 목록(Toolbox, Asset Manager)에 남지 않는다. 안의 메시·이미지가 ID 를 받는지는 문서에 없다.
  - 이름이 `_Att` 로 끝나면 `Attachment` 가 된다. `_InnerCage`, `_OuterCage` 는 옷 감싸기용으로 바뀐다. 보통 메시에는 이 이름을 피한다.
  - glb 는 fbx 보다 `Model` 이 한 겹 더 생기고, 프리미티브마다 `MeshPart` 가 하나씩 생긴다.
  - 중복 메시를 합쳐 주지 않는다. 맵 전체를 한 번에 넣으면 같은 모양도 ID 가 갈린다. `D:performance-optimization/improve.md`
- **Asset Manager**: 이미지, 소리, 단순 메시를 여러 개 한꺼번에. 뼈대·애니메이션은 안 된다.
- **Studio MCP 서버**: 스튜디오가 켜진 컴퓨터에서는 `open_cloud_invoke` 도구로 **API 키 없이** Open Cloud 를 부를 수 있다. `files` 로 허락된 폴더의 파일을 올린다. 게시된 게임의 장소가 열려 있어야 한다. 「확인」 `D:studio/mcp-open-cloud.md`

### Blender 에서 내보낼 때

「확인」 `D:art/modeling/export-requirements.md`, `D:art/modeling/specifications.md`

- FBX: Path Mode `Copy` + Embed Textures, Apply Scalings `FBX Unit Scale`, Add Leaf Bones 끔, 애니메이션이 없으면 Bake Animation 끔.
- 메시마다 재질 하나, UV 한 벌, UV 는 0~1 안. 버텍스당 뼈 4개까지. 뿌리 뼈에는 가중치를 주지 않는다. 구멍 없는 닫힌 모양.
- 노멀맵은 OpenGL 방식 탄젠트 공간만. `D:art/modeling/texture-specifications.md`

## 4. (c) 올리지 않고 실행 중에 만들기

### 4.1 게시된 게임에서 쓰려면

| 조건 | 내용 | 근거 |
| --- | --- | --- |
| 스위치 | 게시된 게임에서는 **기본으로 실패한다.** Creator Dashboard ⟩ 게임 ⟩ Configure ⟩ Settings 의 **Enable Mesh / Image APIs** 를 켠다. 스튜디오에서는 Experience Settings ⟩ Security ⟩ **Allow Mesh / Image APIs** | 「확인」 `D:reference/engine/classes/EditableMesh.yaml`, `EditableImage.yaml` |
| 본인 인증 | 지금 문서에는 이 스위치에 본인 인증이나 나이 조건이 **적혀 있지 않다.** 예전에는 13세 이상·신분 인증이 필요했던 것으로 기억한다. 켜는 화면에서 직접 봐야 한다 | 「미확인」 |
| 남의 에셋 | 기존 에셋을 `Create...Async` 로 불러오려면 게임 주인(또는 스튜디오 사용자, 클라이언트라면 그 이용자)이 가졌거나 공유받은 것이어야 한다. 빈 것에서 시작하면 상관없다 | 「확인」 같은 문서 |
| 메모리 | **클라이언트에만** 엄격한 예산이 있다. 서버, 스튜디오, 플러그인은 제한 없음. 예산이 차면 `CreateEditableMesh`/`CreateEditableImage` 가 `nil` 을 준다 | 「확인」 같은 문서, `AssetService.yaml` |
| 예산 숫자 | 몇 MB 인지 **찾지 못함.** "기기마다 다르다"고만 한다 | - |
| 복제 | `Content.fromObject(...)` 로 붙인 것은 **서버에서 클라이언트로 복제되지 않는다.** 청록·자홍 체크무늬로 보인다. 서버에서 만들어 바로 붙이지 말 것 | 「확인」 `D:reference/engine/datatypes/Content.yaml` |
| 스크립트 능력 | 모래상자(Sandboxed) 안에서 쓰면 `DynamicGeneration`(편집), `AssetRead`(불러오기), `Basic`(파트 만들기) 능력이 필요하다. 보안 등급 자체는 일반 스크립트에서 부를 수 있다 | 「확인」 `API` |

### 4.2 메시

1. `AssetService:CreateEditableMesh()` 로 빈 메시를 만든다. (양보하지 않음)
2. `EditableMesh:BatchAdd(Enum.MeshAttribute.Vertex | Normal | UV | Color | Face, 배열)` 로 한꺼번에 넣는다. 하나씩 넣는 것보다 훨씬 빠르다고 적혀 있다. 면마다 다른 값은 `BatchSetFaceAttributes` 로 준다.
3. `AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = ..., RenderFidelity = ..., FluidFidelity = ... })` 로 `MeshPart` 를 받는다.
4. 다른 `MeshPart` 에 씌우려면 `MeshPart:ApplyMesh(새것)`.

꼭 알 것 「확인」 `EditableMesh.yaml`, `MeshPart.yaml`, `API`

- 한도는 버텍스 60,000, 삼각형 20,000. 사각면은 삼각형 2개로 센다. 넘으면 오류다.
- 앞면은 반시계 방향이다. 뒤집히면 `MeshPart.DoubleSided = true` 로 임시 확인한다.
- `MeshPart.MeshId`/`MeshContent` 는 스크립트로 못 쓴다. 그래서 위의 함수를 쓴다.
- 기존 메시에서 만든 것은 기본이 `FixedSize = true` 라 면을 더하거나 뺄 수 없다.
- 뼈도 넣을 수 있다: `AddBone{Name, ParentId, CFrame}`, `SetVertexBones`, `SetVertexBoneWeights`. 버텍스당 4개까지. 이렇게 만든 뼈가 `MeshPart` 아래 `Bone` 인스턴스로 저절로 생기는지는 **찾지 못함.** 스튜디오에서 시험해야 한다.
- `SpecialMesh`(`FileMesh`)의 `MeshContent` 는 일반 스크립트로 쓸 수 있고 `EditableMesh` 를 받는다. 충돌이 필요 없는 장식에 쓸 수 있다.

### 4.3 이미지

1. `AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })`. 최대 1024×1024, 기본 512×512.
2. `EditableImage:WritePixelsBuffer(position, size, buffer)`. 버퍼는 픽셀당 4바이트(R, G, B, **알파**), 길이는 `w*h*4`. 투명도가 아니라 알파다.
3. 붙이기: `MeshPart.TextureContent`, `ImageLabel.ImageContent`, `Decal.TextureContent` 등에 `Content.fromObject(image)`.

- **화면에 보이는 `EditableImage` 는 프레임당 하나만 갱신된다.** 셋을 바꾸면 세 프레임이 걸린다. 「확인」 `EditableImage.yaml`
- PBR: `AssetService:CreateSurfaceAppearanceAsync({ ColorMap, NormalMap, MetalnessMap, RoughnessMap, EmissiveMask })`. 만든 뒤에는 맵을 바꿀 수 없다. 「확인」 `AssetService.yaml`
- `SurfaceAppearance.*Content` 와 `MaterialVariant` 의 맵은 쓰기 등급이 `PluginSecurity` 다. **게임 스크립트로는 `MaterialVariant` 에 맵을 못 넣는다.** 「확인」 `API`
- 벽 그림: `CreateDecalAsync({ TextureContent, NormalMapContent, ... })`, 이미 올린 이미지 여러 장을 겹치는 `ComposeDecalAsync`(8겹까지).

### 4.4 복제되는 새 길: `CreateDataModelContentAsync`

`local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(meshOrImage))`

- 결과는 `Enum.ContentSourceType.Opaque` 인 `Content` 다. 편집본은 `:Destroy()` 해서 메모리를 돌려준다. 다시 고치려면 `CreateEditableMeshAsync(content)` 로 되돌린다. 「확인」 `AssetService.yaml`, `EditableMesh.yaml`
- 그 세션 동안만 산다. 서버 저장 예산이 있고, 차면 `StorageLimitExceeded` 가 온다. 「확인」 `AssetService.yaml`
- **클라이언트로 복제되고, 서버 디스크 한도는 200 MB, 에셋 심사를 거치지 않는다**(내용의 책임은 제작자에게 있다). 근거는 로블록스 직원 발표의 자막뿐이다. 2026-03-31 당시 **스튜디오 베타**라고 했다. 지금 정식인지는 **찾지 못함.** 「부분 확인」 `D:videos/assistant-mcp-server-and-more-roblox-staff-q-a.md`

정식이라면 "서버가 한 번 만들고 모두가 본다"가 된다. 아니면 클라이언트마다 직접 만들어야 한다. **설계는 두 방식을 스위치로 바꿀 수 있게 하라.**

### 4.5 데이터는 어디에 두나

메시·이미지 원본을 코드 안에 압축해 넣고 실행 중에 푼다. 「추론」

- 풀기: `EncodingService:Base64Decode(buffer)` → `EncodingService:DecompressBuffer(buffer, Enum.CompressionAlgorithm.Zstd)`. 일반 스크립트에서 부를 수 있다. 「확인」 `API`
- 크기 감각: 버텍스 10,082개, 삼각형 20,160개인 울퉁불퉁한 공을 16비트로 줄여 담으니 252,026바이트였다. zstd 로 156,814, base64 로 209,088자였다. 이미지는 압축이 더 필요하므로 작은 도트나 색판이 어울린다. 「실행」 (노이즈가 섞인 견본 하나의 값이다)
- 그러므로 큰 메시는 여러 모듈로 나눠야 할 수 있다. 문자열 한도는 [limits.md](limits.md) 5장을 보라.
- 외부 서버에서 `HttpService` 로 받아 만들 수도 있지만, 심사를 건너뛰는 꼴이 되고 서버가 죽으면 게임이 깨진다. 권하지 않는다.

### 4.6 애니메이션

- `AnimationClipProvider:RegisterAnimationClip` 의 ID 는 **스튜디오 밖에서는 못 쓴다.** 게시된 게임에는 업로드한 ID 가 필요하다. 「확인」 `D:reference/engine/classes/AnimationClipProvider.yaml`
- 업로드 없이 하는 길: 키프레임을 Luau 표로 두고 관절의 `Transform`(`Motor6D`, `AnimationConstraint`, `Bone`)을 매 프레임 쓴다. `Transform` 은 복제되지 않는다. **각 클라이언트가 계산해야 한다.** 「확인」 `API` / 재생기를 만드는 일은 우리 몫
- 새 물리 방식에서는 `RunService:BindToSimulation()` 안에서 쓴다(`Workspace.UseFixedSimulation` 필요). `Animator` 가 함께 돌면 `EvaluationThrottled` 일 때는 건너뛴다. 「확인」 `D:animation/procedural-animation.md`

### 4.7 엔진 안의 생성 기능

`GenerationService:GenerateModelAsync(inputs, schema, options)` 는 글로 여러 부품짜리 모델을 만든다. 실행 중에 부를 수 있고 모두에게 복제된다. 분당 한도가 있다고만 하고 숫자는 **찾지 못함.** 「확인」 `D:parts/model-generation.md`, `D:reference/engine/classes/GenerationService.yaml`

## 5. (d) 파트·CSG·SpecialMesh 로 조립

업로드, 스위치, 심사가 모두 필요 없는 길이다.

- 기본 파트 + 기본 재질. 기본 재질은 직접 만든 텍스처보다 메모리를 훨씬 적게 쓴다. 「확인」 `D:performance-optimization/design.md`
- CSG: `GeometryService:UnionAsync`, `SubtractAsync`, `IntersectAsync`, `SweepPartAsync`, `FragmentAsync`. 게임 안에서 부를 수 있다. 결과가 삼각형 2만 개를 넘으면 2만으로 줄인다. 클라이언트에서 부르면 그 클라이언트가 만든 물체에만 되고 복제되지 않는다. 「확인」 `D:parts/solid-modeling.md`, `API`
- `GeometryService:NegateAsync`, `SeparateAsync` 는 플러그인·Open Cloud 전용(`PluginOrOpenCloud`)이다. 「확인」 `API`
- `SpecialMesh` 의 기본 모양(공, 원기둥 등)은 업로드가 필요 없다. `FileMesh` 종류는 메시가 필요하다.
- 지형: `Terrain:WriteVoxels(region, 4, materials, occupancy)`. 높이맵이나 절차 생성 지형을 코드로 넣는다. 한 번에 4,194,304 복셀까지. 「확인」 `D:reference/engine/classes/Terrain.yaml`

## 6. (e) .rbxl / .rbxm 파일에 직접 넣기 (Rojo 7.8.1)

「실행」 `.model.json` 과 프로젝트 파일을 `rojo build` 로 만들어 본 결과다. 스튜디오에서 열어 보지는 못했다.

| 넣은 것 | 결과 |
| --- | --- |
| `Part`, `Decal`, `Sound`, `SpecialMesh`, `Animation`, `Bone`, `Model.LevelOfDetail` | 써짐 |
| `MeshPart` 의 `MeshId`, `TextureID`, `CollisionFidelity`, `RenderFidelity`, `DoubleSided`, `MaterialVariant` | 써짐. `MeshId` 는 `MeshContent` 로 저절로 옮겨 적힌다 |
| `SurfaceAppearance` 와 맵 4장, `MaterialVariant` 와 맵 | 써짐 (ID 만) |
| `KeyframeSequence`, `Keyframe`, `Pose` | 써짐. 단, 재생에는 업로드가 필요 |
| `Lighting.LightingStyle`, `Workspace.StreamingEnabled` | 써짐 (게임 스크립트로는 못 쓰는 속성) |
| 5 MB 짜리 `ModuleScript`, 30만 자 `StringValue` | Rojo 는 오류 없이 써 줌. **엔진이 받아 주는지는 별개다** |
| 폴더 안의 `.png`, `.glb`, `.ogg` | **아무 말 없이 무시된다.** Rojo 는 에셋을 올리지 않는다 |

못 넣는 것:

- 메시 모양, 이미지 픽셀, 소리 데이터. 파일에는 `rbxassetid://` 주소만 들어간다.
- CSG 결과 모양을 JSON 으로 적기. 빈 `UnionOperation` 만 만들어졌다. 스튜디오에서 저장한 rbxm 을 쓰거나 실행 중에 `UnionAsync` 를 부른다.
- 지형: 복셀은 이진 데이터다. 코드로 만드는 편이 쉽다.

함정 두 가지:

1. `rojo serve`(실시간 동기화)는 `MeshPart.MeshId`, 지형, CSG 를 못 넣는다. **`rojo build` 로 만든 파일을 열어야 한다.** 「확인」 `D:projects/rojo/fully-managed.md`
2. **Open Cloud 로 장소를 게시하면 `EditableImage`, `EditableMesh`, `PartOperation`, `SurfaceAppearance`, `BaseWrap` 은 갱신되지 않는다.** 이것들을 고쳤으면 스튜디오에서 게시하라고 적혀 있다. 「확인」 `D:cloud/guides/usage-place-publishing.md`
   - 피해 가기: 파일에 `SurfaceAppearance` 를 넣지 않고, 실행 중에 `CreateSurfaceAppearanceAsync` 에 `Content.fromAssetId(id)` 를 넣어 만든다. 「추론」

## 7. 시험해야 할 것

스튜디오가 있는 사람이 차례로 확인한다.

1. 빈 게임을 게시하고 Mesh/Image APIs 스위치를 켤 수 있는가. 조건은 무엇인가.
2. 게시된 게임의 서버에서 `CreateDataModelContentAsync` 가 되는가. 다른 이용자에게 보이는가.
3. `CreateMeshPartAsync` 에 뼈가 든 `EditableMesh` 를 넣으면 `Bone` 이 생기는가.
4. Rojo 로 만든 `MeshPart` 와 `SurfaceAppearance` 가 스튜디오에서 제대로 보이는가. 크기 비율이 맞는가.
5. 휴대전화에서 `EditableMesh`/`EditableImage` 를 몇 개 만들면 `nil` 이 오는가.
6. 외부에서 만든 `KeyframeSequence` rbxm 이 Assets API 로 올라가는가.
