# dump.luau 가 뽑은 파트와 화면을 그린다(근사 미리보기). 실제 로블록스 화면이 아니다.
#   asset-studio/.venv/bin/python games/arrow-grow/duel/docs/preview/src/render.py <장면.json> <결과.jpg> [폭] [샘플 수] [제목]
# 빛 조각(파티클), 재질 무늬는 그리지 않는다.
import json, math, os, sys, tempfile
import bpy
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1], sys.argv[2]
width = int(sys.argv[3]) if len(sys.argv) > 3 else 1280
samples = int(sys.argv[4]) if len(sys.argv) > 4 else 24
title = sys.argv[5] if len(sys.argv) > 5 else ""
data = json.load(open(src))
height = int(width * data["view"][1] / data["view"][0])

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
AXES = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Y가 위 -> Z가 위


def base(kind):
    if kind == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=16, radius=0.5)
    elif kind == "Cylinder":
        bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.5, depth=1, rotation=(0, math.pi / 2, 0))
        bpy.ops.object.transform_apply(rotation=True)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    mesh = obj.data
    if kind in ("Ball", "Cylinder"):
        for face in mesh.polygons:
            face.use_smooth = kind == "Ball" or abs(face.normal.x) < 0.9
    bpy.data.objects.remove(obj)
    return mesh


BASES = {k: base(k) for k in ("Block", "Ball", "Cylinder")}
BASES["Egg"] = BASES["Ball"]
SHINY = {"Metal": (0.35, 0.8), "Foil": (0.25, 0.9), "DiamondPlate": (0.4, 0.8), "Glass": (0.08, 0.0), "Ice": (0.15, 0.0), "Marble": (0.3, 0.0)}


def linear(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


cache = {}


def material(color, name, clear):
    key = (tuple(round(v, 3) for v in color), name, round(clear, 2))
    if key in cache:
        return cache[key]
    mat = bpy.data.materials.new("m")
    mat.use_nodes = True
    node = mat.node_tree.nodes["Principled BSDF"]
    rgb = linear(color)
    node.inputs["Base Color"].default_value = (*rgb, 1)
    rough, metal = SHINY.get(name, (0.75, 0.0))
    node.inputs["Roughness"].default_value = rough
    node.inputs["Metallic"].default_value = metal * 0.5
    if name == "Neon":
        node.inputs["Emission Color"].default_value = (*rgb, 1)
        node.inputs["Emission Strength"].default_value = 1.5
        node.inputs["Base Color"].default_value = (0, 0, 0, 1)
    node.inputs["Alpha"].default_value = 1 - clear
    cache[key] = mat
    return mat


def add(part):
    c = part["cf"]
    m = Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))
    size = list(part["s"])
    if part["k"] == "Ball":
        size = [min(size)] * 3
    elif part["k"] == "Cylinder":
        size[1] = size[2] = min(size[1], size[2])
    obj = bpy.data.objects.new(part.get("n", "p"), BASES[part["k"]])
    scene.collection.objects.link(obj)
    obj.matrix_world = AXES @ m @ Matrix.Diagonal((*size, 1))
    if not obj.data.materials:
        obj.data.materials.append(None)
    obj.material_slots[0].link = "OBJECT"
    obj.material_slots[0].material = material(part["c"], part["m"], part["t"])
    if part.get("l"):
        r, g, b, reach = part["l"]
        lamp = bpy.data.lights.new("l", "POINT")
        lamp.color = linear((r, g, b))
        lamp.energy = reach * reach * 12
        lamp.shadow_soft_size = max(size) * 0.6
        spot = bpy.data.objects.new("l", lamp)
        spot.location = (AXES @ m).translation + Vector((0, -max(size), 0))
        scene.collection.objects.link(spot)


parts = data["parts"]
# 크기를 견줄 사람(실제 캐릭터가 아니라 그린 사람이 넣은 블록). 몸은 게임이 정한 방향을 본다.
c = data["root"]
body = Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))
for dx, dy, dz, sx, sy, sz, color in (
    (0, 0, 0, 2, 2, 1, (0.16, 0.5, 0.85)), (0, 1.6, 0, 1.2, 1.2, 1.2, (0.96, 0.8, 0.62)),
    (-0.5, -2, 0, 0.95, 2, 1, (0.2, 0.25, 0.35)), (0.5, -2, 0, 0.95, 2, 1, (0.2, 0.25, 0.35)),
    (-1.45, 0, 0, 0.9, 2, 1, (0.96, 0.8, 0.62)), (1.45, 0.6, -0.8, 0.9, 0.9, 2, (0.96, 0.8, 0.62)),
):
    m = body @ Matrix.Translation((dx, dy, dz))
    parts.append({"cf": [m[0][3], m[1][3], m[2][3], *m[0][:3], *m[1][:3], *m[2][:3]], "s": [sx, sy, sz], "c": color, "m": "Plastic", "t": 0, "k": "Block"})
for part in parts:
    add(part)

night = False
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
tree = world.node_tree
back = tree.nodes["Background"]
haze = linear((0.9, 0.62, 0.5))
coord = tree.nodes.new("ShaderNodeTexCoord")
split = tree.nodes.new("ShaderNodeSeparateXYZ")
ramp = tree.nodes.new("ShaderNodeValToRGB")
tree.links.new(coord.outputs["Generated"], split.inputs[0])
tree.links.new(split.outputs["Z"], ramp.inputs[0])
tree.links.new(ramp.outputs[0], back.inputs[0])
top = (0.012, 0.014, 0.07) if night else tuple(a * 0.35 + b * 0.65 for a, b in zip(haze, (0.1, 0.3, 0.72)))
ramp.color_ramp.elements[0].color = (*haze, 1)
ramp.color_ramp.elements[1].color = (*top, 1)
ramp.color_ramp.elements[1].position = 0.65
back.inputs[1].default_value = 1.3 if night else 0.8

sun = bpy.data.lights.new("sun", "SUN")
sun.energy = 1.2 if night else 3.4
sun.color = (0.7, 0.75, 1) if night else (1, 0.95, 0.86)
sun.angle = 0.05
lamp = bpy.data.objects.new("sun", sun)
lamp.rotation_euler = Vector((0.45, 0.75, -0.85)).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(lamp)

camera = bpy.data.cameras.new("cam")
camera.sensor_fit = "VERTICAL"
camera.angle = math.radians(data["fov"])
camera.clip_end = 3000
eye = bpy.data.objects.new("cam", camera)
to = lambda v: AXES @ Vector(v)
eye.location = to(data["eye"])
eye.rotation_euler = (to(data["look"]) - to(data["eye"])).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(eye)
scene.camera = eye

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = samples
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 4
scene.cycles.transparent_max_bounces = 12
scene.render.resolution_x, scene.render.resolution_y = width, height
scene.view_settings.view_transform = "Standard"
scene.render.image_settings.file_format = "PNG"
scene.render.threads_mode = "FIXED"
scene.render.threads = int(os.environ.get("THREADS", "4"))
raw = tempfile.mktemp(suffix=".png")
scene.render.filepath = raw
bpy.ops.render.render(write_still=True)

image = Image.open(raw).convert("RGBA")
font_path = next((p for p in (os.environ.get("FONT", ""), "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc") if p and os.path.exists(p)), None)
zoom = width / data["view"][0]


def text(draw, x, y, words, size, color=(255, 255, 255, 255), center=False):
    font = ImageFont.truetype(font_path, size) if font_path else ImageFont.load_default(size)
    box = draw.textbbox((0, 0), words, font=font)
    if center:
        x, y = x - (box[0] + box[2]) / 2, y - (box[1] + box[3]) / 2
    draw.text((x, y), words, font=font, fill=color, stroke_width=max(1, size // 14), stroke_fill=(10, 12, 18, color[3]))


def rgba(c, clear):
    return tuple(int(v * 255) for v in c[:3]) + (int(255 * (1 - clear)),)


# 게임의 화면 글자와 네모를 게임이 정한 자리와 크기 그대로 얹는다(글꼴은 다르다).
for item in data["screen"]:
    layer = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    down = 0 if item["full"] else data["inset"]
    x0, y0, x1, y1 = (v * zoom for v in (item["r"][0], item["r"][1] + down, item["r"][2], item["r"][3] + down))
    if x1 - x0 < 1 or y1 - y0 < 1:
        continue
    if item.get("edge") and item["t"] < 1:
        across = item["edge"] in ("Edge1", "Edge2")
        span = int(x1 - x0 if across else y1 - y0)
        for n in range(span):
            share = n / span if item["edge"] in ("Edge2", "Edge4") else 1 - n / span
            fill = rgba(item["c"], 1 - (1 - item["t"]) * share)
            if across:
                draw.line((x0 + n, y0, x0 + n, y1), fill=fill)
            else:
                draw.line((x0, y0 + n, x1, y0 + n), fill=fill)
    elif item["t"] < 1 or item.get("line"):
        line = item.get("line")
        draw.rounded_rectangle((x0, y0, x1, y1), min(item["round"] * zoom, (y1 - y0) / 2, (x1 - x0) / 2), fill=rgba(item["c"], item["t"]) if item["t"] < 1 else None, outline=rgba(line, 0) if line else None, width=int(max(1, line[3] * zoom)) if line else 0)
    if item["turn"]:
        layer = layer.rotate(-item["turn"], center=((x0 + x1) / 2, (y0 + y1) / 2), resample=Image.BICUBIC)
        draw = ImageDraw.Draw(layer)
    if item.get("text"):
        color = rgba(item["tc"], item["tt"])
        size = max(8, int(item["size"] * zoom * 0.86))
        for n, words in enumerate(item["text"].split("\n")):
            if item["left"]:
                text(draw, x0, y0 + n * size * 1.2, words, size, color)
            else:
                text(draw, (x0 + x1) / 2, (y0 + y1) / 2, words, size, color, True)
    image = Image.alpha_composite(image, layer)
text(ImageDraw.Draw(image), 14, 14, (title + "  ·  " if title else "") + "근사 미리보기(실제 로블록스 화면이 아님)", width // 70)
image = image.convert("RGB")
quality = 86
while True:
    image.save(out, quality=quality, optimize=True)
    if os.path.getsize(out) < 290_000 or quality < 50:
        break
    quality -= 6
os.remove(raw)
print(out, os.path.getsize(out) // 1024, "KB")
