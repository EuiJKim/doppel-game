"""그림을 색 사각형 모자이크로 바꾼다. 그림을 올리지(업로드) 않고 게임에 넣는 방법이다.

결과는 "mosaic" v1 Luau 모듈이다(형식: MOSAIC_FORMAT.md). 게임은 사각형마다 Frame 하나를 놓으면 된다.

과정:
  1. 시트에서 칸 자르기         slice_sheet()
  2. 칸 격자로 줄이기           to_grid()   방법 vote(다수결) | median | nearest | average
  3. 팔레트 줄이기              고정 팔레트(palette=) 또는 k-평균(max_colors=)
  4. 다듬기                     despeckle(), add_outline(), flip_h(), 칸 단위 수정은 배열을 직접 고친다
  5. 사각형으로 합치기          merge_rects()  방법 best | chord | greedy | layered
  6. 쓰기와 확인                Sprite.to_luau(), parse_luau(), render()

명령줄 (asset-studio/image 에서):
    ../.venv/bin/python mosaic.py convert in.png --w 16 --h 16 --name Slime --out Slime.luau [--palette kit.json]
    ../.venv/bin/python mosaic.py render Slime.luau --scale 16 --out slime_x16.png
    ../.venv/bin/python mosaic.py bench 폴더        # 사각형 합치기 방법 비교

격자 번호(label) 배열: 모양 (h, w), 정수. -1 은 투명, 0 이상은 팔레트 번호(0부터. Luau 로 쓸 때 1부터로 바뀐다).
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from dataclasses import dataclass, field
from typing import Any, Optional, Sequence

import numpy as np
from PIL import Image

FORMAT = "mosaic"
VERSION = 1


# ---------- 1. 시트 자르기 ----------
def _rgba(im: Image.Image) -> Image.Image:
    return im if im.mode == "RGBA" else im.convert("RGBA")


def slice_sheet(im: Image.Image, cols: int, rows: int, auto: bool = True, min_gap: int = 4, inset: int = 0) -> list:
    """스프라이트 시트를 cols×rows 칸으로 자른다(읽는 순서).

    auto: 투명 틈으로 실제 행·열을 찾는다. 개수가 맞지 않으면 고른 격자로 자른다.
    투명 배경이 아닌 시트(타일)는 auto=False 로 고른 격자를 쓴다.
    """
    im = _rgba(im)
    if auto:
        import post  # 같은 폴더의 후처리 도구

        rws = post.detect_cells(im, min_gap)["rows"]
        if len(rws) == rows:
            out = []
            for y0, y1 in rws:
                band = im.crop((0, y0, im.width, y1))
                cs = post.detect_cells(band, min_gap)["cols"]
                if len(cs) != cols:
                    out = None
                    break
                out += [band.crop((x0, 0, x1, band.height)) for x0, x1 in cs]
            if out:
                return out
    frames = []
    for r in range(rows):
        for c in range(cols):
            x0, x1 = round(c * im.width / cols), round((c + 1) * im.width / cols)
            y0, y1 = round(r * im.height / rows), round((r + 1) * im.height / rows)
            frames.append(im.crop((x0 + inset, y0 + inset, x1 - inset, y1 - inset)))
    return frames


def content_bbox(im: Image.Image, threshold: int = 32) -> Optional[tuple]:
    a = np.asarray(_rgba(im))[..., 3] > threshold
    if not a.any():
        return None
    ys, xs = np.where(a.any(1))[0], np.where(a.any(0))[0]
    return int(xs[0]), int(ys[0]), int(xs[-1]) + 1, int(ys[-1]) + 1


def strip_outline(im: Image.Image, depth: int, dark: int = 90, alpha_threshold: int = 128) -> Image.Image:
    """바깥 외곽선을 벗긴다: 투명한 곳에 이어진 어두운 화소를 depth 화소 깊이까지 투명하게 만든다.

    생성 그림의 외곽선은 굵기가 들쭉날쭉해서, 그대로 줄이면 16칸짜리 그림의 안쪽을 잡아먹는다.
    먼저 벗기고(이 함수) 줄인 다음 add_outline() 으로 정확히 1칸짜리 선을 다시 두르면 안쪽이 또렷하게 남는다.
    dark: 이 밝기(0~255, 채널 최댓값)보다 어두운 화소를 외곽선으로 본다.
    """
    a = np.asarray(_rgba(im)).copy()
    clear = a[..., 3] < alpha_threshold
    is_dark = (a[..., :3].max(axis=2) < dark) & ~clear
    for _ in range(max(0, int(depth))):
        p = np.pad(clear, 1, constant_values=True)
        near = p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
        grow = near & is_dark & ~clear
        if not grow.any():
            break
        clear |= grow
    a[clear, 3] = 0
    return Image.fromarray(a, "RGBA")


def estimate_pitch(im: Image.Image, lo: float = 5.0, hi: float = 64.0) -> Optional[float]:
    """생성 모델이 그린 '가짜 화소' 한 칸의 크기(화소)를 어림한다. 못 찾으면 None.

    색이 바뀌는 자리(가장자리)가 일정한 간격의 줄에 몰려 있는지를 본다.
    """
    a = np.asarray(_rgba(im)).astype(float)
    a[..., :3] *= a[..., 3:4] / 255.0
    best = []
    for axis in (1, 0):
        d = np.abs(np.diff(a, axis=axis)).sum(axis=2).sum(axis=1 - axis)
        if d.sum() <= 0:
            return None
        d = np.convolve(d, np.ones(3) / 3.0, mode="same")
        mean = d.mean()
        scores = {}
        p = lo
        while p <= min(hi, len(d) / 3):
            top = 0.0
            for ph in np.arange(0, p, 0.5):
                idx = np.rint(np.arange(ph, len(d) - 1, p)).astype(int)
                top = max(top, d[idx].mean() / mean)
            scores[round(p, 2)] = top
            p += 0.25
        mx = max(scores.values())
        if mx < 2.0:
            return None
        best.append(min(p for p, s in scores.items() if s >= 0.85 * mx))
    return float(np.mean(best)) if abs(best[0] - best[1]) <= 0.15 * max(best) else None


# ---------- 2. 격자로 줄이기 ----------
def _dist2(rgb: np.ndarray, pal: np.ndarray) -> np.ndarray:
    """눈에 맞춘 색 거리(redmean). rgb (..., 3), pal (k, 3) -> (..., k)"""
    d = rgb[..., None, :].astype(float) - pal.astype(float)
    rm = (rgb[..., None, 0].astype(float) + pal[:, 0]) / 2.0
    return (2 + rm / 256) * d[..., 0] ** 2 + 4 * d[..., 1] ** 2 + (2 + (255 - rm) / 256) * d[..., 2] ** 2


def nearest_color(rgb: np.ndarray, palette: Sequence) -> np.ndarray:
    pal = np.asarray(palette, float)[:, :3]
    return np.argmin(_dist2(np.asarray(rgb), pal), axis=-1)


def kmeans_palette(pts: np.ndarray, k: int, iters: int = 30) -> np.ndarray:
    """k-평균으로 팔레트를 만든다. 처음 중심은 가장 먼 점을 차례로 골라 실행마다 결과가 같다."""
    pts = np.asarray(pts, float)
    if len(pts) > 20000:
        pts = pts[:: len(pts) // 20000 + 1]
    uniq = np.unique(np.rint(pts), axis=0)
    if len(uniq) <= k:
        return uniq
    cen = [pts[np.argmax(((pts - pts.mean(0)) ** 2).sum(1))]]
    while len(cen) < k:
        d = np.min([((pts - c) ** 2).sum(1) for c in cen], axis=0)
        cen.append(pts[int(np.argmax(d))])
    cen = np.array(cen)
    for _ in range(iters):
        lab = np.argmin(((pts[:, None] - cen[None]) ** 2).sum(-1), axis=1)
        for i in range(k):
            if np.any(lab == i):
                cen[i] = pts[lab == i].mean(0)
    return np.rint(cen)


def place(im: Image.Image, w: int, h: int, *, trim: bool = True, anchor: str = "center", margin: int = 0,
          pitch: Optional[float] = None, cell: Optional[float] = None, alpha_threshold: int = 32) -> Image.Image:
    """그림을 w×h 칸 격자에 맞는 캔버스에 놓는다. 칸의 비율은 지킨다(찌그러뜨리지 않는다).

    trim: 내용만 남기고 여백을 버린 뒤 맞춘다. anchor: center | bottom(발 기준).
    margin: 가장자리에 비워 둘 칸 수(외곽선 자리). pitch: 원본의 가짜 화소 크기. 주면, 맞을 때 1:1 로 옮긴다.
    cell: 한 칸이 원본의 몇 화소인지 직접 정한다. 여러 그림을 같은 배율로 줄일 때 쓴다(cell_size() 로 구한다).
    """
    im = _rgba(im)
    if trim:
        bb = content_bbox(im, alpha_threshold)
        if bb:
            im = im.crop(bb)
    cw, ch = im.size
    s = max(cw / max(1, w - 2 * margin), ch / max(1, h - 2 * margin))
    if pitch and pitch >= s * 0.999:
        s = pitch
    if cell:
        s = cell
    W, H = int(np.ceil(w * s)), int(np.ceil(h * s))
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    x = round(round(((w * s - cw) / 2) / s) * s)
    y = round(h * s - margin * s - ch) if anchor == "bottom" else round(round(((h * s - ch) / 2) / s) * s)
    canvas.paste(im, (max(0, x), max(0, y)))
    return canvas


def cell_size(ims: Sequence[Image.Image], w: int, h: int, margin: int = 0, alpha_threshold: int = 32) -> float:
    """여러 그림이 모두 w×h 칸에 들어가는 한 칸의 크기(원본 화소). 가장 큰 그림에 맞춘다."""
    s = 0.0
    for im in ims:
        bb = content_bbox(im, alpha_threshold)
        if bb:
            s = max(s, (bb[2] - bb[0]) / max(1, w - 2 * margin), (bb[3] - bb[1]) / max(1, h - 2 * margin))
    return s


def to_grid(im: Image.Image, w: int, h: int, *, method: str = "vote", palette: Optional[Sequence] = None,
            max_colors: Optional[int] = None, cover: float = 0.5, sub: int = 9, core: float = 0.7,
            bias: Optional[dict] = None, alpha_threshold: int = 128) -> tuple:
    """그림 전체를 w×h 칸으로 줄여 (번호 배열, 팔레트)를 돌려준다. 먼저 place() 로 자리를 잡아 두면 좋다.

    method:
      vote     원본 화소를 먼저 팔레트 색으로 바꾸고, 칸마다 가장 많은 색을 고른다. 가장자리가 섞이지 않는다(기본).
      median   칸마다 채널별 중앙값. 그 뒤 팔레트에 붙인다.
      nearest  칸 가운데 한 점.
      average  칸 평균(영역 평균). 경계 칸에 중간색이 생긴다. 비교용.
    palette: 고정 팔레트 [[r,g,b],…]. 없으면 max_colors 개를 k-평균으로 만든다(둘 다 없으면 16).
    cover: 칸의 불투명 비율이 이보다 크면 칠한다.
    core: 칸 가운데의 이 비율만 본다(옆 칸의 번짐을 덜 받는다). vote, median 에 쓴다.
    bias: {팔레트 번호: 배수}. vote 에서 그 색의 표를 불린다. 가는 외곽선이 사라지지 않게 할 때 쓴다(예: {0: 1.6}).
    """
    im = _rgba(im)
    a = np.asarray(im.resize((w * sub, h * sub), Image.NEAREST), float).reshape(h, sub, w, sub, 4)
    a = a.transpose(0, 2, 1, 3, 4)  # (h, w, sub, sub, 4)
    full_solid = (a[..., 3] >= alpha_threshold)
    solid = full_solid.mean(axis=(2, 3)) > cover
    k0 = int(round(sub * (1 - core) / 2))
    c = a[:, :, k0 : sub - k0, k0 : sub - k0, :]
    cs = c[..., 3] >= alpha_threshold
    if palette is None:
        pts = a[..., :3][full_solid]
        pal = kmeans_palette(pts, max_colors or 16) if len(pts) else np.zeros((1, 3))
    else:
        pal = np.asarray(palette, float)[:, :3]
    lab = np.full((h, w), -1, int)
    if method == "vote":
        idx = nearest_color(c[..., :3], pal)  # (h, w, s, s)
        wts = np.ones(len(pal))
        for i, f in (bias or {}).items():
            wts[int(i)] = f
        votes = np.zeros((h, w, len(pal)))
        for i in range(len(pal)):
            votes[..., i] = ((idx == i) & cs).sum(axis=(2, 3)) * wts[i]
        lab = np.where(solid, votes.argmax(-1), -1)
    else:
        if method == "average":
            al = a[..., 3] / 255.0
            rgb = (a[..., :3] * al[..., None]).sum(axis=(2, 3)) / np.maximum(al.sum(axis=(2, 3)), 1e-6)[..., None]
        elif method == "nearest":
            rgb = a[:, :, sub // 2, sub // 2, :3]
        elif method == "median":
            m = np.where(cs[..., None], c[..., :3], np.nan).reshape(h, w, -1, 3)
            with np.errstate(all="ignore"):
                import warnings

                with warnings.catch_warnings():
                    warnings.simplefilter("ignore")
                    rgb = np.nan_to_num(np.nanmedian(m, axis=2))
        else:
            raise ValueError(f"모르는 방법: {method}")
        lab = np.where(solid, nearest_color(rgb, pal), -1)
    return lab, [tuple(int(v) for v in p) for p in pal]


# ---------- 4. 다듬기 ----------
def despeckle(lab: np.ndarray, keep: Sequence[int] = ()) -> np.ndarray:
    """이웃 넷 가운데 같은 색이 하나도 없는 칸을 이웃의 가장 흔한 색으로 바꾼다. keep 의 색(눈, 반짝임)은 그대로 둔다."""
    out = lab.copy()
    h, w = lab.shape
    for y in range(h):
        for x in range(w):
            if lab[y, x] < 0 or lab[y, x] in keep:
                continue
            nb = [lab[v, u] for u, v in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)) if 0 <= u < w and 0 <= v < h and lab[v, u] >= 0]
            if nb and lab[y, x] not in nb:
                out[y, x] = max(sorted(set(nb)), key=nb.count)
    return out


def add_outline(lab: np.ndarray, color: int, diagonal: bool = False) -> np.ndarray:
    """칠한 칸에 닿은 투명 칸을 외곽선 색으로 칠한다(1칸). 그림 가장자리에 빈 칸이 있어야 선이 들어간다."""
    solid = lab >= 0
    p = np.pad(solid, 1)
    near = p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
    if diagonal:
        near |= p[:-2, :-2] | p[:-2, 2:] | p[2:, :-2] | p[2:, 2:]
    out = lab.copy()
    out[near & ~solid] = color
    return out


def flip_h(lab: np.ndarray) -> np.ndarray:
    return lab[:, ::-1].copy()


def remap(lab: np.ndarray, mapping: dict) -> np.ndarray:
    """색 번호를 바꾼다. {옛 번호: 새 번호}"""
    out = lab.copy()
    for a, b in mapping.items():
        out[lab == a] = b
    return out


# ---------- 5. 사각형으로 합치기 ----------
def _greedy_mask(mask: np.ndarray) -> list:
    """한 색의 칸들을 겹치지 않는 사각형으로 덮는다. 남은 칸에서 가장 넓은 사각형을 거듭 고른다(예전 방법)."""
    left = mask.copy()
    H, W = left.shape
    rects = []
    while left.any():
        best = (0, None)
        hgt = np.zeros(W, int)
        for y in range(H):
            hgt = np.where(left[y], hgt + 1, 0)
            for x0 in range(W):
                hh = hgt[x0]
                x1 = x0
                while x1 < W and hgt[x1] > 0:
                    hh = min(hh, hgt[x1])
                    area = hh * (x1 - x0 + 1)
                    if area > best[0]:
                        best = (area, (x0, y - hh + 1, x1 - x0 + 1, hh))
                    x1 += 1
        x, y, w, h = best[1]
        left[y : y + h, x : x + w] = False
        rects.append((x, y, w, h))
    return rects


def _strips_mask(mask: np.ndarray) -> list:
    """가로 띠로 나눈 뒤 위아래로 같은 띠를 잇는다. 빠르고 단순한 비교 대상."""
    H, W = mask.shape
    open_: dict = {}
    rects = []
    for y in range(H + 1):
        runs = set()
        if y < H:
            x = 0
            while x < W:
                if mask[y, x]:
                    x0 = x
                    while x < W and mask[y, x]:
                        x += 1
                    runs.add((x0, x - x0))
                else:
                    x += 1
        for key in list(open_):
            if key not in runs:
                rects.append((key[0], open_[key], key[1], y - open_[key]))
                del open_[key]
        for key in runs:
            open_.setdefault(key, y)
    return rects


def _components(mask: np.ndarray) -> list:
    H, W = mask.shape
    seen = np.zeros_like(mask, bool)
    out = []
    for y in range(H):
        for x in range(W):
            if mask[y, x] and not seen[y, x]:
                comp = np.zeros_like(mask, bool)
                stack = [(y, x)]
                seen[y, x] = True
                while stack:
                    cy, cx = stack.pop()
                    comp[cy, cx] = True
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < H and 0 <= nx < W and mask[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            stack.append((ny, nx))
                out.append(comp)
    return out


def _chord_mask(mask: np.ndarray, prefer: str = "h") -> list:
    """현(弦) 방법. 오목한 꼭짓점 둘을 잇는 선(현)을 서로 엇갈리지 않게 가장 많이 고르고, 남은 오목 꼭짓점에서 선을 하나씩 긋는다.

    직교 다각형을 가장 적은 사각형으로 나누는 알려진 방법이다(이분 그래프 짝짓기). 꼭짓점이 한 줄에 셋 이상 놓인 경우 등은
    최소가 아닐 수 있다. 결과가 사각형이 아닌 조각은 탐욕 방법으로 다시 나눈다.
    """
    H, W = mask.shape
    P = np.pad(mask, 1)  # P[i+1, j+1] = mask[i, j]

    def inside(i, j):
        return P[i + 1, j + 1]

    concave = np.zeros((H + 1, W + 1), bool)
    for i in range(H + 1):
        for j in range(W + 1):
            if int(inside(i - 1, j - 1)) + int(inside(i - 1, j)) + int(inside(i, j - 1)) + int(inside(i, j)) == 3:
                concave[i, j] = True
    hch, vch = [], []
    for i in range(1, H):
        js = np.where(concave[i])[0]
        for j1, j2 in zip(js[:-1], js[1:]):
            if all(inside(i - 1, j) and inside(i, j) for j in range(j1, j2)):
                hch.append((i, int(j1), int(j2)))
    for j in range(1, W):
        is_ = np.where(concave[:, j])[0]
        for i1, i2 in zip(is_[:-1], is_[1:]):
            if all(inside(i, j - 1) and inside(i, j) for i in range(i1, i2)):
                vch.append((j, int(i1), int(i2)))
    adj = [[b for b, (j, i1, i2) in enumerate(vch) if j1 <= j <= j2 and i1 <= i <= i2] for (i, j1, j2) in hch]
    match_r = [-1] * len(vch)
    match_l = [-1] * len(hch)

    def aug(u, seen):
        for v in adj[u]:
            if v in seen:
                continue
            seen.add(v)
            if match_r[v] < 0 or aug(match_r[v], seen):
                match_r[v], match_l[u] = u, v
                return True
        return False

    for u in range(len(hch)):
        aug(u, set())
    zl, zr = set(u for u in range(len(hch)) if match_l[u] < 0), set()
    stack = list(zl)
    while stack:
        u = stack.pop()
        for v in adj[u]:
            if v not in zr:
                zr.add(v)
                if match_r[v] >= 0 and match_r[v] not in zl:
                    zl.add(match_r[v])
                    stack.append(match_r[v])
    wall_h = np.zeros((H + 1, W), bool)  # wall_h[i, j]: 칸 (i-1, j) 와 (i, j) 사이
    wall_v = np.zeros((H, W + 1), bool)  # wall_v[i, j]: 칸 (i, j-1) 와 (i, j) 사이
    done = np.zeros_like(concave)
    for u in zl:
        i, j1, j2 = hch[u]
        wall_h[i, j1:j2] = True
        done[i, j1] = done[i, j2] = True
    for v in range(len(vch)):
        if v not in zr:
            j, i1, i2 = vch[v]
            wall_v[i1:i2, j] = True
            done[i1, j] = done[i2, j] = True

    def vwall_at(i, j):  # 격자점 (i, j) 를 세로 벽이 지나거나 닿는가
        return (i - 1 >= 0 and wall_v[i - 1, j]) or (i < H and wall_v[i, j])

    def hwall_at(i, j):
        return (j - 1 >= 0 and wall_h[i, j - 1]) or (j < W and wall_h[i, j])

    for i in range(H + 1):
        for j in range(W + 1):
            if not concave[i, j] or done[i, j]:
                continue
            miss_left = not inside(i - 1, j - 1) or not inside(i, j - 1)
            miss_up = not inside(i - 1, j - 1) or not inside(i - 1, j)
            if prefer == "h":
                step = 1 if miss_left else -1
                jj = j
                while True:
                    cell = jj if step > 0 else jj - 1
                    if not (inside(i - 1, cell) and inside(i, cell)) or wall_h[i, cell]:
                        break
                    if jj != j and vwall_at(i, jj):
                        break
                    wall_h[i, cell] = True
                    jj += step
            else:
                step = 1 if miss_up else -1
                ii = i
                while True:
                    cell = ii if step > 0 else ii - 1
                    if not (inside(cell, j - 1) and inside(cell, j)) or wall_v[cell, j]:
                        break
                    if ii != i and hwall_at(ii, j):
                        break
                    wall_v[cell, j] = True
                    ii += step
    seen = np.zeros_like(mask, bool)
    rects = []
    for y in range(H):
        for x in range(W):
            if not mask[y, x] or seen[y, x]:
                continue
            cells = []
            stack = [(y, x)]
            seen[y, x] = True
            while stack:
                cy, cx = stack.pop()
                cells.append((cy, cx))
                for ny, nx, blocked in ((cy - 1, cx, wall_h[cy, cx]), (cy + 1, cx, wall_h[cy + 1, cx]),
                                        (cy, cx - 1, wall_v[cy, cx]), (cy, cx + 1, wall_v[cy, cx + 1])):
                    if not blocked and 0 <= ny < H and 0 <= nx < W and mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
            ys, xs = [c[0] for c in cells], [c[1] for c in cells]
            y0, x0, hh, ww = min(ys), min(xs), max(ys) - min(ys) + 1, max(xs) - min(xs) + 1
            if hh * ww == len(cells):
                rects.append((x0, y0, ww, hh))
            else:  # 사각형이 아니다. 이 조각만 탐욕으로
                sub = np.zeros_like(mask, bool)
                for cy, cx in cells:
                    sub[cy, cx] = True
                rects += _greedy_mask(sub)
    return rects


def _best_mask(mask: np.ndarray) -> list:
    out = []
    for comp in _components(mask):
        cands = [_greedy_mask(comp), _strips_mask(comp), _chord_mask(comp, "h"), _chord_mask(comp, "v")]
        out += min(cands, key=len)
    return out


def _layered(lab: np.ndarray) -> list:
    """겹쳐 그리기. 뒤에 그린 사각형이 앞의 것을 덮는다는 약속 아래 사각형 수를 더 줄인다.

    거꾸로 만든다: 맨 위에 올 사각형부터 고른다. 사각형 안은 그 색이거나 '이미 위에서 덮인 칸'이어야 한다.
    투명 칸은 덮을 수 없다. 덮이지 않은 그 색 칸을 가장 많이 얻는 사각형을 거듭 고른다.
    """
    H, W = lab.shape
    covered = np.zeros((H, W), bool)
    todo = lab >= 0
    out = []
    colors = [int(c) for c in np.unique(lab[lab >= 0])]
    while (todo & ~covered).any():
        best = (0, 0, None)
        for c in colors:
            need = (lab == c) & ~covered
            if not need.any():
                continue
            valid = (lab == c) | (covered & todo)
            for y0 in range(H):
                v = np.ones(W, bool)
                g = np.zeros(W, int)
                for y1 in range(y0, H):
                    v &= valid[y1]
                    if not v.any():
                        break
                    g = g + need[y1]
                    # 이어진 v 구간마다 g 의 합
                    x = 0
                    while x < W:
                        if v[x]:
                            x0 = x
                            s = 0
                            while x < W and v[x]:
                                s += g[x]
                                x += 1
                            # 얻는 칸이 없는 양 끝은 잘라 낸다
                            xa, xb = x0, x - 1
                            while xa <= xb and g[xa] == 0:
                                xa += 1
                            while xb >= xa and g[xb] == 0:
                                xb -= 1
                            if s > 0:
                                area = (xb - xa + 1) * (y1 - y0 + 1)
                                if (s, -area) > (best[0], -best[1]) or best[2] is None:
                                    best = (s, area, (xa, y0, xb - xa + 1, y1 - y0 + 1, c))
                        else:
                            x += 1
        x, y, w, h, c = best[2]
        covered[y : y + h, x : x + w] = True
        out.append((x, y, w, h, c))
    out.reverse()
    return out


def merge_rects(lab: np.ndarray, method: str = "best") -> list:
    """번호 배열을 사각형 목록 [(x, y, w, h, 색번호)] 으로 바꾼다.

    best     색마다, 이어진 덩어리마다 greedy·strips·chord 가운데 가장 적은 것(겹치지 않는다. 기본)
    chord    현 방법만
    greedy   남은 칸에서 가장 넓은 사각형을 거듭 고른다(예전 방법. 비교용)
    strips   가로 띠
    layered  겹쳐 그리기(그리는 순서를 지켜야 한다). 가장 적다
    """
    if method == "layered":
        return _layered(lab)
    fn = {"best": _best_mask, "greedy": _greedy_mask, "strips": _strips_mask,
          "chord": lambda m: min(_chord_mask(m, "h"), _chord_mask(m, "v"), key=len)}[method]
    out = []
    for c in np.unique(lab[lab >= 0]):
        out += [(x, y, w, h, int(c)) for x, y, w, h in fn(lab == c)]
    out.sort(key=lambda r: (r[1], r[0]))
    return out


def paint(rects: Sequence, w: int, h: int) -> np.ndarray:
    """사각형 목록을 순서대로 칠해 번호 배열로 되돌린다(확인용)."""
    lab = np.full((h, w), -1, int)
    for x, y, rw, rh, c in rects:
        lab[y : y + rh, x : x + rw] = c
    return lab


# ---------- 6. 쓰기, 읽기, 그리기 ----------
@dataclass
class Sprite:
    """모자이크 한 장(프레임 여럿 가능). frames 는 번호 배열의 목록, palette 는 그 번호가 가리키는 색."""

    name: str
    palette: list
    frames: list
    fps: Optional[float] = None
    tags: list = field(default_factory=list)
    method: str = "best"

    @property
    def w(self) -> int:
        return int(self.frames[0].shape[1])

    @property
    def h(self) -> int:
        return int(self.frames[0].shape[0])

    def compact(self) -> "Sprite":
        """쓰인 색만 남기고 번호를 다시 매긴다(처음 나온 팔레트 순서를 지킨다)."""
        used = sorted({int(c) for f in self.frames for c in np.unique(f[f >= 0])})
        mp = {c: i for i, c in enumerate(used)}
        frames = []
        for f in self.frames:
            g = np.full_like(f, -1)
            for c, i in mp.items():
                g[f == c] = i
            frames.append(g)
        return Sprite(self.name, [tuple(self.palette[c][:3]) for c in used], frames, self.fps, list(self.tags), self.method)

    def rects(self) -> list:
        return [merge_rects(f, self.method) for f in self.frames]

    def rect_count(self) -> int:
        """프레임 가운데 가장 많은 사각형 수(화면에 한 번에 놓이는 수)."""
        return max(len(r) for r in self.rects())

    def to_luau(self, source: str = "asset-studio/image/mosaic.py") -> str:
        s = self.compact()
        pal = ", ".join("{ %d, %d, %d }" % tuple(p) for p in s.palette)
        rows = ""
        for rects in s.rects():
            for x, y, w, h, c in rects:
                assert paint(rects, s.w, s.h)[y, x] >= 0
            rows += "\t\t{ " + ", ".join(f"{x},{y},{w},{h},{c + 1}" for x, y, w, h, c in rects) + " },\n"
        fps = f"\tfps = {self.fps:g},\n" if self.fps and len(self.frames) > 1 else ""
        tags = "\ttags = { " + ", ".join(json.dumps(t, ensure_ascii=False) for t in self.tags) + " },\n" if self.tags else ""
        return (
            f"-- 자동으로 만든 파일이다. 손으로 고치지 않는다. ({source})\n"
            "-- 색 사각형 모자이크. frames 의 정수는 다섯 개씩 x, y, w, h, 색번호 (칸 단위, 왼쪽 위가 0,0, y 는 아래로)\n"
            "-- stylua: ignore\n"
            "return {\n"
            f'\tformat = "{FORMAT}",\n\tversion = {VERSION},\n\tname = "{self.name}",\n\tw = {s.w},\n\th = {s.h},\n'
            f"\tpalette = {{ {pal} }},\n\tframes = {{\n{rows}\t}},\n{fps}{tags}}}\n"
        )

    def write(self, path: os.PathLike, source: str = "asset-studio/image/mosaic.py") -> dict:
        text = self.to_luau(source)
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        return {"name": self.name, "w": self.w, "h": self.h, "frames": len(self.frames),
                "rects": self.rect_count(), "bytes": len(text.encode("utf-8"))}


def parse_luau(text: str) -> dict:
    """mosaic v1 Luau 모듈을 읽는다(이 도구가 쓴 모양과, 같은 키를 가진 단순한 표만).

    반환: {name, w, h, palette[[r,g,b]…], frames[[(x,y,w,h,c)…]…], fps, tags}. 색번호는 Luau 그대로 1부터다.
    """
    def num(key):
        m = re.search(rf"\b{key}\s*=\s*(-?[\d.]+)", text)
        return float(m.group(1)) if m else None

    def block(key):
        m = re.search(rf"\b{key}\s*=\s*\{{", text)
        if not m:
            return None
        depth, i = 1, m.end()
        while depth and i < len(text):
            depth += {"{": 1, "}": -1}.get(text[i], 0)
            i += 1
        return text[m.end() : i - 1]

    if not re.search(r'format\s*=\s*"mosaic"', text) or num("version") != 1:
        raise ValueError("mosaic v1 이 아니다")
    name = re.search(r'\bname\s*=\s*"([^"]*)"', text).group(1)
    pal = [[int(v) for v in re.findall(r"-?\d+", g)] for g in re.findall(r"\{([^{}]*)\}", block("palette"))]
    frames = []
    for g in re.findall(r"\{([^{}]*)\}", block("frames")):
        n = [int(v) for v in re.findall(r"-?\d+", g)]
        if len(n) % 5:
            raise ValueError("frames 의 정수는 5의 배수여야 한다")
        frames.append([tuple(n[i : i + 5]) for i in range(0, len(n), 5)])
    tags = re.findall(r'"([^"]*)"', block("tags") or "")
    w, h = int(num("w")), int(num("h"))
    for fr in frames:
        for x, y, rw, rh, c in fr:
            if not (0 <= x and 0 <= y and rw >= 1 and rh >= 1 and x + rw <= w and y + rh <= h and 1 <= c <= len(pal)):
                raise ValueError(f"{name}: 사각형이 범위를 벗어난다 {(x, y, rw, rh, c)}")
    return {"name": name, "w": w, "h": h, "palette": pal, "frames": frames, "fps": num("fps"), "tags": tags}


def load(path: os.PathLike) -> dict:
    with open(path, encoding="utf-8") as fh:
        return parse_luau(fh.read())


def render(data: Any, scale: int = 8, frame: int = 0, bg: Optional[Sequence[int]] = None, grid: bool = False) -> Image.Image:
    """모자이크를 PNG 로 그린다. data: parse_luau 의 결과, Sprite, 또는 .luau 경로. bg 가 없으면 투명 배경."""
    if isinstance(data, Sprite):
        data = parse_luau(data.to_luau())
    elif isinstance(data, (str, os.PathLike)):
        data = load(data)
    w, h = data["w"], data["h"]
    px = np.zeros((h * scale, w * scale, 4), np.uint8)
    if bg is not None:
        px[...] = tuple(bg[:3]) + (255,)
    for x, y, rw, rh, c in data["frames"][frame % len(data["frames"])]:
        px[y * scale : (y + rh) * scale, x * scale : (x + rw) * scale] = tuple(data["palette"][c - 1]) + (255,)
    if grid and scale >= 4:
        px[::scale, :, :3] = px[::scale, :, :3] * 0.8
        px[:, ::scale, :3] = px[:, ::scale, :3] * 0.8
    return Image.fromarray(px, "RGBA")


def convert(im: Image.Image, name: str, w: int, h: int, *, palette: Optional[Sequence] = None, max_colors: Optional[int] = None,
            method: str = "vote", anchor: str = "center", margin: int = 0, outline: Optional[int] = None,
            speckle: bool = True, flip: bool = False, merge: str = "best", fps: Optional[float] = None,
            tags: Sequence[str] = (), bias: Optional[dict] = None, pitch: Any = None) -> Sprite:
    """그림 한 장(또는 프레임 목록)을 Sprite 로 바꾸는 지름길. pitch="auto" 면 가짜 화소 크기를 어림해 쓴다."""
    ims = list(im) if isinstance(im, (list, tuple)) else [im]
    frames, pal = [], palette
    for one in ims:
        p = estimate_pitch(one) if pitch == "auto" else pitch
        lab, pal2 = to_grid(place(one, w, h, anchor=anchor, margin=margin, pitch=p), w, h, method=method,
                            palette=pal, max_colors=max_colors, bias=bias)
        pal = pal or pal2  # 첫 프레임의 팔레트를 나머지도 쓴다
        if speckle:
            lab = despeckle(lab)
        if outline is not None:
            lab = add_outline(lab, outline)
        if flip:
            lab = flip_h(lab)
        frames.append(lab)
    return Sprite(name, [tuple(p[:3]) for p in pal], frames, fps, list(tags), merge)


def load_palette(path: os.PathLike) -> list:
    """팔레트 파일을 읽는다. [[r,g,b]…] 또는 [["이름",r,g,b]…] 또는 {"palette": …} (그림체 키트)."""
    with open(path, encoding="utf-8") as fh:
        d = json.load(fh)
    if isinstance(d, dict):
        d = d["palette"]
    return [tuple(int(v) for v in (p[1:4] if isinstance(p[0], str) else p[:3])) for p in d]


def bench(labs: Sequence[np.ndarray]) -> dict:
    """번호 배열들에 대해 합치기 방법별 사각형 수 합계를 잰다."""
    out = {}
    for m in ("greedy", "strips", "chord", "best", "layered"):
        total = 0
        for lab in labs:
            rects = merge_rects(lab, m)
            assert np.array_equal(paint(rects, lab.shape[1], lab.shape[0]), lab), m
            total += len(rects)
        out[m] = total
    return out


def main(argv: Optional[Sequence[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="그림을 색 사각형 모자이크(Luau)로 바꾼다")
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("convert", help="그림 -> .luau")
    c.add_argument("image")
    c.add_argument("--name", required=True)
    c.add_argument("--w", type=int, default=16)
    c.add_argument("--h", type=int, default=16)
    c.add_argument("--out", required=True)
    c.add_argument("--palette", help="팔레트 JSON 또는 그림체 키트")
    c.add_argument("--colors", type=int, help="팔레트가 없을 때 색 수")
    c.add_argument("--method", default="vote", choices=["vote", "median", "nearest", "average"])
    c.add_argument("--merge", default="best", choices=["best", "chord", "greedy", "strips", "layered"])
    c.add_argument("--sheet", help="시트의 칸 수 '열x행'. 칸마다 프레임 하나가 된다")
    c.add_argument("--fps", type=float)
    c.add_argument("--anchor", default="center", choices=["center", "bottom"])
    c.add_argument("--margin", type=int, default=0)
    c.add_argument("--outline", type=int, help="외곽선 색의 팔레트 번호(0부터)")
    c.add_argument("--flip", action="store_true")
    r = sub.add_parser("render", help=".luau -> PNG")
    r.add_argument("luau")
    r.add_argument("--scale", type=int, default=16)
    r.add_argument("--frame", type=int, default=0)
    r.add_argument("--out", required=True)
    b = sub.add_parser("bench", help="폴더의 그림들로 합치기 방법 비교")
    b.add_argument("dir")
    b.add_argument("--grid", type=int, default=24)
    b.add_argument("--colors", type=int, default=6)
    a = ap.parse_args(argv)
    if a.cmd == "convert":
        im = Image.open(a.image)
        if a.sheet:
            cols, rows = (int(v) for v in a.sheet.lower().split("x"))
            im = slice_sheet(im, cols, rows)
        sp = convert(im, a.name, a.w, a.h, palette=load_palette(a.palette) if a.palette else None, max_colors=a.colors,
                     method=a.method, anchor=a.anchor, margin=a.margin, outline=a.outline, flip=a.flip, merge=a.merge, fps=a.fps)
        print(json.dumps(sp.write(a.out), ensure_ascii=False))
    elif a.cmd == "render":
        render(a.luau, a.scale, a.frame).save(a.out)
        print(a.out)
    else:
        labs = []
        for f in sorted(os.listdir(a.dir)):
            if f.lower().endswith(".png"):
                im = Image.open(os.path.join(a.dir, f))
                labs.append(despeckle(to_grid(place(im, a.grid, a.grid), a.grid, a.grid, max_colors=a.colors)[0]))
        res = bench(labs)
        print(json.dumps({"images": len(labs), **res}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    sys.exit(main())
