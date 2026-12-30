"""간단한 생물 몸체: 네발짐승. 블렌더 Skin 모디파이어로 뼈대에 살을 붙인다."""

from __future__ import annotations

import numpy as np

from .. import ops
from ..core import MeshData, from_bpy, merge, rbx_to_bl, reset_scene
from ..parts import Kit, unit_shape
from .common import Asset, shade


def _skin_mesh(points, radii, edges, subdiv: int) -> MeshData:
    import bpy

    reset_scene()
    me = bpy.data.meshes.new("skeleton")
    me.from_pydata([tuple(p) for p in rbx_to_bl(np.array(points))], edges, [])
    obj = bpy.data.objects.new("creature", me)
    bpy.context.scene.collection.objects.link(obj)
    skin = obj.modifiers.new("skin", "SKIN")
    for i, sv in enumerate(me.skin_vertices[0].data):
        sv.radius = (radii[i], radii[i])
        sv.use_root = i == 0
    skin.use_smooth_shade = True
    if subdiv > 0:
        sub = obj.modifiers.new("sub", "SUBSURF")
        sub.levels = subdiv
        sub.render_levels = subdiv
    return from_bpy(obj, "creature")


def creature(seed=0, tris=700, length=6.0, leg=0.5, neck=0.38, head=0.34, tail=0.5, color=(196, 138, 84), smooth=True) -> Asset:
    """네발짐승. length: 몸통 길이(스터드). 머리는 -Z(로블록스의 앞)를 본다.

    leg / neck / head / tail 은 몸통 길이에 대한 비율이다. 값을 바꾸면 개·말·사슴 비슷한 체형이 나온다.
    """
    rng = np.random.default_rng(seed)
    L = float(length)
    leg_len = L * leg * rng.uniform(0.92, 1.08)
    body_r = L * rng.uniform(0.17, 0.21)
    hip_y = leg_len + body_r * 0.6
    sh_z, hip_z = -L / 2, L / 2
    head_r = L * head * 0.5
    neck_top = np.array([0, hip_y + L * neck * 0.8, sh_z - L * neck * 0.55])
    head_c = neck_top + np.array([0, head_r * 0.3, -head_r * 0.9])
    snout = head_c + np.array([0, -head_r * 0.35, -head_r * 1.5])
    spread = body_r * 0.75
    pts, rad, edges = [], [], []

    def add(p, r, parent=None):
        pts.append(np.array(p, float))
        rad.append(float(r))
        if parent is not None:
            edges.append((parent, len(pts) - 1))
        return len(pts) - 1

    hip = add((0, hip_y, hip_z), body_r * 0.95)
    mid = add((0, hip_y + body_r * 0.08, 0), body_r * 0.88, hip)
    sh = add((0, hip_y + body_r * 0.05, sh_z), body_r, mid)
    nk = add(neck_top, body_r * 0.6, sh)
    hd = add(head_c, head_r, nk)
    add(snout, head_r * 0.55, hd)
    t1 = add((0, hip_y + body_r * 0.3, hip_z + L * tail * 0.5), body_r * 0.28, hip)
    add((0, hip_y + body_r * (0.3 + tail), hip_z + L * tail), body_r * 0.16, t1)
    for z, root in ((sh_z + body_r * 0.2, sh), (hip_z - body_r * 0.2, hip)):
        for sx in (-1, 1):
            thigh = add((sx * spread, hip_y - body_r * 0.55, z), body_r * 0.5, root)
            knee = add((sx * spread, leg_len * 0.5, z + body_r * 0.1), body_r * 0.38, thigh)
            add((sx * spread, body_r * 0.15, z), body_r * 0.33, knee)
    for sx in (-1, 1):
        ear = add(head_c + np.array([sx * head_r * 0.7, head_r * 0.9, head_r * 0.35]), head_r * 0.34, hd)
        add(head_c + np.array([sx * head_r * 0.95, head_r * 1.75, head_r * 0.45]), head_r * 0.2, ear)

    raw = _skin_mesh(pts, rad, edges, 1)
    if raw.tri_count > tris * 4:
        raw = _skin_mesh(pts, rad, edges, 0)
    eye_r = head_r * 0.2
    eye_tris = 2 * len(unit_shape("Ball")[1])
    body = ops.decimate_to(raw, max(tris - eye_tris, 60))
    lo, hi = body.bounds()
    # 색: 등은 기본색, 배는 밝게, 발끝과 코끝은 어둡게
    fn = body.face_normals()
    cen = body.v[body.f].mean(axis=1)
    cols = np.tile(np.array(color, float), (len(body.f), 1))
    cols[fn[:, 1] < -0.35] = shade(color, 1.28)
    cols[cen[:, 1] < lo[1] + leg_len * 0.22] = shade(color, 0.45)
    cols[cen[:, 2] < lo[2] + head_r * 0.5] = shade(color, 0.4)
    body.set_face_colors(np.clip(cols, 0, 255).astype(np.uint8))
    body = ops.jitter_face_colors(body, 0.04, seed)
    bv, bf = unit_shape("Ball")
    eyes = []
    for sx in (-1, 1):
        p = head_c + np.array([sx * head_r * 0.82, head_r * 0.25, -head_r * 0.45])
        eyes.append(MeshData("eye", bv * eye_r * 2 + p, bf, np.tile(np.array([24, 22, 26], np.uint8), (len(bf), 1))))
    mesh = merge([body] + eyes, "creature")
    mesh.smooth_angle = 50.0 if smooth else 0.0
    mesh = ops.normalize(mesh, ground=True)

    # 파트 조합: 같은 체형을 상자로
    kit = Kit("creature")
    dark = shade(color, 0.45)
    bw = body_r * 1.8
    kit.block((bw, bw, L + body_r), (0, hip_y, 0), color=color, material="SmoothPlastic", name="Body")
    kit.block((bw * 0.8, body_r * 0.3, L * 0.9), (0, hip_y - bw / 2, 0), color=shade(color, 1.28), material="SmoothPlastic", name="Belly")
    nvec = neck_top - np.array([0, hip_y, sh_z])
    pitch = np.degrees(np.arctan2(-nvec[2], nvec[1]))
    kit.block((body_r * 1.1, np.linalg.norm(nvec) + body_r, body_r * 1.1), (np.array([0, hip_y, sh_z]) + neck_top) / 2, (-pitch, 0, 0), color, "SmoothPlastic", "Neck")
    kit.block((head_r * 1.7, head_r * 1.6, head_r * 1.9), head_c, color=color, material="SmoothPlastic", name="Head")
    kit.block((head_r * 1.0, head_r * 0.9, head_r * 1.4), (head_c + snout) / 2 + np.array([0, 0, -head_r * 0.3]), color=shade(color, 1.15), material="SmoothPlastic", name="Snout")
    kit.block((head_r * 0.5, head_r * 0.35, head_r * 0.2), snout + np.array([0, head_r * 0.2, -head_r * 0.35]), color=dark, material="SmoothPlastic", name="Nose")
    for sx in (-1, 1):
        kit.wedge((head_r * 0.25, head_r * 0.8, head_r * 0.55), head_c + np.array([sx * head_r * 0.6, head_r * 1.15, head_r * 0.45]), (0, 180, 0), shade(color, 0.8), "SmoothPlastic", "Ear")
        kit.ball(eye_r * 2, head_c + np.array([sx * head_r * 0.86, head_r * 0.25, -head_r * 0.45]), color=(24, 22, 26), material="SmoothPlastic", name="Eye")
    lw = body_r * 0.62
    for z in (sh_z + body_r * 0.2, hip_z - body_r * 0.2):
        for sx in (-1, 1):
            kit.block((lw, hip_y - lw * 0.5, lw), (sx * spread, (hip_y + lw * 0.5) / 2, z), color=color, material="SmoothPlastic", name="Leg")
            kit.block((lw * 1.1, lw * 0.6, lw * 1.2), (sx * spread, lw * 0.3, z - lw * 0.1), color=dark, material="SmoothPlastic", name="Hoof")
    tvec = np.array([0, body_r * tail, L * tail])
    tp = np.degrees(np.arctan2(tvec[1], tvec[2]))
    kit.block((body_r * 0.4, body_r * 0.4, np.linalg.norm(tvec)), np.array([0, hip_y + body_r * 0.3, hip_z + body_r * 0.5]) + tvec / 2, (-tp, 0, 0), shade(color, 0.85), "SmoothPlastic", "Tail")
    kit.ground()
    return Asset("creature", mesh, kit)
