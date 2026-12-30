"""건물 조각: 오두막, 탑. 파트 조합으로 설계한다."""

from __future__ import annotations

import numpy as np

from .. import ops
from ..parts import Kit
from .common import Asset, shade

WALL = (226, 214, 188)
TIMBER = (96, 68, 46)
ROOF = (168, 72, 56)
STONE = (140, 138, 134)


def hut(seed=0, tris=700, width=14.0, depth=11.0, wall_height=7.0, roof=ROOF, wall=WALL) -> Asset:
    """박공지붕 오두막. 문은 -Z 쪽, 창문은 +X 쪽."""
    rng = np.random.default_rng(seed)
    W, D, H = float(width), float(depth), float(wall_height)
    t = 0.6
    kit = Kit("hut")
    kit.block((W + 1.2, 0.8, D + 1.2), (0, 0.4, 0), color=STONE, material="Cobblestone", name="Base")
    y0 = 0.8
    yc = y0 + H / 2
    door_w, door_h = 3.0, 5.2
    side = (W - door_w) / 2
    # 앞벽(-Z): 문 양옆과 문 위
    for sgn in (-1, 1):
        kit.block((side, H, t), (sgn * (door_w / 2 + side / 2), yc, -D / 2 + t / 2), color=wall, material="Plaster", name="FrontWall")
    kit.block((door_w, H - door_h, t), (0, y0 + door_h + (H - door_h) / 2, -D / 2 + t / 2), color=wall, material="Plaster", name="Lintel")
    kit.block((door_w - 0.3, door_h, 0.3), (0, y0 + door_h / 2, -D / 2 + t / 2), color=shade(TIMBER, 1.25), material="WoodPlanks", name="Door")
    kit.ball(0.36, (door_w / 2 - 0.6, y0 + door_h * 0.48, -D / 2 + 0.05), color=(210, 170, 70), material="Metal", name="Knob")
    kit.block((W, H, t), (0, yc, D / 2 - t / 2), color=wall, material="Plaster", name="BackWall")
    # 왼벽(-X)은 통짜, 오른벽(+X)은 창문 구멍을 남기고 네 조각
    inner = D - 2 * t
    kit.block((t, H, inner), (-W / 2 + t / 2, yc, 0), color=wall, material="Plaster", name="LeftWall")
    win_w, win_h, sill = 3.0, 2.6, 2.4
    x = W / 2 - t / 2
    kit.block((t, sill, inner), (x, y0 + sill / 2, 0), color=wall, material="Plaster", name="RightLow")
    top_h = H - sill - win_h
    kit.block((t, top_h, inner), (x, y0 + sill + win_h + top_h / 2, 0), color=wall, material="Plaster", name="RightHigh")
    seg = (inner - win_w) / 2
    for sgn in (-1, 1):
        kit.block((t, win_h, seg), (x, y0 + sill + win_h / 2, sgn * (win_w / 2 + seg / 2)), color=wall, material="Plaster", name="RightSide")
    kit.block((0.15, win_h, win_w), (x, y0 + sill + win_h / 2, 0), color=(170, 210, 230), material="Glass", name="Window", transparency=0.45, collide=False)
    kit.block((t + 0.3, 0.3, win_w + 0.6), (x, y0 + sill - 0.15, 0), color=TIMBER, material="Wood", name="Sill")
    kit.block((0.25, win_h, 0.25), (x + 0.1, y0 + sill + win_h / 2, 0), color=TIMBER, material="Wood", name="Mullion")
    # 모서리 기둥과 들보
    for sx in (-1, 1):
        for sz in (-1, 1):
            kit.block((t + 0.25, H, t + 0.25), (sx * (W / 2 - t / 2), yc, sz * (D / 2 - t / 2)), color=TIMBER, material="Wood", name="Post")
    for sz in (-1, 1):
        kit.block((W + 0.3, 0.6, t + 0.3), (0, y0 + H - 0.3, sz * (D / 2 - t / 2)), color=TIMBER, material="Wood", name="Beam")
    # 박공: 벽 삼각형과 지붕 쐐기 두 장
    rh = D * rng.uniform(0.34, 0.42)
    ry = y0 + H
    over = 1.0
    for sx in (-1, 1):
        kit.wedge((t, rh * 0.9, D / 2 - 0.2), (sx * (W / 2 - t / 2), ry + rh * 0.45, -(D / 4 - 0.1)), (0, 0, 0), wall, "Plaster", "GableF")
        kit.wedge((t, rh * 0.9, D / 2 - 0.2), (sx * (W / 2 - t / 2), ry + rh * 0.45, D / 4 - 0.1), (0, 180, 0), wall, "Plaster", "GableB")
    half = D / 2 + over
    full_h = rh * half / (D / 2)
    kit.wedge((W + 2 * over, full_h, half), (0, ry - (full_h - rh) + full_h / 2 + 0.25, -half / 2), (0, 0, 0), roof, "ClayRoofTiles", "RoofF")
    kit.wedge((W + 2 * over, full_h, half), (0, ry - (full_h - rh) + full_h / 2 + 0.25, half / 2), (0, 180, 0), roof, "ClayRoofTiles", "RoofB")
    kit.block((W + 2 * over + 0.2, 0.4, 0.7), (0, ry + rh + 0.25, 0), color=shade(roof, 0.7), material="Wood", name="Ridge")
    cx = -W * 0.26
    kit.block((1.6, rh + 2.2, 1.6), (cx, ry + (rh + 2.2) / 2, D * 0.2), color=shade(STONE, 0.85), material="Brick", name="Chimney")
    kit.block((2.0, 0.4, 2.0), (cx, ry + rh + 2.4, D * 0.2), color=shade(STONE, 0.65), material="Slate", name="ChimneyCap")
    mesh = ops.bake_ao(kit.to_mesh(), 0.5, seed=seed)
    return Asset("hut", mesh, kit)


def tower(seed=0, tris=900, diameter=10.0, height=22.0, stone=STONE, roof=(70, 92, 140)) -> Asset:
    """둥근 돌탑. 위에 톱니 난간과 뾰족지붕이 있다."""
    rng = np.random.default_rng(seed)
    d, h = float(diameter), float(height)
    kit = Kit("tower")
    kit.cylinder(1.2, d * 1.12, (0, 0.6, 0), color=shade(stone, 0.8), material="Cobblestone", name="Foot")
    kit.cylinder(h, d, (0, h / 2, 0), color=stone, material="Brick", name="Shaft")
    kit.cylinder(1.0, d * 1.18, (0, h + 0.5, 0), color=shade(stone, 0.9), material="Cobblestone", name="Deck")
    n = 8
    r = d * 0.59 - 0.5
    for i in range(n):
        a = 360.0 * i / n
        ar = np.radians(a)
        kit.block((1.6, 1.6, 1.0), (np.cos(ar) * r, h + 1.8, -np.sin(ar) * r), (0, a + 90, 0), shade(stone, 1.05), "Cobblestone", "Merlon")
    kit.cylinder(3.2, d * 0.62, (0, h + 2.6, 0), color=shade(stone, 0.95), material="Brick", name="Turret")
    kit.pyramid((d * 0.8, d * 0.8), d * 0.75, (0, h + 4.2, 0), yaw=rng.uniform(0, 45), color=roof, material="Slate", name="Roof")
    kit.block((2.4, 4.4, 0.5), (0, 2.2, -d / 2 + 0.05), color=TIMBER, material="WoodPlanks", name="Door")
    for i, y in enumerate((0.42, 0.7)):
        a = np.radians(40 + 110 * i)
        kit.block((1.0, 2.2, 0.4), (np.sin(a) * d * 0.49, h * y, -np.cos(a) * d * 0.49), (0, -np.degrees(a), 0), (40, 44, 56), "Slate", "Slit")
    mesh = ops.bake_ao(kit.to_mesh(), 0.45, seed=seed)
    return Asset("tower", mesh, kit)
