# dump.luau 가 뽑은 파트를 그린다(근사 미리보기). 실제 로블록스 화면이 아니다.
#   asset-studio/.venv/bin/python docs/preview/src/render.py <장면.json> <결과.jpg> [폭] [샘플 수] [제목]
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
board = data.get("board", False)
# SHAPE 는 화면의 가로÷세로(휴대전화는 812/375 = 2.165). 시야각은 세로로 정해진다.
height = int(width / float(os.environ.get("SHAPE", 16 / 9)))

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


def wedge():  # 뒤(+Z)가 높은 쐐기
    h = 0.5
    points = [(-h, -h, -h), (h, -h, -h), (h, -h, h), (-h, -h, h), (-h, h, h), (h, h, h)]
    mesh = bpy.data.meshes.new("wedge")
    mesh.from_pydata(points, [], [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)])
    return mesh


BASES = {k: base(k) for k in ("Block", "Ball", "Cylinder")}
BASES["Wedge"] = wedge()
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
if data.get("root"):  # 크기를 견줄 사람(실제 캐릭터가 아니라 그린 사람이 넣은 블록)
    x, y, z = data["root"]
    for dx, dy, dz, sx, sy, sz, c in (
        (0, 0, 0, 2, 2, 1, (0.16, 0.5, 0.85)), (0, 1.6, 0, 1.2, 1.2, 1.2, (0.96, 0.8, 0.62)),
        (-0.5, -2, 0, 0.95, 2, 1, (0.2, 0.25, 0.35)), (0.5, -2, 0, 0.95, 2, 1, (0.2, 0.25, 0.35)),
        (-1.45, 0, 0, 0.9, 2, 1, (0.96, 0.8, 0.62)), (1.45, 0.6, -0.8, 0.9, 0.9, 2, (0.96, 0.8, 0.62)),
        (1.45, 0.6, -2, 0.25, 3.6, 0.25, (0.5, 0.3, 0.16)),
    ):
        parts.append({"cf": [x + dx, y + dy, z + dz, 1, 0, 0, 0, 1, 0, 0, 0, 1], "s": [sx, sy, sz], "c": c, "m": "Plastic", "t": 0, "k": "Block"})
for n, (x, y, z) in enumerate(data.get("crowd", [])):  # 함께 쏘는 다른 사람(그린 사람이 넣은 블록)
    shirt = [(0.85, 0.3, 0.3), (0.3, 0.7, 0.4), (0.95, 0.7, 0.25), (0.55, 0.4, 0.85), (0.3, 0.6, 0.8)][n % 5]
    for dx, dy, dz, sx, sy, sz, c in (
        (0, 0, 0, 2, 2, 1, shirt), (0, 1.6, 0, 1.2, 1.2, 1.2, (0.96, 0.8, 0.62)), (0, -2, 0, 1.95, 2, 1, (0.2, 0.25, 0.35)),
        (-1.45, 0, 0, 0.9, 2, 1, (0.96, 0.8, 0.62)), (1.45, 0.6, -0.8, 0.9, 0.9, 2, (0.96, 0.8, 0.62)), (1.45, 0.6, -2, 0.25, 3.6, 0.25, (0.5, 0.3, 0.16)),
    ):
        parts.append({"cf": [x + dx, y + dy, z + dz, 1, 0, 0, 0, 1, 0, 0, 0, 1], "s": [sx, sy, sz], "c": c, "m": "Plastic", "t": 0, "k": "Block"})
for part in parts:
    add(part)

night = data.get("night", False)
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
tree = world.node_tree
back = tree.nodes["Background"]
haze = linear(data.get("haze", (0.55, 0.66, 0.8)))
if board:
    back.inputs[0].default_value = (0.12, 0.16, 0.24, 1)
    back.inputs[1].default_value = 1.0
else:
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
if data.get("outdoor") and not night:  # 그 성의 바깥 빛깔로 해를 조금 물들인다
    o = data["outdoor"]
    sun.color = tuple(min(1, s * (v / max(o)) ** 1.5) for s, v in zip((1, 0.95, 0.9), o))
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

image = Image.open(raw).convert("RGB")
draw = ImageDraw.Draw(image)
font_path = next((p for p in (os.environ.get("FONT", ""), "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", "/usr/share/fonts/truetype/nanum/NanumGothicBold.ttf", "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc") if p and os.path.exists(p)), None)


def text(x, y, words, size, center=False):
    font = ImageFont.truetype(font_path, size) if font_path else ImageFont.load_default(size)
    if center:
        x -= draw.textlength(words, font=font) / 2
    draw.text((x, y), words, font=font, fill=(255, 255, 255), stroke_width=max(1, size // 12), stroke_fill=(20, 24, 34))


if data.get("labels"):
    unit = height / (2 * math.tan(math.radians(data["fov"] / 2)) * data["eye"][2])
    for item in data["labels"]:
        text(width / 2 + item["x"] * unit, height / 2 - (item["y"] - data["look"][1]) * unit, item["text"], width // 62, True)
elif board:
    for n, name in enumerate(("나무", "강철", "금", "다이아몬드", "거대 통나무", "기차", "고래", "성", "화산", "달")):
        column, row = n % 5, n // 5
        text(width / 2 + (column - 2) * 11 * height / 33.6, height * (0.455 + row * 0.355) + row * 6, f"{n + 1}. {name}", width // 52, True)
text(14, 10, (title + "  ·  " if title else "") + "근사 미리보기(실제 로블록스 화면이 아님)", width // 64)
quality = 86
while True:
    image.save(out, quality=quality, optimize=True)
    if os.path.getsize(out) < 290_000 or quality < 50:
        break
    quality -= 6
os.remove(raw)
print(out, os.path.getsize(out) // 1024, "KB")
