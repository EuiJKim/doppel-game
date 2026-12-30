"""지형 조각: 높낮이가 있는 네모난 땅 한 장."""

from __future__ import annotations

import numpy as np

from .. import ops
from ..core import MeshData
from ..parts import Kit
from .common import Asset, Lattice, orient_outward

SAND = (214, 196, 150)
GRASS = (104, 158, 84)
ROCK = (128, 124, 118)
SNOW = (236, 240, 244)


def _height(lat: Lattice, x, z, size, relief, island):
    h = lat.fbm(x / size * 3.0 + 3.0, z / size * 3.0 + 7.0, 4)
    h = np.clip((h - 0.28) / 0.5, 0, 1) ** 1.3
    if island:
        r = np.sqrt(x * x + z * z) / (size / 2)
        h = h * np.clip(1.25 - r * r, 0, 1)
    return h * relief


def _palette(t, slope):
    """높이 비율 t(0~1)와 기울기로 (색, 재질 이름) 을 고른다."""
    if t > 0.8:
        return SNOW, "Snow"
    if slope > 0.9 or t > 0.6:
        return ROCK, "Rock"
    if t < 0.07:
        return SAND, "Sand"
    return GRASS, "Grass"


def terrain(seed=0, tris=900, size=48.0, relief=14.0, base=2.0, island=True, cells=6) -> Asset:
    """size x size 스터드 땅 조각. 옆면과 밑면이 막혀 있다.

    tris 로 격자 촘촘함을 정한다. cells: 파트 조합에서 한 변의 기둥 수.
    """
    lat = Lattice(seed)
    S = float(size)
    n = max(int((np.sqrt(4 + 2 * (tris - 2)) - 2) // 2), 2)  # 2n² + 4n + 2 <= tris
    xs = np.linspace(-S / 2, S / 2, n + 1)
    gx, gz = np.meshgrid(xs, xs, indexing="ij")
    gy = _height(lat, gx, gz, S, relief, island) + base
    top = np.stack([gx, gy, gz], axis=-1).reshape(-1, 3)

    def idx(i, j):
        return i * (n + 1) + j

    f = []
    for i in range(n):
        for j in range(n):
            a, b, c, d = idx(i, j), idx(i + 1, j), idx(i + 1, j + 1), idx(i, j + 1)
            if (i + j) % 2 == 0:
                f += [[a, c, b], [a, d, c]]
            else:
                f += [[a, d, b], [b, d, c]]
    n_top = len(f)
    # 테두리를 따라 아래 고리를 만들고 옆면과 밑면을 막는다
    border = [idx(i, 0) for i in range(n)] + [idx(n, j) for j in range(n)] + [idx(i, n) for i in range(n, 0, -1)] + [idx(0, j) for j in range(n, 0, -1)]
    low = top[border].copy()
    low[:, 1] = 0.0
    v = np.vstack([top, low])
    m = len(border)
    b0 = len(top)
    for k in range(m):
        k2 = (k + 1) % m
        f += [[border[k], border[k2], b0 + k2], [border[k], b0 + k2, b0 + k]]
    corners = [0, n, 2 * n, 3 * n]
    f += [[b0 + corners[0], b0 + corners[1], b0 + corners[2]], [b0 + corners[0], b0 + corners[2], b0 + corners[3]]]
    # 밑면 사각형의 변 위에 놓인 고리 꼭짓점을 그대로 두면 틈(T 자 이음)이 생기므로 부채꼴로 다시 막는다
    f = f[:-2]
    centre = len(v)
    v = np.vstack([v, [[0.0, 0.0, 0.0]]])
    for k in range(m):
        f.append([b0 + k, b0 + (k + 1) % m, centre])
    f = np.array(f)
    # 윗면은 +Y 를 보게, 전체는 바깥을 보게
    f = orient_outward(v, f)
    mesh = MeshData("terrain", v, f)
    fn = mesh.face_normals()
    cen_y = v[f].mean(axis=1)[:, 1]
    cols = np.zeros((len(f), 3), np.uint8)
    for fi in range(len(f)):
        if fi < n_top:
            slope = np.sqrt(max(1 - fn[fi, 1] ** 2, 0)) / max(abs(fn[fi, 1]), 1e-6)
            cols[fi] = _palette((cen_y[fi] - base) / relief, slope)[0]
        else:
            cols[fi] = (112, 92, 72)  # 흙 단면
    mesh.set_face_colors(cols)
    mesh = ops.jitter_face_colors(mesh, 0.05, seed)

    # 파트 조합: 거친 격자의 기둥들. 높이는 1스터드 단위로 맞춘다
    g = int(cells)
    cs = S / g
    kit = Kit("terrain")
    cx = (np.arange(g) + 0.5) * cs - S / 2
    for i in range(g):
        for j in range(g):
            sx, sz = np.meshgrid(cx[i] + np.linspace(-0.4, 0.4, 3) * cs, cx[j] + np.linspace(-0.4, 0.4, 3) * cs)
            hs = _height(lat, sx, sz, S, relief, island)
            hh = float(np.round((hs.mean() + hs.max()) / 2)) + base
            slope = float(hs.max() - hs.min()) / cs
            col, mat = _palette((hh - base) / relief, slope * 1.2)
            kit.block((cs, hh, cs), (cx[i], hh / 2, cx[j]), color=col, material=mat, name=f"Cell_{i}_{j}")
    return Asset("terrain", mesh, kit)
