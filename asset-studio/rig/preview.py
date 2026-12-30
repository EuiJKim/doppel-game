"""상자 인형 미리보기. 골격의 상자(box)와 뼈 선을 직교 투영으로 그린다(Pillow 만 쓴다).

색: 왼쪽 = 파랑, 오른쪽 = 빨강, 가운데 = 회색. 캐릭터는 -Z 를 본다(+Z 를 보는 골격은 front="+z" 를 준다).
보는 방향 yaw: 90 = 캐릭터의 오른쪽에서(화면 오른쪽이 앞), 180 = 정면, 135 = 앞-오른쪽 비스듬히.
"""
from __future__ import annotations

import numpy as np
from PIL import Image, ImageDraw

from .skeleton import Skeleton

FACES = [(0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)]
COLORS = {"L": (70, 120, 220), "R": (220, 90, 70), "C": (150, 150, 160)}
VIEWS = {"side": (90, 0), "front": (180, 0), "three": (135, 18), "top": (180, 89)}
FRONTS = {"-z": 0.0, "+z": 180.0}  # 캐릭터의 앞 -> yaw 에 더할 값


def camera(yaw: float, pitch: float):
    y, p = np.radians(yaw), np.radians(pitch)
    c = np.array([np.sin(y) * np.cos(p), np.sin(p), np.cos(y) * np.cos(p)])
    fwd = -c
    right = np.cross(fwd, [0, 1.0, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    return right, up, c


def bounds_of(skel: Skeleton, rots, poss=None, scales=None):
    pts = skel.box_corners(rots, poss, scales).reshape(-1, 3)
    wpos, _ = skel.fk(rots, poss)
    pts = np.concatenate([pts, wpos.reshape(-1, 3)])
    lo, hi = pts.min(0), pts.max(0)
    lo[1] = min(lo[1], 0.0)
    return lo, hi


def render_frame(skel: Skeleton, rot, pos=None, scale=None, view="side", size=(220, 220), bounds=None, label=None, bones=True, front="-z"):
    if front not in FRONTS:
        raise ValueError(f'front 는 "-z" 나 "+z" 다: {front!r}')
    yaw, pitch = VIEWS[view] if isinstance(view, str) else view
    yaw += FRONTS[front]
    right, up, c = camera(yaw, pitch)
    lo, hi = bounds if bounds is not None else bounds_of(skel, rot, pos, scale)
    center = (lo + hi) / 2
    radius = np.linalg.norm(hi - lo) / 2 * 1.02
    w, h = size
    k = min(w, h) / (2 * radius)

    def proj(p):
        d = p - center
        return np.stack([w / 2 + (d @ right) * k, h / 2 - (d @ up) * k], axis=-1), d @ c

    img = Image.new("RGB", size, (245, 245, 240))
    dr = ImageDraw.Draw(img)
    g = np.array([[x, 0, z] for x in (lo[0] - 1, hi[0] + 1) for z in (lo[2] - 1, hi[2] + 1)])
    gp, _ = proj(g)
    if abs(pitch) < 2:
        yline = float(gp[:, 1].mean())
        dr.line([(0, yline), (w, yline)], fill=(120, 110, 100), width=2)
    else:
        dr.polygon([tuple(gp[i]) for i in (0, 1, 3, 2)], fill=(225, 222, 212), outline=(170, 165, 155))

    corners = skel.box_corners(rot, pos, scale)  # (B,8,3)
    ids = skel.box_joints()
    light = np.array([0.4, 0.8, 0.45])
    light /= np.linalg.norm(light)
    faces = []
    for b, j in enumerate(ids):
        col = np.array(COLORS.get(skel.joints[j].side[-1:], COLORS["C"]), dtype=float)
        p2, depth = proj(corners[b])
        cb = corners[b].mean(0)
        for f in FACES:
            pts = corners[b][list(f)]
            nrm = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            ln = np.linalg.norm(nrm)
            if ln < 1e-9:
                continue
            nrm /= ln
            if np.dot(nrm, pts.mean(0) - cb) < 0:
                nrm = -nrm
            if np.dot(nrm, c) <= 0:
                continue  # 뒷면
            sh = 0.55 + 0.45 * max(0.0, float(np.dot(nrm, light)))
            faces.append((float(depth[list(f)].mean()), [tuple(p2[i]) for i in f], tuple(int(v) for v in col * sh)))
    faces.sort(key=lambda t: t[0])
    for _, poly, col in faces:
        dr.polygon(poly, fill=col, outline=(40, 40, 40))
    if bones:
        wpos, _ = skel.fk(rot, pos)
        p2, _ = proj(wpos)
        for j, p in enumerate(skel.parents):
            if p >= 0:
                dr.line([tuple(p2[p]), tuple(p2[j])], fill=(20, 20, 20), width=1)
        for j in range(len(skel)):
            x, y = p2[j]
            dr.ellipse([x - 1.5, y - 1.5, x + 1.5, y + 1.5], fill=(255, 220, 0))
    if label:
        dr.text((4, 3), str(label), fill=(0, 0, 0))
    return img


def render_sheet(skel, rots, poss=None, scales=None, frames=None, views=("side", "three"), cell=(200, 200), labels=None, path=None, front="-z"):
    """고른 프레임들을 가로로, 보는 방향을 세로로 늘어놓은 한 장짜리 그림."""
    n = rots.shape[0]
    frames = list(range(n)) if frames is None else list(frames)
    b = bounds_of(skel, rots, poss, scales)
    sheet = Image.new("RGB", (cell[0] * len(frames), cell[1] * len(views)), (255, 255, 255))
    for r, v in enumerate(views):
        for c, f in enumerate(frames):
            lab = labels[c] if labels else f"f{f}"
            im = render_frame(skel, rots[f], None if poss is None else poss[f], None if scales is None else scales[f], v, cell, b, lab if r == 0 else None, front=front)
            sheet.paste(im, (c * cell[0], r * cell[1]))
    if path:
        sheet.save(path, optimize=True)
    return sheet


def render_gif(skel, rots, poss=None, scales=None, fps=30.0, path="out.gif", views=("side", "three"), cell=(160, 160), step=2, loop=True, colors=24, front="-z"):
    """GIF 로 저장한다. step 프레임마다 하나씩 그려 파일을 작게 한다."""
    n = rots.shape[0]
    b = bounds_of(skel, rots, poss, scales)
    idx = list(range(0, n - 1 if loop and n > 1 else n, step))
    ims = []
    for f in idx:
        fr = Image.new("RGB", (cell[0] * len(views), cell[1]), (255, 255, 255))
        for c, v in enumerate(views):
            im = render_frame(skel, rots[f], None if poss is None else poss[f], None if scales is None else scales[f], v, cell, b, bones=False, front=front)
            fr.paste(im, (c * cell[0], 0))
        ims.append(fr.quantize(colors=colors, dither=Image.Dither.NONE))
    ims[0].save(path, save_all=True, append_images=ims[1:], duration=int(round(1000 * step / fps)), loop=0, optimize=True, disposal=1)
    return path
