"""공용 자료형과 블렌더 다리.

MeshData: 삼각형 메시 하나. 좌표는 로블록스 기준(스터드, Y-up, 오른손).
  v  (N,3) float  꼭짓점 위치
  f  (M,3) int    삼각형 (바깥에서 볼 때 반시계 방향)
  cc (M,3,3) uint8  삼각형 모서리마다의 색 (sRGB 0-255)
  uv (M,3,2) float  모서리마다의 UV. 원점은 왼쪽 위(이미지 좌표). 없으면 None
  smooth_angle  이 각도(도)보다 완만하게 만나는 면끼리는 노멀을 부드럽게 잇는다. 0 이면 완전한 각진 면.
  texture  PIL.Image 또는 None

축 변환: 로블록스 (x, y, z)  <->  블렌더 (x, -z, y). 둘 다 오른손 좌표계라 면 방향이 뒤집히지 않는다.
"""

from __future__ import annotations

import contextlib
import os
import sys
from dataclasses import dataclass, field

import numpy as np


@dataclass
class MeshData:
    name: str
    v: np.ndarray
    f: np.ndarray
    cc: np.ndarray | None = None
    uv: np.ndarray | None = None
    smooth_angle: float = 0.0
    texture: object | None = None
    meta: dict = field(default_factory=dict)

    def __post_init__(self):
        self.v = np.asarray(self.v, dtype=np.float64).reshape(-1, 3)
        self.f = np.asarray(self.f, dtype=np.int64).reshape(-1, 3)
        if self.cc is None:
            self.cc = np.full((len(self.f), 3, 3), 200, dtype=np.uint8)
        self.cc = np.asarray(self.cc, dtype=np.uint8)
        if self.cc.ndim == 2:  # 면마다 한 색 -> 모서리 색으로 펼친다
            self.cc = np.repeat(self.cc[:, None, :], 3, axis=1)

    # ---- 기본 값 ----
    @property
    def tri_count(self) -> int:
        return int(len(self.f))

    @property
    def vert_count(self) -> int:
        return int(len(self.v))

    def bounds(self):
        return self.v.min(axis=0), self.v.max(axis=0)

    def size(self):
        lo, hi = self.bounds()
        return hi - lo

    def copy(self) -> "MeshData":
        return MeshData(
            self.name,
            self.v.copy(),
            self.f.copy(),
            self.cc.copy(),
            None if self.uv is None else self.uv.copy(),
            self.smooth_angle,
            self.texture,
            dict(self.meta),
        )

    def set_face_colors(self, colors):
        colors = np.asarray(colors, dtype=np.uint8)
        if colors.ndim == 1:
            colors = np.tile(colors, (len(self.f), 1))
        self.cc = np.repeat(colors[:, None, :], 3, axis=1)

    # ---- 노멀 ----
    def face_normals(self) -> np.ndarray:
        a, b, c = self.v[self.f[:, 0]], self.v[self.f[:, 1]], self.v[self.f[:, 2]]
        n = np.cross(b - a, c - a)
        ln = np.linalg.norm(n, axis=1, keepdims=True)
        return n / np.where(ln < 1e-12, 1.0, ln)

    def face_areas(self) -> np.ndarray:
        a, b, c = self.v[self.f[:, 0]], self.v[self.f[:, 1]], self.v[self.f[:, 2]]
        return 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)

    def corner_normals(self) -> np.ndarray:
        """(M,3,3) 모서리 노멀. smooth_angle 안쪽으로 만나는 이웃 면만 평균한다."""
        fn = self.face_normals()
        out = np.repeat(fn[:, None, :], 3, axis=1)
        if self.smooth_angle <= 0:
            return out
        cos_lim = np.cos(np.radians(self.smooth_angle))
        area = self.face_areas()
        incident: dict[int, list[int]] = {}
        for fi, tri in enumerate(self.f):
            for vi in tri:
                incident.setdefault(int(vi), []).append(fi)
        for fi, tri in enumerate(self.f):
            for k in range(3):
                nb = np.array(incident[int(tri[k])])
                ok = nb[(fn[nb] @ fn[fi]) >= cos_lim - 1e-9]
                n = (fn[ok] * area[ok, None]).sum(axis=0)
                ln = np.linalg.norm(n)
                out[fi, k] = n / ln if ln > 1e-12 else fn[fi]
        return out


def merge(meshes: list[MeshData], name: str | None = None) -> MeshData:
    """여러 메시를 하나로 붙인다 (꼭짓점은 합치지 않는다)."""
    vs, fs, ccs, uvs = [], [], [], []
    off = 0
    any_uv = any(m.uv is not None for m in meshes)
    for m in meshes:
        vs.append(m.v)
        fs.append(m.f + off)
        ccs.append(m.cc)
        if any_uv:
            uvs.append(m.uv if m.uv is not None else np.zeros((len(m.f), 3, 2)))
        off += len(m.v)
    return MeshData(
        name or meshes[0].name,
        np.vstack(vs),
        np.vstack(fs),
        np.vstack(ccs),
        np.vstack(uvs) if any_uv else None,
        max(m.smooth_angle for m in meshes),
    )


def hex_rgb(c) -> tuple[int, int, int]:
    """'#rrggbb' 또는 (r,g,b) 를 0-255 정수 세 개로."""
    if isinstance(c, str):
        c = c.lstrip("#")
        return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16))
    r, g, b = c
    return (int(r), int(g), int(b))


# ---------------------------------------------------------------- 블렌더 다리


def rbx_to_bl(p: np.ndarray) -> np.ndarray:
    p = np.asarray(p, dtype=np.float64)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], axis=-1)


def bl_to_rbx(p: np.ndarray) -> np.ndarray:
    p = np.asarray(p, dtype=np.float64)
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], axis=-1)


COLOR_ATTR = "Col"


@contextlib.contextmanager
def quiet():
    """블렌더가 표준 출력에 쏟아내는 진행 글자를 잠깐 막는다 (MESH_VERBOSE=1 이면 막지 않는다)."""
    if os.environ.get("MESH_VERBOSE"):
        yield
        return
    sys.stdout.flush()
    saved = os.dup(1)
    null = os.open(os.devnull, os.O_WRONLY)
    try:
        os.dup2(null, 1)
        yield
    finally:
        sys.stdout.flush()
        os.dup2(saved, 1)
        os.close(saved)
        os.close(null)


def reset_scene():
    import bpy

    bpy.ops.wm.read_factory_settings(use_empty=True)
    return bpy.context.scene


def to_bpy(mesh: MeshData, collection=None, strict: bool = True):
    """MeshData -> 블렌더 오브젝트. 모서리 색은 'Col' 색 속성, UV 는 'UVMap'."""
    import bpy

    me = bpy.data.meshes.new(mesh.name)
    v = rbx_to_bl(mesh.v)
    n_f = len(mesh.f)
    me.vertices.add(len(v))
    me.vertices.foreach_set("co", v.ravel())
    me.loops.add(n_f * 3)
    me.loops.foreach_set("vertex_index", mesh.f.ravel().astype(np.int32))
    me.polygons.add(n_f)
    me.polygons.foreach_set("loop_start", np.arange(0, n_f * 3, 3, dtype=np.int32))
    me.polygons.foreach_set("loop_total", np.full(n_f, 3, dtype=np.int32))
    me.update(calc_edges=True)
    me.validate()
    if len(me.polygons) != n_f:
        if not strict:  # 겹친 면 등을 블렌더가 지웠다: 블렌더가 고친 메시를 다시 읽어 쓴다
            fixed = np.empty(len(me.polygons) * 3, dtype=np.int32)
            me.loops.foreach_get("vertex_index", fixed)
            bpy.data.meshes.remove(me)
            return to_bpy(MeshData(mesh.name, mesh.v, fixed.reshape(-1, 3), None, None, mesh.smooth_angle), collection, True)
        raise ValueError(f"{mesh.name}: 블렌더가 잘못된 면 {n_f - len(me.polygons)}개를 지웠다")
    attr = me.color_attributes.new(COLOR_ATTR, "BYTE_COLOR", "CORNER")
    rgba = np.ones((n_f * 3, 4), dtype=np.float32)
    rgba[:, :3] = mesh.cc.reshape(-1, 3) / 255.0
    attr.data.foreach_set("color_srgb", rgba.ravel())
    me.color_attributes.active_color = attr
    me.color_attributes.render_color_index = 0
    if mesh.uv is not None:
        layer = me.uv_layers.new(name="UVMap")
        uv = mesh.uv.reshape(-1, 2).copy()
        uv[:, 1] = 1.0 - uv[:, 1]  # 이미지 좌표(왼쪽 위) -> 블렌더(왼쪽 아래)
        layer.data.foreach_set("uv", uv.ravel())
    smooth = mesh.smooth_angle > 0
    me.polygons.foreach_set("use_smooth", np.full(n_f, smooth, dtype=bool))
    if smooth:
        # 모서리 노멀을 직접 넣어 블렌더와 우리 계산이 같게 한다
        cn = rbx_to_bl(mesh.corner_normals().reshape(-1, 3))
        me.normals_split_custom_set([tuple(x) for x in cn])
    obj = bpy.data.objects.new(mesh.name, me)
    (collection or bpy.context.scene.collection).objects.link(obj)
    return obj


def from_bpy(obj, name: str | None = None, smooth_angle: float = 0.0) -> MeshData:
    """블렌더 오브젝트(모디파이어 적용 결과) -> 삼각형 MeshData."""
    import bmesh
    import bpy

    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = bpy.data.meshes.new_from_object(ev, depsgraph=deps)
    me.transform(obj.matrix_world)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    n_v, n_f = len(me.vertices), len(me.polygons)
    co = np.empty(n_v * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    idx = np.empty(n_f * 3, dtype=np.int32)
    me.loops.foreach_get("vertex_index", idx)
    cc = None
    if me.color_attributes:
        attr = me.color_attributes.active_color or me.color_attributes[0]
        if attr.domain == "CORNER":
            rgba = np.empty(n_f * 3 * 4, dtype=np.float32)
            attr.data.foreach_get("color_srgb", rgba)
            cc = (rgba.reshape(n_f, 3, 4)[:, :, :3] * 255 + 0.5).astype(np.uint8)
    uv = None
    if me.uv_layers:
        raw = np.empty(n_f * 3 * 2, dtype=np.float32)
        me.uv_layers.active.data.foreach_get("uv", raw)
        uv = raw.reshape(n_f, 3, 2).astype(np.float64)
        uv[:, :, 1] = 1.0 - uv[:, :, 1]
    out = MeshData(name or obj.name, bl_to_rbx(co.reshape(-1, 3)), idx.reshape(-1, 3), cc, uv, smooth_angle)
    bpy.data.meshes.remove(me)
    return out
