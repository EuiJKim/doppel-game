"""로블록스 한도 검사.

숫자의 출처 (Roblox/creator-docs 저장소, main 가지, 2026-12-30 에 내려받아 확인):
  [S1] content/en-us/art/modeling/specifications.md
       "Individual meshes can not exceed 20,000 triangles." / "All geometry must be watertight" /
       "Meshes cannot be 0 thickness"
  [S2] reference/engine/classes/EditableMesh.yaml
       "EditableMesh currently has a limit of 60,000 vertices and 20,000 triangles."
  [S3] reference/engine/classes/EditableImage.yaml — Size: "The maximum size is 1024×1024."
  [S4] reference/engine/classes/BasePart.yaml — Size: 각 변은 0.001 이상 2048 이하.
       0.05 보다 작으면 물리는 0.05 로 계산한다.
  [S5] art/modeling/texture-specifications.md — 한 곳은 "up to 4096×4096", 다른 곳은
       "Maximum Texture Resolution — 1024×1024" 라고 적는다. 문서 안에서 서로 어긋난다.
       그래서 1024 초과는 경고, 4096 초과는 오류로 둔다.
  [M1] 「미확인」스크립트 Source 는 20만 글자 근처에 한도가 있다고 기억한다. 문서에서 확인하지 못했다.
       그래서 Luau 자료 모듈이 18만 글자를 넘으면 경고만 낸다.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from functools import lru_cache

import numpy as np

from .core import MeshData
from .parts import MATERIALS, SHAPES, Kit, unit_shape

MAX_TRIS = 20_000  # [S1][S2]
MAX_VERTS = 60_000  # [S2]
MAX_EDITABLE_IMAGE = 1024  # [S3]
MAX_TEXTURE_SOFT = 1024  # [S5]
MAX_TEXTURE_HARD = 4096  # [S5]
PART_MIN, PART_MAX = 0.001, 2048.0  # [S4]
PHYSICS_MIN = 0.05  # [S4]
MAX_INDEX = 65_535  # meshkit 자료 형식이 u16 색인을 쓴다 (export.py)
LUAU_SOURCE_SOFT = 180_000  # [M1]
COPLANAR_TOL = 0.001  # 이만큼(스터드)보다 가까운 두 평면은 같은 평면으로 본다. 우리가 정한 값이다.
COPLANAR_MIN_AREA = 1e-3  # 이보다 좁게 겹치면(제곱 스터드) 지적하지 않는다. 우리가 정한 값이다.
PART_COUNT_SOFT = 400  # 권장값. 한도가 아니다. 파트가 많으면 조립 시간과 그리기 비용이 는다.


@dataclass
class Issue:
    level: str  # "error" | "warn" | "info"
    code: str
    message: str


@dataclass
class Report:
    name: str
    issues: list[Issue] = field(default_factory=list)
    stats: dict = field(default_factory=dict)

    @property
    def ok(self) -> bool:
        return not any(i.level == "error" for i in self.issues)

    def add(self, level, code, message):
        self.issues.append(Issue(level, code, message))

    def text(self) -> str:
        head = f"[{'통과' if self.ok else '실패'}] {self.name}  " + "  ".join(f"{k}={v}" for k, v in self.stats.items())
        return "\n".join([head] + [f"  {i.level:5s} {i.code}: {i.message}" for i in self.issues])


def _edges(f: np.ndarray) -> dict:
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    und = np.sort(e, axis=1)
    uniq, idx, counts = np.unique(und, axis=0, return_inverse=True, return_counts=True)
    direction = np.where(e[:, 0] < e[:, 1], 1, -1)
    balance = np.zeros(len(uniq), dtype=np.int64)
    np.add.at(balance, idx.reshape(-1), direction)
    return {
        "boundary": int((counts == 1).sum()),
        "nonmanifold": int((counts > 2).sum()),
        "flipped": int(((counts == 2) & (balance != 0)).sum()),
    }


def edge_stats(mesh: MeshData, tol: float = 1e-5) -> dict:
    """모서리를 센다.

    boundary: 면이 하나만 붙은 모서리(구멍). nonmanifold: 면이 셋 이상 붙은 모서리.
    flipped: 이웃한 두 면의 방향이 어긋난 모서리.

    먼저 색인 그대로 센다. 닫힌 껍질 여러 개가 서로 맞닿아 있는 모델(파트 조합에서 만든 메시)은
    이 단계에서 깨끗하다고 나온다. 그렇지 않을 때만 위치가 같은 꼭짓점을 하나로 보고 다시 센다
    (꼭짓점을 공유하지 않고 내보낸 메시를 위해).
    """
    first = _edges(mesh.f)
    if first["boundary"] == 0 and first["nonmanifold"] == 0:
        return first
    key = np.round(mesh.v / tol).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True)
    return _edges(inv.reshape(-1)[mesh.f])


def signed_volume(mesh: MeshData) -> float:
    a, b, c = mesh.v[mesh.f[:, 0]], mesh.v[mesh.f[:, 1]], mesh.v[mesh.f[:, 2]]
    return float(np.einsum("ij,ij->i", a, np.cross(b, c)).sum() / 6.0)


def check_mesh(mesh: MeshData, target: str = "both") -> Report:
    """target: 'upload'((A) 업로드), 'runtime'((B) EditableMesh), 'both'."""
    r = Report(mesh.name)
    size = mesh.size()
    r.stats = {"tris": mesh.tri_count, "verts": mesh.vert_count, "size": "x".join(f"{s:.2f}" for s in size)}
    if mesh.tri_count == 0:
        r.add("error", "empty", "삼각형이 없다")
        return r
    if mesh.tri_count > MAX_TRIS:
        r.add("error", "tris", f"삼각형 {mesh.tri_count}개 > 한도 {MAX_TRIS} [S1][S2]")
    if mesh.tri_count * 3 > MAX_VERTS and target in ("runtime", "both"):
        r.add("warn", "verts", f"모서리 수 {mesh.tri_count * 3} > 꼭짓점 한도 {MAX_VERTS}. 꼭짓점을 공유해야 한다 [S2]")
    if not np.isfinite(mesh.v).all():
        r.add("error", "nan", "좌표에 NaN/무한대가 있다")
        return r
    if size.max() > PART_MAX:
        r.add("error", "size_max", f"가장 긴 변 {size.max():.1f} 스터드 > {PART_MAX} [S4]")
    if size.min() < PART_MIN:
        r.add("error", "thickness", f"두께가 0 에 가깝다 ({size.min():.5f}) [S1][S4]")
    elif size.min() < PHYSICS_MIN:
        r.add("warn", "thin", f"가장 얇은 변 {size.min():.3f} < {PHYSICS_MIN}: 물리는 {PHYSICS_MIN} 로 계산된다 [S4]")
    area = mesh.face_areas()
    degenerate = int((area < 1e-10).sum())
    if degenerate:
        r.add("warn", "degenerate", f"넓이가 0 인 삼각형 {degenerate}개")
    es = edge_stats(mesh)
    r.stats.update(es)
    if es["boundary"] or es["nonmanifold"]:
        r.add("warn", "watertight", f"물샐틈이 있다: 구멍 모서리 {es['boundary']}, 셋 이상 겹친 모서리 {es['nonmanifold']} [S1]")
    if es["flipped"]:
        r.add("warn", "winding", f"이웃 면과 방향이 어긋난 모서리 {es['flipped']}개")
    if signed_volume(mesh) <= 0:
        r.add("error", "inside_out", "면이 안쪽을 보고 있다 (부피가 0 이하)")
    if mesh.texture is not None:
        check_texture(mesh.texture, r, target)
    if mesh.uv is not None and ((mesh.uv < -1e-6).any() or (mesh.uv > 1 + 1e-6).any()):
        r.add("warn", "uv_range", "UV 가 0~1 밖으로 나간다")
    return r


def check_texture(image, report: Report | None = None, target: str = "both") -> Report:
    r = report or Report("texture")
    w, h = image.size
    r.stats["texture"] = f"{w}x{h}"
    if max(w, h) > MAX_TEXTURE_HARD:
        r.add("error", "tex_size", f"텍스처 {w}x{h} > {MAX_TEXTURE_HARD} [S5]")
    elif max(w, h) > MAX_TEXTURE_SOFT:
        r.add("warn", "tex_size", f"텍스처 {w}x{h} > {MAX_TEXTURE_SOFT}: 문서가 서로 어긋나는 구간이다 [S5]")
    if target in ("runtime", "both") and max(w, h) > MAX_EDITABLE_IMAGE:
        r.add("error", "editable_image_size", f"EditableImage 는 {MAX_EDITABLE_IMAGE}x{MAX_EDITABLE_IMAGE} 까지다 [S3]")
    return r


@lru_cache(maxsize=None)
def _flat_faces(shape: str) -> list[np.ndarray]:
    """기본 도형(크기 1)의 평평한 면마다 꼭짓점을 바깥에서 볼 때 반시계로 늘어놓은 다각형. 굽은 면은 뺀다."""
    if shape == "Ball":
        return []
    v, f = unit_shape(shape)
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    out = []
    for key in np.unique(np.round(n, 6), axis=0):
        if shape == "Cylinder" and abs(key[0]) < 0.5:
            continue  # 옆면은 실제로는 굽은 면이다
        pts = v[np.unique(f[np.abs(n - key).max(axis=1) < 1e-5])]
        c = pts.mean(axis=0)
        ax = pts[0] - c
        ax /= np.linalg.norm(ax)
        ay = np.cross(key, ax)
        out.append(pts[np.argsort(np.arctan2((pts - c) @ ay, (pts - c) @ ax))])
    return out


def _clip(subject: np.ndarray, clip: np.ndarray) -> np.ndarray:
    """볼록 다각형 둘(2차원, 반시계)의 겹친 부분 (Sutherland-Hodgman)."""
    out = subject
    for a, b in zip(clip, np.roll(clip, -1, axis=0)):
        if len(out) == 0:
            break
        e = b - a
        side = e[0] * (out[:, 1] - a[1]) - e[1] * (out[:, 0] - a[0])
        nxt, side_n = np.roll(out, -1, axis=0), np.roll(side, -1)
        pts = []
        for p, q, sp, sq in zip(out, nxt, side, side_n):
            if sp >= 0:
                pts.append(p)
            if (sp > 0 > sq) or (sp < 0 < sq):
                pts.append(p + (q - p) * (sp / (sp - sq)))
        out = np.array(pts).reshape(-1, 2)
    return out


def _area(poly: np.ndarray) -> float:
    if len(poly) < 3:
        return 0.0
    n = np.roll(poly, -1, axis=0)
    return float((poly[:, 0] * n[:, 1] - n[:, 0] * poly[:, 1]).sum() / 2)


def coplanar_overlaps(kit: Kit, tol: float = COPLANAR_TOL, min_area: float = COPLANAR_MIN_AREA) -> list[tuple[int, int, float]]:
    """같은 평면에서 같은 쪽을 보며 겹치는 면을 찾는다. [(파트 번호, 파트 번호, 겹친 넓이)] 를 넓은 것부터.

    이런 면은 어느 쪽이 앞인지 정해지지 않는다. 미리보기에서는 검게, 게임에서는 깜빡여(z-fighting) 보일 수 있다.
    세지 않는 것: 서로 마주 보고 맞닿은 면(속에 숨는다), 다른 불투명한 파트 속에 묻힌 곳, 모델 맨 아래의 바닥 면,
    완전히 투명한 파트, 굽은 면(구, 원기둥 옆면)끼리 겹친 것.
    """
    parts = kit.parts
    polys, owner, normals = [], [], []
    solids = []  # 파트를 이루는 반공간: (번호, 법선, 거리). 묻힌 곳을 가릴 때 쓴다
    for i, p in enumerate(parts):
        if p["transparency"] >= 1:
            continue
        size, rot = np.array(p["size"], float), np.asarray(p["rot"], float)
        mine = []
        for f in _flat_faces(p["shape"]):
            w = (f * size) @ rot.T + p["pos"]
            n = np.zeros(3)
            for a, b in zip(w, np.roll(w, -1, axis=0)):  # Newell 법선
                n += np.cross(a - w[0], b - w[0])
            ln = np.linalg.norm(n)
            if ln < 1e-12:
                continue
            polys.append(w)
            owner.append(i)
            normals.append(n / ln)
            mine.append((n / ln, float(n @ w[0] / ln)))
        if p["transparency"] == 0 and p["shape"] in ("Block", "Wedge", "CornerWedge") and mine:
            solids.append((i, np.array([m[0] for m in mine]), np.array([m[1] for m in mine])))
    if not polys:
        return []
    owner, normals = np.array(owner), np.array(normals)
    centre = np.array([w.mean(axis=0) for w in polys])
    lo, hi = np.array([w.min(axis=0) for w in polys]) - tol, np.array([w.max(axis=0) for w in polys]) + tol
    floor = kit.bounds()[0][1]
    skip = (normals[:, 1] < -0.99999) & (centre[:, 1] < floor + tol)
    found: dict[tuple[int, int], float] = {}
    for i in range(len(polys) - 1):
        if skip[i]:
            continue
        s = slice(i + 1, None)
        near = (
            (owner[s] != owner[i])
            & (normals[s] @ normals[i] > 1 - 1e-7)
            & (lo[s] < hi[i]).all(axis=1)
            & (hi[s] > lo[i]).all(axis=1)
        )
        for j in np.flatnonzero(near) + i + 1:
            n = normals[i]
            ax = polys[i][1] - polys[i][0]
            ax = ax / np.linalg.norm(ax)
            ay = np.cross(n, ax)
            o = polys[i][0]
            basis = np.stack([ax, ay], axis=1)
            inter = _clip((polys[j] - o) @ basis, (polys[i] - o) @ basis)
            area = _area(inter)
            if area < min_area:
                continue
            mid = inter.mean(axis=0)
            world = o + mid @ basis.T
            if abs(float((world - centre[j]) @ normals[j])) > tol:
                continue
            probes = np.vstack([mid, mid + (inter - mid) * 0.9]) @ basis.T + o + n * tol * 2
            buried = np.zeros(len(probes), bool)
            for k, sn, sd in solids:
                if k != owner[i] and k != owner[j]:
                    buried |= (probes @ sn.T < sd).all(axis=1)
            if buried.all():
                continue
            key = (int(owner[i]), int(owner[j]))
            found[key] = found.get(key, 0.0) + area
    return sorted(((a, b, s) for (a, b), s in found.items()), key=lambda t: -t[2])


def check_kit(kit: Kit) -> Report:
    r = Report(kit.name)
    r.stats = {"parts": len(kit.parts), "tris": kit.tri_count()}
    if not kit.parts:
        r.add("error", "empty", "파트가 없다")
        return r
    lo, hi = kit.bounds()
    r.stats["size"] = "x".join(f"{s:.2f}" for s in hi - lo)
    if len(kit.parts) > PART_COUNT_SOFT:
        r.add("warn", "part_count", f"파트 {len(kit.parts)}개 > 권장 {PART_COUNT_SOFT}")
    for p in kit.parts:
        n, size = p["name"], np.array(p["size"])
        if p["shape"] not in SHAPES:
            r.add("error", "shape", f"{n}: 모르는 도형 {p['shape']}")
        if p["material"] not in MATERIALS:
            r.add("error", "material", f"{n}: 모르는 재질 {p['material']}")
        if size.max() > PART_MAX or size.min() < PART_MIN:
            r.add("error", "part_size", f"{n}: 크기 {size.tolist()} 가 {PART_MIN}~{PART_MAX} 밖이다 [S4]")
        elif size.min() < PHYSICS_MIN and p["collide"]:
            r.add("warn", "part_thin", f"{n}: {size.min():.3f} < {PHYSICS_MIN} 인 변은 물리가 {PHYSICS_MIN} 로 계산한다 [S4]")
        if p["shape"] == "Cylinder" and abs(size[1] - size[2]) > 1e-6:
            r.add("warn", "cylinder", f"{n}: 원기둥은 size.Y 와 size.Z 가 같아야 뜻대로 보인다")
        if p["shape"] == "Ball" and np.ptp(size) > 1e-6:
            r.add("warn", "ball", f"{n}: 구는 세 변이 같아야 한다")
        rot = p["rot"]
        if not np.allclose(rot @ rot.T, np.eye(3), atol=1e-5) or np.linalg.det(rot) < 0.999:
            r.add("error", "rotation", f"{n}: 회전 행렬이 올바르지 않다 (뒤집힘·늘어남 금지)")
        if not all(0 <= c <= 255 for c in p["color"]):
            r.add("error", "color", f"{n}: 색은 0~255")
        if not 0 <= p["transparency"] <= 1:
            r.add("error", "transparency", f"{n}: 투명도는 0~1")
    if not any(i.level == "error" for i in r.issues):
        pairs = coplanar_overlaps(kit)
        if pairs:
            some = ", ".join(f"{kit.parts[a]['name']}(#{a + 1})·{kit.parts[b]['name']}(#{b + 1}) 넓이 {s:.2f}" for a, b, s in pairs[:5])
            more = f" 외 {len(pairs) - 5}쌍" if len(pairs) > 5 else ""
            r.add("warn", "coplanar", f"같은 평면에 겹친 면 {len(pairs)}쌍: {some}{more}. 검게 나오거나 깜빡일 수 있다. 한쪽을 {COPLANAR_TOL * 2:g} 스터드 넘게 민다")
    names = [a["name"] for a in kit.attachments]
    if len(set(names)) != len(names):
        r.add("warn", "attachment_names", "붙임점 이름이 겹친다")
    return r


def check_module_size(source: str, name: str = "module") -> Report:
    r = Report(name)
    r.stats["chars"] = len(source)
    if len(source) > LUAU_SOURCE_SOFT:
        r.add("warn", "source_size", f"자료 모듈 {len(source)}자 > {LUAU_SOURCE_SOFT} [M1]. 삼각형 예산을 줄이거나 여러 모듈로 나눠라.")
    return r
