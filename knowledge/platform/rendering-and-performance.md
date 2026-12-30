# 보기 좋게, 가볍게

- 표기는 [asset-ingest.md](asset-ingest.md) 와 같다. `D:경로` = creator-docs `content/en-us/경로`. 조사일 2026-12-30.
- 출처가 붙은 사실은 「확인」이다. "제안"이라고 쓴 것은 우리 판단이다. 화면을 직접 본 것은 없다.

## 1. 조명

| 속성 | 뜻 | 쓰기 |
| --- | --- | --- |
| `Lighting.LightingStyle` | `Realistic`: 가장 사실적인 빛과 그림자. `Soft`: 부드럽고 납작한 옛 로블록스 느낌 | 플러그인·Open Cloud 만 |
| `Lighting.PrioritizeLightingQuality` | 품질이 내려갈 때 `true` 는 빛을, `false` 는 시야 거리를 지킨다 | 플러그인·Open Cloud 만 |
| `Lighting.Technology` | **폐기 예정.** 위의 둘로 바뀌었다. 옛 문서의 `Future`, `ShadowMap`, `Voxel` 이 이것이다 | 스크립트로 못 씀 |
| `Lighting.ShadowSoftness` | 0(또렷) ~ 1(부드러움). `Realistic` 에서만 유효 | 됨 |
| `EnvironmentDiffuseScale`, `EnvironmentSpecularScale` | 주변 빛과 반사. 금속은 Specular 를 1 가까이 두면 더 진짜 같다 | 됨 |
| `Ambient`, `OutdoorAmbient`, `Brightness`, `ExposureCompensation`, `ColorShift_Top/Bottom`, `ClockTime` | 색과 밝기 | 됨 |

- 출처: `D:environment/lighting.md`, `D:reference/engine/classes/Lighting.yaml`, API 덤프.
- 앞의 두 속성은 게임 스크립트로 못 바꾼다. **Rojo 프로젝트 파일의 `Lighting.$properties` 에 적는다.** 써지는 것은 `rojo build` 로 확인했다.
- 그림자는 품질 단계 4 미만에서 아예 꺼진다. 그림자가 없어도 읽히는 화면을 만든다. `D:performance-optimization/improve.md`

## 2. 드로콜과 물체 수

- 드로콜은 적을수록 좋다. 같은 메시를 한 번에 그리는 조건은 이렇다. `D:performance-optimization/improve.md`
  1. `MeshContent` 가 같다.
  2. `SurfaceAppearance` 가 있으면 그것이 같다. 없으면 `TextureContent` 가 같다.
  3. 둘 다 없으면 재질이 같다.
- 따라서 **같은 모양은 ID 하나를 돌려쓴다.** 두 번 올리면 서로 다른 물체가 된다.
- 데칼, 텍스처, 파티클은 잘 묶이지 않는다. 많이 쓰면 드로콜이 는다. 같은 문서
- 공식 고정 예산은 없다. 문서가 예로 드는 저사양 기준은 **드로콜 1,000 미만, 삼각형 1,000,000 미만**이다. 기준 기기에서 재라는 뜻의 예시다. `D:performance-optimization/design.md`
- 파트 수 상한은 **찾지 못함.**
- 재는 법: 클라이언트에서 Shift+F2 로 `Draw (scene)` 을 본다. 스튜디오에서 시험할 때는 서버와 클라이언트가 함께 돌아 메모리가 실제보다 훨씬 높게 나온다. 같은 문서

## 3. 메시 설정

| 속성 | 권장 | 출처 |
| --- | --- | --- |
| `RenderFidelity` | `Automatic`. 250 스터드까지 최고, 500까지 중간, 그 밖은 최저 | `D:parts/meshes.md` |
| `CollisionFidelity` | 작거나 만질 일 없는 것은 `Box`, 중간은 `Box`/`Hull`. `Default` 와 정밀 방식은 비싸다 | `D:performance-optimization/improve.md` |
| `CanCollide`, `CanTouch`, `CanQuery` | 충돌이 필요 없으면 셋 다 `false` | 같은 문서 |
| `Anchored` | 안 움직이면 `true` | 같은 문서 |
| `CastShadow` | 작은 장식, 움직이는 물체는 `false` | 같은 문서 |
| `DoubleSided` | 잎, 머리카락, 천에만. 비용이 더 든다 | `MeshPart.yaml`, `D:studio/importer.md` |

- 크고 복잡한 메시는 충돌을 끄고, 보이지 않는 파트로 충돌 모양을 따로 만든다.
- 스키닝 메시나 `Humanoid` 모델을 자주 만들고, 고치고, 없애면 비싸다. 크기를 자주 바꾸는 것도 그렇다. 없애지 말고 모아 두었다가 다시 쓴다. 같은 문서
- `Humanoid` 없는 모델의 스키닝 메시가 움직이면 그리기 묶음(FastCluster)을 계속 다시 만든다. 움직이는 모델에 `Humanoid` 를 넣으면 피할 수 있다. 재 보고 정한다. 같은 문서

## 4. StreamingEnabled

`D:workspace/streaming/index.md`

- 새 장소는 스튜디오에서 기본으로 켜져 있다. 스크립트로 못 바꾼다. **Rojo 로 만들 때는 프로젝트 파일에 `StreamingEnabled: true` 를 직접 적는다.**
- `StreamingMinRadius` 는 기본 64 를 권한다. `StreamingTargetRadius` 기본은 1024 (`Workspace.yaml`). 두 값을 같게 하지 않는다.
- `ModelStreamingBehavior = Improved`, `StreamingIntegrityMode = PauseOutsideLoadedArea` 를 권한다.
- 클라이언트 스크립트는 물체가 아직 없을 수 있다고 보고 쓴다(`WaitForChild`, 태그 신호).
- `ReplicatedStorage` 는 스트리밍 대상이 아니다. 들어올 때 전부 받는다. 큰 모델은 `ServerStorage` 에 둔다.
- 클라이언트가 만든 물체는 스스로 사라지지 않는다. **실행 중에 만든 메시는 우리가 직접 지워야 한다.**

### SLIM (먼 물체 자동 단순화)

`D:workspace/streaming/slim.md`

- 모델의 `LevelOfDetail = SLIM` 이면 클라우드가 합친 메시를 만들어 멀리서 보여 준다. 드로콜, 삼각형, 메모리가 크게 준다.
- 조건: 스트리밍 켜짐, 장소가 로블록스에 저장됨, Team Create 켜짐.
- 안 되는 것: 실행 중에 만든 모델, 움직이거나 물리를 쓰는 모델, `Humanoid` 가 든 모델. **실행 중 생성 경로와는 함께 못 쓴다.**

## 5. 표면에 그림 붙이기

| 방법 | 성격 | 게임 스크립트로 바꾸기 | 어울리는 곳 |
| --- | --- | --- | --- |
| `Decal` | 면에 맞춰 늘어난다. PBR 맵도 가능 | 색 이미지, 색조, 투명도는 됨. PBR 맵은 `CreateDecalAsync` 로 | 표지, 얼룩, 간판 |
| `Texture` | 반복된다. `StudsPerTileU/V`, `OffsetStudsU/V` | 됨. 오프셋을 움직여 물·안개 효과 | 타일, 흐르는 면 |
| `SurfaceGui` | 면 위의 UI. 글자, 버튼. `Brightness` 0~1000, `LightInfluence`, `MaxDistance`(기본 1000) | 됨 | 화면, 점수판 |
| `MeshPart.TextureID` | 메시 UV 에 색 한 장 | 됨 (`TextureContent`) | 저해상도 색판 메시 |
| `SurfaceAppearance` | 메시 전용 PBR. 붙이면 `TextureID` 를 덮는다 | 맵은 안 됨. 색조 `Color` 는 됨 | 주요 소품 |
| `MaterialVariant` | 반복되는 PBR 재질. 물리 성질도 가짐. `MaterialService` 안에 있어야 함 | 맵은 안 됨 | 벽, 바닥, 지형 |

- 출처: `D:parts/textures-decals.md`, `D:parts/materials.md`, `D:ui/in-experience-containers.md`, `D:art/modeling/surface-appearance.md`, API 덤프.
- 버튼이 든 `SurfaceGui` 는 `PlayerGui` 쪽에 두고 `Adornee` 로 파트를 가리켜야 입력을 받는다.
- `SurfaceAppearance.Color` 로 색을 바꿔도 성능 비용이 없다. 밝은 회색 텍스처 한 장으로 여러 색을 낸다. `AlphaMode = TintMask` 면 알파가 진한 곳만 물든다.
- 다만 색조가 다르면 `SurfaceAppearance` 가 "같다"고 볼지, 즉 한 번에 묶여 그려지는지는 **찾지 못함.**
- 도트 그림은 `ResampleMode = Pixelated`. 원래 크기로 올린다. 압축되지 않아 픽셀당 메모리는 더 든다.

## 6. 텍스처 전략

- 텍스처 스트리밍은 자동이다. 낮은 품질부터 보여 주고 메모리만큼 올린다. `D:parts/textures-decals.md`
- 아틀라스(여러 물체 그림을 한 장에)는 함께 묶여 그려지는 물체에만 쓴다. 하나만 가까워도 전체를 고해상도로 부르기 때문이다. 같은 문서
- 여러 구조물이 나눠 쓰는 트림 시트와 반복 재질을 권한다. `D:performance-optimization/improve.md`
- `EditableImage` 로 만든 `SurfaceAppearance` 는 메모리를 더 쓴다. 바꿀 일이 없으면 올린 이미지를 쓴다. `AssetService.yaml`
- 반투명(0 과 1 사이)은 겹칠수록 비싸다. 피한다. `D:performance-optimization/design.md`

## 7. 모바일

- 이용자의 약 65% 가 안드로이드이고, 그중 약 60% 가 RAM 2~4 GB 다. `D:performance-optimization/test-on-hardware.md`
- 한 프레임은 60 FPS 에서 16.67 ms 다. 긴 일은 여러 프레임으로 나눈다. 메시를 풀고 만드는 일도 마찬가지다. `D:performance-optimization/design.md`
- 최저 품질에서도 시야 거리는 500 스터드 이상이다. 같은 문서
- NPC 가 많으면 애니메이션을 클라이언트에서 돌린다. 안 움직이는 NPC 는 `Humanoid` 대신 `AnimationController`. `D:performance-optimization/improve.md`
- 불러오기 화면에서 `Workspace` 전체를 `PreloadAsync` 하지 않는다. 시작 지역과 첫 화면 이미지만. 같은 문서
- 폭발 같은 효과와 트윈은 클라이언트에서 만든다. 같은 문서

## 8. 우리 기본 예산 (제안)

공식 숫자가 아니다. 위 지침에서 뽑은 출발점이다. 실제 휴대전화로 재고 고친다.

| 항목 | 목표 |
| --- | --- |
| 화면 드로콜 / 삼각형 | 800 / 700,000 아래 (문서 예시보다 조금 낮게) |
| 작은 소품 | 삼각형 300~1,500, 텍스처 256 |
| 주요 소품 | 1,500~5,000, 텍스처 512 |
| 주인공·보스 | 8,000~15,000, 텍스처 1024 |
| 한 장면의 서로 다른 메시 | 100 아래. 나머지는 돌려쓰기 |
| 그림자를 만드는 지역 조명 | 한 화면에 4개 아래 |
