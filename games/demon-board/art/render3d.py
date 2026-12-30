"""파트 조합(Kit)을 Cycles(CPU)로 그린다. 왕좌의 방 장면과 마왕 미리보기에 쓴다. (popup-book/art/render_scene.py 의 방법)"""
from __future__ import annotations

import io
import math
import os
import tempfile

from mesh import preview
from mesh.core import quiet
from mesh.parts import Kit

BACKDROP = (18, 12, 28)


def _camera(scene, cam):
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


def render_kit(kit: Kit, camera: dict, size=(1280, 720), samples=24, sun=(55, 150), energy=3.2, ambient=0.55, glow=("Glow", "Eye", "Mouth")):
    """Kit 을 그려 PIL 그림으로. 이름이 glow 에 든 파트는 스스로 빛나게 그린다(게임에서 Neon 으로 바꿀 파트)."""
    import bpy
    from PIL import Image

    scene = preview._setup(samples, size[0])
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.film_transparent = True
    solid, lit = Kit("solid"), Kit("lit")
    for p in kit.parts:
        (lit if p["name"] in glow else solid).parts.append(p)
    if solid.parts:
        m = solid.to_mesh()
        m.smooth_angle = 40.0
        preview.add_mesh(m)
    if lit.parts:
        for o in preview.add_mesh(lit.to_mesh()):
            nt = o.data.materials[0].node_tree
            bsdf = nt.nodes["Principled BSDF"]
            col = next(n for n in nt.nodes if n.type == "VERTEX_COLOR")
            nt.links.new(col.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 4.0
    so = bpy.data.objects["sun"]
    so.rotation_euler = (math.radians(sun[0]), 0, math.radians(sun[1]))
    so.data.energy = energy
    so.data.angle = math.radians(5)
    so.data.color = (1.0, 0.86, 0.78)
    bgn = scene.world.node_tree.nodes["Background"]
    bgn.inputs[0].default_value = (0.55, 0.45, 0.80, 1.0)
    bgn.inputs[1].default_value = ambient
    _camera(scene, camera)
    with tempfile.TemporaryDirectory() as tmp:
        scene.render.filepath = os.path.join(tmp, "r.png")
        with quiet():
            bpy.ops.render.render(write_still=True)
        img = Image.open(scene.render.filepath).convert("RGBA").copy()
    bg = Image.new("RGBA", img.size, BACKDROP + (255,))
    bg.alpha_composite(img)
    return bg.convert("RGB")


def save_jpg(img, path, max_bytes=300_000, long_side=1280):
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
