"""무기: 검, 도끼. 파트 조합으로 설계하고 같은 모양을 메시로도 만든다."""

from __future__ import annotations

import numpy as np

from .. import ops
from ..parts import Kit, orient
from .common import Asset, shade

STEEL = (196, 202, 212)
GOLD = (212, 168, 62)
GRIP = (84, 56, 40)


def sword(seed=0, tris=500, length=6.0, blade=STEEL, gem=(220, 50, 60)) -> Asset:
    """한손검. 날끝이 위(+Y)를 본다. 붙임점 'Grip' 이 손잡이 가운데에 있다."""
    rng = np.random.default_rng(seed)
    L = float(length)
    w = L * rng.uniform(0.085, 0.11)  # 날 너비
    th = L * 0.022  # 날 두께
    grip_len, guard_y = L * 0.2, L * 0.2
    blade_len = L * 0.66
    tip = L - guard_y - blade_len - L * 0.04
    kit = Kit("sword")
    kit.ball(L * 0.07, (0, L * 0.035, 0), color=GOLD, material="Metal", name="Pommel")
    kit.cylinder(grip_len, L * 0.045, (0, L * 0.06 + grip_len / 2, 0), color=GRIP, material="Leather", name="Grip")
    gy = guard_y + L * 0.06
    kit.block((w * 3.0, L * 0.035, th * 3.2), (0, gy, 0), color=GOLD, material="Metal", name="Guard")
    for sgn in (-1, 1):
        kit.wedge((th * 3.2, L * 0.05, w * 0.5), (sgn * w * 1.75, gy + L * 0.008, 0), (0, sgn * 90, 180), GOLD, "Metal", "GuardTip")
    kit.ball(L * 0.04, (0, gy, th * 1.6), color=gem, material="Neon", name="Gem")
    by = gy + L * 0.0175
    kit.block((w, blade_len, th), (0, by + blade_len / 2, 0), color=blade, material="Metal", name="Blade")
    kit.block((w * 0.28, blade_len * 0.86, th * 1.5), (0, by + blade_len * 0.45, 0), color=shade(blade, 0.8), material="Metal", name="Fuller")
    ty = by + blade_len
    kit.wedge((th, tip, w / 2), (-w / 4, ty + tip / 2, 0), (0, 90, 0), blade, "Metal", "TipL")
    kit.wedge((th, tip, w / 2), (w / 4, ty + tip / 2, 0), (0, -90, 0), blade, "Metal", "TipR")
    kit.attach("Grip", (0, L * 0.06 + grip_len / 2, 0))
    mesh = ops.bake_ao(kit.to_mesh(), 0.35, seed=seed)
    return Asset("sword", mesh, kit)


def axe(seed=0, tris=400, length=6.0, head=STEEL) -> Asset:
    """한손 도끼. 날은 +X 쪽."""
    del seed
    L = float(length)
    kit = Kit("axe")
    kit.cylinder(L, L * 0.05, (0, L / 2, 0), color=GRIP, material="Wood", name="Handle")
    kit.cylinder(L * 0.03, L * 0.065, (0, L * 0.015, 0), color=shade(GRIP, 0.7), material="Wood", name="Butt")
    hy = L * 0.82
    hh, hw, ht = L * 0.17, L * 0.13, L * 0.06
    dark = shade(head, 0.7)
    kit.block((hw, hh, ht), (0, hy, 0), color=dark, material="Metal", name="Head")
    kit.block((hw * 0.5, hh * 0.6, ht * 0.9), (-hw * 0.7, hy, 0), color=dark, material="Metal", name="Poll")
    # 날: 쐐기 두 개가 등을 맞대고 +X 쪽으로 얇아진다. 날 길이는 머리보다 길다(아래로 수염처럼 내려온다)
    edge_h, edge_d = hh * 1.9, hw * 1.5
    ex, ey = hw / 2 + edge_d / 2, hy - hh * 0.25
    kit.wedge((edge_h, ht / 2, edge_d), (ex, ey, ht / 4), orient(up="+z", back="-x"), head, "Metal", "EdgeA")
    kit.wedge((edge_h, ht / 2, edge_d), (ex, ey, -ht / 4), orient(up="-z", back="-x"), head, "Metal", "EdgeB")
    kit.cylinder(L * 0.02, L * 0.07, (0, L * 0.995, 0), color=dark, material="Metal", name="Cap")
    kit.attach("Grip", (0, L * 0.25, 0))
    mesh = ops.bake_ao(kit.to_mesh(), 0.35)
    return Asset("axe", mesh, kit)
