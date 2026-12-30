"""생성한 스티커 그림을 색 사각형 모자이크로 바꾼다. 그림을 올리지 않고 게임에 넣는 방법이다.

실행 (저장소 뿌리에서):
    asset-studio/.venv/bin/python games/popup-book/art/mosaic.py
입력: art/stickers_src/<이름>.png (투명 배경 256 화소. art/stickers.yaml 로 만든 것을 옮겨 둔 사본)
출력: src/shared/Stickers/<이름>.luau, art/stickers.json(숫자 모음), docs/preview/stickers.jpg(원본과 모자이크 비교)

과정:
  1. 24×24 칸으로 줄인다(칸마다 알파로 가중한 평균색). 반 넘게 투명한 칸은 비운다.
  2. 색을 몇 개로 줄인다(k-평균). 한 칸짜리 얼룩은 이웃의 가장 흔한 색으로 바꾼다.
  3. 같은 색 이웃을 큰 사각형으로 합친다(남은 칸에서 가장 넓은 사각형을 거듭 고른다).
  4. 사각형이 한도(120)를 넘으면 색 수를 하나 줄여 다시 한다.

자료 형식 (g1 의 tools/STICKER_FORMAT.md 가 없어서 과제에 적힌 기본 형식을 썼다):
    { name, title, page, w, h, colors, rects = { {x, y, w, h, r, g, b}, ... } }
    x, y 는 0 부터, 왼쪽 위가 (0,0), y 는 아래로 자란다. 단위는 칸. r, g, b 는 0~255.
"""

from __future__ import annotations

import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
SRC = os.path.join(HERE, "stickers_src")
OUT = os.path.join(GAME, "src", "shared", "Stickers")
GRID = 24
MAX_RECTS = 120
MAX_COLORS = 6

# (파일 이름, 모듈 이름, 한글 이름, 쪽)
STICKERS = [
    ("acorn", "Acorn", "도토리", 1), ("mushroom", "Mushroom", "버섯", 1), ("fox", "Fox", "여우", 1),
    ("sheep", "Sheep", "양", 2), ("sunflower", "Sunflower", "해바라기", 2), ("windmill", "Windmill", "풍차", 2),
    ("shell", "Shell", "조개", 3), ("anchor", "Anchor", "닻", 3), ("seagull", "Seagull", "갈매기", 3),
    ("crown", "Crown", "왕관", 4), ("lantern", "Lantern", "등불", 4), ("shield", "Shield", "방패", 4),
    ("scale", "DragonScale", "용 비늘", 5), ("flame", "Flame", "불꽃", 5), ("crane", "PaperCrane", "종이학", 5),
]  # fmt: skip


def downsample(img: Image.Image, grid: int):
    a = np.asarray(img.convert("RGBA").resize((grid * 8, grid * 8), Image.LANCZOS), float)
    a = a.reshape(grid, 8, grid, 8, 4)
    alpha = a[..., 3] / 255.0
    wsum = alpha.sum(axis=(1, 3))
    rgb = (a[..., :3] * alpha[..., None]).sum(axis=(1, 3)) / np.maximum(wsum, 1e-6)[..., None]
    return rgb, wsum / 64.0 > 0.5


def kmeans(pts: np.ndarray, k: int, iters: int = 30):
    # 처음 중심: 가장 먼 점을 차례로 고른다(결과가 실행마다 같다)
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
    return cen, np.argmin(((pts[:, None] - cen[None]) ** 2).sum(-1), axis=1)


def despeckle(lab: np.ndarray):
    """이웃 넷 가운데 같은 색이 하나도 없는 칸을 이웃의 가장 흔한 색으로 바꾼다. -1 은 빈 칸."""
    out = lab.copy()
    g = lab.shape[0]
    for y in range(g):
        for x in range(g):
            if lab[y, x] < 0:
                continue
            nb = [lab[v, u] for u, v in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)) if 0 <= u < g and 0 <= v < g and lab[v, u] >= 0]
            if nb and lab[y, x] not in nb:
                out[y, x] = max(set(nb), key=nb.count)
    return out


def merge_rects(lab: np.ndarray):
    """같은 색 칸을 사각형으로 덮는다. 남은 칸에서 가장 넓은 사각형을 거듭 고른다."""
    g = lab.shape[0]
    left = lab.copy()
    rects = []
    while np.any(left >= 0):
        best = (0, None)
        for c in np.unique(left[left >= 0]):
            m = left == c
            h = np.zeros(g, int)
            for y in range(g):
                h = np.where(m[y], h + 1, 0)
                for x0 in range(g):  # 막대그래프에서 가장 넓은 사각형
                    hh = h[x0]
                    x1 = x0
                    while x1 < g and h[x1] > 0 and hh > 0:
                        hh = min(hh, h[x1])
                        area = hh * (x1 - x0 + 1)
                        if area > best[0]:
                            best = (area, (x0, y - hh + 1, x1 - x0 + 1, hh, int(c)))
                        x1 += 1
        x, y, w, h_, c = best[1]
        left[y : y + h_, x : x + w] = -1
        rects.append((x, y, w, h_, c))
    return rects


def mosaic(img: Image.Image, grid=GRID, max_rects=MAX_RECTS, max_colors=MAX_COLORS):
    rgb, solid = downsample(img, grid)
    pts = rgb[solid]
    for k in range(max_colors, 1, -1):
        cen, lab_pts = kmeans(pts, k)
        lab = np.full((grid, grid), -1)
        lab[solid] = lab_pts
        lab = despeckle(lab)
        rects = merge_rects(lab)
        if len(rects) <= max_rects:
            break
    pal = np.rint(cen).astype(int)
    return [tuple(int(v) for v in (x, y, w, h, *pal[c])) for x, y, w, h, c in rects], int(len(np.unique(lab[lab >= 0])))


def luau(name, title, page, rects, colors) -> str:
    rows = "".join("\t\t{ " + ", ".join(str(int(v)) for v in r) + " },\n" for r in rects)
    return (
        "-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/popup-book/art/mosaic.py)\n"
        "-- 생성 그림을 색 사각형으로 바꾼 스티커. rects 의 한 줄은 { x, y, w, h, r, g, b } (칸 단위, 왼쪽 위가 0,0)\n"
        "-- stylua: ignore\n"
        f'return {{\n\tname = "{name}",\n\ttitle = "{title}",\n\tpage = {page},\n\tw = {GRID},\n\th = {GRID},\n\tcolors = {colors},\n\trects = {{\n{rows}\t}},\n}}\n'
    )


def draw(rects, cell=6):
    im = Image.new("RGB", (GRID * cell, GRID * cell), (70, 70, 84))
    px = np.asarray(im).copy()
    for x, y, w, h, r, g, b in rects:
        px[y * cell : (y + h) * cell, x * cell : (x + w) * cell] = (r, g, b)
    return Image.fromarray(px)


def main():
    os.makedirs(OUT, exist_ok=True)
    stats, pairs = [], []
    for fname, name, title, page in STICKERS:
        img = Image.open(os.path.join(SRC, f"{fname}.png")).convert("RGBA")
        rects, colors = mosaic(img)
        text = luau(name, title, page, rects, colors)
        with open(os.path.join(OUT, f"{name}.luau"), "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        cells = sum(r[2] * r[3] for r in rects)
        stats.append({"name": name, "title": title, "page": page, "source": f"stickers_src/{fname}.png", "rects": len(rects), "colors": int(colors), "cells": int(cells), "bytes": len(text.encode("utf-8"))})
        small = Image.new("RGB", (144, 144), (70, 70, 84))
        small.paste(img.resize((144, 144), Image.LANCZOS), (0, 0), img.resize((144, 144), Image.LANCZOS))
        pairs.append((small, draw(rects)))
        print(f"{name:12s} 사각형 {len(rects):3d}  색 {colors}  {len(text.encode('utf-8'))} 바이트")
    with open(os.path.join(HERE, "stickers.json"), "w", encoding="utf-8") as fh:
        json.dump(stats, fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    # 비교 그림: 한 칸에 원본(왼쪽)과 모자이크(오른쪽)
    cols, pad = 5, 8
    cw, ch = 144 * 2 + pad * 2, 144 + pad
    sheet = Image.new("RGB", (cols * cw + pad, 3 * ch + pad), (40, 40, 50))
    for i, (a, b) in enumerate(pairs):
        x, y = pad + (i % cols) * cw, pad + (i // cols) * ch
        sheet.paste(a, (x, y))
        sheet.paste(b, (x + 144 + pad // 2, y))
    out = os.path.join(GAME, "docs", "preview", "stickers.jpg")
    sheet.save(out, "JPEG", quality=85, optimize=True)
    print(f"합계: 사각형 {sum(s['rects'] for s in stats)}개, {sum(s['bytes'] for s in stats)} 바이트 -> {out} ({os.path.getsize(out) // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
