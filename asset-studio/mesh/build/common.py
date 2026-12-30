"""생성기들이 같이 쓰는 작은 도구."""

from __future__ import annotations

import math
from dataclasses import dataclass, field

import numpy as np

from ..core import MeshData
from ..parts import Kit


@dataclass
class Asset:
    name: str
    mesh: MeshData
    kit: Kit
    info: dict = field(default_factory=dict)


def orient_outward(v: np.ndarray, f: np.ndarray) -> np.ndarray:
    """닫힌 메시의 부피가 양수가 되게 면 방향을 맞춘다."""
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    vol = np.einsum("ij,ij->i", a, np.cross(b, c)).sum()
    return f[:, ::-1].copy() if vol < 0 else f


def hull_mesh(name: str, pts: np.ndarray, color=(160, 160, 160)) -> MeshData:
    """점들의 볼록 껍질. 로우폴리 바위·나뭇잎 덩어리에 쓴다. 항상 닫힌 메시가 나온다."""
    from scipy.spatial import ConvexHull

    hull = ConvexHull(pts)
    used = np.unique(hull.simplices)
    remap = -np.ones(len(pts), dtype=np.int64)
    remap[used] = np.arange(len(used))
    v = pts[used]
    f = remap[hull.simplices]
    c = v.mean(axis=0)
    a, b, d = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    flip = np.einsum("ij,ij->i", np.cross(b - a, d - a), a - c) < 0
    f[flip] = f[flip][:, ::-1]
    return MeshData(name, v, f, np.tile(np.array(color, np.uint8), (len(f), 1)))


def blob(name, rng, tris: int, radii, center=(0, 0, 0), rough: float = 0.25, flat_bottom: float | None = None, color=(160, 160, 160)) -> MeshData:
    """울퉁불퉁한 덩어리 (점들의 볼록 껍질). 삼각형 수가 tris 를 넘지 않는 선에서 가장 가깝게 맞춘다.

    flat_bottom: 0~1. 아래에서 이 비율만큼을 잘라 평평한 바닥을 만든다.
    """
    sub = int(rng.integers(0, 2**31 - 1))
    n = max((tris + 4) // 2, 6)
    best = None
    for _ in range(10):
        r2 = np.random.default_rng(sub)
        d = r2.normal(size=(n, 3))
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        pts = d * (1.0 + r2.uniform(-rough, rough, size=(n, 1)))
        if flat_bottom is not None:
            pts[:, 1] = np.maximum(pts[:, 1], -1.0 + 2.0 * flat_bottom)
        m = hull_mesh(name, pts * np.array(radii, float) + np.array(center, float), color)
        if m.tri_count <= tris and (best is None or m.tri_count > best.tri_count):
            best = m
        if m.tri_count > tris:
            n = max(int(n * 0.9) - 1, 6) if best is None else n
            if best is not None:
                break
        elif m.tri_count >= tris * 0.9:
            break
        else:
            n = int(n * min(tris / m.tri_count, 1.6)) + 1
    return best if best is not None else m


def points_for_tris(tris: int) -> int:
    return max((tris + 4) // 2, 6)


def ring(n: int, radius: float, y: float, rng=None, jitter: float = 0.0, center=(0.0, 0.0), phase: float = 0.0) -> np.ndarray:
    ang = phase + np.arange(n) * 2 * math.pi / n
    r = np.full(n, radius)
    if rng is not None and jitter > 0:
        r = r * (1 + rng.uniform(-jitter, jitter, n))
    return np.stack([center[0] + np.cos(ang) * r, np.full(n, y), center[1] + np.sin(ang) * r], axis=1)


def loft(name: str, rings: list[np.ndarray], color=(160, 160, 160), tip: np.ndarray | None = None) -> MeshData:
    """고리들을 차례로 이어 관 모양을 만든다. 양 끝은 뚜껑으로 막는다(tip 이 있으면 위쪽은 뾰족하게)."""
    n = len(rings[0])
    v = np.vstack(rings + ([np.asarray(tip, float)[None, :]] if tip is not None else []))
    f = []
    for k in range(len(rings) - 1):
        a, b = k * n, (k + 1) * n
        for i in range(n):
            j = (i + 1) % n
            f.append([a + i, b + i, b + j])
            f.append([a + i, b + j, a + j])
    for i in range(1, n - 1):  # 아래 뚜껑
        f.append([0, i, i + 1])
    top = (len(rings) - 1) * n
    if tip is not None:
        t = len(rings) * n
        for i in range(n):
            f.append([top + i, t, top + (i + 1) % n])
    else:
        for i in range(1, n - 1):
            f.append([top, top + i + 1, top + i])
    f = orient_outward(v, np.array(f))
    return MeshData(name, v, f, np.tile(np.array(color, np.uint8), (len(f), 1)))


class Lattice:
    """씨앗으로 정해지는 2차원 값 잡음 (여러 옥타브를 더한 fbm)."""

    def __init__(self, seed: int, size: int = 64):
        self.grid = np.random.default_rng(seed).random((size, size))
        self.size = size

    def _value(self, x, z):
        xi, zi = np.floor(x).astype(int), np.floor(z).astype(int)
        tx, tz = x - xi, z - zi
        tx, tz = tx * tx * (3 - 2 * tx), tz * tz * (3 - 2 * tz)
        g, s = self.grid, self.size
        a, b = g[xi % s, zi % s], g[(xi + 1) % s, zi % s]
        c, d = g[xi % s, (zi + 1) % s], g[(xi + 1) % s, (zi + 1) % s]
        return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz

    def fbm(self, x, z, octaves: int = 4, gain: float = 0.5):
        x, z = np.asarray(x, float), np.asarray(z, float)
        total, amp, norm, freq = 0.0, 1.0, 0.0, 1.0
        for o in range(octaves):
            total = total + amp * self._value(x * freq + o * 17.3, z * freq + o * 5.1)
            norm += amp
            amp *= gain
            freq *= 2.0
        return total / norm


def shade(color, k: float):
    return tuple(int(max(0, min(255, c * k))) for c in color)
