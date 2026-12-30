"""모자이크 뒤 칸 단위 손질. 이름 -> 함수(frames, C) -> frames. frames 는 팔레트 번호 배열(투명 -1)의 목록."""
import numpy as np


def _largest_component(mask):
    import mosaic as mz

    comps = mz._components(mask)
    return max(comps, key=lambda m: m.sum()) if comps else mask


def card(frames, C):
    """카드 틀: 그림 창(위)과 글자 칸(아래)을 반듯한 사각형으로 다듬는다. 창 밖에 흩어진 같은 색 칸은 외곽선 색으로 바꾼다."""
    f = frames[0].copy()
    for col in (C["violet_deep"], C["navy"]):
        m = f == col
        big = _largest_component(m)
        ys, xs = np.where(big)
        f[m & ~big] = C["ink"]
        f[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1] = col
    return [f]


def calm(frames, C):
    """한 칸짜리 얼룩을 한 번 더 지운다(사각형 수 한도를 맞춘다)."""
    import mosaic as mz

    return [mz.despeckle(mz.despeckle(f)) for f in frames]


def _tile(base, marks, C):
    """16×16 바닥 한 장. marks: [(x, y, w, h, 색 이름)]"""
    f = np.full((16, 16), C[base], int)
    for x, y, w, h, col in marks:
        f[y : y + h, x : x + w] = C[col]
    return [f]


def ground1(frames, C):
    """돌바닥(민무늬): 닳은 점 둘. 게임은 바닥을 색 판 하나로 깔고 장식 타일만 드문드문 얹으므로, 타일 가장자리에 이음 금을 두지 않는다."""
    return _tile("violet_deep", [(2, 3, 2, 1, "violet"), (11, 11, 1, 1, "violet")], C)


def ground2(frames, C):
    """돌바닥 장식: 갈라진 금과 떨어진 돌 조각. 가장자리 2칸은 비워 어디에 놓아도 민바닥과 이어진다."""
    return _tile("violet_deep", [(4, 3, 1, 2, "ink"), (5, 5, 1, 2, "ink"), (6, 7, 3, 1, "ink"), (9, 8, 1, 3, "ink"), (10, 11, 2, 1, "ink"),
                                 (7, 4, 2, 1, "violet"), (11, 9, 2, 1, "violet"), (3, 11, 2, 2, "violet")], C)


def ground3(frames, C):
    """돌바닥 장식: 이끼 무더기와 짧은 금."""
    return _tile("violet_deep", [(3, 4, 3, 1, "teal_dark"), (4, 5, 3, 1, "teal_dark"), (5, 3, 1, 1, "teal"), (10, 10, 2, 1, "teal_dark"),
                                 (11, 11, 2, 1, "teal_dark"), (12, 4, 1, 1, "teal_dark"), (8, 8, 1, 2, "ink"), (9, 10, 1, 1, "ink"),
                                 (3, 11, 1, 1, "violet")], C)


def path(frames, C):
    """길: 바닥보다 밝은 닳은 돌길. 어느 방향으로 이어 붙여도 맞게 방향 무늬가 없다. 가운데 디딤돌과 자갈 점."""
    return _tile("violet", [(0, 15, 16, 1, "violet_deep"), (15, 0, 1, 15, "violet_deep"), (6, 6, 3, 3, "lavender"), (2, 2, 1, 1, "lavender"),
                            (12, 11, 1, 1, "lavender"), (11, 3, 1, 1, "violet_deep"), (3, 11, 1, 1, "violet_deep")], C)


def shield(frames, C):
    """방패병을 다시 그린다: 뿔 달린 작은 몸 + 앞(오른쪽)에 든 둥근 금 방패. 두 프레임은 다리와 몸의 높이가 다르다."""
    import mosaic as mz

    out = []
    yy, xx = np.mgrid[0:16, 0:16]
    for step in (0, 1):
        f = np.full((16, 16), -1, int)
        b = step  # 둘째 프레임은 몸이 1칸 내려온다
        f[5 + b : 12, 3:8] = C["crimson"]  # 머리와 몸
        f[3 + b : 5 + b, 3] = C["gold"]  # 뿔
        f[3 + b : 5 + b, 7] = C["gold"]
        f[6 + b, 6] = C["ink"]  # 눈
        f[9 + b, 2] = C["crimson"]  # 뒤로 뺀 팔
        if step == 0:
            f[12:14, 3:5] = C["crimson"]
            f[12:14, 6:8] = C["crimson"]
        else:
            f[12:14, 2:4] = C["crimson"]
            f[12:13, 6:8] = C["crimson"]
        d2 = (xx - 10.5) ** 2 + (yy - (8 + b)) ** 2
        f[d2 <= 4.6**2] = C["ink"]  # 방패의 테
        f[d2 <= 3.6**2] = C["gold"]
        f[d2 <= 2.3**2] = C["crimson"]
        f[d2 <= 1.0**2] = C["gold"]
        out.append(mz.add_outline(f, C["ink"]))
    return out


PATCH = {"TileGround1": ground1, "TileGround2": ground2, "TileGround3": ground3, "TilePath": path, "EnemyShield": shield, "DemonFlinch": calm, "CardCommon": card, "CardRare": card, "CardEpic": card, "CardLegend": card}
