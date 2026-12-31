"""미리보기 그림 두 장을 그린다(위에서 본 길, 달리는 눈높이). 근사 미리보기이지 로블록스 화면이 아니다.
장면은 tools/preview.luau 가 실제 규칙·길·화면 코드에서 뽑은 파트 목록이다. 카메라(뒤로 12.5스터드, 15도, 시야각 70)는 어림이다.
  usage: preview.py <scene.json> <나올 폴더>
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

scene = json.load(open(sys.argv[1], encoding="utf-8"))
outdir = sys.argv[2]
FONT = next((p for p in ("/usr/share/fonts/opentype/noto/NotoSansCJK-Black.ttc", "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", "/usr/share/fonts/truetype/nanum/NanumGothicBold.ttf", "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc", os.environ.get("KFONT", "")) if p and os.path.exists(p)), None)


def font(px):
    return ImageFont.truetype(FONT, max(8, int(px))) if FONT else ImageFont.load_default(max(8, int(px)))


def mesh(part):
    """파트 하나를 삼각형들로. 상자, 공, 원기둥(X 축이 높이)."""
    sx, sy, sz = part["size"]
    c = part["cf"]
    pos = np.array(c[:3])
    rot = np.array(c[3:]).reshape(3, 3)
    tris = []
    if part["shape"] == "Block":
        v = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]) * np.array([sx, sy, sz]) / 2
        quads = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    elif part["shape"] == "Cylinder":
        n = 24
        ring = [(math.cos(i / n * 2 * math.pi) * sy / 2, math.sin(i / n * 2 * math.pi) * sz / 2) for i in range(n)]
        v = np.array([[s * sx / 2, y, z] for s in (-1, 1) for y, z in ring] + [[-sx / 2, 0, 0], [sx / 2, 0, 0]])
        quads = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        tris += [(2 * n, (i + 1) % n, i) for i in range(n)] + [(2 * n + 1, n + i, n + (i + 1) % n) for i in range(n)]
    else:
        n, m = 20, 10
        v = np.array([[math.sin(j / m * math.pi) * math.cos(i / n * 2 * math.pi), math.cos(j / m * math.pi), math.sin(j / m * math.pi) * math.sin(i / n * 2 * math.pi)] for j in range(m + 1) for i in range(n)]) * min(sx, sy, sz) / 2
        quads = [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(m) for i in range(n)]
    for a, b, d, e in quads:
        tris += [(a, b, d), (a, d, e)]
    return v @ rot.T + pos, tris


def me_parts():
    """내 캐릭터(흉내 엔진에는 겉모습이 없어 블록 사람을 세운다)."""
    c = scene["me"]["cf"]
    base = np.array(c[:3])
    rot = np.array(c[3:]).reshape(3, 3)
    skin, shirt, leg = [0.96, 0.8, 0.6], [0.2, 0.45, 0.9], [0.15, 0.2, 0.35]
    out = []
    for size, at, color in (([2, 2, 1], [0, 0, 0], shirt), ([1.2, 1.2, 1.2], [0, 1.6, 0], skin), ([0.9, 2, 0.9], [-0.5, -2, 0.4], leg), ([0.9, 2, 0.9], [0.5, -2, -0.4], leg), ([0.9, 2, 0.9], [-1.5, 0, 0], skin), ([0.9, 2, 0.9], [1.5, 0, 0], skin)):
        p = base + rot @ np.array(at)
        out.append({"cf": [*p, *c[3:]], "size": size, "color": color, "alpha": 1, "shape": "Block"})
    return out


LIGHT = np.array([0.35, 0.85, 0.4]) / np.linalg.norm([0.35, 0.85, 0.4])


def render(project, width, height, sky, skip=()):
    """깊이 버퍼로 삼각형을 칠한다. project: (n,3) -> 화면 x, y, 깊이(가까울수록 작다, 0 이하는 뒤)."""
    img = np.zeros((height, width, 3)) + sky
    zbuf = np.full((height, width), np.inf)
    parts = [p for p in scene["parts"] if p["name"] not in skip] + me_parts()
    solid = [p for p in parts if p["alpha"] > 0.99]
    clear = [p for p in parts if p["alpha"] <= 0.99]
    for part in solid + clear:
        verts, tris = mesh(part)
        for tri in tris:
            w = verts[list(tri)]
            normal = np.cross(w[1] - w[0], w[2] - w[0])
            length = np.linalg.norm(normal)
            if length < 1e-9:
                continue
            shade = 0.55 + 0.45 * abs(normal @ LIGHT) / length
            for poly in clip(w, project):
                fill(img, zbuf, poly, np.array(part["color"]) * shade, part["alpha"])
    return img


def clip(w, project):
    p = project(w)
    near = 0.5
    if (p[:, 2] > near).all():
        return [p]
    if (p[:, 2] <= near).all():
        return []
    pts = []
    for i in range(3):
        a, b = w[i], w[(i + 1) % 3]
        da, db = p[i, 2], p[(i + 1) % 3, 2]
        if da > near:
            pts.append(a)
        if (da > near) != (db > near):
            pts.append(a + (b - a) * (near + 1e-3 - da) / (db - da))
    q = project(np.array(pts))
    return [q[[0, i, i + 1]] for i in range(1, len(pts) - 1)]


def fill(img, zbuf, p, color, alpha):
    h, w = zbuf.shape
    x0, x1 = max(0, int(p[:, 0].min())), min(w - 1, int(math.ceil(p[:, 0].max())))
    y0, y1 = max(0, int(p[:, 1].min())), min(h - 1, int(math.ceil(p[:, 1].max())))
    if x0 > x1 or y0 > y1:
        return
    (ax, ay, az), (bx, by, bz), (cx, cy, cz) = p
    det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    if abs(det) < 1e-9:
        return
    ys, xs = np.mgrid[y0 : y1 + 1, x0 : x1 + 1] + 0.5
    u = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / det
    v = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / det
    t = 1 - u - v
    iz = u / az + v / bz + t / cz
    with np.errstate(divide="ignore", invalid="ignore"):
        z = 1 / iz
    sub = zbuf[y0 : y1 + 1, x0 : x1 + 1]
    mask = (u >= 0) & (v >= 0) & (t >= 0) & (z < sub)
    area = img[y0 : y1 + 1, x0 : x1 + 1]
    area[mask] = area[mask] * (1 - alpha) + color * alpha
    if alpha > 0.5:
        sub[mask] = z[mask]


def rgb(c):
    return tuple(int(max(0, min(1, v)) * 255) for v in c)


def label(draw, x, y, text, px, color, anchor="mm"):
    draw.text((x, y), text, font=font(px), fill=color, anchor=anchor, stroke_width=max(1, int(px / 10)), stroke_fill=(20, 20, 26))


def finish(img, scale):
    pic = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    return pic.resize((pic.width // scale, pic.height // scale), Image.LANCZOS)


def badge(draw, x, y, r, sign):
    draw.ellipse([x - r, y - r, x + r, y + r], fill=rgb(sign["color"]), outline=(20, 20, 26), width=2)
    if r > 7:
        draw.text((x, y), sign["text"], font=font(r), fill=(20, 20, 26), anchor="mm")


def eye():
    W, H, S = 1280, 720, 2
    c = scene["me"]["cf"]
    pos = np.array(c[:3])
    look = -np.array(c[3:]).reshape(3, 3)[:, 2]
    look = np.array([look[0], 0, look[2]]) / math.hypot(look[0], look[2])
    pitch = math.radians(15)
    focus = pos + np.array([0, 1.5, 0])
    fwd = look * math.cos(pitch) + np.array([0, -math.sin(pitch), 0])
    cam = focus - fwd * 12.5
    right = np.cross(fwd, [0, 1, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    fov = 70 - 5 * scene["tension"]
    f = H / 2 / math.tan(math.radians(fov) / 2)

    def project(p, k=S):
        d = np.asarray(p, float).reshape(-1, 3) - cam
        z = d @ fwd
        safe = np.where(np.abs(z) < 1e-6, 1e-6, z)
        return np.stack([(W / 2 + d @ right / safe * f) * k, (H / 2 - d @ up / safe * f) * k, z], 1)

    pic = finish(render(project, W * S, H * S, np.array([0.62, 0.76, 0.9])), S).convert("RGB")
    draw = ImageDraw.Draw(pic, "RGBA")
    for sign in sorted(scene["signs"], key=lambda s: -project(s["at"], 1)[0][2]):
        x, y, z = project(sign["at"], 1)[0]
        if z < 1 or not (-100 < x < W + 100 and -50 < y < H + 50):
            continue
        h = sign["pixels"][1] or sign["studs"][1] * f / z
        w = sign["pixels"][0] or sign["studs"][0] * f / z
        if h < 6:
            continue
        if sign["face"]:
            badge(draw, x, y, h / 2, sign)
        else:
            px = min(h * 0.8, w / max(1, len(sign["text"])) * 1.1)
            label(draw, x, y, sign["text"], px, rgb(sign["color"]))
    # 화면 가장자리의 붉은 떨림
    a = scene["tension"] * 0.5
    edge = Image.new("L", (W, H), 0)
    yy, xx = np.mgrid[0:H, 0:W]
    m = np.maximum.reduce([1 - xx / (W * 0.14), 1 - (W - xx) / (W * 0.14), 1 - yy / (H * 0.2), 1 - (H - yy) / (H * 0.2)])
    edge = Image.fromarray((np.clip(m, 0, 1) * a * 255).astype(np.uint8))
    pic.paste(Image.new("RGB", (W, H), (230, 50, 50)), (0, 0), edge)
    draw = ImageDraw.Draw(pic, "RGBA")
    jx, jy, jw, jh = scene["jar"]["rect"]
    draw.ellipse([jx, jy, jx + jw, jy + jh], fill=rgb(scene["jar"]["color"]), outline=(20, 20, 26), width=3)
    for t in scene["texts"]:
        x, y, w, h = t["rect"]
        left, right_ = t["name"] == "Jar.Info", t["name"] in ("Score", "Timer")
        label(draw, x if left else x + w if right_ else x + w / 2, y + h / 2, t["text"], t["px"], rgb(t["color"]), "lm" if left else "rm" if right_ else "mm")
    label(draw, 12, H - 18, "근사 미리보기 - 로블록스 화면이 아니다. 장면은 실제 규칙·화면 코드를 흉내 엔진에서 돌려 뽑았다", 15, (255, 255, 255), "lm")
    pic.quantize(192).save(os.path.join(outdir, "eye.png"), optimize=True)


def top():
    W, H, S = 1400, 520, 2
    k = 1400 / 350

    def project(p, m=S):
        p = np.asarray(p, float).reshape(-1, 3)
        return np.stack([(W / 2 + p[:, 0] * k) * m, (H / 2 + 14 + p[:, 2] * k) * m, 200 - p[:, 1]], 1)

    pic = finish(render(project, W * S, H * S, np.array([0.13, 0.14, 0.18]), ("WaitPad",)), S).convert("RGB")
    draw = ImageDraw.Draw(pic, "RGBA")
    for sign in scene["signs"]:
        x, y, _ = project(sign["at"], 1)[0]
        if sign["face"] and sign["studs"][0] > 3.2:
            badge(draw, x, y, 11, sign)
        elif sign["text"].replace(".", "").isdigit():
            label(draw, x, y, sign["text"], 22, (255, 255, 255))
        elif sign["text"] in ("내 칸", "옆길 +1바퀴"):
            label(draw, x, y + (26 if sign["text"] == "내 칸" else 0), sign["text"], 15, rgb(sign["color"]))
    for cell in range(10):
        x, z = (-120 + cell * 48 + 24, 28) if cell < 5 else (120 - (cell - 5) * 48 - 24, -28)
        px, py, _ = project([x, 0, z], 1)[0]
        label(draw, px, py + (24 if cell < 5 else -24), f"칸 {cell} {'→' if cell < 5 else '←'}" + ("  문" if cell % 5 == 0 else ""), 15, (200, 205, 220))
    mx, my, _ = project(scene["me"]["cf"][:3], 1)[0]
    draw.ellipse([mx - 12, my - 12, mx + 12, my + 12], outline=(255, 255, 255), width=3)
    label(draw, mx, my + 24, "나", 16, (255, 255, 255))
    label(draw, 14, 20, "위에서 본 길: 곧은 길 둘(간격 32)과 칸 열. 숫자는 항아리", 18, (255, 255, 255), "lm")
    label(draw, 14, H - 16, "근사 미리보기 - 로블록스 화면이 아니다. 장면은 실제 규칙·화면 코드를 흉내 엔진에서 돌려 뽑았다", 14, (220, 220, 230), "lm")
    pic.quantize(192).save(os.path.join(outdir, "top.png"), optimize=True)


os.makedirs(outdir, exist_ok=True)
top()
eye()
