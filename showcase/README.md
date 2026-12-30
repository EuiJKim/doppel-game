# 전시장 (showcase)

스튜디오의 게임, 3D 모델, 애니메이션, 생성 이미지, 지식 문서를 한 페이지에서 본다.
정적 페이지다. 빌드 결과가 저장소에 그대로 들어 있어 GitHub Pages 에서 `…/doppel-game/showcase/` 로 열린다. 모든 경로는 상대 경로다.

![데스크톱 화면](docs/desktop.jpg)

휴대전화 화면은 [docs/mobile.jpg](docs/mobile.jpg).

## 다시 만드는 법

저장소 맨 위에서 한 줄:

```
asset-studio/.venv/bin/python showcase/build.py
```

표준 라이브러리와 pillow 만 쓴다. `thumbs/`, `media/`, `models/` 를 지우고 새로 만들고 `data/catalog.json` 을 다시 쓴다. 다른 폴더는 읽기만 한다.

내 컴퓨터에서 볼 때는 작은 서버가 필요하다(파일을 직접 열면 브라우저가 목록 파일 읽기를 막는다):

```
python3 -m http.server 8000     # 저장소 맨 위에서. 그다음 http://localhost:8000/showcase/
```

## 파일

| 파일 | 하는 일 |
|---|---|
| `build.py` | 다른 폴더를 읽어 목록과 사본을 만든다 |
| `index.html`, `style.css`, `app.js` | 페이지. 프레임워크 없음. `data/catalog.json` 만 읽는다 |
| `viewer.js` | GLB 를 돌려 보는 뷰어. 모델 카드를 열 때만 불러온다 |
| `data/catalog.json` | 전시 목록 (빌드 결과) |
| `thumbs/` | 카드 그림. 긴 변 480 이하 webp (빌드 결과) |
| `media/` | 크게 볼 그림. 긴 변 1280 이하 webp, GIF 는 원본 그대로 (빌드 결과) |
| `models/` | GLB 사본 (빌드 결과) |
| `vendor/three/` | three.js 0.160.0 에서 필요한 파일 4개와 LICENSE (MIT). npm 꾸러미 `three` 에서 가져왔다 |
| `docs/` | 이 문서에 쓰는 화면 그림 |

폴더 격리: 페이지는 showcase 밖의 파일을 참조하지 않는다. 밖으로 나가는 것은 GitHub 문서 링크(`https://github.com/EuiJKim/doppel-game/blob/main/<경로>`)뿐이다. 바깥 CDN 도 쓰지 않는다.

## 무엇을 어디서 읽나

| 구역 | 읽는 곳 | 가져오는 것 |
|---|---|---|
| 게임 | `games/README.md` 의 표, `games/<게임>/README.md`, `games/<게임>/docs/*.md`, `games/<게임>/docs/preview/*` | 이름·상태·한 줄 소개(표), 첫 문단, 첫 인용문(확인 범위 안내), 미리보기 그림과 설명, 코드 파일 수·줄 수, 빌드 파일 크기 |
| 3D 모델 | `asset-studio/mesh/samples/README.md` 의 표, `preview/<이름>.png`, `files/<이름>.glb` 등 | 표의 모든 칸(씨앗, 크기, 삼각형/예산, 파트 수, 검사), 형식별 파일 크기, GLB 사본 |
| 애니메이션 | `asset-studio/anim/samples/` 의 `<이름>.gif`, `<이름>.lint.json`, `<이름>.png`(있으면), `README.md` 의 표(있으면) | GIF, 검사 점수·지적 사항·측정값, 표의 순서와 골격 이름 |
| 이미지 | `knowledge/imagegen/samples/manifest.json` 과 그 폴더의 그림 | 모델, 호출 주소, 매개변수, 프롬프트, 토큰, 걸린 시간, 설명 |
| 지식 | `knowledge/**/README.md` | 제목, 첫 문단, README 가 가리키는 같은 폴더의 `.md` 문서들과 그 설명 |

## 전시되려면 지켜야 할 약속

빌드가 기대하는 모양이다. 어긋나면 빌드가 `[주의]` 를 찍고 그 항목을 건너뛴다.

**게임**
- `games/<폴더>/README.md` 가 있어야 한다. 첫 줄은 `# 제목`, 그다음 첫 문단이 소개다.
- `games/README.md` 의 표에 한 줄을 넣는다: 첫 칸에 ``[`<폴더>/`](<폴더>/README.md) 이름``, 머리글에 `상태` 와 `한 줄` 이 들어간 칸.
- 미리보기는 `games/<폴더>/docs/preview/` 에 png·jpg·webp 로 둔다. 파일 이름 순서대로 나온다. 첫 장이 대표 그림이다.
- 그림 설명은 게임의 README 나 `docs/*.md` 에 `![대체글](preview/파일.jpg) 설명` 꼴로 적으면 따라온다.
- 실제 게임 화면이 아니면 문서에 "근사 그림" 이라고 적는다. 그 말이 있으면 전시장이 "근사 그림" 표시를 단다. 스튜디오에서 찍은 화면으로 바꾸면 그 문장을 지운다.

**3D 모델**
- `asset-studio/mesh/samples/README.md` 의 표에 한 줄: 첫 칸 `[이름](preview/이름.png)`, 머리글에 `삼각형` 이 들어간 칸이 있어야 한다. `씨앗`, `파트` 가 들어간 칸도 읽는다.
- `preview/이름.png` 는 가로 4칸 × 세로 2줄 모아 보기다. 왼쪽 위 칸이 카드 그림이 된다.
- `files/이름.glb` 가 있으면 돌려 보는 뷰어가 붙는다. 없으면 그림만 나온다.

**애니메이션**
- `asset-studio/anim/samples/` 에 `<이름>.gif` 를 둔다(하위 폴더도 된다). 같은 이름의 `<이름>.lint.json` 이 있으면 점수가 붙는다.
- `lint.json` 모양: `{"score": 0~100, "issues": [{"rule", "severity", "message"}], "metrics": {"frames", "length", "fps", …}}`.
- `README.md` 에 첫 칸이 `[이름](…)` 인 표가 있으면 그 순서로 나오고 `골격` 칸을 읽는다.

**이미지**
- `knowledge/imagegen/samples/manifest.json` 의 `files` 에 `"파일이름": {…}` 으로 적는다. 목록에 없는 그림은 전시되지 않는다.
- 읽는 값: `note`(카드 제목), `model`, `endpoint`, `params`, `prompt`, `usage.input_tokens`, `usage.output_tokens`, `elapsed_s`, `source`, `ai_generated`. `model` 이 없으면 "후처리" 로 표시한다.
- 묶음(아이콘, 타일, 캐릭터 …)은 파일 이름 앞머리로 정한다. 규칙은 `build.py` 의 `IMAGE_GROUPS` 에 있다. 맞는 것이 없으면 "기타".

**지식**
- 폴더마다 `README.md` 를 둔다. 첫 줄 `# 제목`. 제목 바로 뒤에 글 문단이 있으면 소개로 쓴다.
- README 안에서 같은 폴더의 `.md` 로 가는 링크가 문서 목록이 된다. 같은 줄의 나머지 글이 설명이 된다.

## 확인한 것

「확인」 2026-12-30, 이 환경에서 직접 실행.

- `build.py` 실행: 게임 1, 3D 모델 11, 애니메이션 15, 이미지 49, 지식 묶음 7(문서 19). `thumbs/` 약 1.1MB(한도 5MB), `vendor/` 864KB(한도 1.5MB).
- Playwright(Chromium)로 `python3 -m http.server` 위에서 열어 봄. 1440×900 과 390×844, 밝은 화면과 어두운 화면 모두. 콘솔 오류 0, 실패한 요청 0, 깨진 그림 0, 가로 넘침 0.
- 같은 검사에서 해 본 것: 모델 카드 열기(GLB 가 캔버스에 그려짐), 그림 탭으로 바꾸기, 게임 미리보기 넘겨 보기, 주소 뒤 `#항목이름` 으로 바로 열기, 다음 항목, 검색, 종류·묶음 고르기, 화면 밝기 바꾸기.

「미확인」

- GitHub Pages 에 올린 뒤의 실제 주소에서는 열어 보지 못했다. 상대 경로만 쓰므로 될 것으로 본다.
- 실제 휴대전화, Safari, Firefox 에서는 보지 못했다. 3D 보기가 안 되는 기기에서는 그림으로 바뀌게 해 두었지만 그 경로는 실제 기기로 시험하지 못했다.
