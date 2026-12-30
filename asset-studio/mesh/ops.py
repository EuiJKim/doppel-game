"""메시 손질 도구. 모두 MeshData 를 받아 새 MeshData 를 돌려준다(원본은 그대로)."""

from __future__ import annotations

import math

import numpy as np

from .core import MeshData, from_bpy, reset_scene, to_bpy


# ---------------------------------------------------------------- 정리


def weld(mesh: MeshData, tol: float = 1e-4) -> MeshData:
    """가까운 꼭짓점을 합치고, 넓이가 0인 삼각형을 지운다."""
    key = np.round(mesh.v / tol).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    f = inv[mesh.f]
    keep = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    out = mesh.copy()
    out.v, out.f, out.cc = mesh.v[first], f[keep], mesh.cc[keep]
    if mesh.uv is not None:
        out.uv = mesh.uv[keep]
    return out


def triangulate_object(obj):
    """블렌더 오브젝트의 면을 모두 삼각형으로 바꾼다 (제자리 수정)."""
    import bmesh

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def decimate_to(mesh: MeshData, budget: int) -> MeshData:
    """삼각형 수가 budget 이하가 될 때까지 줄인다 (블렌더 Decimate/Collapse)."""
    if mesh.tri_count <= budget:
        return mesh
    reset_scene()
    src = weld(mesh)
    obj = to_bpy(src, strict=False)
    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.use_collapse_triangulate = True
    ratio = budget / max(src.tri_count, 1)
    out = src
    for _ in range(8):
        mod.ratio = max(min(ratio, 1.0), 0.001)
        out = from_bpy(obj, mesh.name, mesh.smooth_angle)
        if out.tri_count <= budget:
            break
        ratio *= 0.92 * budget / out.tri_count
    out.meta = dict(mesh.meta)
    return out


def normalize(mesh: MeshData, height: float | None = None, max_size: float | None = None, ground: bool = True) -> MeshData:
    """축척과 원점을 정리한다.

    height: 높이(Y)가 이 스터드 값이 되게 고르게 늘이거나 줄인다.
    max_size: 가장 긴 변이 이 값이 되게 한다 (height 와 둘 중 하나만).
    ground: 가장 낮은 점을 y=0, XZ 가운데를 원점으로.
    """
    out = mesh.copy()
    size = out.size()
    if height is not None:
        out.v *= height / max(size[1], 1e-9)
    elif max_size is not None:
        out.v *= max_size / max(size.max(), 1e-9)
    if ground:
        lo, hi = out.bounds()
        out.v -= np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])
    return out


def transform(mesh: MeshData, matrix3=None, offset=(0, 0, 0), scale=1.0) -> MeshData:
    out = mesh.copy()
    v = out.v * scale
    if matrix3 is not None:
        v = v @ np.asarray(matrix3).T
    out.v = v + np.asarray(offset, float)
    return out


# ---------------------------------------------------------------- 색


def _lerp_ramp(t: np.ndarray, stops) -> np.ndarray:
    """stops: [(위치 0..1, (r,g,b)), ...] -> t 에 맞는 색."""
    pos = np.array([s[0] for s in stops], float)
    col = np.array([s[1] for s in stops], float)
    return np.stack([np.interp(t, pos, col[:, k]) for k in range(3)], axis=-1)


def color_by_height(mesh: MeshData, stops, per_face: bool = True) -> MeshData:
    """높이(Y)에 따라 색을 입힌다. stops 의 위치는 0(바닥)~1(꼭대기)."""
    out = mesh.copy()
    lo, hi = out.bounds()
    t = (out.v[:, 1] - lo[1]) / max(hi[1] - lo[1], 1e-9)
    tc = t[out.f]
    if per_face:
        tc = np.repeat(tc.mean(axis=1, keepdims=True), 3, axis=1)
    out.cc = np.clip(_lerp_ramp(tc, stops), 0, 255).astype(np.uint8)
    return out


def jitter_face_colors(mesh: MeshData, amount: float = 0.06, seed: int = 0) -> MeshData:
    """면마다 밝기를 조금씩 흔들어 로우폴리 느낌을 낸다."""
    out = mesh.copy()
    rng = np.random.default_rng(seed)
    k = 1.0 + rng.uniform(-amount, amount, size=(len(out.f), 1, 1))
    out.cc = np.clip(out.cc * k, 0, 255).astype(np.uint8)
    return out


def bake_ao(mesh: MeshData, strength: float = 0.6, rays: int = 24, seed: int = 0, max_dist: float | None = None) -> MeshData:
    """주변 가림(AO)을 꼭짓점 색에 굽는다. 면 가운데에서 반구 방향으로 광선을 쏴 가려진 비율만큼 어둡게.

    numpy 만으로 모든 삼각형과 겨룬다. 삼각형 수천 개까지는 몇 초면 끝난다.
    """
    out = mesh.copy()
    fn = mesh.face_normals()
    tri = mesh.v[mesh.f]
    cen = tri.mean(axis=1)
    diag = float(np.linalg.norm(mesh.size()))
    max_dist = max_dist or diag * 0.5
    rng = np.random.default_rng(seed)
    d = rng.normal(size=(rays, 3))
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    a, e1, e2 = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    occl = np.zeros(len(cen))
    weight = np.zeros(len(cen))
    for ray in d:
        facing = fn @ ray  # 면의 바깥쪽 반구에 있는 광선만 쓴다
        use = facing > 0.05
        if not use.any():
            continue
        o = cen[use] + fn[use] * (diag * 1e-4)
        # Möller–Trumbore: 광선 하나(방향 같음) x 모든 삼각형
        p = np.cross(ray, e2)
        det = np.einsum("ij,ij->i", e1, p)
        ok = np.abs(det) > 1e-12
        inv = np.where(ok, 1.0 / np.where(ok, det, 1.0), 0.0)
        hit = np.zeros(len(o), dtype=bool)
        for s in range(0, len(o), 256):
            oo = o[s : s + 256]
            tv = oo[:, None, :] - a[None, :, :]
            u = np.einsum("nmj,mj->nm", tv, p) * inv
            q = np.cross(tv, e1[None, :, :])
            vv = (q @ ray) * inv
            t = np.einsum("nmj,mj->nm", q, e2) * inv
            h = ok[None, :] & (u >= 0) & (vv >= 0) & (u + vv <= 1) & (t > 1e-6) & (t < max_dist)
            hit[s : s + 256] = h.any(axis=1)
        occl[use] += hit * facing[use]
        weight[use] += facing[use]
    ao = 1.0 - strength * occl / np.maximum(weight, 1e-9)
    out.cc = np.clip(out.cc * ao[:, None, None], 0, 255).astype(np.uint8)
    return out


# ---------------------------------------------------------------- UV 와 텍스처


def auto_uv(mesh: MeshData, angle_limit: float = 66.0, margin: float = 0.02) -> MeshData:
    """블렌더 Smart UV Project 로 UV 를 자동으로 편다."""
    import bpy

    reset_scene()
    obj = to_bpy(mesh)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    if not obj.data.uv_layers:
        obj.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle_limit), island_margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")
    res = from_bpy(obj, mesh.name, mesh.smooth_angle)
    out = mesh.copy()
    if len(res.f) != len(mesh.f):
        raise RuntimeError("UV 펼치기 도중 면 수가 바뀌었다")
    out.uv = res.uv
    return out


def palette_atlas(mesh: MeshData, cell: int = 4, max_size: int = 1024):
    """면 색을 작은 팔레트 텍스처로 옮긴다. 면마다 자기 색 칸의 가운데를 UV 로 가리킨다.

    로우폴리 모델에 흔히 쓰는 방법이다. 텍스처 한 장(보통 16~64 픽셀)이면 끝난다.
    돌려주는 값: (UV·texture 가 채워진 MeshData, PIL.Image)
    """
    from PIL import Image

    face_col = mesh.cc.astype(np.float64).mean(axis=1).round().astype(np.uint8)
    pal, inv = np.unique(face_col, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    n = len(pal)
    cols = 1
    while cols * cols < n:
        cols *= 2
    side = cols * cell
    if side > max_size:
        raise ValueError(f"색이 너무 많다({n}색). 먼저 색 수를 줄여라.")
    img = np.zeros((side, side, 4), dtype=np.uint8)
    img[..., 3] = 255
    img[..., :3] = pal[-1] if n else 0
    for i, c in enumerate(pal):
        r, q = divmod(i, cols)
        img[r * cell : (r + 1) * cell, q * cell : (q + 1) * cell, :3] = c
    out = mesh.copy()
    u = ((inv % cols) + 0.5) / cols
    v = ((inv // cols) + 0.5) / cols
    out.uv = np.repeat(np.stack([u, v], axis=1)[:, None, :], 3, axis=1)
    out.cc = np.full_like(mesh.cc, 255)
    image = Image.fromarray(img, "RGBA")
    out.texture = image
    return out, image


def quantize_colors(mesh: MeshData, max_colors: int = 64) -> MeshData:
    """면 색 수를 max_colors 이하로 줄인다 (PIL 의 색 줄이기 사용)."""
    from PIL import Image

    out = mesh.copy()
    face_col = mesh.cc.astype(np.float64).mean(axis=1).round().astype(np.uint8)
    if len(np.unique(face_col, axis=0)) > max_colors:
        strip = Image.fromarray(face_col[None, :, :], "RGB").quantize(max_colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        face_col = np.asarray(strip.convert("RGB"))[0]
    out.cc = np.repeat(face_col[:, None, :], 3, axis=1)
    return out


def bake_texture(mesh: MeshData, size: int = 256, pad: int = 2):
    """UV 가 있는 메시의 꼭짓점 색을 텍스처로 굽는다 (삼각형마다 색을 섞어 칠한다).

    돌려주는 값: (texture 가 채워지고 꼭짓점 색은 흰색이 된 MeshData, PIL.Image)
    """
    from PIL import Image

    if mesh.uv is None:
        raise ValueError("UV 가 없다. 먼저 auto_uv 를 불러라.")
    img = np.zeros((size, size, 3), dtype=np.float64)
    filled = np.zeros((size, size), dtype=bool)
    px = mesh.uv * size
    for fi in range(len(mesh.f)):
        p, c = px[fi], mesh.cc[fi].astype(np.float64)
        x0, y0 = np.floor(p.min(axis=0)).astype(int) - pad
        x1, y1 = np.ceil(p.max(axis=0)).astype(int) + pad
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (p[1, 1] - p[2, 1]) * (p[0, 0] - p[2, 0]) + (p[2, 0] - p[1, 0]) * (p[0, 1] - p[2, 1])
        if abs(d) < 1e-12:
            continue
        w0 = ((p[1, 1] - p[2, 1]) * (xs - p[2, 0]) + (p[2, 0] - p[1, 0]) * (ys - p[2, 1])) / d
        w1 = ((p[2, 1] - p[0, 1]) * (xs - p[2, 0]) + (p[0, 0] - p[2, 0]) * (ys - p[2, 1])) / d
        w2 = 1 - w0 - w1
        eps = pad / max(np.sqrt(abs(d)), 1e-6)
        inside = (w0 >= -eps) & (w1 >= -eps) & (w2 >= -eps)
        strict = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
        sub_f = filled[y0 : y1 + 1, x0 : x1 + 1]
        write = strict | (inside & ~sub_f)
        w = np.clip(np.stack([w0, w1, w2], axis=-1), 0, 1)
        w /= w.sum(axis=-1, keepdims=True)
        img[y0 : y1 + 1, x0 : x1 + 1][write] = (w @ c)[write]
        sub_f |= inside
    if filled.any():
        img[~filled] = img[filled].mean(axis=0)
    image = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    out = mesh.copy()
    out.cc = np.full_like(mesh.cc, 255)
    out.texture = image
    return out, image
