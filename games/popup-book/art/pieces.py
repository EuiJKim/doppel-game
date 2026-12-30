"""팝업북 원정대의 모든 조각. 색종이를 오려 겹친 모양을 기본 파트로 만든다.

실행 (저장소 뿌리에서):
    PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/popup-book/art/pieces.py

만드는 것:
    games/popup-book/src/shared/Pieces/<이름>.luau   partkit 자료 (조각마다 하나)
    games/popup-book/art/pieces.json                  목록 [{name, size, parts, solid, ...}]

좌표 약속 (약속 문서 그대로):
    원점 = 접는 선의 가운데, y=0 이 쪽 표면, +Y 가 위, 종이의 앞면이 +Z.
    얇은 종이는 xy 평면에 그리고 z 로 겹을 쌓는다. 뒤 겹이 더 어둡다.
충돌 약속:
    딛는 조각(solid)에서는 이름이 "Solid" 로 시작하는 파트만 canCollide=true 다.
    그 밖의 모든 파트는 canCollide=false 다(얇은 종이라 충돌에 맞지 않는다).
CornerWedge 는 쓰지 않는다(엔진에서 방향을 확인하지 못한 도형이다).
"""

from __future__ import annotations

import json
import math
import os
import sys

import numpy as np

from mesh import export
from mesh.parts import Kit, euler

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
PIECES_DIR = os.path.join(GAME, "src", "shared", "Pieces")

# ---- 팔레트 (약속 문서) ----
CREAM = (244, 236, 216)
FOREST = (46, 125, 90)
DGREEN = (30, 90, 70)
TEAL = (38, 150, 160)
CORAL = (232, 90, 70)
MUSTARD = (240, 185, 60)
NAVY = (34, 48, 92)
WHITE = (252, 248, 240)
WOOD = (150, 100, 60)
STONE = (150, 150, 160)


def shade(c, f):
    """f<1 이면 어둡게, f>1 이면 따뜻한 흰색 쪽으로 밝게."""
    if f <= 1:
        return tuple(int(round(x * f)) for x in c)
    k = f - 1
    return tuple(int(round(x + (w - x) * k)) for x, w in zip(c, WHITE))


def mix(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


SLATE = mix(NAVY, STONE, 0.42)  # 성벽: 밤 남색과 돌 회색 사이
GRASS = mix(FOREST, MUSTARD, 0.35)  # 풀밭 윗면

# 겹의 z 자리와 종이 두께
B, M, F, FF = -0.45, 0.0, 0.45, 0.85
T = 0.4

DISC = euler(0, 90, 0)  # 원기둥 축을 z 로
LAY = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)  # 세운 그림을 눕힌다: (x,y,z) -> (x, z, -y)
SIDE = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float)  # zy 평면 그림: (x,y,z) -> (-z, y, x)


class Paper:
    """Kit 위에 얹은 색종이 그리기 도구. 좌표는 (x, y) 와 겹 z."""

    def __init__(self, name: str):
        self.k = Kit(name)
        self._n = 0

    def _lift(self, z):
        """같은 겹의 종이끼리 면이 정확히 겹치지 않게 z 를 아주 조금씩 민다(겹친 면은 깜빡거린다)."""
        self._n += 1
        return z + 0.004 * self._n

    def _put(self, shape, size, pos, rot, color, name=None, collide=False, transparency=0.0):
        self.k._add(shape, size, pos, None, tuple(color), "SmoothPlastic", name, transparency, collide, rot_matrix=np.array(rot, float))
        return self

    # --- 얇은 종이 (xy 평면) ---
    def rect(self, cx, cy, w, h, z=M, c=CREAM, t=T, rz=0.0, name=None):
        return self._put("Block", (w, h, t), (cx, cy, self._lift(z)), euler(0, 0, rz), c, name)

    def seg(self, p, q, w, z=M, c=CREAM, t=T, name=None):
        """두 점을 잇는 띠."""
        p, q = np.array(p, float), np.array(q, float)
        d = q - p
        return self.rect(*(p + q) / 2, float(np.linalg.norm(d)), w, z, c, t, math.degrees(math.atan2(d[1], d[0])), name)

    def disc(self, cx, cy, d, z=M, c=CREAM, t=T, name=None):
        return self._put("Cylinder", (t, d, d), (cx, cy, self._lift(z)), DISC, c, name)

    def tri3(self, a, b, c_, z=M, c=CREAM, t=T, name=None):
        """아무 삼각형. 가장 긴 변에 내린 수선으로 직각삼각형 둘(쐐기 둘)로 나눈다."""
        pts = [np.array(p, float) for p in (a, b, c_)]
        # 직각삼각형이면 쐐기 하나로 끝난다(파트를 아낀다)
        for k in range(3):
            R, P, C = pts[k], pts[(k + 1) % 3], pts[(k + 2) % 3]
            leg, hv = P - R, C - R
            ln, h = float(np.linalg.norm(leg)), float(np.linalg.norm(hv))
            if ln < 1e-6 or h < 1e-6:
                return self
            if abs(float(leg @ hv)) < 1e-6 * ln * h:
                yv, zv = hv / h, -leg / ln
                Y = np.array([yv[0], yv[1], 0.0])
                Z = np.array([zv[0], zv[1], 0.0])
                ctr = R + hv / 2 + leg / 2
                return self._put("Wedge", (t, h, ln), (ctr[0], ctr[1], self._lift(z)), np.stack([np.cross(Y, Z), Y, Z], axis=1), c, name)
        # 가장 긴 변이 AB 가 되게 돌린다
        i = int(np.argmax([np.linalg.norm(pts[(k + 1) % 3] - pts[k]) for k in range(3)]))
        A, Bp, C = pts[i], pts[(i + 1) % 3], pts[(i + 2) % 3]
        ab = Bp - A
        L = float(np.linalg.norm(ab))
        u = ab / L
        s = float((C - A) @ u)
        D = A + u * s
        hv = C - D
        h = float(np.linalg.norm(hv))
        if h < 1e-6:
            return self
        yv = hv / h
        z = self._lift(z)
        for P in (A, Bp):
            leg = P - D
            ln = float(np.linalg.norm(leg))
            if ln < 1e-6:
                continue
            zv = -leg / ln  # 쐐기의 +Z(세로 벽 쪽)가 수선의 발 D 를 향한다
            Y = np.array([yv[0], yv[1], 0.0])
            Z = np.array([zv[0], zv[1], 0.0])
            X = np.cross(Y, Z)
            ctr = D + hv / 2 + leg / 2
            self._put("Wedge", (t, h, ln), (ctr[0], ctr[1], z), np.stack([X, Y, Z], axis=1), c, name)
        return self

    def tri(self, cx, y0, w, h, z=M, c=CREAM, t=T, down=False, name=None):
        """이등변삼각형. 밑변 가운데가 (cx, y0). down 이면 꼭짓점이 아래."""
        if down:
            return self.tri3((cx - w / 2, y0 + h), (cx + w / 2, y0 + h), (cx, y0), z, c, t, name)
        return self.tri3((cx - w / 2, y0), (cx + w / 2, y0), (cx, y0 + h), z, c, t, name)

    def rtri(self, x0, y0, w, h, corner, z=M, c=CREAM, t=T, name=None):
        """직각삼각형. 상자 (x0,y0)-(x0+w,y0+h) 의 corner('bl','br','tl','tr')에 직각이 온다."""
        x1, y1 = x0 + w, y0 + h
        p = {"bl": ((x0, y0), (x1, y0), (x0, y1)), "br": ((x1, y0), (x0, y0), (x1, y1)), "tl": ((x0, y1), (x1, y1), (x0, y0)), "tr": ((x1, y1), (x0, y1), (x1, y0))}[corner]
        return self.tri3(*p, z, c, t, name)

    def star(self, cx, cy, r, z=M, c=MUSTARD, t=T, rot=0.0):
        """별. 가운데 원판 + 삼각형 다섯."""
        ri = r * 0.382
        self.disc(cx, cy, ri * 2, z, c, t)
        for k in range(5):
            a = math.radians(90 + rot + 72 * k)
            a0, a1 = a - math.radians(36), a + math.radians(36)
            self.tri3((cx + ri * math.cos(a0), cy + ri * math.sin(a0)), (cx + ri * math.cos(a1), cy + ri * math.sin(a1)), (cx + r * math.cos(a), cy + r * math.sin(a)), z, c, t)
        return self

    # --- 덩어리 ---
    def box(self, size, pos, c=CREAM, name=None, collide=False, rot=(0, 0, 0), transparency=0.0):
        return self._put("Block", size, pos, euler(*rot), c, name, collide, transparency)

    def cyl(self, length, d, pos, axis="z", c=CREAM, name=None, collide=False, transparency=0.0):
        r = {"x": euler(0, 0, 0), "y": euler(0, 0, 90), "z": DISC}[axis]
        return self._put("Cylinder", (length, d, d), pos, r, c, name, collide, transparency)

    # --- 조립 ---
    def add(self, other: "Paper", m=None, o=(0, 0, 0)):
        """다른 그림을 회전 행렬 m, 이동 o 로 옮겨 붙인다."""
        m = np.eye(3) if m is None else np.array(m, float)
        o = np.array(o, float)
        for part in other.k.parts:
            q = dict(part)
            q["pos"] = m @ part["pos"] + o
            q["rot"] = m @ part["rot"]
            self.k.parts.append(q)
        return self

    def base(self):
        """가장 낮은 점이 y=0 이 되게 올리거나 내린다."""
        lo, _ = self.k.bounds()
        self.k.move((0, -lo[1], 0))
        return self




# ------------------------------------------------------------------ 등록

PIECES: list[dict] = []


def piece(name, x, y, z=None, solid=False, origin="base", max_parts=40, tol=0.10, note=""):
    """origin: base(접는 선 가운데, y=0 바닥) | center(가운데가 원점) | book(책 좌표 그대로) | root(x=0 이 뿌리)."""

    def deco(fn):
        PIECES.append({"name": name, "fn": fn, "target": (x, y, z), "solid": solid, "origin": origin, "max_parts": max_parts, "tol": tol, "note": note})
        return fn

    return deco


def build(name: str) -> Kit:
    spec = next(p for p in PIECES if p["name"] == name)
    p = Paper(name)
    spec["fn"](p)
    if spec["origin"] in ("base", "root"):
        p.base()
    return p.k


def build_all() -> dict[str, Kit]:
    return {s["name"]: build(s["name"]) for s in PIECES}


# ================================================================== 공통


def _arrow(p: Paper, length, width, z, c):
    """위(+y)를 가리키는 화살표. 가운데가 원점."""
    head = width
    p.rect(0, -head / 2, width * 0.42, length - head, z, c, 0.2)
    p.tri(0, length / 2 - head, width, head, z, c, 0.2)


@piece("PullTab", 6, 1, 8, note="쪽에 누운 손잡이. 화살표가 +Z(당기는 쪽)를 본다")
def pull_tab(p):
    q = Paper("q")
    q.rect(0, 0, 6, 8, 0.25, CREAM, 0.5)
    q.rect(0, 0, 5, 7, 0.65, CORAL, 0.3)
    q.rect(0, 3.0, 4.9, 0.5, 0.82, shade(CORAL, 0.8), 0.06)  # 접는 금
    a = Paper("a")
    _arrow(a, 4.6, 3.0, 0.9, WHITE)
    q.add(a, euler(0, 0, 180), (0, -0.4, 0))
    p.add(q, LAY)


@piece("TurnTab", 16, 1, 12, note="쪽 귀퉁이의 넘김 탭. 화살표가 +X 를 본다")
def turn_tab(p):
    q = Paper("q")
    q.rect(0, 0, 16, 12, 0.25, shade(CORAL, 0.8), 0.5)
    q.rect(0, 0, 15, 11, 0.65, CORAL, 0.3)
    q.rect(-6.2, 0, 0.6, 11, 0.83, shade(CORAL, 0.8), 0.06)
    a = Paper("a")
    _arrow(a, 9.5, 6.0, 0.9, WHITE)
    q.add(a, euler(0, 0, -90), (0.8, 0, 0))
    p.add(q, LAY)


@piece("FlapLid", 6, 7, note="들추는 덮개")
def flap_lid(p):
    p.rect(0, 3.5, 6, 7, B, shade(CREAM, 0.86))
    p.rect(0, 3.6, 5.2, 6.0, M, CREAM)
    p.rect(0, 0.4, 6, 0.8, F, shade(CREAM, 0.78), 0.3)  # 접는 선
    p.rect(0, 3.8, 2.3, 2.3, F, CORAL, 0.3, 45)
    p.rect(0, 3.8, 1.1, 1.1, FF, WHITE, 0.3, 45)
    p.disc(0, 6.6, 1.6, F, MUSTARD, 0.3)  # 손톱 자리
    p.rect(0, 7.0 - 0.2, 1.6, 0.4, F, MUSTARD, 0.3)


@piece("StringHandle", 3, 8, note="당기는 줄")
def string_handle(p):
    p.rect(0, 2.9, 0.35, 5.0, M, WHITE)
    p.disc(0, 6.5, 3.0, M, CORAL)
    p.disc(0, 6.5, 1.5, F, CREAM, 0.3)
    p.rect(0, 0.3, 2.0, 0.6, M, WOOD)
    p.disc(0, 0.9, 1.0, F, MUSTARD, 0.3)
    p.rect(0, 5.0, 0.9, 0.5, F, MUSTARD, 0.3)


@piece("StickerStar", 3, 3, note="숨은 스티커")
def sticker_star(p):
    p.disc(0, 1.5, 3.0, B, WHITE, 0.3)
    p.star(0, 1.42, 1.38, M, MUSTARD, 0.35)
    p.disc(0, 1.42, 0.6, F, shade(MUSTARD, 1.5), 0.25)


@piece("PaperPlane", 10, 3, 12, solid=True, note="코가 -Z. 윗면에 선다")
def paper_plane(p):
    top = Paper("t")
    top.tri(0, -6, 10, 12, 0, WHITE, 0.4, name="SolidWing")
    for part in top.k.parts:
        part["collide"] = True
    top.tri(0, -5.9, 2.4, 11.4, 0.23, shade(CREAM, 0.9), 0.08)
    top.rect(0, -1.5, 0.4, 9, 0.26, CORAL, 0.08)
    p.add(top, LAY, (0, 2.78, 0))
    under = Paper("u")
    under.tri(0, -5.8, 7, 9, 0, shade(CREAM, 0.85), 0.2)
    p.add(under, LAY, (0, 2.48, 0))
    keel = Paper("k")  # zy 평면: (z, y)
    keel.tri3((-6, 2.4), (6, 2.4), (4.5, 0), 0, CREAM, 0.6)
    p.add(keel, SIDE)


@piece("Signpost", 4, 7, note="길잡이 팻말")
def signpost(p):
    p.rect(0, 3.5, 0.7, 7, B, WOOD)
    p.rect(-0.5, 5.2, 3.0, 2.0, M, shade(WOOD, 0.75))
    p.tri3((1.0, 4.2), (1.0, 6.2), (2.0, 5.2), M, shade(WOOD, 0.75))
    p.rect(-0.5, 5.2, 2.5, 1.5, F, CREAM, 0.3)
    p.tri3((0.75, 4.45), (0.75, 5.95), (1.5, 5.2), F, CREAM, 0.3)
    p.rect(-0.5, 5.2, 1.6, 0.3, FF, CORAL, 0.2)
    p.rect(0, 0.3, 2.0, 0.6, M, shade(CREAM, 0.85))


# ================================================================== 숲


def _pine(p: Paper, w, h, tiers):
    trunk_h = h * 0.16
    p.rect(0, trunk_h / 2 + 0.2, w * 0.16, trunk_h + 0.4, B, WOOD)
    p.tri(w * 0.05, trunk_h * 0.9, w * 0.8, h - trunk_h * 0.9 - h * 0.04, B, shade(DGREEN, 0.8))  # 뒤 그림자 겹
    span = h - trunk_h
    step = span / (tiers + 0.9)
    cols = [DGREEN, FOREST, mix(FOREST, TEAL, 0.25), shade(FOREST, 1.18)]
    for i in range(tiers):
        tw = w * (1.0 - 0.5 * i / max(tiers - 1, 1))
        y0 = trunk_h + step * i
        th = step * 1.9 if i < tiers - 1 else h - y0
        p.tri(0, y0, tw, th, M if i % 2 == 0 else F, cols[i % len(cols)])
    p.rect(0, 0.3, w * 0.3, 0.6, F, shade(CREAM, 0.88), 0.3)  # 풀칠 날개


@piece("PineS", 8, 14)
def pine_s(p):
    _pine(p, 8, 14, 3)


@piece("PineL", 12, 22)
def pine_l(p):
    _pine(p, 12, 22, 4)


@piece("RoundTree", 12, 16, note="산호색 잎의 둥근 나무")
def round_tree(p):
    d = shade(WOOD, 0.8)
    p.rect(0, 4.5, 1.9, 9, M, WOOD)
    p.rtri(-1.9, 0, 0.95, 2.2, "br", M, WOOD)
    p.rtri(0.95, 0, 0.95, 2.2, "bl", M, WOOD)
    p.seg((0, 6.2), (-3.0, 9.6), 1.0, B, d)
    p.seg((0, 5.6), (3.2, 9.4), 1.0, B, d)
    back = shade(CORAL, 0.8)
    p.disc(-2.4, 11.4, 6.6, B, back)
    p.disc(2.6, 11.8, 6.4, B, back)
    p.disc(-3.1, 10.4, 5.8, F, CORAL)
    p.disc(3.2, 10.2, 5.6, F, CORAL)
    p.disc(0.1, 12.6, 6.8, F, CORAL)
    p.disc(-1.2, 13.4, 3.0, FF, shade(CORAL, 1.25), 0.3)
    p.disc(2.6, 10.9, 2.2, FF, shade(CORAL, 1.25), 0.3)


@piece("Bush", 8, 5)
def bush(p):
    p.rect(0.2, 1.0, 7.2, 2.0, B, DGREEN)
    p.disc(-0.6, 2.4, 5.0, B, DGREEN)
    p.disc(2.4, 2.0, 3.2, B, DGREEN)
    p.rect(-0.2, 0.8, 6.6, 1.6, F, FOREST)
    p.disc(-2.0, 2.0, 4.0, F, FOREST)
    p.disc(0.9, 1.9, 3.4, F, FOREST)
    p.tri(-2.6, 0, 1.3, 1.5, FF, shade(CREAM, 0.92), 0.3)  # 종이 받침
    p.rect(2.4, 2.2, 1.1, 1.1, FF, CORAL, 0.3, 45)
    p.disc(2.4, 2.2, 0.5, FF + 0.2, MUSTARD, 0.2)


@piece("Rock", 8, 6)
def rock(p):
    d = shade(STONE, 0.82)
    p.rect(-0.2, 2.5, 4.0, 5.0, B, d)
    p.rtri(-4, 0, 1.8, 4.0, "br", B, d)
    p.rtri(1.8, 0, 2.2, 3.4, "bl", B, d)
    p.rtri(-2.2, 5.0, 4.0, 1.0, "bl", B, d)
    lt = shade(STONE, 1.25)
    p.rect(-0.9, 1.6, 2.6, 3.2, F, lt)
    p.rtri(-3.3, 0, 1.1, 2.6, "br", F, lt)
    p.rtri(0.4, 0, 2.4, 2.4, "bl", F, STONE)
    p.rtri(-2.2, 3.2, 2.6, 1.2, "bl", F, lt)


@piece("Flower", 3, 4)
def flower(p):
    p.rect(0, 1.3, 0.3, 2.6, B, FOREST)
    p.rtri(-1.3, 0.5, 1.2, 1.0, "br", M, FOREST)
    p.rtri(0.1, 0.9, 1.2, 1.0, "bl", M, MUSTARD)
    p.rect(0, 2.6, 2.0, 2.0, M, CORAL, T, 45)
    p.rect(0, 2.6, 2.0, 2.0, F, shade(CORAL, 0.86), 0.3)
    p.disc(0, 2.6, 0.9, FF, MUSTARD, 0.3)


@piece("LogBridge", 8, 1, 22, solid=True, note="통나무 다리. 길이가 Z")
def log_bridge(p):
    p.box((8, 0.7, 22), (0, 0.35, 0), shade(WOOD, 0.7), "SolidDeck", True)
    for i in range(5):
        c = WOOD if i % 2 == 0 else shade(WOOD, 1.2)
        p.box((6.6, 0.3, 4.2), (0, 0.85, -8.8 + 4.4 * i), c)
    for sx in (-1, 1):
        p.box((0.7, 0.3, 22), (sx * 3.65, 0.85, 0), shade(WOOD, 0.82))


def _banner(p: Paper, cx, top, w, h, z):
    notch = w * 0.45
    p.rect(cx, top - (h - notch) / 2, w, h - notch, z, CORAL, 0.3)
    p.rtri(cx - w / 2, top - h, w / 2, notch, "tl", z, CORAL, 0.3)
    p.rtri(cx, top - h, w / 2, notch, "tr", z, CORAL, 0.3)
    p.rect(cx, top - h * 0.38, w * 0.42, w * 0.42, z + 0.3, WHITE, 0.2, 45)


@piece("Gate", 20, 18, note="문 구멍 8×12 (x -4~4, y 0~12)")
def gate(p):
    d = shade(CREAM, 0.8)
    for sx in (-1, 1):
        p.rect(sx * 7, 7.3, 6, 14.6, M, CREAM)
        p.rect(sx * 7.3, 7.0, 5.4, 14.0, B, d)
        p.rect(sx * 7, 14.1, 6, 1.0, F, d, 0.3)
        p.rect(sx * 7, 0.6, 6, 1.2, F, d, 0.3)
        _banner(p, sx * 7, 12.6, 2.6, 6.0, F)
    p.rect(0, 13.6, 19.9, 3.2, M, CREAM)  # 상인방
    p.rect(0, 12.5, 9.2, 1.0, F, d, 0.3)
    p.tri(0, 15.2, 12, 2.8, M, CREAM)
    p.tri(0, 15.2, 9, 2.1, F, d, 0.3)
    p.star(0, 15.3, 1.2, FF, MUSTARD, 0.3)


@piece("GateDoor", 8, 12, note="Gate 의 구멍에 맞는 문")
def gate_door(p):
    p.rect(0, 6, 8, 12, B, shade(WOOD, 0.72))
    for i in range(3):
        p.rect(-2.6 + 2.6 * i, 6, 2.3, 11.4, M, WOOD if i != 1 else shade(WOOD, 1.15))
    p.rect(0, 2.6, 7.6, 0.8, F, shade(WOOD, 0.6), 0.3)
    p.rect(0, 9.4, 7.6, 0.8, F, shade(WOOD, 0.6), 0.3)
    p.disc(0, 6.9, 2.0, F, shade(MUSTARD, 0.8), 0.3)
    p.rect(0, 5.6, 2.6, 2.2, FF, MUSTARD, 0.3)
    p.rect(0, 5.5, 0.5, 0.9, FF + 0.25, NAVY, 0.2)


@piece("Key", 2, 4)
def key(p):
    p.disc(0, 3.0, 2.0, M, MUSTARD)
    p.disc(0, 3.0, 0.9, F, CREAM, 0.3)
    p.rect(0, 1.1, 0.5, 2.2, M, MUSTARD)
    p.rect(0.45, 0.25, 0.6, 0.5, M, MUSTARD)
    p.rect(0.4, 1.1, 0.5, 0.4, M, MUSTARD)
    p.disc(0, 3.0, 2.0, B, shade(MUSTARD, 0.75), 0.3)


# ================================================================== 풍차


@piece("Hill", 44, 12, 24, solid=True, note="계단식 언덕. 단 높이 4, 뒤쪽(-Z)이 맞춰져 앞에서 오른다")
def hill(p):
    steps = [(44, 24), (30, 19), (16, 14)]
    cols = [FOREST, mix(FOREST, GRASS, 0.5), GRASS]
    for i, (w, dz) in enumerate(steps):
        zc = -12 + dz / 2
        p.box((w, 3.8, dz), (0, 4 * i + 1.9, zc), cols[i], f"SolidStep{i + 1}", True)
        p.box((w, 0.2, dz), (0, 4 * i + 3.9, zc), shade(cols[i], 1.22), f"SolidTop{i + 1}", True)
        zf = -12 + dz + 0.2
        # 앞면 색종이: 어두운 띠와 양끝의 비탈 조각
        p.rect(0, 4 * i + 1.0, w - 3, 2.0, zf, shade(cols[i], 0.82), 0.3)
        p.rtri(-w / 2, 4 * i, 1.5, 2.0, "br", zf, shade(cols[i], 0.82), 0.3)
        p.rtri(w / 2 - 1.5, 4 * i, 1.5, 2.0, "bl", zf, shade(cols[i], 0.82), 0.3)


@piece("WindmillBody", 14, 30, note="날개 축 자리는 (0, 21.5, +1)")
def windmill_body(p):
    d = shade(CREAM, 0.82)
    p.rect(0.5, 11.5, 7.6, 21, B, d)
    p.rect(0, 12, 7, 20, M, CREAM)
    p.rtri(-6, 2, 2.5, 20, "br", M, CREAM)
    p.rtri(3.5, 2, 2.5, 20, "bl", M, CREAM)
    p.rect(0, 1.25, 14, 2.5, F, STONE)
    p.rect(0, 2.2, 12.4, 0.6, FF, shade(STONE, 0.8), 0.3)
    p.tri(0.4, 21.6, 11.6, 8.4, B, shade(CORAL, 0.75))
    p.tri(0, 22, 11, 8, F, CORAL)
    p.rect(0, 22.2, 9.4, 0.9, FF, shade(CORAL, 0.8), 0.3)
    p.rect(0, 4.3, 2.6, 3.6, FF, WOOD, 0.3)
    p.disc(0, 6.1, 2.6, FF, WOOD, 0.3)
    for y in (11.5, 16.5):
        p.rect(0, y, 1.4, 1.6, F, NAVY, 0.3)
        p.disc(0, y + 0.8, 1.4, F, NAVY, 0.3)
    p.k.attach("Hub", (0, 21.5, 1.0))


@piece("WindmillBlades", 26, 26, origin="center", max_parts=40, note="가운데가 원점. z 축으로 돌린다")
def windmill_blades(p):
    one = Paper("b")
    one.rect(6.9, 0, 12.2, 0.8, M, WOOD)
    one.rect(8.3, 2.3, 9.0, 4.0, B, CREAM)
    for x in (5.4, 8.3, 11.2):
        one.rect(x, 2.3, 0.35, 4.0, M, WOOD, 0.3)
    one.rect(8.3, 4.3, 9.4, 0.4, M, WOOD, 0.3)
    one.rect(8.3, 2.3, 9.0, 0.3, M, WOOD, 0.3)
    for k in range(4):
        p.add(one, euler(0, 0, 90 * k))
    p.disc(0, 0, 2.6, F, shade(WOOD, 0.8))
    p.disc(0, 0, 1.1, FF, MUSTARD, 0.3)


@piece("Cloud", 16, 7)
def cloud(p):
    d = shade(CREAM, 0.88)
    p.rect(0.4, 1.7, 12.6, 3.0, B, d)
    p.disc(-2.0, 3.6, 5.6, B, d)
    p.disc(3.2, 3.6, 5.4, B, d)
    p.rect(0, 1.5, 13, 3.0, M, WHITE)
    p.disc(-6.5, 1.5, 3.0, M, WHITE)
    p.disc(6.5, 1.5, 3.0, M, WHITE)
    p.disc(-3.2, 3.4, 5.0, M, WHITE)
    p.disc(1.4, 4.0, 6.0, M, WHITE)
    p.disc(4.9, 2.9, 3.8, M, WHITE)


@piece("CloudBridge", 20, 2, 8, solid=True, note="구름 다리. 윗면 y=2")
def cloud_bridge(p):
    p.box((18, 1.2, 7.9), (0, 1.3, 0), WHITE, "SolidCore", True)
    p.box((17, 0.1, 7), (0, 1.95, 0), shade(CREAM, 1.3), "SolidTop", True)
    for i in range(6):
        p.cyl(8, 2.0, (-9 + 3.6 * i, 1.0, 0), "z", WHITE if i % 2 else shade(CREAM, 0.95))


@piece("Sheep", 5, 4)
def sheep(p):
    p.rect(-1.2, 0.6, 0.45, 1.2, B, shade(WOOD, 0.7))
    p.rect(0.6, 0.6, 0.45, 1.2, B, shade(WOOD, 0.7))
    p.disc(-1.0, 2.3, 3.0, M, WHITE)
    p.disc(0.4, 2.3, 3.0, M, WHITE)
    p.disc(-0.3, 3.1, 1.8, M, CREAM)
    p.disc(1.75, 2.3, 1.5, F, shade(WOOD, 0.8))
    p.rect(1.2, 3.0, 0.7, 0.4, F, shade(WOOD, 0.8), 0.3, 30)
    p.disc(2.0, 2.5, 0.3, FF, WHITE, 0.2)


@piece("Fence", 12, 4)
def fence(p):
    for y in (1.4, 2.7):
        p.rect(0, y, 12, 0.6, B, shade(WOOD, 0.8))
    for x in (-5, 0, 5):
        p.rect(x, 1.7, 1.0, 3.4, M, WOOD)
        p.tri(x, 3.4, 1.0, 0.6, M, WOOD)
        p.rect(x, 0.3, 1.5, 0.6, F, shade(CREAM, 0.88), 0.3)


def _fan(q: Paper, r, a0, a1, n, z, c, t):
    """부채꼴(다각형). 가운데 (0,0), 각 a0~a1(도)를 n 조각으로."""
    rr = r / math.cos(math.radians((a1 - a0) / n / 2))
    for k in range(n):
        b0 = math.radians(a0 + (a1 - a0) * k / n)
        b1 = math.radians(a0 + (a1 - a0) * (k + 1) / n)
        q.tri3((0, 0), (rr * math.cos(b0), rr * math.sin(b0)), (rr * math.cos(b1), rr * math.sin(b1)), z, c, t)


@piece("DayNightWheel", 18, 1, 18, origin="center_flat", note="쪽에 누운 돌림판. y 축으로 돌린다. 왼쪽(-X)이 낮, 오른쪽이 밤")
def day_night_wheel(p):
    q = Paper("q")
    q.disc(0, 0, 18, 0.2, CREAM, 0.4)
    _fan(q, 7.3, 90, 270, 4, 0.52, TEAL, 0.24)
    _fan(q, 7.3, -90, 90, 4, 0.52, NAVY, 0.24)
    q.rect(0, 0, 0.5, 16, 0.7, MUSTARD, 0.12)
    # 해
    q.rect(-3.8, 0.4, 3.4, 3.4, 0.7, shade(MUSTARD, 0.85), 0.12)
    q.rect(-3.8, 0.4, 3.4, 3.4, 0.7, shade(MUSTARD, 0.85), 0.12, 45)
    q.disc(-3.8, 0.4, 3.2, 0.82, MUSTARD, 0.12)
    # 달
    q.disc(3.9, 0.6, 3.6, 0.7, CREAM, 0.12)
    q.disc(4.7, 1.1, 2.9, 0.82, NAVY, 0.12)
    q.rect(2.6, -3.2, 0.7, 0.7, 0.7, MUSTARD, 0.12, 45)
    q.rect(5.0, -2.2, 0.5, 0.5, 0.7, MUSTARD, 0.12, 45)
    q.disc(0, 0, 1.8, 0.88, MUSTARD, 0.24)
    for k in range(8):
        a = math.radians(22.5 + 45 * k)
        q.rect(8.2 * math.cos(a), 8.2 * math.sin(a), 1.2, 0.8, 0.5, MUSTARD, 0.2, math.degrees(a))
    p.add(q, LAY)
    p.base()


@piece("Sun", 8, 8)
def sun(p):
    s = 8 / math.sqrt(2)
    p.rect(0, 4, s, s, B, shade(MUSTARD, 0.86))
    p.rect(0, 4, s, s, B, shade(MUSTARD, 0.86), T, 45)
    p.disc(0, 4, 5.6, M, MUSTARD)
    p.disc(0, 4, 4.0, F, shade(MUSTARD, 1.3), 0.3)
    p.disc(-0.9, 4.3, 0.5, FF, shade(WOOD, 0.7), 0.2)
    p.disc(0.9, 4.3, 0.5, FF, shade(WOOD, 0.7), 0.2)
    p.rect(0, 3.3, 1.2, 0.3, FF, CORAL, 0.2)


@piece("Moon", 8, 8, note="남색 원판 위의 초승달")
def moon(p):
    p.disc(0, 4, 8.0, B, NAVY)
    p.disc(-0.5, 4, 6.2, M, CREAM)
    p.disc(0.9, 4.6, 5.0, F, NAVY, 0.3)
    p.rect(1.6, 5.2, 0.8, 0.8, FF, MUSTARD, 0.2, 45)
    p.rect(2.4, 2.6, 0.55, 0.55, FF, MUSTARD, 0.2, 45)
    p.rect(0.6, 3.2, 0.4, 0.4, FF, WHITE, 0.2, 45)


# ================================================================== 바다


@piece("WaveStrip", 44, 5, note="옆으로 미는 파도 띠")
def wave_strip(p):
    d = mix(TEAL, DGREEN, 0.55)
    # 뒤 겹: 한쪽으로 쏠린 물마루(직각삼각형 하나씩). 앞 겹: 둥근 물결.
    p.rect(0, 1.65, 44, 3.3, B, d)
    for i in range(6):
        p.rtri(-22 + 44 / 6 * i, 3.3, 44 / 6, 1.7, "br", B, d)
    p.rect(0, 1.0, 44, 2.0, F, TEAL)
    for i in range(10):
        p.disc(-19.8 + 4.4 * i, 1.7, 4.4, F, TEAL)
    for x in (-14, 2, 18):
        p.disc(x, 3.5, 1.3, FF, WHITE, 0.3)


@piece("Lighthouse", 12, 38)
def lighthouse(p):
    p.rect(0, 1.5, 12, 3.0, M, STONE)
    p.rect(0, 2.6, 10.6, 0.8, F, shade(STONE, 0.8), 0.3)
    widths = [9.0, 8.3, 7.6, 6.9, 6.2]
    p.rect(0.6, 14.2, 7.6, 22.4, B, shade(CREAM, 0.75))
    for i, w in enumerate(widths):
        p.rect(0, 3 + 4.5 * i + 2.25, w, 4.5, M, CORAL if i % 2 == 0 else WHITE)
    p.rect(0, 4.4, 2.2, 2.8, F, WOOD, 0.3)
    p.disc(0, 5.8, 2.2, F, WOOD, 0.3)
    p.disc(0, 16.6, 1.5, F, NAVY, 0.3)
    p.rect(0, 26.0, 8.6, 1.0, F, shade(WOOD, 0.7))
    p.rect(0, 27.0, 8.2, 1.0, FF, CREAM, 0.3)
    p.rect(0, 28.9, 4.6, 4.8, M, MUSTARD, T, name="Glow")
    p.rect(-1.0, 28.9, 0.4, 4.8, F, CORAL, 0.3)
    p.rect(1.0, 28.9, 0.4, 4.8, F, CORAL, 0.3)
    p.tri(0.3, 31.0, 7.4, 5.2, B, shade(CORAL, 0.75))
    p.tri(0, 31.3, 7.4, 5.0, F, CORAL)
    p.disc(0, 37.1, 1.8, M, CORAL)


@piece("Boat", 12, 9, 8, solid=True, note="갑판 윗면 y=2.9")
def boat(p):
    p.box((8, 2.6, 8), (0, 1.3, 0), CORAL, "SolidHull", True)
    p.rtri(4, 0, 2, 2.6, "tl", 0, CORAL, 8)
    p.rtri(-6, 0, 2, 2.6, "tr", 0, CORAL, 8)
    p.box((12, 0.3, 8), (0, 2.75, 0), MUSTARD, "SolidDeck", True)
    p.rect(0, 1.9, 9.0, 0.6, 4.1, WHITE, 0.2)
    p.rect(0, 5.95, 0.5, 6.1, M, WOOD)
    p.rtri(0.45, 3.6, 4.0, 4.6, "bl", M, CREAM)
    p.rtri(-3.0, 3.6, 2.7, 3.6, "br", F, WHITE)
    p.rtri(0.25, 8.1, 1.5, 0.9, "bl", F, CORAL, 0.3)


@piece("Seagull", 4, 3, note="철사 끝의 갈매기")
def seagull(p):
    p.rect(0, 0.45, 0.16, 0.9, B, STONE, 0.2)
    p.disc(0, 1.3, 1.2, M, WHITE)
    p.disc(0.6, 1.6, 0.8, M, WHITE)
    p.tri3((0.9, 1.75), (0.9, 1.4), (1.5, 1.5), F, MUSTARD, 0.3)
    p.seg((-0.2, 1.5), (-1.9, 2.65), 0.6, F, WHITE)
    p.seg((0.2, 1.5), (1.7, 2.65), 0.6, B, shade(CREAM, 0.9))
    p.rtri(-1.1, 0.85, 0.7, 0.5, "br", M, shade(CREAM, 0.9))


@piece("RockIsland", 20, 8, 16, solid=True, note="아래 단 윗면 y=4(앞쪽), 위 단 윗면 y=8(뒤쪽)")
def rock_island(p):
    d = shade(STONE, 0.85)
    p.box((16, 3.8, 16), (0, 1.9, 0), STONE, "SolidBase", True)
    p.box((16, 0.2, 16), (0, 3.9, 0), shade(STONE, 1.3), "SolidBaseTop", True)
    p.rtri(8, 0, 2, 4, "bl", 0, d, 16, name="SolidRampR")
    p.rtri(-10, 0, 2, 4, "br", 0, d, 16, name="SolidRampL")
    p.box((10, 3.8, 9), (-1, 5.9, -3.5), d, "SolidUpper", True)
    p.box((10, 0.2, 9), (-1, 7.9, -3.5), shade(STONE, 1.3), "SolidUpperTop", True)
    p.rtri(4, 4, 2.5, 4, "bl", -3.5, shade(STONE, 0.75), 9, name="SolidRampU")
    for part in p.k.parts:
        if part["name"].startswith("Solid"):
            part["collide"] = True
    # 앞면 색종이 결
    p.rtri(-7, 0, 5, 3.2, "bl", 8.15, shade(STONE, 1.2), 0.3)
    p.rtri(1, 0, 6, 2.4, "br", 8.15, shade(STONE, 0.7), 0.3)
    p.rtri(-5, 4, 4, 3.0, "bl", 1.15, shade(STONE, 1.15), 0.3)
    p.disc(5.5, 4.0, 2.4, 8.15, FOREST, 0.3)
    p.rect(5.5, 3.4, 2.4, 1.2, 8.15, STONE, 0.34)


@piece("Pier", 18, 3, 8, solid=True, note="부두. 윗면 y=3")
def pier(p):
    for i in range(6):
        p.box((2.9, 0.8, 8), (-7.5 + 3 * i, 2.6, 0), WOOD if i % 2 == 0 else shade(WOOD, 1.18), f"SolidPlank{i + 1}", True)
    p.box((17.8, 0.3, 6.8), (0, 2.05, 0), shade(WOOD, 0.7))
    for x in (-8, 0, 8):
        for z in (-3, 3):
            p.box((1.0, 2.1, 1.0), (x, 1.05, z), shade(WOOD, 0.6))


# ================================================================== 성


def _window(p: Paper, cx, y0, w, h, z, name="Glow"):
    p.rect(cx, y0 + h / 2, w + 0.7, h + 0.4, z, CREAM, 0.3)
    p.disc(cx, y0 + h + 0.1, w + 0.7, z, CREAM, 0.3)
    p.rect(cx, y0 + h / 2 + 0.1, w, h, z + 0.25, MUSTARD, 0.25, name=name)
    p.disc(cx, y0 + h + 0.1, w, z + 0.25, MUSTARD, 0.25, name=name)


def _bricks(p: Paper, spots, z, c):
    for x, y in spots:
        p.rect(x, y, 2.2, 0.9, z, c, 0.2)


@piece("CastleWall", 32, 18)
def castle_wall(p):
    p.rect(0, 7.6, 32, 15.2, B, shade(SLATE, 0.78))
    p.rect(0, 7.25, 32, 14.5, M, SLATE)
    p.rect(0, 15.2, 32, 1.6, F, CREAM)
    for i in range(6):
        p.rect(-14.5 + 5.8 * i, 17.0, 3.0, 2.0, F, CREAM)
    p.rect(0, 0.7, 32, 1.4, F, shade(STONE, 0.85), 0.3)
    _bricks(p, [(-12, 4), (-8.5, 10.6), (-3, 3.2), (4, 11.5), (11, 4.6), (13.5, 9.5)], F, shade(SLATE, 1.25))
    _window(p, -6, 6.0, 2.0, 2.6, F)
    _window(p, 6, 6.0, 2.0, 2.6, F)


@piece("CastleTower", 10, 30)
def castle_tower(p):
    p.rect(0.4, 10.2, 8.2, 20.4, B, shade(SLATE, 0.78))
    p.rect(0, 10, 8, 20, M, SLATE)
    p.tri(0, 21.6, 8.4, 8.4, B, shade(CORAL, 0.8))
    p.tri(-0.3, 21.6, 7.6, 7.8, M, CORAL)
    p.rect(0, 20.8, 10, 1.6, F, CREAM)
    for x in (-3.9, 0, 3.9):
        p.rect(x, 22.4, 2.2, 1.6, F, CREAM)
    p.rect(0, 0.7, 9, 1.4, F, shade(STONE, 0.85), 0.3)
    _bricks(p, [(-2, 4.5), (2.2, 8.5), (-1.8, 16.8)], F, shade(SLATE, 1.25))
    _window(p, 0, 11.0, 2.0, 2.8, F)


@piece("CastleGate", 16, 18, note="문 구멍 8×12 (x -4~4, y 0~12)")
def castle_gate(p):
    d = shade(SLATE, 0.78)
    for sx in (-1, 1):
        p.rect(sx * 6, 7.5, 4, 15, M, SLATE)
        p.rect(sx * 6.2, 7.6, 3.6, 15.2, B, d)
        p.rect(sx * 4.4, 6.7, 0.8, 10.6, F, CREAM, 0.3)
        p.rect(sx * 6, 0.7, 4, 1.4, F, shade(STONE, 0.85), 0.3)
    p.rect(0, 13.6, 15.9, 3.2, M, SLATE)
    p.rect(0, 12.4, 9.6, 0.8, F, CREAM, 0.3)
    p.rect(0, 13.5, 2.0, 1.6, F, CREAM, 0.3)  # 쐐기돌
    p.rect(0, 15.7, 16, 1.4, F, CREAM)
    for x in (-6.8, -2.3, 2.3, 6.8):
        p.rect(x, 17.2, 2.4, 1.6, F, CREAM)
    _bricks(p, [(-6.4, 5), (6.3, 9), (-6.0, 11)], F, shade(SLATE, 1.25))


@piece("Drawbridge", 8, 1, 20, solid=True, note="도개교. 길이가 Z. 줄 고리는 +Z 끝")
def drawbridge(p):
    p.box((8, 0.7, 20), (0, 0.35, 0), shade(WOOD, 0.6), "SolidDeck", True)
    for i in range(5):
        p.box((7.4, 0.3, 3.8), (0, 0.85, -8 + 4 * i), shade(WOOD, 0.9) if i % 2 == 0 else WOOD)
    for sx in (-1, 1):
        p.cyl(0.3, 1.2, (sx * 3.2, 0.88, 8.6), "y", MUSTARD)


@piece("Lantern", 3, 5, note="불빛 파트 이름은 Glow")
def lantern(p):
    p.rect(0, 4.6, 0.5, 0.8, M, NAVY)
    p.tri(0, 3.6, 3.0, 0.9, M, NAVY)
    p.rect(0, 2.15, 2.2, 2.9, B, NAVY)
    p.rect(0, 2.15, 1.7, 2.5, M, MUSTARD, T, name="Glow")
    p.rect(0, 2.15, 0.9, 1.7, F, shade(MUSTARD, 1.45), 0.3, name="Glow")
    p.rect(0, 2.15, 0.2, 2.5, FF, NAVY, 0.2)
    p.rect(0, 0.55, 3.0, 0.5, M, NAVY)
    p.rect(0, 0.15, 1.0, 0.3, M, NAVY)


@piece("HangingStar", 3, 3, note="실에 매달린 별")
def hanging_star(p):
    p.star(0, 1.28, 1.58, M, MUSTARD, 0.4)
    p.disc(0, 1.28, 0.7, F, shade(MUSTARD, 1.5), 0.25)


@piece("WindowFlap", 5, 6, note="들추는 창문 덮개")
def window_flap(p):
    p.rect(0, 1.75, 5, 3.5, B, CREAM)
    p.disc(0, 3.5, 5, B, CREAM)
    p.rect(0, 1.9, 4, 3.2, M, NAVY)
    p.disc(0, 3.5, 4, M, NAVY)
    p.rect(0, 2.8, 0.4, 5.2, F, CREAM, 0.3)
    p.rect(0, 3.0, 4, 0.4, F, CREAM, 0.3)
    p.rect(0, 0.3, 5, 0.6, F, shade(CREAM, 0.8), 0.3)


@piece("Banner", 4, 10)
def banner(p):
    p.rect(0.3, 5.8, 3.8, 8.0, B, shade(CORAL, 0.75))
    p.rect(0, 6, 4, 8, M, CORAL)
    p.rtri(-2, 0, 2, 2, "tl", M, CORAL)
    p.rtri(0, 0, 2, 2, "tr", M, CORAL)
    p.rect(0, 9.7, 4, 0.6, F, MUSTARD, 0.3)
    p.rect(0, 5.8, 1.9, 1.9, F, WHITE, 0.3, 45)
    p.rect(0, 5.8, 0.9, 0.9, FF, MUSTARD, 0.2, 45)


@piece("CrenelStep", 16, 8, 8, solid=True, note="성벽 발판. 윗면 y=8")
def crenel_step(p):
    p.box((16, 7, 8), (0, 3.5, 0), SLATE, "SolidBody", True)
    p.box((16, 1, 8), (0, 7.5, 0), CREAM, "SolidCap", True)
    for x in (-6, -2, 2, 6):
        p.rect(x, 6.2, 2.0, 1.6, 4.1, CREAM, 0.2)
    _bricks(p, [(-5, 2.2), (0.5, 4.0), (5.5, 1.6)], 4.1, shade(SLATE, 1.25))
    p.rect(0, 0.6, 16, 1.2, 4.1, shade(STONE, 0.85), 0.2)


# ================================================================== 용
# 용은 +Z(보는 사람 쪽)를 바라본다. 몸과 목은 주름 접은 종이 상자를 쌓은 모양이다.


def _bellows(p: Paper, big, small, h, n, y0=0.0, belly=True):
    """위로 쌓은 주름 마디. 큰 판과 작은 판을 번갈아 쌓는다."""
    hh = h / n
    for i in range(n):
        s = big if i % 2 == 0 else small
        p.box((s, hh, s), (0, y0 + hh * (i + 0.5), 0), CORAL if i % 2 == 0 else shade(CORAL, 0.78))
        if belly:
            p.box((s * 0.62, hh * 0.86, 0.3), (0, y0 + hh * (i + 0.5), s / 2 + 0.05), MUSTARD if i % 2 == 0 else shade(MUSTARD, 0.82))


@piece("DragonHead", 14, 12, 16, note="코가 +Z. 목 관절 자리는 (0, 1, -3.5)")
def dragon_head(p):
    dk = shade(CORAL, 0.78)
    p.box((8, 6.2, 7), (0, 4.9, -3.5), CORAL, "Skull")
    p.box((6, 3.2, 7), (0, 3.4, 3.5), CORAL, "Snout")
    p._put("Wedge", (3.2, 3.0, 6.0), (0, 6.5, 3.0), euler(0, 180, 0), dk, "Ridge")
    p.box((6.4, 0.5, 1.2), (0, 5.2, 6.5), dk, "Nose")
    p.box((5.2, 1.4, 12.6), (0, 0.7, 1.5), MUSTARD, "Jaw")
    p.box((4.0, 0.5, 5.0), (0, 1.55, 3.5), shade(CORAL, 0.6), "Tongue")
    # 이빨: 앞에서 보이는 삼각형
    for x in (-2.2, -0.75, 0.75, 2.2):
        p.tri(x, 0.95, 1.1, 0.95, 7.15, WHITE, 0.3, down=True)
    # 눈
    for sx in (-1, 1):
        p.box((1.9, 1.7, 0.4), (sx * 2.75, 6.5, 0.2), MUSTARD)
        p.box((0.7, 1.3, 0.2), (sx * 2.6, 6.5, 0.48), NAVY)
        p._put("Wedge", (2.3, 0.8, 0.9), (sx * 2.75, 7.6, 0.35), euler(0, 180, 0), dk, "Brow")
        # 옆 지느러미(귀)
        fin = Paper("f")
        fin.tri3((sx * 4, 7.6), (sx * 4, 4.2), (sx * 7, 8.6), 0, dk, 0.5)
        fin.tri3((sx * 4, 6.6), (sx * 4, 4.6), (sx * 6.0, 7.5), 0.3, MUSTARD, 0.2)
        p.add(fin, None, (0, 0, -4.5))
        # 뿔 (zy 평면)
        horn = Paper("h")
        horn.tri3((-2.6, 8.0), (-5.8, 8.0), (-8.0, 12.0), 0, CREAM, 0.7)
        p.add(horn, SIDE, (sx * 2.7, 0, 0))
        p.cyl(0.25, 0.7, (sx * 1.7, 4.3, 7.05), "z", NAVY)
    crest = Paper("c")
    crest.tri3((-0.4, 8.0), (-3.2, 8.0), (-3.0, 10.2), 0, MUSTARD, 0.5)
    crest.tri3((-3.6, 8.0), (-6.6, 8.0), (-6.4, 9.8), 0, MUSTARD, 0.5)
    p.add(crest, SIDE)
    p.k.attach("Neck", (0, 1.0, -3.5))


@piece("DragonNeck", 8, 8, 8, note="주름 마디. 아래가 관절, 위(0,8,0)에 다음 마디")
def dragon_neck(p):
    _bellows(p, 7.6, 6.2, 8, 4)
    p.box((0.5, 3.0, 0.2), (0, 4.0, -3.9), MUSTARD)
    p.k.attach("Next", (0, 8, 0))


@piece("DragonBody", 12, 12, 12, note="주름 몸통. 붙임점 Neck, WingL, WingR, Tail")
def dragon_body(p):
    _bellows(p, 11.4, 9.4, 12, 5)
    for sx in (-1, 1):
        p.cyl(0.6, 3.0, (sx * 5.7, 9.6, -2.5), "x", shade(CORAL, 0.6))
    p.box((12, 0.5, 12), (0, 0.25, 0), shade(CREAM, 0.9))  # 쪽에 붙는 풀칠 판
    p.k.attach("Neck", (0, 12, 1.5))
    p.k.attach("WingR", (6.0, 9.6, -2.5))
    p.k.attach("WingL", (-6.0, 9.6, -2.5))
    p.k.attach("Tail", (0, 3.2, -6))


@piece("DragonWing", 22, 16, origin="root", note="오른쪽 날개. x=0 이 뿌리, +X 로 뻗는다. 앞뒤가 같아서 y 축으로 180도 돌리면 왼쪽 날개")
def dragon_wing(p):
    S, R0, W = (0, 5.0), (0, 0.0), (7.5, 14.6)
    T1, T2, T3 = (21.6, 12.6), (18.0, 5.2), (10.5, 0.0)
    m2 = shade(MUSTARD, 0.86)
    p.tri3(W, T1, T2, 0, MUSTARD, 0.3)
    p.tri3(W, T2, T3, 0, m2, 0.3)
    p.tri3(W, T3, R0, 0, MUSTARD, 0.3)
    p.tri3(W, R0, S, 0, m2, 0.3)
    p.seg(S, W, 1.3, 0, CORAL, 0.7)
    p.seg((0, 2.6), S, 1.3, 0, CORAL, 0.7)
    for tip in (T1, T2, T3):
        p.seg(W, tip, 0.7, 0, CORAL, 0.6)
    p.tri3((6.6, 14.8), (8.4, 14.8), (7.9, 16.0), 0, CREAM, 0.6)
    p.disc(7.5, 14.6, 1.6, 0, shade(CORAL, 0.8), 0.74)


@piece("DragonTail", 6, 6, 14, note="꼬리 끝 마디. 앞(+Z 끝)이 관절, -Z 로 가늘어진다")
def dragon_tail(p):
    sizes = [6.0, 5.0, 4.2, 3.4, 2.6]
    for i, s in enumerate(sizes):
        p.box((s, s, 2.3), (0, s / 2, 7 - 2.3 * (i + 0.5)), CORAL if i % 2 == 0 else shade(CORAL, 0.78))
        p.box((s * 0.6, 0.3, 2.0), (0, s - 0.1, 7 - 2.3 * (i + 0.5)), MUSTARD if i % 2 == 0 else shade(MUSTARD, 0.82))
    tip = Paper("t")
    tip.tri3((-2.2, 4.4), (2.2, 4.4), (0, 7.0), 0, MUSTARD, 0.5)
    tip.rect(0, 4.5, 0.9, 0.4, 0, MUSTARD, 0.5)
    p.add(tip, LAY, (0, 1.3, 0))


@piece("DragonTab", 6, 1, 7, note="용 몸에 달린 당김 탭. 눕힌 모양, 화살표가 +Z")
def dragon_tab(p):
    q = Paper("q")
    q.rect(0, 0, 6, 7, 0.25, shade(MUSTARD, 0.8), 0.5)
    q.rect(0, 0, 5, 6, 0.65, MUSTARD, 0.3)
    a = Paper("a")
    _arrow(a, 3.8, 2.8, 0.9, CORAL)
    q.add(a, euler(0, 0, 180), (0, -0.5, 0))
    q.disc(0, 2.5, 0.9, 0.9, NAVY, 0.2)
    p.add(q, LAY)


@piece("SlamShadow", 14, 0.2, 14, origin="center_flat", max_parts=4, note="내려찍기 예고 그림자")
def slam_shadow(p):
    p.cyl(0.2, 14, (0, 0.1, 0), "y", NAVY, "Shadow", False, 0.55)
    p.cyl(0.21, 9, (0, 0.105, 0), "y", shade(NAVY, 0.6), "Core", False, 0.45)

# ------------------------------------------------------------------ 배경막 (쪽 뒤에 세우는 큰 종이)


@piece("HillBack", 40, 14, note="쪽 뒤에 세우는 둥근 언덕 배경막")
def hill_back(p):
    far = mix(FOREST, TEAL, 0.35)
    p.rect(0, 2.5, 40, 5.0, B, far)
    p.disc(-12.5, 6.6, 14.6, B, far)
    p.disc(0.5, 7.0, 14.0, B, far)
    p.disc(12.8, 6.4, 14.2, B, far)
    near = shade(GRASS, 1.12)
    p.rect(0, 1.6, 38, 3.2, F, near)
    p.disc(-13, 4.6, 9.2, F, near)
    p.disc(-3, 5.0, 10.0, F, GRASS)
    p.disc(7, 4.4, 8.8, F, near)
    p.disc(15, 3.6, 7.2, F, GRASS)
    p.disc(-12, 7.2, 2.0, FF, shade(GRASS, 1.3), 0.3)
    p.disc(-2, 8.0, 2.4, FF, shade(GRASS, 1.3), 0.3)
    p.rect(0, 0.3, 36, 0.6, FF, shade(CREAM, 0.88), 0.3)


@piece("Volcano", 44, 30, note="마지막 쪽의 화산 배경막")
def volcano(p):
    dark = mix(NAVY, CORAL, 0.35)
    mid = mix(NAVY, CORAL, 0.55)
    # 뒤 겹: 큰 산
    p.tri3((-22, 0), (22, 0), (-5, 27), B, dark)
    p.tri3((-5, 27), (22, 0), (6, 27), B, dark)
    # 앞 겹: 밝은 비탈
    p.tri3((-18, 0), (6, 0), (-4, 22), M, mid)
    p.tri3((2, 0), (20, 0), (7, 20), M, shade(mid, 0.9))
    # 분화구와 용암
    p.rect(0.5, 26.6, 8.6, 1.4, F, CORAL)
    p.disc(0.5, 28.2, 3.6, F, MUSTARD)
    p.seg((-2, 26.4), (-7, 14), 1.8, F, CORAL)
    p.seg((2, 26.4), (5, 12), 2.2, F, CORAL)
    p.seg((5, 12), (3, 5), 1.6, F, CORAL)
    p.seg((2.2, 26.2), (4.6, 14), 0.8, FF, MUSTARD, 0.3)
    p.seg((-2.2, 26.0), (-5.6, 17), 0.7, FF, MUSTARD, 0.3)
    p.rect(0, 0.3, 40, 0.6, FF, shade(CREAM, 0.88), 0.3)


@piece("PalmTree", 12, 18, note="바닷가의 야자수")
def palm_tree(p):
    d = shade(WOOD, 0.8)
    p.seg((0, 0), (0.8, 6.5), 1.7, M, WOOD)
    p.seg((0.8, 6.0), (0.2, 12.6), 1.5, M, WOOD)
    for y in (3.4, 8.6):
        p.rect(0.5, y, 1.9, 0.45, F, d, 0.3)
    leaf, back = FOREST, DGREEN
    for (ex, ey), z, c in (((-5.6, 12.6), B, back), ((5.8, 12.2), B, back), ((-4.6, 16.2), M, leaf), ((4.9, 16.0), M, leaf), ((0.3, 17.6), F, shade(leaf, 1.15)), ((-5.9, 9.6), F, leaf), ((5.9, 9.4), F, leaf)):
        p.seg((0.2, 13.0), (ex, ey), 2.0, z, c)
    p.disc(0.2, 13.0, 2.6, FF, shade(leaf, 1.15), 0.3)
    p.disc(-0.8, 11.9, 1.3, FF, WOOD, 0.3)
    p.disc(1.1, 11.8, 1.3, FF, d, 0.3)
    p.rect(0, 0.3, 3.4, 0.6, FF, shade(CREAM, 0.88), 0.3)


@piece("Starfish", 3, 3, note="바닷가의 불가사리(세워 둔 색종이)")
def starfish(p):
    p.disc(0, 1.5, 1.7, B, shade(CORAL, 0.8))
    p.star(0, 1.5, 1.5, F, CORAL)
    p.disc(0, 1.5, 0.5, FF, MUSTARD, 0.3)


@piece("Flame", 6, 10, note="색종이 불꽃")
def flame(p):
    p.disc(0, 3.0, 6.0, B, CORAL)
    p.tri3((-2.9, 3.6), (2.9, 3.6), (0.6, 10.0), B, CORAL)
    p.tri3((-2.6, 4.2), (-0.4, 4.2), (-2.4, 7.6), B, shade(CORAL, 0.85))
    p.disc(0.1, 2.5, 4.0, F, MUSTARD)
    p.tri3((-1.8, 3.2), (2.0, 3.2), (0.3, 7.4), F, MUSTARD)
    p.disc(0.1, 1.9, 2.0, FF, WHITE, 0.3)
    p.tri3((-0.8, 2.4), (1.0, 2.4), (0.2, 4.6), FF, WHITE, 0.3)
    p.rect(0, 0.3, 3.4, 0.6, FF, shade(CREAM, 0.88), 0.3)


# ================================================================== 환경
# 책 좌표 그대로 놓는다: 쪽 종이 윗면이 y=0, 표지는 그 아래, 책상은 표지 아래.


@piece("PageSheet", 160, 1, 110, solid=True, origin="book", note="윗면 y=0. 책등은 x=0")
def page_sheet(p):
    for sx in (-1, 1):
        p.box((79.85, 0.4, 110), (sx * 40.075, -0.2, 0), CREAM, "SolidPage", True)
    p.box((159.6, 0.3, 109.7), (0, -0.55, 0), shade(CREAM, 0.86))
    p.box((160, 0.3, 110), (0, -0.85, 0), shade(CREAM, 0.94))
    p.box((0.3, 0.3, 110), (0, -0.3, 0), shade(CREAM, 0.7))


@piece("BookCover", 174, 2, 124, solid=True, origin="book", note="윗면 y=-1 (쪽 종이 바로 아래)")
def book_cover(p):
    p.box((174, 2, 124), (0, -2, 0), CORAL, "SolidCover", True)
    p.box((6, 0.06, 124), (0, -0.97, 0), shade(CORAL, 0.75))
    q = Paper("q")  # 귀퉁이 보호대: 네 귀에 눕힌 삼각형. 눕히면 세계 z = -v
    for sx in (-1, 1):
        for sz in (-1, 1):
            q.rtri(81 if sx > 0 else -87, 56 if sz < 0 else -62, 6, 6, ("t" if sz < 0 else "b") + ("r" if sx > 0 else "l"), 0, MUSTARD, 0.06)
    p.add(q, LAY, (0, -0.97, 0))


@piece("Desk", 400, 4, 300, solid=True, origin="book", note="윗면 y=-3 (표지 바로 아래)")
def desk(p):
    p.box((400, 4, 300), (0, -5, 0), shade(WOOD, 0.8), "SolidDesk", True)
    for i in range(5):
        p.box((399.6, 0.05, 0.8), (0, -2.98, -120 + 60 * i), shade(WOOD, 0.6))


@piece("DeskLamp", 30, 60, 30, note="책상 위의 등불. 불빛 파트 이름은 Glow")
def desk_lamp(p):
    dk = shade(WOOD, 0.45)
    p.box((26, 4, 26), (0, 2, 0), dk)
    p.box((19, 32, 19), (0, 20, 0), shade(MUSTARD, 1.3), "Glow")
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.box((2.6, 32, 2.6), (sx * 10, 20, sz * 10), dk)
    for a in (40, -40):
        p.box((27, 1.4, 0.6), (0, 20, 10.6 + a * 0.002), dk, rot=(0, 0, a * 1.45))
        p.box((0.6, 1.4, 27), (10.6 + a * 0.002, 20, 0), dk, rot=(a * 1.45, 0, 0))
    p.box((30, 3, 30), (0, 37.5, 0), dk)
    for i, s in enumerate((24, 17, 10)):
        p.box((s, 3.4, s), (0, 40.7 + 3.4 * i, 0), dk if i != 1 else shade(WOOD, 0.55))
    p.box((1.6, 10.2, 1.6), (-5, 54.3, 0), dk)
    p.box((1.6, 10.2, 1.6), (5, 54.3, 0), dk)
    p.box((12.0, 1.6, 1.8), (0, 59.2, 0), dk)


# ------------------------------------------------------------------ 쓰기


def summary(kits: dict[str, Kit]) -> list[dict]:
    rows = []
    for s in PIECES:
        k = kits[s["name"]]
        lo, hi = k.bounds()
        row = {"name": s["name"], "size": [round(float(x), 2) for x in hi - lo], "parts": len(k.parts), "solid": s["solid"], "origin": s["origin"]}
        row["boundsMin"] = [round(float(x), 2) for x in lo]
        row["boundsMax"] = [round(float(x), 2) for x in hi]
        if s["note"]:
            row["note"] = s["note"]
        rows.append(row)
    return rows


def module_text(kit: Kit) -> str:
    """partkit Luau 모듈 글자. 파트 하나를 한 줄에 두려고 stylua 가 건드리지 않게 표시한다."""
    return export.HEADER + "-- stylua: ignore\nreturn " + export.to_luau(kit.to_dict()) + "\n"


def main():
    kits = build_all()
    os.makedirs(PIECES_DIR, exist_ok=True)
    for name, k in kits.items():
        with open(os.path.join(PIECES_DIR, f"{name}.luau"), "w", encoding="utf-8", newline="\n") as fh:
            fh.write(module_text(k))
    rows = summary(kits)
    with open(os.path.join(HERE, "pieces.json"), "w", encoding="utf-8") as fh:
        fh.write("[\n" + ",\n".join("  " + json.dumps(r, ensure_ascii=False) for r in rows) + "\n]\n")
    print(f"조각 {len(rows)}종, 파트 {sum(r['parts'] for r in rows)}개 -> {PIECES_DIR}")


if __name__ == "__main__":
    sys.exit(main())
