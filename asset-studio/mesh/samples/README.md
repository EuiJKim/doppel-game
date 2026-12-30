# 견본

`python -m mesh samples` 로 다시 만든다 (asset-studio 폴더에서, 약 1분). 이 파일도 그때 새로 쓰인다.

- `preview/` 미리보기. 윗줄이 메시, 아랫줄이 파트 조합. 왼쪽부터 원근, 앞(-Z 에서), 옆(+X 에서), 위.
- `files/` (A) 업로드용 FBX · GLB · OBJ. 꼭짓점 색이 들어 있다. `hut` 은 팔레트 텍스처도 들어 있다.
- `luau/*Mesh.luau` (B) 런타임 EditableMesh 용 자료. 실패할 때 쓸 파트 대체물이 같은 파일에 들어 있다.
- `luau/*Parts.luau`, `partkit/*.json` (C) 파트 조합 자료.

크기 단위는 KB. 「확인」아래 숫자는 모두 이 표를 만들 때 실제 파일에서 잰 값이다.

| 견본 | 씨앗 | 크기(스터드 x×y×z) | 삼각형 / 예산 | 파트 수 | FBX | GLB | OBJ | (B) meshkit | (C) partkit Luau | 텍스처 | 검사 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| [rock](preview/rock.png) | 3 | 4.0×1.7×3.1 | 112 / 120 | 10 | 19.0 | 12.2 | 8.1 | 6.6 | 2.4 | - | 통과 |
| [crate](preview/crate.png) | 1 | 4.0×4.0×4.0 | 204 / 300 | 17 | 18.2 | 17.2 | 11.4 | 9.4 | 3.2 | - | 통과 |
| [barrel](preview/barrel.png) | 0 | 3.3×4.5×3.3 | 360 / 400 | 6 | 22.0 | 19.5 | 18.7 | 11.8 | 1.3 | - | 통과 |
| [pine](preview/pine.png) | 2 | 8.1×14.0×8.4 | 86 / 160 | 13 | 17.5 | 9.4 | 5.4 | 6.0 | 2.8 | - | 통과 |
| [tree](preview/tree.png) | 4 | 10.0×12.0×10.9 | 288 / 320 | 5 | 25.3 | 29.7 | 21.6 | 11.5 | 1.2 | - | 통과 |
| [sword](preview/sword.png) | 1 | 2.3×6.2×0.5 | 464 / 500 | 10 | 24.6 | 24.8 | 26.3 | 16.0 | 2.1 | - | 통과 |
| [axe](preview/axe.png) | 0 | 2.3×6.0×0.4 | 220 / 400 | 7 | 19.3 | 12.6 | 11.9 | 8.2 | 1.5 | - | 통과 |
| [hut](preview/hut.png) | 1 | 16.2×14.6×13.0 | 492 / 700 | 30 | 24.9 | 47.3 | 34.4 | 26.6 | 5.3 | 64x64 | 통과 |
| [tower](preview/tower.png) | 2 | 11.8×33.7×11.8 | 396 / 900 | 19 | 23.6 | 26.9 | 22.4 | 15.9 | 3.8 | - | 통과 |
| [terrain](preview/terrain.png) | 5 | 48.0×8.4×48.0 | 900 / 900 | 36 | 37.2 | 88.8 | 63.8 | 34.0 | 5.9 | - | 통과 |
| [creature](preview/creature.png) | 1 | 2.8×7.4×12.5 | 698 / 700 | 19 | 41.1 | 44.0 | 57.5 | 26.5 | 3.8 | - | 통과 |

## 미리보기

### rock

![rock](preview/rock.png)

### crate

![crate](preview/crate.png)

### barrel

![barrel](preview/barrel.png)

### pine

![pine](preview/pine.png)

### tree

![tree](preview/tree.png)

### sword

![sword](preview/sword.png)

### axe

![axe](preview/axe.png)

### hut

![hut](preview/hut.png)

### tower

![tower](preview/tower.png)

### terrain

![terrain](preview/terrain.png)

### creature

![creature](preview/creature.png)
