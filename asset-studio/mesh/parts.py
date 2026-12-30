"""파트 조합 DSL — 블록·쐐기·모서리쐐기·원기둥·구만으로 모델을 설계한다.

이렇게 만든 모델은 로블록스에서 어떤 권한도, 업로드도 없이 조립된다 (출력 (C)).
같은 설계를 삼각형 메시로도 바꿀 수 있어 미리보기와 (A)(B) 출력에 그대로 쓴다.

좌표: 로블록스 기준. 스터드, Y 가 위. 모델 원점은 보통 바닥 가운데(y=0 이 땅).
회전: rot=(rx, ry, rz) 도 단위. 로블록스 CFrame.Angles(rx, ry, rz) 와 같은 뜻 (R = Rx·Ry·Rz).
      또는 rot=orient(up="+z", back="-x") 처럼 3x3 행렬을 바로 줄 수 있다.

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
        if rot_matrix is None and np.ndim(rot) == 2:
            rot_matrix = rot
        r = np.array(rot_matrix, float) if rot_matrix is not None else euler(*rot)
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
        r = euler(*rot) @ base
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

    def attach(self, name, pos=(0, 0, 0), rot=(0, 0, 0)):
        """붙임점(Attachment). 예: 무기의 손잡이 위치."""
        self.attachments.append({"name": name, "pos": np.array(pos, float), "rot": euler(*rot)})
        return self

    def add(self, other: "Kit", pos=(0, 0, 0), rot=(0, 0, 0), prefix: str | None = None):
        """다른 Kit 을 통째로 옮겨 붙인다."""
        r = euler(*rot)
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
