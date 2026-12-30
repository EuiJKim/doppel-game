"""파트 조합 DSL — 블록·쐐기·모서리쐐기·원기둥·구만으로 모델을 설계한다.

이렇게 만든 모델은 로블록스에서 어떤 권한도, 업로드도 없이 조립된다 (출력 (C)).
같은 설계를 삼각형 메시로도 바꿀 수 있어 미리보기와 (A)(B) 출력에 그대로 쓴다.

좌표: 로블록스 기준. 스터드, Y 가 위. 모델 원점은 보통 바닥 가운데(y=0 이 땅).
회전: rot=(rx, ry, rz) 도 단위. 로블록스 CFrame.Angles(rx, ry, rz) 와 같은 뜻 (R = Rx·Ry·Rz).
      또는 rot=orient(up="+z", back="-x") 처럼 3x3 행렬(또는 수 9개)을 바로 줄 수 있다.

기본 도형의 방향 (크기 size=(sx, sy, sz), 가운데가 원점):
  Block        상자.
  Wedge        빗면이 위쪽과 -Z 쪽을 본다. 세로 벽은 +Z 쪽, 높은 모서리는 (y=+sy/2, z=+sz/2).
  CornerWedge  바닥은 사각형, 꼭대기는 한 점 (x=+sx/2, y=+sy/2, z=-sz/2).
  Cylinder     축이 X. 길이 sx, 지름 sy(=sz).
  Ball         지름 sx(=sy=sz).
  「확인」Wedge 방향: 삼각형을 쐐기 두 개로 채우는 널리 쓰이는 글의 수식과 맞는다
        (github.com/EgoMoose/Articles "3D triangles" — 직각 변이 +Z, 뾰족한 모서리가 -Z·아래).
  「미확인」CornerWedge 의 꼭대기가 어느 모서리 위인지는 엔진에서 재 보지 못했다. 다르면
        roblox-runtime 의 PartKit.config.cornerWedgeYaw 로 한 번에 바로잡는다.
  「확인」Cylinder 는 X 축 방향이다 — creator-docs reference/engine/enums/PartType.yaml.
"""

from __future__ import annotations

import math
from functools import lru_cache

import numpy as np

from .core import MeshData, hex_rgb, merge

FORMAT = "partkit"
VERSION = 1
SHAPES = ("Block", "Wedge", "CornerWedge", "Cylinder", "Ball")

# 「확인」creator-docs reference/engine/enums/Material.yaml 에 있는 이름들
MATERIALS = (
    "Plastic SmoothPlastic Neon Wood WoodPlanks Marble Basalt Slate CrackedLava Concrete Limestone Granite "
    "Pavement Brick Pebble Cobblestone Rock Sandstone CorrodedMetal DiamondPlate Foil Metal Grass LeafyGrass "
    "Sand Fabric Snow Mud Ground Asphalt Salt Ice Glacier Glass ForceField Cardboard Carpet CeramicTiles "
    "ClayRoofTiles RoofShingles Leather Plaster Rubber"
).split()

CYL_SIDES = 16
BALL_SEG = (12, 8)


def euler(rx: float, ry: float, rz: float) -> np.ndarray:
    """CFrame.Angles(rx, ry, rz) 와 같은 회전 행렬 (입력은 도)."""
    x, y, z = (math.radians(a) for a in (rx, ry, rz))
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    mx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    my = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    mz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return mx @ my @ mz


_AXES = {"+x": (1, 0, 0), "-x": (-1, 0, 0), "+y": (0, 1, 0), "-y": (0, -1, 0), "+z": (0, 0, 1), "-z": (0, 0, -1)}


def orient(up: str = "+y", back: str = "+z") -> np.ndarray:
    """도형의 위(+Y)와 뒤(+Z)가 세계의 어느 축을 볼지 정해 회전 행렬을 만든다.

    예: 쐐기의 높은 벽을 -X 쪽에, 두께 방향을 +Z 로 -> orient(up="+z", back="-x").
    rot 인자에 이 행렬을 그대로 넣을 수 있다.
    """
    u, b = np.array(_AXES[up], float), np.array(_AXES[back], float)
    if abs(u @ b) > 1e-9:
        raise ValueError("up 과 back 은 서로 수직이어야 한다")
    return np.stack([np.cross(u, b), u, b], axis=1)


# 그림을 xy 평면(앞면 +Z)에 그린 뒤 통째로 돌릴 때 쓰는 회전
LAY = orient(up="-z", back="+y")  # 눕히기: (x, y, z) -> (x, z, -y). 앞면이 위를 본다
SIDE = orient(up="+y", back="-x")  # 옆으로 세우기: (x, y, z) -> (-z, y, x). 그림의 x 가 세계의 z 가 된다


def as_rot(rot) -> np.ndarray:
    """(rx, ry, rz) 도, 3x3 행렬, 행 순서로 늘어놓은 수 9개 가운데 무엇이든 3x3 회전 행렬로."""
    a = np.array(rot, float)
    if a.shape == (3,):
        return euler(*a)
    if a.shape not in ((3, 3), (9,)):
        raise ValueError(f"회전은 각 3개(도), 3x3 행렬, 수 9개 가운데 하나여야 한다: 모양 {a.shape}")
    m = a.reshape(3, 3)
    if not np.allclose(m @ m.T, np.eye(3), atol=1e-4) or np.linalg.det(m) < 0:
        raise ValueError("회전 행렬이 올바르지 않다 (뒤집힘·늘어남 금지)")
    return m


def _point3(p) -> np.ndarray:
    """2차원 점은 z=0 평면의 점으로 본다."""
    a = np.array(p, float)
    if a.shape == (2,):
        return np.append(a, 0.0)
    if a.shape != (3,):
        raise ValueError(f"점은 (x, y) 나 (x, y, z) 다: {p}")
    return a


def _hull(points: np.ndarray):
    from scipy.spatial import ConvexHull

    hull = ConvexHull(points)
    f = hull.simplices.copy()
    c = points.mean(axis=0)
    a, b, d = points[f[:, 0]], points[f[:, 1]], points[f[:, 2]]
    flip = np.einsum("ij,ij->i", np.cross(b - a, d - a), a - c) < 0
    f[flip] = f[flip][:, ::-1]
    return points, f


@lru_cache(maxsize=None)
def unit_shape(shape: str):
    """크기 1 짜리 기본 도형의 (꼭짓점, 삼각형). 바깥에서 볼 때 반시계."""
    h = 0.5
    if shape == "Block":
        pts = np.array([[x, y, z] for x in (-h, h) for y in (-h, h) for z in (-h, h)], float)
    elif shape == "Wedge":
        pts = np.array([[x, -h, z] for x in (-h, h) for z in (-h, h)] + [[-h, h, h], [h, h, h]], float)
    elif shape == "CornerWedge":
        pts = np.array([[x, -h, z] for x in (-h, h) for z in (-h, h)] + [[h, h, -h]], float)
    elif shape == "Cylinder":
        ang = np.arange(CYL_SIDES) * 2 * math.pi / CYL_SIDES
        ring = np.stack([np.cos(ang) * h, np.sin(ang) * h], axis=1)
        pts = np.array([[x, r[0], r[1]] for x in (-h, h) for r in ring], float)
    elif shape == "Ball":
        nu, nv = BALL_SEG
        pts = [[0, h, 0], [0, -h, 0]]
        for j in range(1, nv):
            t = math.pi * j / nv
            for i in range(nu):
                p = 2 * math.pi * i / nu
                pts.append([h * math.sin(t) * math.cos(p), h * math.cos(t), h * math.sin(t) * math.sin(p)])
        pts = np.array(pts, float)
    else:
        raise ValueError(f"모르는 도형: {shape}")
    return _hull(pts)


class Kit:
    """파트 조합 모델 하나."""

    def __init__(self, name: str):
        self.name = name
        self.parts: list[dict] = []
        self.attachments: list[dict] = []

    # ---- 도형 추가 ----
    def _add(self, shape, size, pos, rot, color, material, name, transparency, collide, rot_matrix=None):
        if material not in MATERIALS:
            raise ValueError(f"모르는 재질: {material}")
        size = [float(s) for s in size]
        if min(size) <= 0:
            raise ValueError(f"{name or shape}: 크기는 0보다 커야 한다 {size}")
        r = np.array(rot_matrix, float) if rot_matrix is not None else as_rot(rot)
        self.parts.append(
            {
                "name": name or f"{shape}{len(self.parts) + 1}",
                "shape": shape,
                "size": size,
                "pos": np.array(pos, float),
                "rot": r,
                "color": hex_rgb(color),
                "material": material,
                "transparency": float(transparency),
                "collide": bool(collide),
            }
        )
        return self

    def block(self, size, pos=(0, 0, 0), rot=(0, 0, 0), color="#a0a0a0", material="Plastic", name=None, transparency=0.0, collide=True):
        return self._add("Block", size, pos, rot, color, material, name, transparency, collide)

    def wedge(self, size, pos=(0, 0, 0), rot=(0, 0, 0), color="#a0a0a0", material="Plastic", name=None, transparency=0.0, collide=True):
        return self._add("Wedge", size, pos, rot, color, material, name, transparency, collide)

    def corner(self, size, pos=(0, 0, 0), rot=(0, 0, 0), color="#a0a0a0", material="Plastic", name=None, transparency=0.0, collide=True):
        return self._add("CornerWedge", size, pos, rot, color, material, name, transparency, collide)

    def cylinder(self, length, diameter, pos=(0, 0, 0), axis="y", rot=(0, 0, 0), color="#a0a0a0", material="Plastic", name=None, transparency=0.0, collide=True):
        """axis: 원기둥이 서는 방향 'x' | 'y' | 'z'. rot 은 그 다음에 더 돌린다."""
        base = {"x": euler(0, 0, 0), "y": euler(0, 0, 90), "z": euler(0, 90, 0)}[axis]
        r = as_rot(rot) @ base
        return self._add("Cylinder", (length, diameter, diameter), pos, rot, color, material, name, transparency, collide, rot_matrix=r)

    def ball(self, diameter, pos=(0, 0, 0), color="#a0a0a0", material="Plastic", name=None, transparency=0.0, collide=True):
        return self._add("Ball", (diameter,) * 3, pos, (0, 0, 0), color, material, name, transparency, collide)

    def pyramid(self, base, height, pos=(0, 0, 0), yaw=0.0, color="#a0a0a0", material="Plastic", name=None, collide=True):
        """사각뿔. CornerWedge 네 개를 꼭대기가 가운데로 모이게 놓는다. pos 는 바닥 가운데.

        base: (x 길이, z 길이). yaw: Y 축 회전(도).
        """
        bx, bz = base
        spin = euler(0, yaw, 0)
        for k in range(4):
            r = euler(0, 90 * k, 0)
            size = (bx / 2, height, bz / 2) if k % 2 == 0 else (bz / 2, height, bx / 2)
            local = r @ np.array([-size[0] / 2, height / 2, size[2] / 2])
            self._add("CornerWedge", size, spin @ local + np.array(pos, float), None, color, material, f"{name or 'Pyramid'}{len(self.parts) + 1}", 0.0, collide, rot_matrix=spin @ r)
        return self

    def tri(self, a, b, c, thickness=0.2, color="#a0a0a0", material="Plastic", name=None, transparency=0.0, collide=True):
        """아무 삼각형이나 얇은 판으로. 가장 긴 변에 수선을 내려 직각삼각형 둘(쐐기 둘)로 나눈다.

        점은 (x, y) 또는 (x, y, z). 세 점을 지나는 평면이 판의 두께 가운데다. 직각삼각형이면 쐐기 하나로 끝날 수 있다.
        """
        pts = [_point3(p) for p in (a, b, c)]
        i = int(np.argmax([np.linalg.norm(pts[(k + 1) % 3] - pts[k]) for k in range(3)]))
        p, q, top = pts[i], pts[(i + 1) % 3], pts[(i + 2) % 3]  # pq 가 가장 긴 변
        length = float(np.linalg.norm(q - p))
        if length < 1e-9:
            raise ValueError(f"{name or 'tri'}: 세 점이 한곳에 있다")
        u = (q - p) / length
        foot = p + u * float((top - p) @ u)  # 수선의 발
        rise = top - foot
        h = float(np.linalg.norm(rise))
        if h < 1e-6 * length:
            raise ValueError(f"{name or 'tri'}: 세 점이 한 직선 위에 있다")
        y = rise / h
        for end in (p, q):
            leg = end - foot
            ln = float(np.linalg.norm(leg))
            if ln < 1e-6 * length:
                continue
            z = -leg / ln  # 쐐기의 세로 벽(+Z)이 수선의 발을 향한다
            r = np.stack([np.cross(y, z), y, z], axis=1)
            self._add("Wedge", (thickness, h, ln), foot + rise / 2 + leg / 2, None, color, material, name, transparency, collide, rot_matrix=r)
        return self

    def strip(self, p, q, width, thickness=0.2, normal=(0, 0, 1), color="#a0a0a0", material="Plastic", name=None, transparency=0.0, collide=True):
        """두 점을 잇는 얇은 띠(상자 하나). normal: 띠의 넓은 면이 볼 방향(띠와 나란하면 안 된다)."""
        p, q = _point3(p), _point3(q)
        length = float(np.linalg.norm(q - p))
        if length < 1e-9:
            raise ValueError(f"{name or 'strip'}: 두 점이 같다")
        x = (q - p) / length
        n = np.array(normal, float)
        z = n - x * float(n @ x)
        if np.linalg.norm(z) < 1e-6 * max(np.linalg.norm(n), 1e-9):
            raise ValueError(f"{name or 'strip'}: normal 이 띠와 나란하다")
        z = z / np.linalg.norm(z)
        r = np.stack([x, np.cross(z, x), z], axis=1)
        return self._add("Block", (length, width, thickness), (p + q) / 2, None, color, material, name, transparency, collide, rot_matrix=r)

    def attach(self, name, pos=(0, 0, 0), rot=(0, 0, 0)):
        """붙임점(Attachment). 예: 무기의 손잡이 위치."""
        self.attachments.append({"name": name, "pos": np.array(pos, float), "rot": as_rot(rot)})
        return self

    def add(self, other: "Kit", pos=(0, 0, 0), rot=(0, 0, 0), prefix: str | None = None):
        """다른 Kit 의 파트를 통째로 옮겨 붙인다. rot 은 각 3개(도), 3x3 행렬, 수 9개 가운데 하나.

        붙임점(attachments)은 옮기지 않는다.
        """
        r = as_rot(rot)
        p = np.array(pos, float)
        for part in other.parts:
            q = dict(part)
            q["pos"] = r @ part["pos"] + p
            q["rot"] = r @ part["rot"]
            if prefix:
                q["name"] = prefix + part["name"]
            self.parts.append(q)
        return self

    def move(self, offset):
        off = np.array(offset, float)
        for p in self.parts:
            p["pos"] = p["pos"] + off
        for a in self.attachments:
            a["pos"] = a["pos"] + off
        return self

    def rotate(self, rot):
        """원점을 중심으로 통째로 돌린다. rot 은 add 와 같은 꼴."""
        r = as_rot(rot)
        for item in self.parts + self.attachments:
            item["pos"] = r @ item["pos"]
            item["rot"] = r @ item["rot"]
        return self

    def lay(self):
        """세워 그린 그림(xy 평면)을 눕힌다: (x, y, z) -> (x, z, -y). 앞면(+Z)이 위를 본다."""
        return self.rotate(LAY)

    def side(self):
        """세워 그린 그림(xy 평면)을 옆으로 돌린다: (x, y, z) -> (-z, y, x)."""
        return self.rotate(SIDE)

    def scale(self, s: float):
        for p in self.parts:
            p["pos"] = p["pos"] * s
            p["size"] = [x * s for x in p["size"]]
        for a in self.attachments:
            a["pos"] = a["pos"] * s
        return self

    # ---- 조회 ----
    def _world_points(self, part) -> np.ndarray:
        pts, _ = unit_shape(part["shape"])
        return (pts * np.array(part["size"])) @ part["rot"].T + part["pos"]

    def bounds(self):
        allp = np.vstack([self._world_points(p) for p in self.parts])
        return allp.min(axis=0), allp.max(axis=0)

    def ground(self):
        """가장 낮은 점이 y=0, XZ 가운데가 원점에 오게 옮긴다."""
        lo, hi = self.bounds()
        return self.move((-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2))

    # ---- 출력 ----
    def to_dict(self) -> dict:
        """(C) 형식 자료. 사양은 README.md 의 'partkit 형식' 참고."""
        lo, hi = self.bounds()

        def r4(a):
            return [round(float(x), 4) for x in a]

        def cf(pos, rot):
            return r4(pos) + [round(float(x), 6) for x in np.asarray(rot).ravel()]

        parts = []
        for p in self.parts:
            d = {"name": p["name"], "shape": p["shape"], "size": r4(p["size"]), "cframe": cf(p["pos"], p["rot"]), "color": list(p["color"])}
            if p["material"] != "Plastic":
                d["material"] = p["material"]
            if p["transparency"] > 0:
                d["transparency"] = round(p["transparency"], 3)
            if not p["collide"]:
                d["canCollide"] = False
            parts.append(d)
        out = {
            "format": FORMAT,
            "version": VERSION,
            "name": self.name,
            "units": "studs",
            "boundsMin": r4(lo),
            "boundsMax": r4(hi),
            "parts": parts,
        }
        if self.attachments:
            out["attachments"] = [{"name": a["name"], "cframe": cf(a["pos"], a["rot"])} for a in self.attachments]
        return out

    @staticmethod
    def from_dict(d: dict) -> "Kit":
        if d.get("format") != FORMAT:
            raise ValueError("partkit 형식이 아니다")
        k = Kit(d["name"])
        for p in d["parts"]:
            c = p["cframe"]
            k._add(p["shape"], p["size"], c[:3], None, p["color"], p.get("material", "Plastic"), p["name"], p.get("transparency", 0.0), p.get("canCollide", True), rot_matrix=np.array(c[3:]).reshape(3, 3))
        for a in d.get("attachments", []):
            c = a["cframe"]
            k.attachments.append({"name": a["name"], "pos": np.array(c[:3], float), "rot": np.array(c[3:]).reshape(3, 3)})
        return k

    def to_mesh(self, name: str | None = None) -> MeshData:
        """같은 모양의 삼각형 메시. 파트끼리는 붙이지 않는다(각 파트가 닫힌 껍질)."""
        chunks = []
        for p in self.parts:
            _, f = unit_shape(p["shape"])
            v = self._world_points(p)
            chunks.append(MeshData(p["name"], v, f, np.tile(np.array(p["color"], np.uint8), (len(f), 1))))
        m = merge(chunks, name or self.name)
        m.smooth_angle = 40.0  # 원기둥 옆면·구는 부드럽게, 상자 모서리는 각지게
        m.meta["part_face_ranges"] = np.cumsum([0] + [len(c.f) for c in chunks]).tolist()
        return m

    def tri_count(self) -> int:
        return sum(len(unit_shape(p["shape"])[1]) for p in self.parts)
