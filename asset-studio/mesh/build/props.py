"""소품: 바위, 상자, 통."""

from __future__ import annotations

import numpy as np

from .. import ops
from ..parts import Kit
from .common import Asset, blob, shade


def rock(seed=0, tris=120, size=4.0, flat=0.22, moss=True, color=(128, 126, 122)) -> Asset:
    """각진 로우폴리 바위. size: 가장 긴 변(스터드)."""
    rng = np.random.default_rng(seed)
    radii = np.array([1.0, rng.uniform(0.55, 0.85), rng.uniform(0.7, 0.95)])
    mesh = blob("rock", rng, tris, radii, rough=0.22, flat_bottom=flat, color=color)
    mesh = ops.normalize(mesh, max_size=size)
    mesh = ops.color_by_height(mesh, [(0.0, shade(color, 0.72)), (0.6, color), (1.0, shade(color, 1.18))])
    if moss:
        up = mesh.face_normals()[:, 1] > 0.78
        mesh.cc[up] = np.array([96, 132, 72], np.uint8)
    mesh = ops.jitter_face_colors(mesh, 0.07, seed)

    # 파트 조합: 가운데 상자 둘레에 쐐기 4개와 모서리쐐기 4개를 기대 세워 각진 둔덕을 만든다
    inner = Kit("rock")
    s = float(size)
    cw, cd, ch = s * 0.5, s * rng.uniform(0.34, 0.44), s * rng.uniform(0.34, 0.46)
    wd = s * 0.2
    top_col, top_mat = ((96, 132, 72), "Grass") if moss else (shade(color, 1.15), "Slate")
    inner.block((cw, ch, cd), (0, ch / 2, 0), color=color, material="Slate", name="Core")
    inner.block((cw * 0.8, ch * 0.16, cd * 0.8), (0, ch * 1.06, 0), (0, rng.uniform(-15, 15), 0), top_col, top_mat, "Cap")
    hs = [ch * rng.uniform(0.6, 1.0) for _ in range(4)]
    spots = [((cw, wd), (0, -(cd / 2 + wd / 2))), ((cd, wd), (-(cw / 2 + wd / 2), 0)), ((cw, wd), (0, cd / 2 + wd / 2)), ((cd, wd), (cw / 2 + wd / 2, 0))]
    for k, ((lx, lz), (px, pz)) in enumerate(spots):
        inner.wedge((lx, hs[k], lz), (px, hs[k] / 2, pz), (0, 90 * k, 0), shade(color, 0.86 + 0.07 * k), "Slate", f"Slope{k + 1}")
    quads = [(-1, 1, 1, 2), (1, 1, 2, 3), (1, -1, 3, 0), (-1, -1, 0, 1)]
    for k, (qx, qz, a, b) in enumerate(quads):
        hc = min(hs[a], hs[b]) * 0.9
        inner.corner((wd, hc, wd), (qx * (cw / 2 + wd / 2), hc / 2, qz * (cd / 2 + wd / 2)), (0, 90 * k, 0), shade(color, 0.8), "Slate", f"Corner{k + 1}")
    kit = Kit("rock").add(inner, rot=(0, rng.uniform(0, 90), 0))
    kit.scale(s / float((kit.bounds()[1] - kit.bounds()[0]).max()))
    kit.ground()
    return Asset("rock", mesh, kit)


def crate(seed=0, tris=300, size=4.0, color=(150, 108, 62)) -> Asset:
    """나무 상자. 테두리 각목과 X 자 버팀목이 있다."""
    rng = np.random.default_rng(seed)
    s, t = float(size), float(size) * 0.11
    dark, light = shade(color, 0.78), shade(color, 1.12)
    kit = Kit("crate")
    kit.block((s - t, s - t, s - t), (0, s / 2, 0), color=dark, material="WoodPlanks", name="Core")
    h = s / 2 - t / 2
    for a in (-1, 1):
        for b in (-1, 1):
            kit.block((s, t, t), (0, s / 2 + a * h, b * h), color=light, material="Wood", name="BeamX")
            kit.block((t, s, t), (a * h, s / 2, b * h), color=light, material="Wood", name="BeamY")
            kit.block((t, t, s), (a * h, s / 2 + b * h, 0), color=light, material="Wood", name="BeamZ")
    brace = (s - t) * 1.32
    flip = 1 if rng.random() < 0.5 else -1
    off = s / 2 - t * 0.35
    for sgn in (-1, 1):
        kit.block((t * 0.8, brace, t * 0.5), (0, s / 2, sgn * off), (0, 0, 45 * flip * sgn), color, "Wood", "BraceZ")
        kit.block((t * 0.5, brace, t * 0.8), (sgn * off, s / 2, 0), (45 * flip * sgn, 0, 0), color, "Wood", "BraceX")
    mesh = ops.bake_ao(kit.to_mesh(), 0.55, seed=seed)
    return Asset("crate", mesh, kit)


def barrel(seed=0, tris=400, height=4.5, diameter=3.2, color=(140, 96, 54)) -> Asset:
    """나무 통. 가운데가 볼록하고 쇠테가 둘러져 있다."""
    del seed
    h, d = float(height), float(diameter)
    iron = (70, 72, 78)
    kit = Kit("barrel")
    kit.cylinder(h, d * 0.88, (0, h / 2, 0), color=shade(color, 0.9), material="WoodPlanks", name="Body")
    kit.cylinder(h * 0.56, d, (0, h / 2, 0), color=color, material="WoodPlanks", name="Belly")
    for i, y in enumerate((0.18, 0.5, 0.82)):
        kit.cylinder(h * 0.06, d * (1.04 if i == 1 else 0.93), (0, h * y, 0), color=iron, material="Metal", name=f"Hoop{i + 1}")
    kit.cylinder(h * 0.04, d * 0.74, (0, h * 0.985, 0), color=shade(color, 0.7), material="Wood", name="Lid")
    mesh = ops.bake_ao(kit.to_mesh(), 0.4)
    return Asset("barrel", mesh, kit)
