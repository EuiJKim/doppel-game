# 게임

게임 하나가 폴더 하나다. 각 폴더는 혼자서 빌드되고 시험된다.

| 게임 | 상태 | 한 줄 |
|---|---|---|
| [`arrow-grow/`](arrow-grow/README.md) 화살 키우기 | 첫 버전. 스튜디오에서 아직 실행해 보지 못함 | 성문을 부수고 보스를 잡아 더 센 화살을 얻는다 |

## 게임 폴더의 모양

```
<게임>/
  README.md             여는 방법, 확인한 것과 못 한 것
  docs/                 설계 문서와 미리보기
  default.project.json  Rojo 빌드 설정
  src/                  server / client / shared
  tests/                스튜디오 없이 도는 시험
  tools/                검사·시험·빌드 스크립트
  build/                스튜디오로 여는 게임 파일
```
