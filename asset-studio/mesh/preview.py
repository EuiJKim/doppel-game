"""미리보기 그림. 블렌더 Cycles(CPU)로 낮은 샘플 수로 빠르게 그린다.

이 환경에는 GPU 도 화면도 없어 EEVEE 는 쓸 수 없다 (직접 실행해 보니 libEGL 이 없어 멈춘다).
메시와 파트 조합을 같은 조명·같은 카메라로 그려 나란히 비교할 수 있다.
"""

from __future__ import annotations

import math
import os
import tempfile

import numpy as np

from .core import COLOR_ATTR, MeshData, quiet, reset_scene, to_bpy
from .parts import Kit, unit_shape

# 로블록스 재질 -> (거칠기, 금속성, 빛남) 대충 어림. 미리보기 전용이다.
MATERIAL_LOOK = {
    "Metal": (0.35, 0.9, 0.0),
    "DiamondPlate": (0.4, 0.9, 0.0),
    "Foil": (0.2, 1.0, 0.0),
    "CorrodedMetal": (0.8, 0.6, 0.0),
    "Neon": (0.5, 0.0, 2.5),
    "Glass": (0.05, 0.0, 0.0),
    "Ice": (0.1, 0.0, 0.0),
    "SmoothPlastic": (0.45, 0.0, 0.0),
    "Plastic": (0.55, 0.0, 0.0),
}

# 보기 이름 -> (방위각, 고도각, 직교 여부). 방위각 0 은 모델의 앞에서 바라본 모습.
# 앞이 어느 쪽인지는 front 인자로 고른다: "-z"(기본, 로블록스의 LookVector) 또는 "+z". README "앞 방향 약속" 참고.
VIEWS = {
    "persp": (35.0, 22.0, False),
    "front": (0.0, 0.0, True),
    "side": (90.0, 0.0, True),
    "top": (0.0, 89.9, True),
    "back": (215.0, 22.0, False),
}
FRONTS = {"-z": 0.0, "+z": 180.0}  # 앞 방향 -> 방위각에 더할 값


def _front_yaw(front: str) -> float:
    if front not in FRONTS:
        raise ValueError(f'front 는 "-z" 나 "+z" 다: {front!r}')
    return FRONTS[front]


def _setup(samples: int, res: int):
    import bpy

    scene = reset_scene()
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True  # 샘플 수가 적어도 얼룩이 없고, PNG 도 작아진다
    scene.cycles.max_bounces = 2
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.cycles.pixel_filter_type = "BLACKMAN_HARRIS"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.78, 0.82, 0.88, 1.0)
    bg.inputs[1].default_value = 0.9
    scene.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.2
    sun.angle = math.radians(6)
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(52), 0, math.radians(-38))
    scene.collection.objects.link(so)
    return scene


def _vc_material(name="vc", rough=0.6, metal=0.0, texture=None):
    import bpy

    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    col = nt.nodes.new("ShaderNodeVertexColor")
    col.layer_name = COLOR_ATTR
    if texture is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = texture
        tex.interpolation = "Closest"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        nt.links.new(col.outputs["Color"], mix.inputs[6])
        nt.links.new(tex.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    else:
        nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def pil_to_bpy_image(img, name="tex"):
    import bpy

    img = img.convert("RGBA")
    w, h = img.size
    bimg = bpy.data.images.new(name, w, h, alpha=True)
    arr = np.asarray(img, dtype=np.float32)[::-1] / 255.0
    bimg.pixels.foreach_set(arr.ravel())
    bimg.pack()
    return bimg


def add_mesh(mesh: MeshData):
    obj = to_bpy(mesh)
    tex = pil_to_bpy_image(mesh.texture) if mesh.texture is not None else None
    obj.data.materials.append(_vc_material(texture=tex))
    return [obj]


def add_kit(kit: Kit):
    """파트 조합을 파트마다 따로 그린다. 재질·투명도도 어림해 반영한다."""
    import bpy

    objs = []
    cache = {}
    for p in kit.parts:
        _, f = unit_shape(p["shape"])
        m = MeshData(p["name"], kit._world_points(p), f, np.tile(np.array(p["color"], np.uint8), (len(f), 1)))
        m.smooth_angle = 40.0
        obj = to_bpy(m)
        key = (p["material"], round(p["transparency"], 2))
        if key not in cache:
            rough, metal, glow = MATERIAL_LOOK.get(p["material"], (0.8, 0.0, 0.0))
            mat = _vc_material(f"m_{key}", rough, metal)
            bsdf = mat.node_tree.nodes["Principled BSDF"]
            if p["transparency"] > 0:
                bsdf.inputs["Alpha"].default_value = 1.0 - p["transparency"]
            if glow > 0:
                col = mat.node_tree.nodes["Color Attribute"] if "Color Attribute" in mat.node_tree.nodes else None
                if col is not None:
                    mat.node_tree.links.new(col.outputs["Color"], bsdf.inputs["Emission Color"])
                bsdf.inputs["Emission Strength"].default_value = glow
            cache[key] = mat
        obj.data.materials.append(cache[key])
        objs.append(obj)
    del bpy
    return objs


def _frame_camera(scene, lo, hi, az, el, ortho):
    """로블록스 좌표의 경계 상자(lo, hi)가 꽉 차게 카메라를 놓는다."""
    import bpy
    from mathutils import Vector

    centre = (lo + hi) / 2
    radius = float(np.linalg.norm(hi - lo)) / 2 * 1.08 + 1e-6
    a, e = math.radians(az), math.radians(el)
    # 로블록스 좌표에서의 카메라 방향 (az=0 이면 -Z 쪽, 180 이면 +Z 쪽에서 바라본다)
    d = np.array([math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])
    cam = bpy.data.cameras.new("cam")
    obj = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(obj)
    if ortho:
        cam.type = "ORTHO"
        cam.ortho_scale = radius * 2
        dist = radius * 4
    else:
        cam.lens = 60
        dist = radius / math.tan(math.atan(18 / 60)) * 1.02
    pos = centre + d * dist

    def bl(p):
        return Vector((p[0], -p[2], p[1]))

    obj.location = bl(pos)
    look = bl(centre) - bl(pos)
    obj.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
    cam.clip_start = max(dist - radius * 3, 0.01)
    cam.clip_end = dist + radius * 400
    scene.camera = obj
    return obj


def _add_ground(lo, hi):
    import bpy

    span = float(np.linalg.norm(hi - lo)) * 60
    me = bpy.data.meshes.new("ground")
    c = (lo + hi) / 2
    y = lo[1] - 0.001
    pts = [(c[0] - span, c[2] * -1 - span, y), (c[0] + span, c[2] * -1 - span, y), (c[0] + span, c[2] * -1 + span, y), (c[0] - span, c[2] * -1 + span, y)]
    me.from_pydata(pts, [], [(0, 1, 2, 3)])
    obj = bpy.data.objects.new("ground", me)
    mat = bpy.data.materials.new("ground")
    mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.62, 0.66, 0.72, 1)
    b.inputs["Roughness"].default_value = 1.0
    me.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def render_tiles(subject, views=("persp", "front", "side", "top"), res=224, samples=12, ground=True, front="-z"):
    """subject(MeshData 또는 Kit)를 여러 방향에서 그려 PIL 이미지 목록으로 돌려준다.

    front: 모델의 앞이 보는 쪽 "-z" | "+z". 이름으로 준 보기와 (방위각, 고도각, 직교) 로 준 보기 모두에 적용한다.
    """
    import bpy
    from PIL import Image

    turn = _front_yaw(front)
    scene = _setup(samples, res)
    if isinstance(subject, Kit):
        add_kit(subject)
        lo, hi = subject.bounds()
    else:
        add_mesh(subject)
        lo, hi = subject.bounds()
    if ground:
        _add_ground(lo, hi)
    tiles = []
    with tempfile.TemporaryDirectory() as tmp:
        for i, view in enumerate(views):
            az, el, ortho = VIEWS[view] if isinstance(view, str) else view
            cam = _frame_camera(scene, lo, hi, az + turn, el, ortho)
            scene.render.filepath = os.path.join(tmp, f"v{i}.png")
            with quiet():
                bpy.ops.render.render(write_still=True)
            tiles.append(Image.open(scene.render.filepath).convert("RGB").copy())
            bpy.data.objects.remove(cam)
    return tiles


def sheet(rows, pad=4, bg=(255, 255, 255)):
    """rows: 이미지 목록의 목록 -> 한 장으로 이어 붙인 그림."""
    from PIL import Image

    w = max(sum(t.width for t in r) + pad * (len(r) + 1) for r in rows)
    h = sum(max(t.height for t in r) for r in rows) + pad * (len(rows) + 1)
    out = Image.new("RGB", (w, h), bg)
    y = pad
    for r in rows:
        x = pad
        for t in r:
            out.paste(t, (x, y))
            x += t.width + pad
        y += max(t.height for t in r) + pad
    return out


def three_view(subject, path=None, res=224, samples=12, front="-z"):
    """원근 1장 + 앞·옆·위 3면도."""
    img = sheet([render_tiles(subject, res=res, samples=samples, front=front)])
    if path:
        save_small(img, path)
    return img


def turntable(subject, path=None, frames=8, res=160, samples=10, elevation=20.0, front="-z"):
    """한 바퀴 돌려 본 모습을 한 줄로."""
    views = [(360.0 * i / frames, elevation, False) for i in range(frames)]
    img = sheet([render_tiles(subject, views=views, res=res, samples=samples, front=front)])
    if path:
        save_small(img, path)
    return img


def compare(mesh: MeshData, kit: Kit, path=None, res=224, samples=12, front="-z"):
    """윗줄은 메시, 아랫줄은 파트 조합."""
    img = sheet([render_tiles(s, res=res, samples=samples, front=front) for s in (mesh, kit)])
    if path:
        save_small(img, path)
    return img


def save_small(img, path, colors: int = 64):
    """색 수를 줄인 PNG 로 저장한다 (저장소에 남길 견본을 작게)."""
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    img.quantize(colors, dither=0).save(path, optimize=True)
    return path
