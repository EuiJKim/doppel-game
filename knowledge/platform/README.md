# 플랫폼 지식: 에셋을 로블록스에 넣기

조사일 2026-12-30. 근거는 `Roblox/creator-docs` 와 API 덤프다. 스튜디오에서 시험한 것은 없다.

| 문서 | 내용 |
| --- | --- |
| [asset-ingest.md](asset-ingest.md) | 반입 경로 비교. Open Cloud, 스튜디오, 실행 중 생성, 파트 조립, Rojo 파일 |
| [limits.md](limits.md) | 숫자 한도와 출처. 못 찾은 것도 적음 |
| [rendering-and-performance.md](rendering-and-performance.md) | 조명, 드로콜, 스트리밍, 표면 재질, 모바일 |

## 요약

1. 파일(rbxl)에는 메시, 이미지, 소리의 **데이터가 들어가지 않는다.** 에셋 ID 만 들어간다.
2. 데이터를 넣는 길은 둘이다. **올려서 ID 를 받거나, 실행 중에 코드로 만들거나.**
3. 올리기: `POST https://apis.roblox.com/assets/v1/assets`. 이미지, 소리, 모델(glb/fbx)이 된다. 메시만 따로 올리는 것은 안 된다.
4. 실행 중 생성: 메시와 이미지는 된다. **소리는 안 된다.** 애니메이션은 클립 대신 관절을 직접 움직인다.
5. 실행 중 생성은 게시된 게임에서 기본으로 막혀 있다. 게임 주인이 **Enable Mesh / Image APIs** 를 켜야 한다.
6. 한도: 메시당 삼각형 20,000, 실행 중 이미지 1024×1024.
7. `EditableMesh`/`EditableImage` 는 서버에서 클라이언트로 복제되지 않는다.
8. Open Cloud 로 게시하면 `SurfaceAppearance` 와 CSG 가 갱신되지 않는다.

## 이 스튜디오의 권장 경로 (제안)

공통 원칙: **원본 파일 → 중간 형식 → 넣는 방법**을 나눈다. 게임 코드는 이름(`"crate"`)만 알고, 그 뒤가 ID 인지 실행 중 생성인지는 모르게 한다. 키가 생기면 게임 코드를 고치지 않고 갈아탄다.

### A. 올릴 키가 없을 때 (지금)

조사한 환경에서는 `apis.roblox.com` 연결이 막혀 있다(2026-12-30, 403).

| 종류 | 방법 |
| --- | --- |
| 배경, 구조물 | 파트 + 기본 재질 + 실행 중 CSG. 지형은 `Terrain:WriteVoxels`. 스위치가 없어도 항상 된다. **기본 뼈대는 이걸로 만든다** |
| 특별한 소품 | glb → 16비트로 줄인 메시 → zstd + base64 → `ModuleScript` 조각 → 클라이언트에서 `EditableMesh:BatchAdd` → `CreateMeshPartAsync` |
| 이미지 | 작은 색판·도트·아이콘만 같은 방법으로 `EditableImage`. 큰 그림은 피한다. 대신 버텍스 색을 쓴다 |
| 애니메이션 | 키프레임을 Luau 표로 뽑아 클라이언트에서 `Transform` 에 쓴다 |
| 소리 | 만든 파일은 넣을 수 없다. Creator Store 의 무료 소리 ID 를 쓰거나 비워 둔다 |

- 스위치가 꺼졌거나 메모리가 모자라 `nil` 이 오면 **파트로 만든 대체 모양**을 보여 준다. 게임이 멈추면 안 된다.
- 충돌은 서버의 보이지 않는 파트가 맡는다. 클라이언트가 만든 메시는 보이기만 한다.
- `CreateDataModelContentAsync` 가 정식으로 확인되면 서버에서 한 번 만들어 복제하는 쪽으로 바꾼다.

### B. 올릴 키가 있을 때

1. 게임 주인이 할 일: 게임을 만들고, 게임과 **같은 주인**으로 키를 만든다. 키 권한은 `asset:read`, `asset:write`, `universe:publish`. 메시 ID 자동 추출까지 하려면 `universe.place.luau-execution-session:write` 도 더한다. 키는 저장소에 넣지 않는다.
2. 이미지·소리: Assets API 로 올린다. `Decal` 이 아니라 `Image` 로 올린다. `expectedPrice` 를 0 으로 보내면 유료일 때 400 으로 멈출 것이다(문서 설명에서 추론, 시험 안 함).
3. 메시: glb/fbx 를 `Model` 로 올린다. Luau 실행 작업에서 불러와 안의 `MeshId` 를 받아 온다.
4. 결과를 `이름 → { id, sha256, 종류, 심사 상태 }` 목록 파일로 저장한다. 같은 해시는 다시 올리지 않는다. 드로콜, 메모리, 횟수 제한을 모두 아낀다.
5. Rojo 가 그 ID 로 `MeshPart` 를 만든다. PBR 은 실행 중 `CreateSurfaceAppearanceAsync` 로 붙이거나, 마지막 게시를 스튜디오에서 한다.
6. 애니메이션은 먼저 하나만 올려 본다. 외부에서 만든 rbxm 은 보장이 없다. 안 되면 스튜디오 Importer 로 fbx 를 넣는다.

스튜디오가 켜진 컴퓨터가 있으면 세 번째 길도 있다. Studio MCP 서버는 키 없이 업로드를 대신 해 준다.

### 먼저 확인할 것

[asset-ingest.md](asset-ingest.md) 7장의 시험 6개. 그중 **1번(스위치를 켤 수 있는가)** 과 **2번(복제되는 콘텐츠가 정식인가)** 이 A 경로의 모양을 정한다.
