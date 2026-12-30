"""장면 JSON 을 그림으로. 조각을 cf 그대로(접힌 각도 포함) 놓고 Cycles(CPU)로 그린다.

실행 (저장소 뿌리에서):
    PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/popup-book/art/render_scene.py <장면.json 또는 폴더> ... [-o 출력폴더]
출력 폴더의 기본값은 games/popup-book/docs/preview. 그림은 긴 변 1280, 300KB 이하 JPG.

장면 형식(약속 문서):
    {"name", "items": [{"piece", "cf": [12개], "scale"}], "parts": [partkit 파트(세계 좌표)], "camera": {"pos", "look", "fov"}}
    fov 는 로블록스처럼 세로 시야각(도)이다.
"""

from __future__ import annotations

import argparse
import glob
import io
import json
import math
import os
import sys
import tempfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pieces as P  # noqa: E402
from mesh import preview  # noqa: E402
from mesh.core import quiet  # noqa: E402
from mesh.parts import Kit  # noqa: E402

DEFAULT_CAMERA = {"pos": [0, 112, 138], "look": [0, 4, -6], "fov": 40}
BACKDROP = (58, 40, 32)  # 책상 너머의 어두운 방

_cache: dict[str, Kit] = {}


def piece_kit(name: str) -> Kit:
    if name not in _cache:
        _cache[name] = P.build(name)
    return _cache[name]


def scene_kit(scene: dict) -> tuple[Kit, list[str]]:
    """장면의 모든 조각과 낱파트를 세계 좌표의 Kit 하나로 모은다. 모르는 조각 이름은 목록으로 돌려준다."""
    out = Kit(scene.get("name", "scene"))
    missing = []
    known = {s["name"] for s in P.PIECES}
    for it in scene.get("items", []):
        if it["piece"] not in known:
            missing.append(it["piece"])
            continue
        k = piece_kit(it["piece"])
        cf = it.get("cf") or [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]
        pos, rot = np.array(cf[:3], float), np.array(cf[3:], float).reshape(3, 3)
        s = float(it.get("scale", 1.0))
        for part in k.parts:
            q = dict(part)
            q["pos"] = rot @ (part["pos"] * s) + pos
            q["rot"] = rot @ part["rot"]
            q["size"] = [x * s for x in part["size"]]
            out.parts.append(q)
    for d in scene.get("parts", []):
        c = d["cframe"]
        out._add(d.get("shape", "Block"), d["size"], c[:3], None, d.get("color", [160, 160, 160]), d.get("material", "SmoothPlastic"), d.get("name", "Part"), d.get("transparency", 0.0), d.get("canCollide", True), rot_matrix=np.array(c[3:]).reshape(3, 3))
    return out, sorted(set(missing))


def _camera(scene, cam, aspect):
    import bpy
    from mathutils import Vector

    def bl(p):
        return Vector((p[0], -p[2], p[1]))

    data = bpy.data.cameras.new("cam")
    obj = bpy.data.objects.new("cam", data)
    scene.collection.objects.link(obj)
    data.sensor_fit = "VERTICAL"
    data.sensor_height = 24
    data.lens = 12 / math.tan(math.radians(cam.get("fov", 40)) / 2)
    pos, look = bl(cam["pos"]), bl(cam["look"])
    obj.location = pos
    obj.rotation_euler = (look - pos).to_track_quat("-Z", "Y").to_euler()
    dist = (look - pos).length
    data.clip_start = max(dist / 200, 0.05)
    data.clip_end = dist * 40
    scene.camera = obj
    return obj


def render_kit(kit: Kit, camera: dict | None = None, size=(1280, 800), samples=24, sun=(48, -30), warm=True):
    """Kit 을 그려 PIL 그림으로 돌려준다. 투명한 파트만 따로, 나머지는 한 덩어리 메시로 올린다(빠르다)."""
    import bpy
    from PIL import Image

    scene = preview._setup(samples, size[0])
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.film_transparent = True
    solid, clear = Kit("solid"), Kit("clear")
    for p in kit.parts:
        (clear if p["transparency"] > 0 else solid).parts.append(p)
    if solid.parts:
        m = solid.to_mesh()
        m.smooth_angle = 40.0
        preview.add_mesh(m)
    if clear.parts:
        preview.add_kit(clear)
    so = bpy.data.objects["sun"]
    so.rotation_euler = (math.radians(sun[0]), 0, math.radians(sun[1]))
    so.data.energy = 3.4
    so.data.angle = math.radians(4)
    if warm:
        so.data.color = (1.0, 0.94, 0.84)
        scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.80, 0.78, 0.86, 1.0)
        scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.75
    _camera(scene, camera or DEFAULT_CAMERA, size[0] / size[1])
    with tempfile.TemporaryDirectory() as tmp:
        scene.render.filepath = os.path.join(tmp, "r.png")
        with quiet():
            bpy.ops.render.render(write_still=True)
        img = Image.open(scene.render.filepath).convert("RGBA").copy()
    bg = Image.new("RGBA", img.size, BACKDROP + (255,))
    bg.alpha_composite(img)
    return bg.convert("RGB")


def save_jpg(img, path, max_bytes=300_000, long_side=1280):
    """긴 변과 파일 크기를 맞춰 JPG 로 쓴다."""
    if max(img.size) > long_side:
        s = long_side / max(img.size)
        img = img.resize((round(img.width * s), round(img.height * s)))
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    for q in (88, 82, 76, 70, 62, 54, 46, 38):
        buf = io.BytesIO()
        img.save(buf, "JPEG", quality=q, optimize=True, progressive=True)
        if buf.tell() <= max_bytes:
            break
    with open(path, "wb") as fh:
        fh.write(buf.getvalue())
    return buf.tell()


def render_file(path: str, out_dir: str, samples=24) -> str:
    scene = json.load(open(path, encoding="utf-8"))
    name = scene.get("name") or os.path.splitext(os.path.basename(path))[0]
    kit, missing = scene_kit(scene)
    if missing:
        print(f"  [경고] {name}: 모르는 조각 {missing} 은 그리지 않았다")
    img = render_kit(kit, scene.get("camera"), samples=samples)
    out = os.path.join(out_dir, f"{name}.jpg")
    n = save_jpg(img, out)
    print(f"  {name}: 조각 {len(scene.get('items', []))}개, 파트 {len(kit.parts)}개 -> {out} ({n // 1024} KB)")
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description="장면 JSON 을 그린다")
    ap.add_argument("inputs", nargs="+")
    ap.add_argument("-o", "--out", default=os.path.join(P.GAME, "docs", "preview"))
    ap.add_argument("--samples", type=int, default=24)
    a = ap.parse_args(argv)
    files = []
    for i in a.inputs:
        files += sorted(glob.glob(os.path.join(i, "*.json"))) if os.path.isdir(i) else [i]
    for f in files:
        render_file(f, a.out, a.samples)


if __name__ == "__main__":
    main()
