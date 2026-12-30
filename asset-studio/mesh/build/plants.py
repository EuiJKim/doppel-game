"""식물: 침엽수(pine), 둥근 나무(tree)."""

from __future__ import annotations

import numpy as np

from .. import ops
from ..core import merge
from ..parts import Kit
from .common import Asset, blob, loft, ring, shade

BARK = (104, 76, 52)


def pine(seed=0, tris=160, height=14.0, tiers=3, leaf=(46, 110, 72)) -> Asset:
    """층층이 쌓인 원뿔 모양 침엽수."""
    rng = np.random.default_rng(seed)
    h = float(height)
    tiers = int(tiers)
    sides_t = 5 if tris < 120 else 6
    left = tris - (4 * sides_t - 4)
    sides = int(np.clip(left // (2 * tiers), 5, 12))
    tr = h * 0.05
    trunk = loft("trunk", [ring(sides_t, tr * 1.25, 0.0), ring(sides_t, tr * 0.8, h * 0.3)], BARK)
    parts = [trunk]
    y0, span = h * 0.2, h * 0.8
    lean = rng.uniform(-0.03, 0.03, 2) * h
    kit = Kit("pine")
    kit.cylinder(h * 0.3, tr * 2.2, (0, h * 0.15, 0), color=BARK, material="Wood", name="Trunk")
    for i in range(tiers):
        t = i / tiers
        base_y = y0 + span * t * 0.82
        top_y = min(base_y + span * (0.62 - 0.12 * i), h) if i < tiers - 1 else h
        rad = h * (0.30 - 0.19 * t)
        col = shade(leaf, 0.82 + 0.3 * t)
        c = lean * t
        cone = loft(f"tier{i}", [ring(sides, rad, base_y, rng, 0.12, c, rng.uniform(0, 1))], col, tip=np.array([c[0] * 1.2, top_y, c[1] * 1.2]))
        parts.append(cone)
        kit.pyramid((rad * 1.7, rad * 1.7), top_y - base_y, (c[0], base_y, c[1]), yaw=45.0 * (i % 2), color=col, material="Grass", name=f"Tier{i + 1}_")
    mesh = merge(parts, "pine")
    mesh = ops.jitter_face_colors(mesh, 0.06, seed)
    return Asset("pine", mesh, kit)


def tree(seed=0, tris=320, height=12.0, blobs=4, leaf=(88, 150, 70)) -> Asset:
    """굽은 줄기 위에 나뭇잎 덩어리가 얹힌 둥근 나무."""
    rng = np.random.default_rng(seed)
    h = float(height)
    blobs = int(blobs)
    sides = 6
    trunk_h = h * 0.52
    bend = rng.uniform(-0.06, 0.06, 2) * h
    rings = [
        ring(sides, h * 0.075, 0.0),
        ring(sides, h * 0.05, trunk_h * 0.5, center=bend * 0.6),
        ring(sides, h * 0.04, trunk_h, center=bend),
    ]
    trunk = loft("trunk", rings, BARK)
    budget_each = max((tris - trunk.tri_count) // blobs, 12)
    parts = [trunk]
    kit = Kit("tree")
    kit.cylinder(trunk_h, h * 0.11, (bend[0] * 0.5, trunk_h / 2, bend[1] * 0.5), color=BARK, material="Wood", name="Trunk")
    crown = np.array([bend[0], h * 0.7, bend[1]])
    for i in range(blobs):
        if i == 0:
            off, r = np.array([0, h * 0.06, 0]), h * 0.3
        else:
            ang = 2 * np.pi * (i / (blobs - 1)) + rng.uniform(-0.4, 0.4)
            off = np.array([np.cos(ang) * h * 0.24, rng.uniform(-0.1, 0.02) * h, np.sin(ang) * h * 0.24])
            r = h * rng.uniform(0.19, 0.25)
        col = shade(leaf, rng.uniform(0.85, 1.12))
        parts.append(blob(f"leaf{i}", rng, budget_each, (r, r * 0.85, r), crown + off, rough=0.16, color=col))
        kit.ball(r * 1.9, crown + off, color=col, material="Grass", name=f"Leaf{i + 1}")
    mesh = merge(parts, "tree")
    lo, hi = mesh.bounds()
    mesh.v[:, 1] *= h / (hi[1] - lo[1])
    kit.ground()
    # 위에서 빛이 오는 느낌: 위를 보는 면은 밝게, 아래를 보는 면은 어둡게
    ny = mesh.face_normals()[:, 1]
    leafy = np.arange(len(mesh.f)) >= trunk.tri_count
    k = np.where(leafy, 0.92 + 0.2 * ny, 1.0)
    mesh.cc = np.clip(mesh.cc * k[:, None, None], 0, 255).astype(np.uint8)
    mesh = ops.jitter_face_colors(mesh, 0.05, seed)
    return Asset("tree", mesh, kit)
