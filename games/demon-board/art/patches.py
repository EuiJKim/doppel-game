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


PATCH = {"DemonFlinch": calm, "CardCommon": card, "CardRare": card, "CardEpic": card, "CardLegend": card}
