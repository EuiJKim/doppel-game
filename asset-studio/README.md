# 에셋 스튜디오

게임에 들어갈 것을 만드는 도구 모음이다. 모두 로블록스 스튜디오 없이 돈다. 로블록스 엔진 안에서 확인한 것은 아직 없다.

| 폴더 | 하는 일 | 결과물 |
|---|---|---|
| [`image/`](image/README.md) | 이미지 생성·편집(OpenAI 이미지 API), 병렬 일괄 작업, 후처리 | PNG와 내력 파일, 아틀라스, GIF |
| [`mesh/`](mesh/README.md) | 3D 모델 생성, 검사, 미리보기, 내보내기 | 업로드용 FBX/GLB/OBJ, 실행 중 메시 자료, 파트 조합 자료 |
| [`rig/`](rig/README.md) | 골격 정의, 골격 사이 옮기기(리타게팅), IK, BVH | 골격 JSON, FBX |
| [`anim/`](anim/README.md) | 애니메이션 원칙을 연산자로 쓰는 동작 제작, 품질 검사, 굽기 | 동작 자료(Luau), GIF 미리보기, 검사 점수 |
| [`roblox-runtime/`](roblox-runtime/README.md) | 게임에 넣는 Luau 모듈: 파트 조합·메시·이미지 자료를 조립 | `AssetKit` |
| [`roblox-runtime-anim/`](roblox-runtime-anim/README.md) | 게임에 넣는 Luau 모듈: 구운 동작을 업로드 없이 재생 | `AnimPlayer` |

## 준비

```bash
python3 -m venv asset-studio/.venv
```

```bash
asset-studio/.venv/bin/pip install bpy numpy pillow trimesh scipy pyyaml pytest
```

## 게임이 가져다 쓰는 방법

게임은 이 폴더의 파일을 직접 가리키지 않는다. 필요한 Luau 모듈과 자료를 자기 폴더로 복사해 쓴다. 그래야 게임 하나만 떼어 내도 빌드된다.

## 알아 둘 것

- **업로드 없이 넣는 길이 기본이다.** 모델은 파트 조합으로, 동작은 관절 값을 매 프레임 쓰는 방식으로 넣는다. 실행 중에 메시와 이미지를 만드는 기능은 게임 주인이 설정을 켜야 해서 덤으로만 쓴다.
- **SMPL-X는 관절 이름과 계층만 쓴다.** 모델 파일과 형태 자료는 비상업 연구용이라 이 저장소에 없다. 자세한 조건은 [`knowledge/character/smplx.md`](../knowledge/character/smplx.md)에 있다.
- **생성 이미지에는 내력이 붙는다.** 어떤 모델과 프롬프트로 만들었는지 곁의 JSON에 남는다.
