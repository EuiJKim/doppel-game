"""임의의 메시를 상자 파트 묶음으로 어림한다 (복셀로 채운 뒤 같은 색 칸을 큰 상자로 합친다).

결과는 계단처럼 각진다. 손으로 설계한 파트 조합(parts.Kit)이 없을 때 쓰는 마지막 수단이다.
"""

from __future__ import annotations

import numpy as np

from . import ops
from .core import MeshData
from .parts import Kit


def _inside_grid(mesh: MeshData, origin: np.ndarray, shape, pitch: float) -> np.ndarray:
    """칸의 가운데가 메시 안에 있는지. 세로(+Y) 광선이 면을 나가는 횟수 - 들어가는 횟수가 양수면 안이다.

    껍질 여러 개가 겹친 메시(파트 조합에서 만든 것)도 바르게 센다.
    """
    nx, ny, nz = shape
    tri = mesh.v[mesh.f]
    fn = mesh.face_normals()
    keep = np.abs(fn[:, 1]) > 1e-9
    tri, sign = tri[keep], np.sign(fn[keep, 1])
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    ys = origin[1] + np.arange(ny) * pitch
    occ = np.zeros(shape, dtype=bool)
    den = (b[:, 2] - c[:, 2]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 2] - c[:, 2])
    ok = np.abs(den) > 1e-14
    den = np.where(ok, den, 1.0)
    for i in range(nx):
        px = origin[0] + i * pitch + pitch * 1.37e-4  # 모서리를 정확히 지나지 않게 아주 조금 비킨다
        for k in range(nz):
            pz = origin[2] + k * pitch + pitch * 2.11e-4
            w0 = ((b[:, 2] - c[:, 2]) * (px - c[:, 0]) + (c[:, 0] - b[:, 0]) * (pz - c[:, 2])) / den
            w1 = ((c[:, 2] - a[:, 2]) * (px - c[:, 0]) + (a[:, 0] - c[:, 0]) * (pz - c[:, 2])) / den
            w2 = 1 - w0 - w1
            hit = ok & (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
            if not hit.any():
                continue
            hy = w0[hit] * a[hit, 1] + w1[hit] * b[hit, 1] + w2[hit] * c[hit, 1]
            above = hy[None, :] > ys[:, None]
            occ[i, :, k] = (above * sign[hit][None, :]).sum(axis=1) > 0
    return occ


def voxel_kit(mesh: MeshData, pitch: float | None = None, max_colors: int = 6, material: str = "SmoothPlastic", target_cells: int = 14) -> Kit:
    """pitch: 복셀 한 칸의 크기(스터드). 안 주면 가장 긴 변을 target_cells 칸으로 나눈다.

    칸의 가운데가 메시 안에 있을 때만 채운다. 그래서 칸보다 얇은 부분(칼날 등)은 사라질 수 있다.
    """
    from scipy.spatial import cKDTree

    mesh = ops.quantize_colors(mesh, max_colors)
    lo, hi = mesh.bounds()
    pitch = pitch or float((hi - lo).max()) / target_cells
    shape = tuple(int(n) for n in np.maximum(np.ceil((hi - lo) / pitch - 1e-9), 1))
    origin = lo + pitch / 2  # 첫 칸의 가운데
    occ = _inside_grid(mesh, origin, shape, pitch)
    idx = np.argwhere(occ)
    if len(idx) == 0:
        raise ValueError("채워진 칸이 없다. pitch 를 줄여라.")
    centres = origin + idx * pitch
    face_col = mesh.cc.astype(np.float64).mean(axis=1).round().astype(np.uint8)
    pal, face_idx = np.unique(face_col, axis=0, return_inverse=True)
    _, near = cKDTree(mesh.v[mesh.f].mean(axis=1)).query(centres)
    col = -np.ones(occ.shape, dtype=np.int64)
    col[tuple(idx.T)] = face_idx.reshape(-1)[near]
    kit = Kit(mesh.name)
    done = np.zeros(occ.shape, dtype=bool)
    nx, ny, nz = occ.shape
    for x, y, z in idx:
        if done[x, y, z]:
            continue
        c = col[x, y, z]

        def free(sl):
            return bool(np.all(col[sl] == c) and not done[sl].any())

        x1 = x + 1
        while x1 < nx and free((slice(x1, x1 + 1), slice(y, y + 1), slice(z, z + 1))):
            x1 += 1
        z1 = z + 1
        while z1 < nz and free((slice(x, x1), slice(y, y + 1), slice(z1, z1 + 1))):
            z1 += 1
        y1 = y + 1
        while y1 < ny and free((slice(x, x1), slice(y1, y1 + 1), slice(z, z1))):
            y1 += 1
        done[x:x1, y:y1, z:z1] = True
        a = origin + (np.array([x, y, z]) - 0.5) * pitch
        b = origin + (np.array([x1, y1, z1]) - 0.5) * pitch
        kit.block(tuple(b - a), tuple((a + b) / 2), color=tuple(int(v) for v in pal[c]), material=material, name=f"V{len(kit.parts) + 1}")
    return kit
