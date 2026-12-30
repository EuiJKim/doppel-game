"""골격 정의 형식(JSON)과 정기구학(FK).

관절의 세계 자세는 로블록스 Motor6D 와 같은 식으로 구한다.

    세계(관절) = 세계(부모) * [휴지 오프셋·휴지 회전] * [Transform 위치·회전]

여기서 Transform 이 애니메이션이 쓰는 값이다(Motor6D.Transform 과 같은 뜻).
"""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

from . import mathx as mx

BUILTIN_DIR = Path(__file__).parent / "builtin"
FORMAT = "doppel-rig"
VERSION = 1


@dataclass
class Joint:
    name: str
    parent: str | None
    offset: np.ndarray  # 부모 관절 틀에서 본 이 관절의 위치(스터드)
    rest_rot: np.ndarray  # 휴지 회전 쿼터니언
    role: str = ""  # 역할 태그: hips, chest, head, upper_arm ...
    side: str = "C"  # L / R / C
    mirror: str | None = None  # 좌우 짝 관절 이름
    part: str | None = None  # 이 관절이 움직이는 파트 이름(Motor6D.Part1)
    limits: dict = field(default_factory=dict)  # {"x":[min,max], ...} 도, 중립 자세 기준 회전벡터 성분
    neutral: np.ndarray = field(default_factory=mx.qid)  # 차렷 자세로 만드는 Transform 회전
    box: dict | None = None  # {"size":[x,y,z], "center":[x,y,z]} 관절 틀 기준 상자
    tip: np.ndarray | None = None  # 끝 관절의 뼈 끝점(관절 틀 기준)


class Skeleton:
    def __init__(self, name: str, joints: list[Joint], meta: dict | None = None):
        self.name = name
        self.meta = dict(meta or {})
        self.joints = self._sorted(joints)
        self.names = [j.name for j in self.joints]
        self._idx = {n: i for i, n in enumerate(self.names)}
        if len(self._idx) != len(self.joints):
            raise ValueError("관절 이름이 겹친다")
        self.parents = [self._idx[j.parent] if j.parent else -1 for j in self.joints]
        self.offsets = np.array([j.offset for j in self.joints], dtype=float)
        self.rest_rots = np.array([j.rest_rot for j in self.joints], dtype=float)
        self.neutral = np.array([j.neutral for j in self.joints], dtype=float)
        # 중립 자세에서 각 관절의 세계 회전(의미 축 ↔ 관절 축 변환에 쓴다)
        _, self.frame = self.fk(self.neutral)
        self.rest_pos, self.rest_wrot = self.fk(mx.qid(len(self.joints)))
        self.neutral_pos, _ = self.fk(self.neutral)

    # ---------- 구성 ----------
    @staticmethod
    def _sorted(joints):
        by = {j.name: j for j in joints}
        out, seen = [], set()

        def visit(j, depth=0):
            if j.name in seen:
                return
            if depth > len(joints):
                raise ValueError("부모 관계가 돈다")
            if j.parent:
                if j.parent not in by:
                    raise ValueError(f"{j.name} 의 부모 {j.parent} 가 없다")
                visit(by[j.parent], depth + 1)
            seen.add(j.name)
            out.append(j)

        for j in joints:
            visit(j)
        return out

    def __len__(self):
        return len(self.joints)

    def idx(self, name: str) -> int:
        return self._idx[name]

    def has(self, name: str) -> bool:
        return name in self._idx

    def children(self, i: int) -> list[int]:
        return [k for k, p in enumerate(self.parents) if p == i]

    def chain_to_root(self, i: int) -> list[int]:
        out = []
        while i >= 0:
            out.append(i)
            i = self.parents[i]
        return out

    def depth(self, i: int) -> int:
        return len(self.chain_to_root(i)) - 1

    # ---------- 역할 ----------
    def role(self, role: str, side: str = "C") -> int | None:
        for i, j in enumerate(self.joints):
            if j.role == role and j.side == side:
                return i
        return None

    def roles(self, role: str, side: str | None = None) -> list[int]:
        """같은 역할의 관절들을 뿌리에서 가까운 순서로 준다(꼬리·척추 사슬)."""
        return [i for i, j in enumerate(self.joints) if j.role == role and (side is None or j.side == side)]

    def mirror_index(self, i: int) -> int:
        m = self.joints[i].mirror
        return self._idx[m] if m and m in self._idx else i

    # ---------- 자세 ----------
    def identity(self, frames: int | None = None):
        n = len(self.joints)
        return mx.qid(n) if frames is None else mx.qid((frames, n))

    def fk(self, rot, pos=None):
        """Transform 회전(…,J,4)·위치(…,J,3) → 세계 위치(…,J,3), 세계 회전(…,J,4)."""
        rot = np.asarray(rot, dtype=float)
        lead = rot.shape[:-2]
        n = len(self.joints)
        wpos = np.zeros(lead + (n, 3))
        wrot = np.zeros(lead + (n, 4))
        for i in range(n):
            lrot = mx.qmul(self.rest_rots[i], rot[..., i, :])
            lpos = self.offsets[i]
            if pos is not None:
                lpos = lpos + mx.qrot(self.rest_rots[i], pos[..., i, :])
            p = self.parents[i]
            if p < 0:
                wrot[..., i, :] = lrot
                wpos[..., i, :] = lpos
            else:
                wrot[..., i, :] = mx.qmul(wrot[..., p, :], lrot)
                wpos[..., i, :] = wpos[..., p, :] + mx.qrot(wrot[..., p, :], lpos)
        return wpos, wrot

    def sem_to_local(self, sem):
        """의미 회전(캐릭터 축, 중립 자세 기준) → Transform 회전.

        local = N * F⁻¹ * q * F.  N 은 중립 회전, F 는 중립 자세에서의 관절 세계 회전.
        """
        sem = np.asarray(sem, dtype=float)
        f = self.frame
        return mx.qmul(self.neutral, mx.qmul(mx.qconj(f), mx.qmul(sem, f)))

    def local_to_sem(self, rot):
        rot = np.asarray(rot, dtype=float)
        f = self.frame
        inner = mx.qmul(mx.qconj(self.neutral), rot)
        return mx.qmul(f, mx.qmul(inner, mx.qconj(f)))

    def bone_dir(self, i: int) -> np.ndarray:
        """휴지 자세에서 뼈가 향하는 방향(세계). 첫 자식 쪽, 없으면 tip, 그것도 없으면 부모 반대쪽."""
        kids = self.children(i)
        j = self.joints[i]
        if kids:
            d = self.rest_pos[kids[0]] - self.rest_pos[i]
            if len(kids) > 1:
                # 가지가 여러 개면 가운데 줄기(side == "C")를 먼저, 없으면 가장 긴 쪽을 쓴다
                mid = [k for k in kids if self.joints[k].side == "C" and self.joints[k].role != "tail"]
                ds = [self.rest_pos[k] - self.rest_pos[i] for k in (mid or kids)]
                d = max(ds, key=lambda v: np.linalg.norm(v))
        elif j.tip is not None:
            d = mx.qrot(self.rest_wrot[i], j.tip)
        elif self.parents[i] >= 0:
            d = self.rest_pos[i] - self.rest_pos[self.parents[i]]
        else:
            d = np.array([0.0, 1.0, 0.0])
        n = np.linalg.norm(d)
        return d / n if n > 1e-9 else np.array([0.0, 1.0, 0.0])

    def leg_length(self, side: str = "R") -> float:
        u, l, f = self.role("upper_leg", side), self.role("lower_leg", side), self.role("foot", side)
        if None in (u, l, f):
            return 0.0
        p = self.neutral_pos
        return float(np.linalg.norm(p[l] - p[u]) + np.linalg.norm(p[f] - p[l]))

    def height(self) -> float:
        pts = self.box_corners(self.neutral)
        return float(pts[..., 1].max() - min(0.0, pts[..., 1].min()))

    def box_corners(self, rot, pos=None, scale=None):
        """상자가 있는 관절마다 세계 꼭짓점 8개. (…, B, 8, 3)"""
        wpos, wrot = self.fk(rot, pos)
        out = []
        for i, j in enumerate(self.joints):
            if not j.box:
                continue
            size = np.asarray(j.box["size"], dtype=float)
            c = np.asarray(j.box.get("center", [0, 0, 0]), dtype=float)
            if scale is not None:
                size = size * scale[..., i, :]
            sg = np.array([[sx, sy, sz] for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]) * 0.5
            local = c + sg * (size[..., None, :] if np.ndim(size) > 1 else size)
            out.append(wpos[..., i, None, :] + mx.qrot(wrot[..., i, None, :], local))
        return np.stack(out, axis=-3) if out else np.zeros(wpos.shape[:-2] + (0, 8, 3))

    def box_joints(self) -> list[int]:
        return [i for i, j in enumerate(self.joints) if j.box]

    # ---------- 저장·읽기 ----------
    def to_dict(self) -> dict:
        def r(a):
            return [round(float(x), 6) for x in a]

        joints = []
        for j in self.joints:
            d = {"name": j.name, "parent": j.parent, "offset": r(j.offset)}
            if not np.allclose(j.rest_rot, mx.qid()):
                d["rest_rot"] = r(j.rest_rot)
            if j.role:
                d["role"] = j.role
            d["side"] = j.side
            if j.mirror:
                d["mirror"] = j.mirror
            if j.part:
                d["part"] = j.part
            if j.limits:
                d["limits"] = j.limits
            if not np.allclose(j.neutral, mx.qid()):
                d["neutral"] = r(j.neutral)
            if j.box:
                d["box"] = j.box
            if j.tip is not None:
                d["tip"] = r(j.tip)
            joints.append(d)
        return {"format": FORMAT, "version": VERSION, "name": self.name, **self.meta, "joints": joints}

    def save(self, path):
        text = json.dumps(self.to_dict(), ensure_ascii=False, indent=1)
        Path(path).write_text(text + "\n", encoding="utf-8")

    @classmethod
    def from_dict(cls, d: dict) -> "Skeleton":
        if d.get("format") != FORMAT:
            raise ValueError("doppel-rig 형식이 아니다")
        joints = []
        for j in d["joints"]:
            joints.append(
                Joint(
                    name=j["name"],
                    parent=j.get("parent"),
                    offset=np.array(j.get("offset", [0, 0, 0]), dtype=float),
                    rest_rot=np.array(j.get("rest_rot", [0, 0, 0, 1]), dtype=float),
                    role=j.get("role", ""),
                    side=j.get("side", "C"),
                    mirror=j.get("mirror"),
                    part=j.get("part"),
                    limits=j.get("limits", {}),
                    neutral=np.array(j.get("neutral", [0, 0, 0, 1]), dtype=float),
                    box=j.get("box"),
                    tip=np.array(j["tip"], dtype=float) if j.get("tip") is not None else None,
                )
            )
        meta = {k: v for k, v in d.items() if k not in ("format", "version", "name", "joints")}
        return cls(d["name"], joints, meta)

    def validate(self) -> list[str]:
        """형식 검사. 문제 목록을 돌려준다(비면 정상)."""
        out = []
        roots = [j.name for j in self.joints if j.parent is None]
        if len(roots) != 1:
            out.append(f"뿌리 관절이 {len(roots)}개다(1개여야 한다): {roots}")
        for j in self.joints:
            if j.mirror:
                if j.mirror not in self._idx:
                    out.append(f"{j.name}: 짝 관절 {j.mirror} 가 없다")
                else:
                    m = self.joints[self._idx[j.mirror]]
                    if m.mirror != j.name:
                        out.append(f"{j.name}: 짝 {m.name} 이 되돌아 가리키지 않는다")
                    if j.side != "C" and not np.allclose(m.offset * [-1, 1, 1], j.offset, atol=1e-6):
                        out.append(f"{j.name}: 짝과 오프셋이 좌우 대칭이 아니다")
            for ax, rng in j.limits.items():
                if ax not in "xyz" or len(rng) != 2 or rng[0] > rng[1]:
                    out.append(f"{j.name}: 한계 {ax}={rng} 가 잘못됐다")
            if abs(np.linalg.norm(j.rest_rot) - 1) > 1e-4 or abs(np.linalg.norm(j.neutral) - 1) > 1e-4:
                out.append(f"{j.name}: 쿼터니언 길이가 1 이 아니다")
        return out


def load(name_or_path) -> Skeleton:
    """내장 이름('r15' 등) 또는 JSON 경로로 골격을 읽는다."""
    p = Path(str(name_or_path))
    if not p.suffix:
        p = BUILTIN_DIR / f"{name_or_path}.json"
    return Skeleton.from_dict(json.loads(p.read_text(encoding="utf-8")))


def builtin_names() -> list[str]:
    return sorted(p.stem for p in BUILTIN_DIR.glob("*.json"))
