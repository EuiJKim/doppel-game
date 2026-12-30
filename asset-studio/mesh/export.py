"""내보내기.

(A) 업로드용 파일: FBX / GLB / OBJ — 블렌더 내보내기를 그대로 쓴다. 좌표는 Y-up, 1 단위 = 1 스터드.
(B) 런타임 자료: meshkit / imagekit Luau 모듈 — 이진 자료를 base64 글자로 싣는다.
(C) 파트 조합: partkit JSON / Luau 모듈.

이진 형식 (모두 리틀 엔디언). roblox-runtime/src/Codec.luau 가 같은 형식을 읽는다.

meshkit 덩어리 "MKB1"
   0  4s   "MKB1"
   4  u8   flags   1=노멀 있음, 2=색 있음, 4=UV 있음
   5  u8*3 0
   8  u32  nPos, nNrm, nCol, nUV, nTri
  28  f32*3 boundsMin, f32*3 boundsSize
  52  위치 nPos * u16*3        pos = boundsMin + q / 65535 * boundsSize
      노멀 nNrm * i8*3         n = q / 127 (읽은 뒤 길이 1 로 맞춘다)
      색   nCol * u8*4         r, g, b, a
      UV   nUV  * u16*2        uv = q / 65535, 원점은 왼쪽 위
      삼각형 nTri * (u16*3 위치 색인 [+ u16*3 노멀] [+ u16*3 색] [+ u16*3 UV])   색인은 0 부터

imagekit 덩어리 "IKB1"
   0  4s   "IKB1"
   4  u16  width, u16 height
   8  u8   mode    0=RGBA 그대로, 1=팔레트(256색 이하)+연속 길이 압축
   9  u8   0
  10  u16  paletteCount
  12  mode 0: width*height*4 바이트 (r,g,b,a, 위에서 아래로)
      mode 1: 팔레트 paletteCount*4 바이트, 이어서 (u8 길이-1, u8 색번호) 쌍들
"""

from __future__ import annotations

import base64
import json
import os
import struct

import numpy as np

from .core import MeshData, quiet, reset_scene, to_bpy
from .parts import Kit

MESH_MAGIC = b"MKB1"
IMAGE_MAGIC = b"IKB1"
HEADER = "-- 자동으로 만든 파일이다. 손으로 고치지 말 것. 만든 도구: asset-studio/mesh (export.py)\n"

STYLUA_IGNORE = "-- stylua: ignore"  # 바로 다음 문장(return 표)을 stylua 가 건드리지 않게 한다


def module_text(value) -> str:
    """값 하나를 돌려주는 Luau 자료 모듈의 글자. 머리말, stylua 표시(한 번), return 표."""
    return f"{HEADER}{STYLUA_IGNORE}\nreturn {to_luau(value)}\n"


# ---------------------------------------------------------------- (A) 파일


def _scene_with(mesh: MeshData):
    import bpy

    from .preview import _vc_material, pil_to_bpy_image

    reset_scene()
    obj = to_bpy(mesh)
    tex = pil_to_bpy_image(mesh.texture, mesh.name + "_tex") if mesh.texture is not None else None
    obj.data.materials.append(_vc_material(mesh.name + "_mat", texture=tex))
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    return obj


def export_fbx(mesh: MeshData, path: str) -> str:
    """FBX. 스튜디오 3D Importer 에서 Scale Unit 을 Stud 로 두면 1 단위 = 1 스터드가 된다."""
    import bpy

    _scene_with(mesh)
    with quiet():
        bpy.ops.export_scene.fbx(
            filepath=path,
            use_selection=True,
            apply_scale_options="FBX_SCALE_UNITS",
            axis_forward="-Z",
            axis_up="Y",
            object_types={"MESH"},
            mesh_smooth_type="FACE",
            colors_type="SRGB",
            bake_anim=False,
            add_leaf_bones=False,
            path_mode="COPY",
            embed_textures=True,
        )
    return path


def export_glb(mesh: MeshData, path: str) -> str:
    import bpy

    _scene_with(mesh)
    with quiet():
        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_vertex_color="ACTIVE",
            export_all_vertex_colors=False,
            export_apply=True,
        )
    return path


def export_obj(mesh: MeshData, path: str) -> str:
    import bpy

    _scene_with(mesh)
    with quiet():
        bpy.ops.wm.obj_export(
            filepath=path,
            export_selected_objects=True,
            forward_axis="NEGATIVE_Z",
            up_axis="Y",
            export_colors=True,
            export_materials=True,
            export_triangulated_mesh=True,
            path_mode="COPY",
        )
    return path


# ---------------------------------------------------------------- (B) 이진 자료


def _pool(rows: np.ndarray):
    """같은 값을 하나로 모은다 -> (값 목록, 원래 자리별 색인)."""
    uniq, inv = np.unique(rows, axis=0, return_inverse=True)
    return uniq, inv.reshape(-1)


def encode_mesh(mesh: MeshData, normals: bool = True, colors: bool = True, uvs: bool | None = None) -> bytes:
    uvs = (mesh.uv is not None) if uvs is None else uvs
    lo, hi = mesh.bounds()
    size = np.maximum(hi - lo, 1e-9)
    qpos = np.round((mesh.v - lo) / size * 65535).astype(np.int64)
    pos, pos_inv = _pool(qpos)
    tri_cols = [pos_inv[mesh.f]]
    flags = 0
    chunks = [pos.astype("<u2").tobytes()]
    counts = [len(pos), 0, 0, 0]
    if normals:
        flags |= 1
        qn = np.clip(np.round(mesh.corner_normals().reshape(-1, 3) * 127), -127, 127).astype(np.int64)
        pool, inv = _pool(qn)
        chunks.append(pool.astype("i1").tobytes())
        counts[1] = len(pool)
        tri_cols.append(inv.reshape(-1, 3))
    if colors:
        flags |= 2
        rgba = np.concatenate([mesh.cc.reshape(-1, 3), np.full((len(mesh.f) * 3, 1), 255, np.uint8)], axis=1).astype(np.int64)
        pool, inv = _pool(rgba)
        chunks.append(pool.astype("u1").tobytes())
        counts[2] = len(pool)
        tri_cols.append(inv.reshape(-1, 3))
    if uvs:
        flags |= 4
        quv = np.round(np.clip(mesh.uv.reshape(-1, 2), 0, 1) * 65535).astype(np.int64)
        pool, inv = _pool(quv)
        chunks.append(pool.astype("<u2").tobytes())
        counts[3] = len(pool)
        tri_cols.append(inv.reshape(-1, 3))
    if max(counts) > 65535:
        raise ValueError(f"{mesh.name}: 색인이 u16 범위를 넘는다 {counts}. 삼각형 예산을 줄여라.")
    tris = np.concatenate(tri_cols, axis=1).astype("<u2")
    head = MESH_MAGIC + struct.pack("<B3x5I", flags, *counts, len(mesh.f)) + struct.pack("<6f", *lo, *size)
    return head + b"".join(chunks) + tris.tobytes()


def decode_mesh(blob: bytes) -> dict:
    """encode_mesh 의 반대. 시험과 검사에 쓴다 (Codec.luau 와 같은 결과가 나와야 한다)."""
    if blob[:4] != MESH_MAGIC:
        raise ValueError("MKB1 이 아니다")
    flags, n_pos, n_nrm, n_col, n_uv, n_tri = struct.unpack_from("<B3x5I", blob, 4)
    b = struct.unpack_from("<6f", blob, 28)
    lo, size = np.array(b[:3]), np.array(b[3:])
    o = 52
    out = {"flags": flags, "boundsMin": lo, "boundsSize": size}
    out["positions"] = lo + np.frombuffer(blob, "<u2", n_pos * 3, o).reshape(-1, 3) / 65535 * size
    o += n_pos * 6
    if flags & 1:
        n = np.frombuffer(blob, "i1", n_nrm * 3, o).reshape(-1, 3) / 127.0
        out["normals"] = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        o += n_nrm * 3
    if flags & 2:
        out["colors"] = np.frombuffer(blob, "u1", n_col * 4, o).reshape(-1, 4)
        o += n_col * 4
    if flags & 4:
        out["uvs"] = np.frombuffer(blob, "<u2", n_uv * 2, o).reshape(-1, 2) / 65535
        o += n_uv * 4
    streams = 1 + bin(flags & 7).count("1")
    tris = np.frombuffer(blob, "<u2", n_tri * 3 * streams, o).reshape(n_tri, streams, 3)
    o += n_tri * 6 * streams
    if o != len(blob):
        raise ValueError("길이가 맞지 않는다")
    names = ["positions"] + [n for bit, n in ((1, "normals"), (2, "colors"), (4, "uvs")) if flags & bit]
    for k, n in enumerate(names):
        out["tri_" + n] = tris[:, k, :].astype(np.int64)
    return out


def encode_image(image) -> bytes:
    img = np.asarray(image.convert("RGBA"), dtype=np.uint8)
    h, w = img.shape[:2]
    flat = img.reshape(-1, 4)
    raw = IMAGE_MAGIC + struct.pack("<HHBBH", w, h, 0, 0, 0) + flat.tobytes()
    pal, inv = np.unique(flat, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    if len(pal) > 256:
        return raw
    runs = bytearray()
    start = np.flatnonzero(np.concatenate([[True], inv[1:] != inv[:-1]]))
    lengths = np.diff(np.concatenate([start, [len(inv)]]))
    for s, ln in zip(start, lengths):
        idx = int(inv[s])
        while ln > 0:
            n = min(int(ln), 256)
            runs += bytes((n - 1, idx))
            ln -= n
    packed = IMAGE_MAGIC + struct.pack("<HHBBH", w, h, 1, 0, len(pal)) + pal.tobytes() + bytes(runs)
    return packed if len(packed) < len(raw) else raw


def decode_image(blob: bytes) -> np.ndarray:
    if blob[:4] != IMAGE_MAGIC:
        raise ValueError("IKB1 이 아니다")
    w, h, mode, _, n_pal = struct.unpack_from("<HHBBH", blob, 4)
    if mode == 0:
        return np.frombuffer(blob, "u1", w * h * 4, 12).reshape(h, w, 4)
    pal = np.frombuffer(blob, "u1", n_pal * 4, 12).reshape(-1, 4)
    runs = np.frombuffer(blob, "u1", offset=12 + n_pal * 4).reshape(-1, 2)
    idx = np.repeat(runs[:, 1], runs[:, 0].astype(np.int64) + 1)
    return pal[idx].reshape(h, w, 4)


# ---------------------------------------------------------------- Luau 글자 만들기


def _num(x) -> str:
    if isinstance(x, (bool, np.bool_)):
        return "true" if x else "false"
    if isinstance(x, (int, np.integer)):
        return str(int(x))
    s = f"{float(x):.6f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def to_luau(value, indent: int = 0, inline_depth: int = 1) -> str:
    """파이썬 값 -> Luau 표 글자. 숫자/짧은 표만 든 표는 한 줄로 쓴다."""
    tab = "\t" * indent
    if value is None:
        return "nil"
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, (bool, int, float, np.integer, np.floating, np.bool_)):
        return _num(value)
    if isinstance(value, np.ndarray):
        value = value.tolist()
    if isinstance(value, (list, tuple)):
        if all(not isinstance(x, (list, tuple, dict, np.ndarray)) for x in value):
            return "{ " + ", ".join(to_luau(x) for x in value) + " }" if value else "{}"
        return "{\n" + "".join(f"{tab}\t{to_luau(x, indent + 1, inline_depth)},\n" for x in value) + tab + "}"
    if isinstance(value, dict):
        simple = all(not isinstance(x, dict) and not (isinstance(x, (list, tuple)) and any(isinstance(y, (list, tuple, dict)) for y in x)) for x in value.values())
        if simple and indent >= inline_depth:
            return "{ " + ", ".join(f"{k} = {to_luau(v)}" for k, v in value.items()) + " }"
        return "{\n" + "".join(f"{tab}\t{k} = {to_luau(v, indent + 1, inline_depth)},\n" for k, v in value.items()) + tab + "}"
    raise TypeError(type(value))


def image_table(image, name: str = "texture") -> dict:
    blob = encode_image(image)
    w, h = image.size
    return {"format": "imagekit", "version": 1, "name": name, "width": w, "height": h, "bytes": len(blob), "encoding": "base64", "data": base64.b64encode(blob).decode()}


def mesh_table(mesh: MeshData, fallback: Kit | None = None, collision: str = "Hull") -> dict:
    blob = encode_mesh(mesh)
    lo, hi = mesh.bounds()
    t = {
        "format": "meshkit",
        "version": 1,
        "name": mesh.name,
        "units": "studs",
        "triangles": mesh.tri_count,
        "boundsMin": [round(float(x), 4) for x in lo],
        "boundsMax": [round(float(x), 4) for x in hi],
        "collision": collision,
        "bytes": len(blob),
        "encoding": "base64",
        "data": base64.b64encode(blob).decode(),
    }
    if mesh.texture is not None:
        t["texture"] = image_table(mesh.texture, mesh.name + "_texture")
    if fallback is not None:
        t["fallback"] = fallback.to_dict()
    return t


def _write(path: str, text: str) -> str:
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    return path


def write_mesh_module(mesh: MeshData, path: str, fallback: Kit | None = None, collision: str = "Hull") -> str:
    """(B) meshkit Luau 모듈. fallback 을 주면 (C) 대체물도 같은 파일에 넣는다."""
    return _write(path, module_text(mesh_table(mesh, fallback, collision)))


def write_image_module(image, path: str, name: str = "texture") -> str:
    return _write(path, module_text(image_table(image, name)))


def write_kit_module(kit: Kit, path: str) -> str:
    """(C) partkit Luau 모듈."""
    return _write(path, module_text(kit.to_dict()))


def write_kit_json(kit: Kit, path: str) -> str:
    """(C) partkit JSON. Rojo 프로젝트나 다른 도구가 읽기 쉽다."""
    d = kit.to_dict()
    parts = ",\n".join("    " + json.dumps(p, ensure_ascii=False) for p in d["parts"])
    head = {k: v for k, v in d.items() if k != "parts"}
    text = json.dumps(head, ensure_ascii=False, indent=2)[:-2] + ',\n  "parts": [\n' + parts + "\n  ]\n}\n"
    json.loads(text)
    return _write(path, text)


def export_all(asset, out_dir: str, formats=("fbx", "glb", "obj", "mesh_luau", "parts_luau", "parts_json"), atlas: bool = False) -> dict:
    """Asset 하나를 여러 형식으로 한꺼번에 내보낸다. {형식: (경로, 바이트 수)} 를 돌려준다."""
    from . import ops

    os.makedirs(out_dir, exist_ok=True)
    name = asset.name
    mesh = asset.mesh
    if atlas:
        mesh, _ = ops.palette_atlas(mesh)
    cap = name[:1].upper() + name[1:]
    done = {}
    jobs = {
        "fbx": lambda p: export_fbx(mesh, p),
        "glb": lambda p: export_glb(mesh, p),
        "obj": lambda p: export_obj(mesh, p),
        "mesh_luau": lambda p: write_mesh_module(mesh, p, asset.kit),
        "parts_luau": lambda p: write_kit_module(asset.kit, p),
        "parts_json": lambda p: write_kit_json(asset.kit, p),
    }
    names = {"fbx": f"{name}.fbx", "glb": f"{name}.glb", "obj": f"{name}.obj", "mesh_luau": f"{cap}Mesh.luau", "parts_luau": f"{cap}Parts.luau", "parts_json": f"{name}.partkit.json"}
    for fmt in formats:
        path = os.path.join(out_dir, names[fmt])
        jobs[fmt](path)
        done[fmt] = (path, os.path.getsize(path))
    return done
