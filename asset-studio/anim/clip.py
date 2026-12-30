"""자세(Pose), 키프레임 묶음(KeyClip), 표본 클립(Clip).

- Pose: 역할 이름으로 관절을 돌리는 의미 자세. 각은 도. 축은 캐릭터 기준이다.
    x = 앞으로 드는 쪽(팔·다리), 몸통은 -x 가 앞으로 숙임
    y = 왼쪽으로 돌기, z = 오른쪽으로 벌리기.  왼쪽 관절(side="L")은 y·z 부호를 자동으로 뒤집는다.
- KeyClip: (시각, Pose, 이징) 목록. sample() 로 Clip 을 만든다.
- Clip: 고정 프레임률 표본. rot(n,J,4)·pos(n,J,3)·scale(n,J,3) 은 관절 Transform 값이다.
  반복 클립은 마지막 프레임이 첫 프레임과 같다(길이 = (n-1)/fps).
"""
from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np

from rig import mathx as mx
from rig.skeleton import Skeleton

from . import curves


@dataclass
class Marker:
    t: float
    name: str
    value: str = ""


@dataclass
class Phase:
    name: str
    t0: float
    t1: float


class Pose:
    def __init__(self, skel: Skeleton):
        self.skel = skel
        self.q = skel.identity()  # 의미 회전(중립 대비)
        self.root = np.zeros(3)  # 엉덩이 이동(캐릭터 축, 스터드)
        self.extra_pos: dict[int, np.ndarray] = {}  # 그 밖의 관절 Transform 위치

    def copy(self) -> "Pose":
        p = Pose(self.skel)
        p.q = self.q.copy()
        p.root = self.root.copy()
        p.extra_pos = {k: v.copy() for k, v in self.extra_pos.items()}
        return p

    def _ids(self, role, side):
        if self.skel.has(role):
            return [self.skel.idx(role)]
        return self.skel.roles(role, side)

    def set(self, role: str, side: str = "C", x: float = 0, y: float = 0, z: float = 0, add: bool = False, spread: bool = True) -> "Pose":
        """역할(또는 관절 이름)의 회전을 정한다. 같은 역할이 여럿이면 각을 고르게 나눈다."""
        ids = self._ids(role, side)
        if not ids:
            return self
        k = len(ids) if spread else 1
        for i in ids:
            s = -1.0 if self.skel.joints[i].side == "L" else 1.0
            q = mx.q_euler(x / k, y * s / k, z * s / k)
            self.q[i] = mx.qmul(q, self.q[i]) if add else q
        return self

    def add(self, role, side="C", x=0, y=0, z=0) -> "Pose":
        return self.set(role, side, x, y, z, add=True)

    def torso(self, x=0, y=0, z=0, add=False) -> "Pose":
        """척추 전체(spine…, chest)에 회전을 고르게 나눠 준다."""
        ids = self.skel.roles("spine") + self.skel.roles("chest")
        for i in ids:
            q = mx.q_euler(x / len(ids), y / len(ids), z / len(ids))
            self.q[i] = mx.qmul(q, self.q[i]) if add else q
        return self

    def look(self, x=0, y=0, z=0, add=False) -> "Pose":
        """목과 머리에 회전을 나눠 준다."""
        ids = self.skel.roles("neck") + self.skel.roles("head")
        for i in ids:
            q = mx.q_euler(x / len(ids), y / len(ids), z / len(ids))
            self.q[i] = mx.qmul(q, self.q[i]) if add else q
        return self

    def hips(self, dx=0.0, dy=0.0, dz=0.0, x=None, y=None, z=None) -> "Pose":
        """엉덩이 이동(스터드)과 회전(도)."""
        self.root = np.array([dx, dy, dz], dtype=float)
        if x is not None or y is not None or z is not None:
            self.set("hips", "C", x or 0, y or 0, z or 0)
        return self

    def mirrored(self) -> "Pose":
        """좌우를 바꾼 자세."""
        p = Pose(self.skel)
        flip = np.array([1.0, -1.0, -1.0, 1.0])
        for i in range(len(self.skel)):
            p.q[self.skel.mirror_index(i)] = self.q[i] * flip
        p.root = self.root * [-1, 1, 1]
        return p

    def local(self):
        """→ Transform 회전(J,4), 위치(J,3)."""
        sk = self.skel
        rot = sk.sem_to_local(self.q)
        pos = np.zeros((len(sk), 3))
        r = next(i for i, p in enumerate(sk.parents) if p < 0)
        pos[r] = mx.qrot(mx.qconj(sk.rest_rots[r]), self.root)
        for i, v in self.extra_pos.items():
            pos[i] = v
        return rot, pos


def blend_pose(a: Pose, b: Pose, t: float) -> Pose:
    """두 자세를 섞는다. t 는 0~1 밖도 된다(밖이면 차이를 늘린다)."""
    p = Pose(a.skel)
    d = mx.qmul(_align(a.q, b.q), mx.qconj(a.q))
    p.q = mx.qnorm(mx.qmul(mx.q_pow(d, np.full(len(a.skel), t)), a.q))
    p.root = a.root + (b.root - a.root) * t
    keys = set(a.extra_pos) | set(b.extra_pos)
    z = np.zeros(3)
    p.extra_pos = {k: a.extra_pos.get(k, z) + (b.extra_pos.get(k, z) - a.extra_pos.get(k, z)) * t for k in keys}
    return p


def _align(ref, q):
    return np.where(np.sum(ref * q, axis=-1, keepdims=True) < 0, -q, q)


@dataclass
class Key:
    t: float
    pose: Pose
    ease: str = "inOutCubic"  # 앞 키에서 이 키로 올 때의 이징. "spline" 이면 이웃 키를 써서 매끄럽게 지난다.
    name: str = ""


class KeyClip:
    def __init__(self, skel: Skeleton, name: str = "", loop: bool = False):
        self.skel = skel
        self.name = name
        self.loop = loop
        self.keys: list[Key] = []
        self.markers: list[Marker] = []
        self.phases: list[Phase] = []
        self.meta: dict = {}

    def key(self, t: float, pose: Pose, ease: str = "inOutCubic", name: str = "") -> "KeyClip":
        self.keys.append(Key(float(t), pose.copy(), ease, name))
        self.keys.sort(key=lambda k: k.t)
        return self

    def find(self, name: str) -> int:
        for i, k in enumerate(self.keys):
            if k.name == name:
                return i
        raise KeyError(name)

    def copy(self) -> "KeyClip":
        c = KeyClip(self.skel, self.name, self.loop)
        c.keys = [Key(k.t, k.pose.copy(), k.ease, k.name) for k in self.keys]
        c.markers = [Marker(m.t, m.name, m.value) for m in self.markers]
        c.phases = [Phase(p.name, p.t0, p.t1) for p in self.phases]
        c.meta = dict(self.meta)
        return c

    @property
    def length(self) -> float:
        return self.keys[-1].t if self.keys else 0.0

    def shift(self, from_t: float, dt: float):
        """from_t 이후의 키·마커·구간을 dt 만큼 민다."""
        for k in self.keys:
            if k.t >= from_t - 1e-9:
                k.t += dt
        for m in self.markers:
            if m.t >= from_t - 1e-9:
                m.t += dt
        for p in self.phases:
            if p.t0 >= from_t - 1e-9:
                p.t0 += dt
            if p.t1 >= from_t - 1e-9:
                p.t1 += dt

    def pose_at(self, t: float) -> Pose:
        ks = self.keys
        if t <= ks[0].t:
            return ks[0].pose.copy()
        if t >= ks[-1].t:
            return ks[-1].pose.copy()
        i = max(k for k in range(len(ks) - 1) if ks[k].t <= t)
        a, b = ks[i], ks[i + 1]
        u = (t - a.t) / max(b.t - a.t, 1e-9)
        if b.ease == "spline":
            pm = ks[i - 1].pose if i > 0 else a.pose
            pn = ks[i + 2].pose if i + 2 < len(ks) else b.pose
            p = Pose(self.skel)
            p.q = mx.qnorm(curves.squad(pm.q, a.pose.q, b.pose.q, pn.q, np.full(len(self.skel), u)))
            p.root = curves.catmull_rom(pm.root, a.pose.root, b.pose.root, pn.root, u)
            return p
        return blend_pose(a.pose, b.pose, curves.ease(b.ease, u))

    def sample(self, fps: float = 30.0) -> "Clip":
        n = int(round(self.length * fps)) + 1
        rot = np.zeros((n, len(self.skel), 4))
        pos = np.zeros((n, len(self.skel), 3))
        for f in range(n):
            rot[f], pos[f] = self.pose_at(f / fps).local()
        c = Clip(self.skel, mx.q_continuous(rot), pos, None, fps, self.loop, self.name)
        c.markers = [Marker(m.t, m.name, m.value) for m in self.markers]
        c.phases = [Phase(p.name, p.t0, p.t1) for p in self.phases]
        c.meta = dict(self.meta)
        return c


class Clip:
    def __init__(self, skel: Skeleton, rot, pos=None, scale=None, fps: float = 30.0, loop: bool = False, name: str = ""):
        self.skel = skel
        self.rot = np.array(rot, dtype=float)
        n, j = self.rot.shape[:2]
        self.pos = np.zeros((n, j, 3)) if pos is None else np.array(pos, dtype=float)
        self.scale = np.ones((n, j, 3)) if scale is None else np.array(scale, dtype=float)
        self.fps = float(fps)
        self.loop = loop
        self.name = name
        self.markers: list[Marker] = []
        self.phases: list[Phase] = []
        self.meta: dict = {}

    @property
    def n(self) -> int:
        return self.rot.shape[0]

    @property
    def length(self) -> float:
        return (self.n - 1) / self.fps

    @property
    def times(self):
        return np.arange(self.n) / self.fps

    def copy(self) -> "Clip":
        c = Clip(self.skel, self.rot, self.pos, self.scale, self.fps, self.loop, self.name)
        c.markers = [Marker(m.t, m.name, m.value) for m in self.markers]
        c.phases = [Phase(p.name, p.t0, p.t1) for p in self.phases]
        c.meta = dict(self.meta)
        return c

    def fk(self):
        return self.skel.fk(self.rot, self.pos)

    def frame_of(self, t: float) -> int:
        return int(np.clip(round(t * self.fps), 0, self.n - 1))

    def phase(self, name: str) -> Phase | None:
        return next((p for p in self.phases if p.name == name), None)

    def mark(self, t: float, name: str, value: str = "") -> "Clip":
        self.markers.append(Marker(float(t), name, value))
        self.markers.sort(key=lambda m: m.t)
        return self

    def sample_at(self, t: float):
        """시각 t 의 (rot, pos, scale). 표본 사이는 slerp/lerp."""
        if self.loop and self.length > 0:
            t = t % self.length
        f = np.clip(t * self.fps, 0, self.n - 1)
        i = int(min(np.floor(f), self.n - 2)) if self.n > 1 else 0
        u = f - i
        if self.n == 1:
            return self.rot[0], self.pos[0], self.scale[0]
        rot = mx.q_slerp(self.rot[i], self.rot[i + 1], np.full(self.rot.shape[1], u))
        return rot, mx.lerp(self.pos[i], self.pos[i + 1], u), mx.lerp(self.scale[i], self.scale[i + 1], u)

    def resample(self, fps: float | None = None, length: float | None = None) -> "Clip":
        """프레임률이나 길이를 바꾼다(길이를 바꾸면 빨라지거나 느려진다)."""
        fps = fps or self.fps
        length = self.length if length is None else length
        n = max(2, int(round(length * fps)) + 1)
        k = self.length / max(length, 1e-9)
        rot = np.zeros((n,) + self.rot.shape[1:])
        pos = np.zeros((n,) + self.pos.shape[1:])
        sc = np.zeros((n,) + self.scale.shape[1:])
        for f in range(n):
            t = min(f / fps * k, self.length)
            rot[f], pos[f], sc[f] = self.sample_at(t) if not (self.loop and f == n - 1) else (self.rot[0], self.pos[0], self.scale[0])
        c = Clip(self.skel, mx.q_continuous(rot), pos, sc, fps, self.loop, self.name)
        c.markers = [Marker(m.t / k, m.name, m.value) for m in self.markers]
        c.phases = [Phase(p.name, p.t0 / k, p.t1 / k) for p in self.phases]
        c.meta = dict(self.meta)
        if "speed" in c.meta and k != 1:
            c.meta["speed"] = c.meta["speed"] * k
        return c

    def has_scale(self) -> bool:
        return bool(np.any(np.abs(self.scale - 1.0) > 1e-6))
