# 숫자 한도 모음

- 표기는 [asset-ingest.md](asset-ingest.md) 와 같다. `D:경로` = creator-docs `content/en-us/경로`. 조사일 2026-12-30.
- 표에 「미확인」·「찾지 못함」이 없으면 모두 「확인」(적힌 출처에 있음)이다. 엔진에서 재 본 값은 없다.

## 1. 메시

| 항목 | 한도 | 출처 |
| --- | --- | --- |
| 메시 하나의 삼각형 | 20,000 | `D:art/modeling/specifications.md` |
| `EditableMesh` | 버텍스 60,000 / 삼각형 20,000 | `D:reference/engine/classes/EditableMesh.yaml` |
| CSG 결과 삼각형 | 20,000 (넘으면 줄이고, 못 줄이면 오류) | `D:parts/solid-modeling.md` |
| 버텍스당 뼈 | 4 | `D:art/modeling/specifications.md` |
| 뼈 이름 (`EditableMesh`) | 100자, 메시 안에서 겹치면 안 됨 | `EditableMesh.yaml` |
| 메시당 뼈 수 | "최대 수가 있다"고만 함. 숫자는 **찾지 못함** | `EditableMesh.yaml` |
| R15 추가 관절 | 기본 15 + 선택 37 | `D:characters/index.md` |
| 메시당 재질 / UV | 재질 1, UV 1벌, 좌표는 0~1 | `D:art/modeling/texture-specifications.md` |
| `BasePart.Size` 한 변 | 0.001 ~ 2048 스터드 (0.05 미만은 물리에서 0.05 로 침) | `D:reference/engine/classes/BasePart.yaml` |
| 업로드 파일 | 20 MB (Assets API), 20 MiB 미만 (Luau 작업 안) | `D:cloud/guides/usage-assets.md`, `AssetService.yaml` |

## 2. 텍스처와 이미지

| 항목 | 한도 | 출처 |
| --- | --- | --- |
| 업로드 크기 | 8000×8000 미만 | `D:cloud/guides/usage-assets.md` |
| 엔진이 지원하는 해상도 | 4096×4096 까지 | `D:art/modeling/texture-specifications.md` |
| UV 텍스처맵 최대, PBR 권장 최대 | 1024×1024 | 같은 문서 |
| `EditableImage` | 1024×1024, 기본 512×512 | `EditableImage.yaml`, `AssetService.yaml` |
| 화면에 보이는 `EditableImage` 갱신 | 프레임당 1장 | `EditableImage.yaml` |
| `ComposeDecalAsync` | 8겹 | `AssetService.yaml` |
| 형식 (API) | png, jpeg, bmp, tga | `D:cloud/guides/usage-assets.md` |
| 형식 (Importer) | 위 + gif | `D:studio/importer.md` |

**문서끼리 어긋난다.** 같은 문서(`texture-specifications.md`)가 4096 과 1024 를 함께 적는다. 안전한 규칙은 이렇다: **한 장에 1024 까지로 만들고, 꼭 필요할 때만 더 크게 한다.**

크기 고르기 (`D:art/modeling/texture-specifications.md`)

| 물체 크기 | 일반 텍스처 | | 물체 크기(PBR) | 맵 크기 |
| --- | --- | --- | --- | --- |
| 5×5 스터드 | 256 | | 1×1×1 | 64~128 |
| 10×10 | 512 | | 2×2×2 | 256 |
| 20×20 | 1024 | | 4×4×4 | 512 |
| | | | 8×8×8 | 1024 |

- 화면을 크게 차지하지 않는 이미지는 512 면 충분하고, 자잘한 것은 256 보다 작아야 한다. `D:performance-optimization/improve.md`
- 메모리는 픽셀 수로 정해진다. 파일 용량, 색 수, 알파 유무는 상관없다. 1024 는 512 의 4배다. 같은 문서

## 3. PBR 맵 (`SurfaceAppearance`)

| 맵 | 형식 |
| --- | --- |
| Color | RGB 24비트 (알파는 `AlphaMode` 에 따라 씀) |
| Normal | RGB 24비트, OpenGL 방식 탄젠트 공간 |
| Roughness, Metalness, Emissive Mask | 회색 한 채널 8비트 |

- 출처: `D:art/modeling/texture-specifications.md`. `CreateSurfaceAppearanceAsync` 는 뒤 세 종류에서 빨강 채널만 쓴다(`AssetService.yaml`).
- `ResampleMode = Pixelated` 이면 모든 맵을 색 맵과 같은 크기로 만든다. `MeshPart.TextureID`, 지형, `MaterialVariant` 에는 이 설정이 없다. `D:parts/textures-decals.md`

## 4. 소리, 동영상, 애니메이션

| 항목 | 한도 | 출처 |
| --- | --- | --- |
| 소리 형식 | mp3, ogg, wav, flac | `D:audio/assets.md` |
| 소리 길이 / 용량 | 7분 / 20 MB | 같은 문서 |
| 샘플레이트 | 48 kHz 까지 | 같은 문서 |
| 채널 | 모노, 스테레오 2.0, 3.0, 5.1 | 같은 문서 |
| 소리 업로드 횟수 | **어긋남.** 인증 2,000 / 미인증 100 (30일) | `D:audio/assets.md` |
| 〃 | 인증 100 / 미인증 10 (한 달) | `D:cloud/guides/usage-assets.md` |
| 글→말 생성 | 요청당 300자 | `D:audio/objects.md` |
| 동영상 | 5분, 4096×2160, 3.75 GB, 하루 20개, 개당 2,000 로벅스, 동시에 2개 재생 | `D:ui/video-frames.md` |
| 가져오기 애니메이션 | 파일당 트랙 1개 | `D:art/modeling/specifications.md` |
| 애니메이션 길이·키프레임 수 | **찾지 못함** | - |
| 애니메이션 그래프 | 노드 256, 깊이 16, 상태 64, 상태당 전이 8 | `D:animation/graph-editor.md` |

소리 업로드 횟수는 **작은 쪽(월 100 / 10)을 기준으로 계획**한다. 실제 값은 대시보드나 API 응답으로 확인한다.

## 5. 데이터, 스크립트, 네트워크

| 항목 | 한도 | 출처 |
| --- | --- | --- |
| 장소 파일 | 100 MB (104,857,600바이트) | `D:includes/place-size-limit.md` |
| `StringValue` | 200,000자. 넘으면 `String too long` | `D:reference/engine/classes/StringValue.yaml` |
| `ModuleScript` 소스 | **찾지 못함.** 스크립트로 `Source` 를 쓸 때 200,000자 근처에서 막힌다고 기억한다. 파일로 넣을 때도 같은지는 모른다 | 「미확인」 |
| `buffer` | 1 GiB | `D:reference/engine/libraries/buffer.yaml` |
| `UnreliableRemoteEvent` | 1,000바이트. 넘으면 버려짐 | `UnreliableRemoteEvent.yaml` |
| `RemoteEvent` 크기 | **찾지 못함** ("큰 데이터를 한 번에 보내지 말라"고만 함) | `D:performance-optimization/improve.md` |
| 리모트 횟수 (클라이언트→서버) | 이용자당 초당 약 500, 같은 종류끼리 합산 | `RemoteEvent.yaml` |
| 속성(Attribute) 이름 | 100자. 값 크기 한도는 **찾지 못함** | `Instance.yaml` |
| `HttpService` 외부 요청 | 서버당 분당 500 | `HttpService.yaml` |
| `HttpService` Open Cloud 요청 | 서버당 분당 2,500 | 같은 파일 |
| `HttpService` 응답 크기 | **찾지 못함** | - |
| `Terrain:WriteVoxels` | 한 번에 4,194,304 복셀, 해상도 4 | `Terrain.yaml` |

**모듈에 데이터를 넣는 규칙(제안):** 조각 하나를 180,000자 아래로 자른다. 문자열 한도와 기억 속 소스 한도를 모두 피한다.

## 6. 메모리와 인스턴스

| 항목 | 값 | 출처 |
| --- | --- | --- |
| 서버 메모리 | 6.25 GiB + 100 MiB × 최대 동시 접속자. 50% 아래로 유지 권장 | `D:performance-optimization/identify.md` |
| 클라이언트 메모리 | 고정 숫자 없음. 안드로이드가 이용자의 약 65%, 그중 약 60% 가 RAM 2~4 GB | `D:performance-optimization/test-on-hardware.md` |
| `EditableMesh`/`Image` 예산 | 클라이언트만 제한. 숫자는 **찾지 못함**. 서버는 무제한 | `EditableMesh.yaml` |
| `CreateDataModelContentAsync` 저장 | 서버당 200 MB (발표 자막, 베타 때 값) | `D:videos/assistant-mcp-server-and-more-roblox-staff-q-a.md` |
| 인스턴스·파트 수 | **찾지 못함.** 공식 상한 숫자는 없다 | - |
| 파티클 | 발생기당 초당 400 (모바일 100), 수명 20초까지 | `D:effects/particle-emitters.md` |

계산값: 1024×1024 RGBA 원본은 4 MiB, 512×512 는 1 MiB 다. 엔진이 실제로 쓰는 양은 다를 수 있다.

## 7. Open Cloud

에셋 API 의 속도 제한은 [asset-ingest.md](asset-ingest.md) 2.1 에 있다.

| 항목 | 한도 |
| --- | --- |
| Luau 작업 만들기 | 분당 5번, 장소당 미완료 10개 |
| Luau 작업 실행 | 5분, 스크립트 4 MB, 반환값 4 MB, 로그 450 KB |
| 이진 입력 / 출력 | 100 MiB (15분 유효) / 256 MiB |
| 에셋 설명 | 1,000자 |

출처: `D:reference/cloud/openapi.json`
