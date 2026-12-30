"""절차적 생성기. 골격의 역할 태그(hips, chest, upper_arm, foot …)만 보고 동작을 만든다.

길이 단위는 다리 길이 L 에 비례하게 잡는다. 시간은 √(L / 1.7) 배로 늘린다(큰 몸은 느리다. 1.7 은 R15 의 다리 길이).
모든 생성기는 Clip 을 돌려준다. 이동 동작은 제자리 동작이며 meta["speed"] 에 맞는 이동 속도를 적는다.
"""
from __future__ import annotations

import numpy as np

from rig import ik
from rig import mathx as mx
from rig.skeleton import Skeleton

from . import curves, game, principles
from .clip import Clip, KeyClip, Pose

REF_LEG = 1.7
FWD = np.array([0.0, 0.0, -1.0])


# ---------- 공통 도구 ----------
def leg_len(skel: Skeleton) -> float:
    return skel.leg_length("R") or skel.leg_length("L") or skel.height() * 0.33


def time_scale(skel: Skeleton) -> float:
    return float(np.sqrt(leg_len(skel) / REF_LEG))


def _foot_geom(skel: Skeleton, j: int):
    """(발끝까지 앞 길이, 뒤꿈치까지 뒤 길이, 발목에서 바닥까지 높이)"""
    b = skel.joints[j].box
    sole = skel.neutral_pos[j][1]
    if not b:
        return 0.25 * sole + 0.2, 0.1, sole
    c, s = b["center"], b["size"]
    return -(c[2] - s[2] / 2), c[2] + s[2] / 2, sole


def apply_ik(clip: Clip, chain, targets, weight=1.0, pole=None, end_rot=None, seed: bool = False) -> int:
    """프레임마다 2관절 IK 를 걸고 weight(0~1)로 원래 자세와 섞는다. 닿지 못한 프레임 수를 돌려준다."""
    n = clip.n
    targets = np.broadcast_to(np.asarray(targets, dtype=float), (n, 3))
    weight = np.broadcast_to(np.asarray(weight, dtype=float), (n,))
    pole = None if pole is None else np.broadcast_to(np.asarray(pole, dtype=float), (n, 3))
    end_rot = None if end_rot is None else np.broadcast_to(np.asarray(end_rot, dtype=float), (n, 4))
    miss = 0
    prev = None
    for f in range(n):
        w = float(weight[f])
        if w <= 1e-6:
            prev = None
            continue
        r = clip.rot[f].copy()
        if prev is not None:  # 앞 프레임의 풀이에서 출발한다(팔이 머리 위로 갈 때 방향이 뒤집히지 않게)
            for j in chain[:2]:
                r[j] = prev[j]
        ok = ik.pin(clip.skel, r, clip.pos[f], chain, targets[f], None if pole is None else pole[f], None if end_rot is None else end_rot[f])
        miss += 0 if ok else 1
        prev = r if seed else None
        for j in chain:
            clip.rot[f, j] = r[j] if w >= 1 - 1e-6 else mx.q_slerp(clip.rot[f, j], r[j], w)
    clip.rot = mx.q_continuous(clip.rot)
    return miss


def lift_limb_above_ground(clip: Clip, chain, pole=None, passes: int = 3) -> Clip:
    """팔·다리 끝의 상자가 땅을 뚫는 프레임에서, 끝을 그만큼 위로 올려 IK 로 다시 푼다(몸은 그대로)."""
    sk = clip.skel
    if not sk.joints[chain[2]].box:
        return clip
    k = sk.box_joints().index(chain[2])
    for _ in range(passes):
        low = sk.box_corners(clip.rot, clip.pos)[:, k, :, 1].min(axis=1)
        pen = np.maximum(0.0, -low)
        if pen.max() < 0.02:
            break
        wpos, _ = clip.fk()
        tg = wpos[:, chain[2]] + np.stack([np.zeros(clip.n), pen, np.zeros(clip.n)], axis=1)
        apply_ik(clip, chain, tg, (pen > 1e-4).astype(float), pole, seed=True)
    return clip


def pin_feet(clip: Clip, weight=1.0, kinds=("leg",)) -> Clip:
    """두 발(또는 네 발)을 중립 자세의 자리에 고정한다. 엉덩이가 움직여도 발이 미끄러지지 않는다."""
    sk = clip.skel
    hips = next(i for i, p in enumerate(sk.parents) if p < 0)
    _, wrot = clip.fk()
    fwd = mx.qrot(mx.qmul(wrot[:, hips], mx.qconj(sk.frame[hips])), FWD)
    for kind in kinds:
        for side in ("L", "R"):
            chain = ik.limb(sk, kind, side)
            if not chain:
                continue
            out = np.array([-0.12 if side == "L" else 0.12, 0, 0])
            pole = (fwd if kind == "leg" and not sk.roles("front_foot") else (fwd if kind == "leg" else -fwd)) + out
            apply_ik(clip, chain, sk.neutral_pos[chain[2]], weight, pole, sk.frame[chain[2]])
    return clip


def _ramp(clip: Clip, t0: float, t1: float, rising: bool = True):
    """t0~t1 사이에서 0→1(또는 1→0)로 매끄럽게 바뀌는 프레임별 가중치."""
    t = clip.times
    u = np.clip((t - t0) / max(t1 - t0, 1e-6), 0, 1)
    s = u * u * (3 - 2 * u)
    return s if rising else 1 - s


def _keyed(times, values, t, ease="inOutSine"):
    """(시각, 값) 키를 이징으로 이은 곡선을 t(배열)에서 읽는다."""
    times = np.asarray(times, dtype=float)
    values = np.asarray(values, dtype=float)
    eases = [ease] * len(times) if isinstance(ease, str) else list(ease)
    out = np.empty((len(t),) + values.shape[1:])
    for k, x in enumerate(t):
        if x <= times[0]:
            out[k] = values[0]
        elif x >= times[-1]:
            out[k] = values[-1]
        else:
            i = int(np.searchsorted(times, x, side="right") - 1)
            u = (x - times[i]) / (times[i + 1] - times[i])
            out[k] = values[i] + (values[i + 1] - values[i]) * curves.ease(eases[i + 1], u)
    return out


def _stand(skel: Skeleton, hunch: float = 0.0) -> Pose:
    """기본 선 자세. hunch(0~1)가 크면 구부정하다(큰 괴물용)."""
    L = leg_len(skel)
    p = Pose(skel)
    p.hips(dy=-0.02 * L - 0.06 * L * hunch)
    p.torso(x=-2 - 16 * hunch)
    p.look(x=2 + 12 * hunch)
    for s in ("L", "R"):
        p.set("upper_arm", s, x=2 + 14 * hunch, z=5 + 6 * hunch)
        p.set("lower_arm", s, x=8 + 12 * hunch)
    return p


# ---------- 걷기·달리기 ----------
def _swing_height(u, lift, kick=0.0):
    return lift * np.sin(np.pi * u) ** 2 + kick * np.sin(np.pi * np.clip(u * 1.7, 0, 1)) ** 2


def _foot_track(psi, duty, stride_len, lift, kick, geom, strike_deg, toeoff_deg):
    """한 발의 주기 위상 psi(0=착지)에서 (앞쪽 거리, 발목 높이, 발 피치)를 준다."""
    toe, heel, sole = geom
    if psi < duty:
        u = psi / duty
        z = stride_len / 2 - stride_len * u
        # 착지 때 발끝이 들려 있다가 평평해지고, 떼기 전에 뒤꿈치가 들린다
        if u < 0.18:
            pitch = strike_deg * (1 - curves.ease("outCubic", u / 0.18))
        elif u > 0.62:
            pitch = -toeoff_deg * curves.ease("inOutSine", (u - 0.62) / 0.38)
        else:
            pitch = 0.0
        h = 0.0
    else:
        u = (psi - duty) / (1 - duty)
        m = max(-stride_len / duty * (1 - duty), -1.6 * stride_len)  # 접지 구간의 속도와 이어지게 하는 접선(너무 크면 자른다)
        z = float(curves.hermite(-stride_len / 2, m, stride_len / 2, m, u))
        pitch = -toeoff_deg + (strike_deg + toeoff_deg) * curves.ease("inOutSine", u)
        h = float(_swing_height(u, lift, kick))
    rad = np.radians(pitch)
    y = sole * 1.0 + h + (toe * np.sin(-rad) if rad < 0 else heel * np.sin(rad))
    return z, y, pitch


def locomotion(skel: Skeleton, speed: float, kind: str = "walk", fps: float = 30.0, cycle: float | None = None, arm_swing: float = 1.0, bounce: float = 1.0, name: str | None = None) -> Clip:
    """두 발 걷기·달리기 한 주기(반복). speed 는 스터드/초.

    발은 접지 동안 정확히 speed 로 뒤로 흐르므로, 캐릭터가 speed 로 움직이면 미끄러지지 않는다.
    cycle(초)을 안 주면 다리 길이에 맞는 보폭으로 정한다.
    """
    run = kind == "run"
    L = leg_len(skel)
    hips = skel.role("hips")
    ts = time_scale(skel)
    reach = (0.85 if run else 0.8) * L  # 접지 동안 발이 지나는 거리
    # 달리기는 빠를수록 접지 비율(duty)을 줄여 공중에 떠 있는 시간을 늘린다. 주기가 너무 짧아지지 않게 한다.
    duty = float(np.clip(reach / (speed * 0.62 * ts), 0.22, 0.40)) if run else 0.62
    T = cycle or reach / (speed * duty)
    n = max(8, int(round(T * fps)))
    n += n % 2  # 좌우가 정확히 반 주기 어긋나게 짝수로
    T = n / fps
    stance = speed * duty * T
    lift, kick = (0.26 * L, 0.2 * L) if run else (0.09 * L, 0.03 * L)
    bob = (0.045 if run else 0.022) * L * bounce
    yaw_a, roll_a, lean = (9.0, 2.5, 9.0) if run else (5.0, 3.0, 2.5)
    lean += min(8.0, speed / (L * 6.0) * 3.0) if run else 0.0
    arm_a = (38.0 if run else 20.0) * arm_swing
    track = 0.55 if run else 0.8

    chains = {s: ik.limb(skel, "leg", s) for s in ("L", "R")}
    geom = {s: _foot_geom(skel, chains[s][2]) for s in chains}
    hip_off = {s: skel.neutral_pos[chains[s][0]] - skel.neutral_pos[hips] for s in chains}
    phase_of = {"R": 0.0, "L": 0.5}

    def bobf(phi):
        if run:
            return -np.cos(4 * np.pi * (phi - duty / 2))
        return -np.cos(4 * np.pi * (phi - 0.02))

    def targets(phi, hip_h):
        out = {}
        for s in chains:
            z, y, pitch = _foot_track((phi + phase_of[s]) % 1.0, duty, stance, lift, kick, geom[s], 14.0 if not run else 6.0, 32.0 if not run else 40.0)
            x = hip_off[s][0] * track
            out[s] = (np.array([x, y, -z - (0.04 * L if run else 0.0)]), pitch)
        return out

    # 엉덩이 높이: 접지한 발에 다리가 닿는 가장 높은 값
    hip_y0 = skel.neutral_pos[hips][1]
    base = hip_y0
    phis = np.arange(n) / n
    for _ in range(200):
        ok = True
        for phi in phis:
            hy = base + bob * bobf(phi)
            for s, (tg, _) in targets(phi, hy).items():
                if (phi + phase_of[s]) % 1.0 >= duty:
                    continue  # 공중에 뜬 발은 닿지 않아도 된다(IK 가 뻗는 데까지만 뻗는다)
                hp = np.array([hip_off[s][0], hy + hip_off[s][1], 0.0])
                if np.linalg.norm(tg - hp) > 0.985 * L:
                    ok = False
        if ok:
            break
        base -= 0.01 * L

    rot = np.zeros((n + 1, len(skel), 4))
    pos = np.zeros((n + 1, len(skel), 3))
    lag = 0.04
    for f in range(n + 1):
        phi = (f % n) / n
        c, s2 = np.cos(2 * np.pi * phi), np.cos(2 * np.pi * (phi - duty / 2))
        p = Pose(skel)
        yaw = yaw_a * c
        roll = roll_a * s2
        p.hips(dx=(0.012 if run else 0.03) * L * s2, dy=base - hip_y0 + bob * bobf(phi), x=-lean * 0.4, y=yaw, z=roll)
        p.torso(x=-lean * 0.6, y=-yaw * 1.7, z=-roll * 0.8)
        p.look(x=lean * 0.7, y=yaw * 0.7)
        for side, sgn in (("R", 1.0), ("L", -1.0)):
            a = np.cos(2 * np.pi * (phi - lag)) * sgn  # 오른다리가 앞일 때 오른팔은 뒤
            a2 = np.cos(2 * np.pi * (phi - lag - 0.06)) * sgn  # 팔꿈치는 조금 더 늦게(겹침)
            p.set("upper_arm", side, x=-arm_a * a + (8 if run else 0), z=6 + (4 if run else 0), y=-6 * a if run else 0)
            p.set("lower_arm", side, x=(78 - 22 * a2) if run else (14 - 10 * a2))
            p.set("hand", side, x=-6 * a2)
        rot[f], pos[f] = p.local()
    clip = Clip(skel, mx.q_continuous(rot), pos, None, fps, True, name or f"{skel.name}_{kind}")
    hy = base + bob * np.array([bobf((f % n) / n) for f in range(n + 1)])
    for s in chains:
        tg = np.array([targets((f % n) / n, hy[f])[s][0] for f in range(n + 1)])
        pitch = np.array([targets((f % n) / n, hy[f])[s][1] for f in range(n + 1)])
        end = mx.qmul(mx.q_euler(pitch, 0 * pitch, 0 * pitch), skel.frame[chains[s][2]])
        pole = FWD + np.array([0.12 if s == "R" else -0.12, 0, 0])
        apply_ik(clip, chains[s], tg, 1.0, pole, end)
    clip.rot[-1], clip.pos[-1] = clip.rot[0], clip.pos[0]
    clip.mark(0.0, "Footstep", "R").mark(T / 2, "Footstep", "L")
    clip.meta["contacts"] = {skel.names[chains[s][2]]: [((-phase_of[s]) % 1.0) * T, ((-phase_of[s]) % 1.0 + duty) * T] for s in chains}
    clip.meta.update({"kind": kind, "speed": float(speed), "stride": float(speed * T), "duty": duty, "priority": "Movement"})
    return clip


def walk(skel: Skeleton, speed: float | None = None, **kw) -> Clip:
    return locomotion(skel, speed or 1.7 * leg_len(skel) / time_scale(skel), "walk", **kw)


def run(skel: Skeleton, speed: float | None = None, **kw) -> Clip:
    return locomotion(skel, speed or 9.4 * leg_len(skel) / time_scale(skel), "run", **kw)


def quadruped_gait(skel: Skeleton, speed: float | None = None, kind: str = "walk", fps: float = 30.0, name: str | None = None) -> Clip:
    """네 발 걷기(walk: 한 발씩) 또는 속보(trot: 대각선 두 발씩) 한 주기."""
    back = {s: ik.limb(skel, "leg", s) for s in ("L", "R")}
    front = {s: ik.limb(skel, "front_leg", s) for s in ("L", "R")}
    L = float(np.linalg.norm(skel.neutral_pos[back["R"][1]] - skel.neutral_pos[back["R"][0]]) + np.linalg.norm(skel.neutral_pos[back["R"][2]] - skel.neutral_pos[back["R"][1]]))
    trot = kind == "trot"
    speed = speed or (4.0 if trot else 1.8) * L
    duty = 0.5 if trot else 0.68
    T = 0.8 * L / (speed * duty)
    n = max(8, int(round(T * fps)))
    n += (4 - n % 4) % 4
    T = n / fps
    stance = speed * duty * T
    lift = (0.2 if trot else 0.13) * L
    offs = {("B", "L"): 0.0, ("F", "L"): 0.5 if trot else 0.25, ("B", "R"): 0.5, ("F", "R"): 0.0 if trot else 0.75}
    drop = 0.0
    while np.hypot(stance / 2, L * 0.999 - drop + 0) > 0.985 * L and drop < L:
        drop += 0.01 * L
    drop += 0.04 * L
    rot = np.zeros((n + 1, len(skel), 4))
    pos = np.zeros((n + 1, len(skel), 3))
    for f in range(n + 1):
        phi = (f % n) / n
        p = Pose(skel)
        w = 2 * np.pi * phi
        p.hips(dy=-drop + 0.015 * L * np.cos(2 * w), dx=0.02 * L * np.sin(w), y=4 * np.sin(w), z=2.5 * np.sin(w + 0.6))
        p.torso(y=-7 * np.sin(w), z=-2 * np.sin(w + 0.6))
        p.look(x=2.5 * np.cos(2 * w + 0.8), y=3 * np.sin(w))
        rot[f], pos[f] = p.local()
    clip = Clip(skel, mx.q_continuous(rot), pos, None, fps, True, name or f"{skel.name}_{kind}")
    for (fb, s), off in offs.items():
        ch = (back if fb == "B" else front)[s]
        geom = _foot_geom(skel, ch[2])
        base = skel.neutral_pos[ch[2]]
        tg, pit = [], []
        for f in range(n + 1):
            z, y, pitch = _foot_track(((f % n) / n + off) % 1.0, duty, stance, lift, 0.0, geom, 4.0, 18.0)
            tg.append([base[0], y, base[2] - z])
            pit.append(pitch)
        pit = np.array(pit)
        end = mx.qmul(mx.q_euler(pit, 0 * pit, 0 * pit), skel.frame[ch[2]])
        apply_ik(clip, ch, np.array(tg), 1.0, FWD if fb == "B" else -FWD, end)
        clip.mark(((1 - off) % 1.0) * T, "Footstep", fb + s)
        clip.meta.setdefault("contacts", {})[skel.names[ch[2]]] = [((1 - off) % 1.0) * T, ((1 - off) % 1.0 + duty) * T]
    clip.rot[-1], clip.pos[-1] = clip.rot[0], clip.pos[0]
    clip = principles.drag(clip, "tail", 2.2, 0.45)
    clip.meta.update({"kind": kind, "speed": float(speed), "stride": float(speed * T), "duty": duty, "priority": "Movement"})
    return clip


# ---------- 대기 ----------
def idle(skel: Skeleton, fps: float = 30.0, length: float | None = None, hunch: float = 0.0, name: str | None = None) -> Clip:
    """대기(반복): 숨쉬기, 무게 옮기기, 느린 고개 움직임. 발은 고정."""
    ts = time_scale(skel)
    L = leg_len(skel)
    T = length or 4.0 * ts
    n = int(round(T * fps))
    base = _stand(skel, hunch)
    rot = np.zeros((n + 1, len(skel), 4))
    pos = np.zeros((n + 1, len(skel), 3))
    for f in range(n + 1):
        w = 2 * np.pi * (f % n) / n
        p = base.copy()
        p.root = base.root + np.array([0.035 * L * np.sin(w), -0.012 * L * (1 - np.cos(2 * w)) / 2, 0.01 * L * np.sin(w + 1.0)])
        p.add("hips", "C", z=1.6 * np.sin(w), y=1.5 * np.sin(w + 0.5))
        p.torso(z=-1.8 * np.sin(w - 0.3), y=-2.0 * np.sin(w + 0.2), add=True)
        p.look(y=5 * np.sin(w + 2.0), x=1.5 * np.sin(2 * w), z=1.5 * np.sin(w + 0.9), add=True)
        for s, sg in (("L", 1.0), ("R", -1.0)):
            p.add("upper_arm", s, x=2.5 * np.sin(w + 0.8 + sg), z=1.5 * sg * np.sin(w))
            p.add("lower_arm", s, x=3 * np.sin(w + 1.6 + sg))
        p.add("jaw", "C", x=2 + 2 * hunch * (1 - np.cos(2 * w)))
        rot[f], pos[f] = p.local()
    clip = Clip(skel, mx.q_continuous(rot), pos, None, fps, True, name or f"{skel.name}_idle")
    pin_feet(clip)
    clip = principles.secondary_breath(clip, rate_hz=0.5 / ts, chest_deg=1.5 + 2.5 * hunch, scale=0.012 + 0.02 * hunch)
    if skel.roles("tail"):
        tail = skel.roles("tail")
        sem = skel.local_to_sem(clip.rot)
        for k, j in enumerate(tail):
            a = 2 * np.pi * np.arange(n + 1) / n
            sem[:, j] = mx.qmul(mx.q_euler(3 * np.sin(2 * a - 0.7 * k), 9 * np.sin(a - 0.9 * k), 0 * a), sem[:, j])
        clip.rot = mx.q_continuous(skel.sem_to_local(sem))
    clip.rot[-1], clip.pos[-1], clip.scale[-1] = clip.rot[0], clip.pos[0], clip.scale[0]
    clip.meta.update({"kind": "idle", "priority": "Idle"})
    return clip


# ---------- 점프 ----------
def jump(skel: Skeleton, fps: float = 30.0, air_time: float = 0.55, name: str | None = None) -> Clip:
    """점프: 웅크림(예비) → 뻗으며 뜀 → 공중에서 다리 접음 → 착지 눌림 → 일어섬.

    몸을 실제로 띄우는 것은 게임(Humanoid) 쪽이다. 이 동작은 몸 안의 자세만 담는다.
    구간: windup / air / recovery.  마커: Jump(발이 떨어지는 때), Land.
    """
    ts = time_scale(skel)
    L = leg_len(skel)
    stand = _stand(skel)
    crouch = stand.copy().hips(dy=-0.30 * L, dz=0.04 * L).torso(x=-24)
    crouch.look(x=14)
    launch = stand.copy().hips(dy=0.0).torso(x=6)
    launch.look(x=-6)
    tuck = stand.copy().hips(dy=0.0).torso(x=-8)
    fall = stand.copy().hips(dy=0.0).torso(x=-4)
    land = stand.copy().hips(dy=-0.24 * L, dz=0.02 * L).torso(x=-20)
    land.look(x=10)
    for s in ("L", "R"):
        o = 1.0 if s == "R" else 0.88  # 좌우를 조금 다르게
        crouch.set("upper_arm", s, x=-48 * o, z=12).set("lower_arm", s, x=25 / o)
        launch.set("upper_arm", s, x=128 * o, z=14 / o).set("lower_arm", s, x=20 / o).set("foot", s, x=-40)
        tuck.set("upper_arm", s, x=95, z=28).set("lower_arm", s, x=40)
        tuck.set("upper_leg", s, x=42 if s == "R" else 26).set("lower_leg", s, x=-70 if s == "R" else -48).set("foot", s, x=-15)
        fall.set("upper_arm", s, x=40, z=50).set("lower_arm", s, x=25)
        fall.set("upper_leg", s, x=14 if s == "R" else 6).set("lower_leg", s, x=-16).set("foot", s, x=-25)
        land.set("upper_arm", s, x=30, z=24).set("lower_arm", s, x=35)
    t_c, t_l = 0.20 * ts, 0.34 * ts
    t_land = t_l + air_time * ts
    kc = KeyClip(skel, name or f"{skel.name}_jump")
    kc.key(0, stand, name="stand")
    kc.key(t_c, crouch, "outCubic", "crouch")
    kc.key(t_l, launch, "inQuad", "launch")
    kc.key(t_l + air_time * ts * 0.45, tuck, "outSine", "tuck")
    kc.key(t_land - 0.03 * ts, fall, "inOutSine", "fall")
    kc.key(t_land + 0.09 * ts, land, "outCubic", "land")
    kc.key(t_land + 0.42 * ts, stand, "inOutCubic", "end")
    clip = kc.sample(fps)
    air = (clip.times > t_l) & (clip.times < t_land)
    w = np.where(air, 0.0, 1.0)
    w = np.convolve(np.pad(w, 1, mode="edge"), np.ones(3) / 3, mode="valid")
    pin_feet(clip, w)
    clip = game.keep_above_ground(clip)  # 발끝으로 밀 때 발끝이 땅을 뚫지 않게
    clip = principles.follow_through(clip, ["head"], 4.0 / ts, 0.6)
    amt = _keyed([0, t_c, t_l, t_l + 0.1 * ts, t_land, t_land + 0.09 * ts, clip.length], [1, 0.9, 1.12, 1.03, 1.04, 0.86, 1.0], clip.times)
    clip = principles.squash_stretch(clip, skel.roles("chest"), amt)
    clip.phases = [game.Phase("windup", 0, t_l), game.Phase("air", t_l, t_land), game.Phase("recovery", t_land, clip.length)]
    clip.mark(t_l, "Jump").mark(t_land, "Land")
    clip.meta.update({"kind": "jump", "action": True, "main": [skel.names[skel.role("upper_arm", "R")]], "priority": "Action"})
    return clip


# ---------- 피격·사망 ----------
def hit(skel: Skeleton, fps: float = 30.0, direction: float = 0.0, strength: float = 1.0, name: str | None = None) -> Clip:
    """피격: 2프레임 만에 뒤로 젖혀지고 천천히 돌아온다. direction(도)은 맞은 쪽(0 = 앞에서 맞음, 90 = 왼쪽에서)."""
    ts = time_scale(skel)
    L = leg_len(skel)
    k = strength
    tw = np.sin(np.radians(direction))
    stand = _stand(skel)
    rec = stand.copy().hips(dy=-0.06 * L * k, dz=0.10 * L * k, dx=0.08 * L * k * tw).torso(x=20 * k, y=-14 * k * (tw if abs(tw) > 0.1 else 0.6), z=10 * k * tw)
    rec.look(x=-16 * k, y=8 * k)
    rec.set("jaw", "C", x=14)
    back = stand.copy().hips(dy=-0.03 * L * k, dz=-0.015 * L).torso(x=-7 * k, y=3 * k)
    for s in ("L", "R"):
        rec.set("upper_arm", s, x=30 * k, z=24 * k).set("lower_arm", s, x=35 * k)
        back.set("upper_arm", s, x=6, z=9).set("lower_arm", s, x=16)
    kc = KeyClip(skel, name or f"{skel.name}_hit")
    kc.key(0, stand).key(0.067 * ts, rec, "outQuart", "recoil").key(0.25 * ts, back, "inOutSine", "settle").key(0.5 * ts, stand, "inOutSine")
    clip = kc.sample(fps)
    pin_feet(clip)
    clip = principles.follow_through(clip, ["head", "upper_arm", "lower_arm", "tail"], 5.0 / ts, 0.4)
    clip = principles.squash_stretch(clip, skel.roles("chest"), _keyed([0, 0.067 * ts, 0.25 * ts, 0.5 * ts], [1, 0.93, 1.03, 1], clip.times))
    clip.mark(0.0, "Hit")
    clip.meta.update({"kind": "hit", "reaction": True, "priority": "Action"})
    return clip


def death(skel: Skeleton, fps: float = 30.0, forward: bool = False, name: str | None = None) -> Clip:
    """사망: 휘청 → 무릎이 꺾임 → 쓰러짐 → 바닥에 닿아 한 번 튐 → 멈춤. forward=True 면 앞으로 쓰러진다(큰 괴물)."""
    ts = time_scale(skel)
    L = leg_len(skel)
    hips = skel.role("hips")
    H = skel.neutral_pos[hips][1]
    hb = skel.joints[hips].box
    thick = (hb["size"][2] / 2 + abs(hb["center"][2])) if hb else 0.15 * H
    cb = [skel.joints[i].box for i in skel.roles("chest")]
    if cb and cb[0]:
        thick = max(thick, cb[0]["size"][2] / 2 + abs(cb[0]["center"][2]))
    for i in skel.roles("head"):
        if skel.joints[i].box and not forward:
            thick = max(thick, skel.joints[i].box["size"][2] / 2)
    sg = -1.0 if forward else 1.0  # 몸통 회전 방향: +x 가 뒤로 젖힘
    stand = _stand(skel)
    rec = stand.copy().hips(dy=-0.05 * L, dz=0.12 * L * sg).torso(x=22 * sg, y=-12)
    rec.look(x=-18 * sg, y=10)
    buckle = stand.copy().hips(dy=-0.42 * L, dz=0.10 * L * sg, x=10 * sg).torso(x=-14 * sg + 6, y=8)
    buckle.look(x=20)
    fall = stand.copy().hips(dy=-(H - thick) * 0.72, dz=0.55 * H * sg, x=68 * sg).torso(x=4 * sg)
    fall.look(x=18 * sg)
    lie = stand.copy().hips(dy=-(H - thick), dz=0.72 * H * sg, x=90 * sg, y=6).torso(x=2 * sg)
    lie.look(x=-6 * sg, y=24)
    bounce = lie.copy()
    bounce.root = lie.root + np.array([0, 0.07 * L, 0])
    bounce.set("hips", "C", x=85 * sg, y=6)
    for s in ("L", "R"):
        o = 1.0 if s == "R" else 0.7
        rec.set("upper_arm", s, x=30, z=26).set("lower_arm", s, x=30)
        buckle.set("upper_arm", s, x=12, z=20).set("lower_arm", s, x=40)
        buckle.set("upper_leg", s, x=58 * o).set("lower_leg", s, x=-100 * o).set("foot", s, x=20)
        if forward:
            fall.set("upper_arm", s, x=70, z=30).set("lower_arm", s, x=50)
            fall.set("upper_leg", s, x=40).set("lower_leg", s, x=-95)
            lie.set("upper_arm", s, x=176, z=20 + 14 * o).set("lower_arm", s, x=12)
            lie.set("upper_leg", s, x=4, z=10).set("lower_leg", s, x=-12 * o).set("foot", s, x=-40)
        else:
            fall.set("upper_arm", s, x=95, z=40).set("lower_arm", s, x=30)
            fall.set("upper_leg", s, x=48 * o).set("lower_leg", s, x=-50 * o)
            lie.set("upper_arm", s, x=20, z=62 * o).set("lower_arm", s, x=24)
            lie.set("upper_leg", s, x=8 * o, z=12).set("lower_leg", s, x=-10 * o).set("foot", s, x=-25)
        bounce.q[skel.roles("upper_arm", s)] = lie.q[skel.roles("upper_arm", s)]
        for r in ("lower_arm", "upper_leg", "lower_leg", "foot"):
            bounce.q[skel.roles(r, s)] = lie.q[skel.roles(r, s)]
    lie.set("jaw", "C", x=25)
    if forward:  # 엎어지면 꼬리가 하늘을 보게 되므로 바닥 쪽으로 늘어뜨린다
        fall.set("tail", x=45)
        lie.set("tail", x=84)
        bounce.set("tail", x=84)
    kc = KeyClip(skel, name or f"{skel.name}_death")
    kc.key(0, stand)
    kc.key(0.10 * ts, rec, "outQuart", "recoil")
    kc.key(0.45 * ts, buckle, "inOutSine", "buckle")
    kc.key(0.86 * ts, lie, "inQuad", "impact")
    kc.key(0.96 * ts, bounce, "outQuad", "bounce")
    kc.key(1.08 * ts, lie, "inQuad", "rest")
    kc.key(1.5 * ts, lie, "linear", "end")
    clip = kc.sample(fps)
    pin_feet(clip, _ramp(clip, 0.36 * ts, 0.52 * ts, rising=False))
    clip = principles.follow_through(clip, ["head", "hand", "tail", "jaw"], 3.5 / ts, 0.45)
    clip = game.keep_above_ground(clip)
    clip.mark(0.0, "Death").mark(0.86 * ts, "Impact", "body")
    clip.meta.update({"kind": "death", "reaction": True, "priority": "Override", "hold_last": True})
    return clip


# ---------- 공격 ----------
def melee(skel: Skeleton, fps: float = 30.0, weight: float = 1.0, name: str | None = None) -> Clip:
    """근접 공격(오른손 가로 베기). 준비 자세와 베는 자세만 정하고, 예비 동작은 anticipation 연산자가 만든다.

    weight(무게 등급 0~3)가 클수록 준비가 길다. 구간: windup / active / recovery.  마커: ActiveStart, ActiveEnd, Cancel, Swing.
    """
    ts = time_scale(skel)
    L = leg_len(skel)
    ready = _stand(skel).hips(dy=-0.06 * L).torso(x=-6, y=-8)
    ready.set("upper_arm", "R", x=25, z=22).set("lower_arm", "R", x=70).set("upper_arm", "L", x=20, z=8).set("lower_arm", "L", x=60)
    strike = _stand(skel).hips(dy=-0.12 * L, dz=-0.10 * L, y=14).torso(x=-12, y=40)
    strike.look(y=-36)
    strike.set("upper_arm", "R", x=84, z=-28).set("lower_arm", "R", x=12).set("hand", "R", z=-20)
    strike.set("upper_arm", "L", x=-30, z=22).set("lower_arm", "L", x=50)
    over = principles.blend_pose(ready, strike, 1.15)
    stand = _stand(skel)
    t_w = (0.12 + 0.10 * weight) * ts
    t_a = (0.07 + 0.015 * weight) * ts
    kc = KeyClip(skel, name or f"{skel.name}_melee")
    kc.key(0, stand).key(0.08 * ts, ready, "outCubic", "ready")
    kc.key(0.08 * ts + t_a, strike, "inCubic", "strike")
    kc.key(0.08 * ts + t_a + 0.10 * ts, over, "outCubic", "follow")
    kc.key(0.08 * ts + t_a + (0.38 + 0.08 * weight) * ts, stand, "inOutCubic", "end")
    kc = principles.anticipation(kc, "ready", amount=0.55, duration=t_w, ease="outCubic")
    t0 = kc.keys[kc.find("anticipation")].t
    t1 = kc.keys[kc.find("strike")].t
    clip = kc.sample(fps)
    pin_feet(clip)
    clip = principles.follow_through(clip, ["head"], 5.0 / ts, 0.55)
    clip = principles.follow_through(clip, [skel.role("hand", "R")], 7.0 / ts, 0.5)
    game.mark_phases(clip, t0, t1)
    clip.mark(t0, "Swing")
    clip.meta.update({"kind": "melee", "action": True, "main": [skel.names[skel.role("upper_arm", "R")]], "effector": skel.names[skel.role("hand", "R")], "priority": "Action"})
    return clip


def bow_shot(skel: Skeleton, fps: float = 30.0, hold: float = 0.12, name: str | None = None) -> Clip:
    """활쏘기: 몸을 옆으로 틀고 왼팔을 뻗음 → 오른손으로 시위를 당김(예비) → 놓음 → 여운 → 내림.

    팔은 IK 로 푼다(왼손은 겨누는 쪽으로, 오른손은 턱 옆까지). 마커: Nock, DrawStart, FullDraw, Release.
    """
    ts = time_scale(skel)
    L = leg_len(skel)
    stand = _stand(skel)
    aim = stand.copy().hips(dy=-0.05 * L, y=-34).torso(x=2, y=-40, z=-2)
    aim.look(y=66, x=2)
    drawn = aim.copy().torso(x=6, y=-46, z=-3)
    drawn.look(y=72, x=2)
    released = aim.copy().torso(x=1, y=-36)
    released.look(y=62)
    t_raise, t_draw = 0.26 * ts, 0.42 * ts
    t_full = t_raise + t_draw
    t_rel = t_full + hold * ts
    t_ft = t_rel + 0.07 * ts
    t_end = t_ft + 0.62 * ts
    kc = KeyClip(skel, name or f"{skel.name}_bow_shot")
    kc.key(0, stand).key(t_raise, aim, "inOutCubic", "aim").key(t_full, drawn, "outCubic", "drawn").key(t_rel, drawn, "linear", "hold")
    kc.key(t_ft, released, "outQuart", "release").key(t_ft + 0.14 * ts, released, "linear").key(t_end, stand, "inOutCubic", "end")
    clip = kc.sample(fps)
    pin_feet(clip)

    wpos, wrot = clip.fk()
    la, ra = ik.limb(skel, "arm", "L"), ik.limb(skel, "arm", "R")
    arm = float(np.linalg.norm(skel.neutral_pos[la[1]] - skel.neutral_pos[la[0]]) + np.linalg.norm(skel.neutral_pos[la[2]] - skel.neutral_pos[la[1]]))
    head = skel.roles("head")[-1]
    t = clip.times
    sh_l = wpos[:, la[0]]
    bow = sh_l + FWD * arm * 0.96 + np.array([0, 0.02 * L, 0])  # 활 든 손
    recoil = _keyed([0, t_rel, t_ft, t_ft + 0.2 * ts, t_end], [0, 0, 1, 0.3, 0], t, "outCubic")
    bow = bow + recoil[:, None] * np.array([0.03, -0.10, -0.04]) * arm
    anchor = wpos[:, head] + np.array([0.16, 0.22, 0.10]) * arm  # 턱 옆(오른쪽 뒤)
    nock = bow - FWD * arm * 0.28
    to = nock - wpos[:, ra[0]]  # 오른손이 닿는 데까지만 뻗는다(몸을 틀면 시위까지 팔이 모자란다)
    dist = np.linalg.norm(to, axis=1, keepdims=True)
    nock = wpos[:, ra[0]] + to / dist * np.minimum(dist, 0.9 * arm)
    behind = anchor - FWD * arm * 0.32 + np.array([0.10, 0.02, 0]) * arm
    u_draw = _keyed([0, t_raise, t_full, t_rel], [0, 0, 1, 1], t, ["linear", "linear", "outCubic", "linear"])
    u_rel = _keyed([0, t_rel, t_ft, t_end], [0, 0, 1, 1], t, ["linear", "linear", "outQuart", "linear"])
    rh = nock + (anchor - nock) * u_draw[:, None] + (behind - anchor) * u_rel[:, None]
    rh = rh + (np.sin(t * 2 * np.pi * 9)[:, None] * 0.006 * arm * ((t > t_full) & (t < t_rel))[:, None])  # 겨눌 때의 잔떨림
    # 시작과 끝에서는 손 목표가 "팔을 내린 자리"에서 출발하고 돌아온다. 그래야 IK 와 원래 자세 사이가 튀지 않는다.
    a = _keyed([0, t_raise, t_ft + 0.14 * ts, t_end - 0.06 * ts], [0, 1, 1, 0], t, "inOutCubic")[:, None]
    w = _keyed([0, 0.08 * ts, t_end - 0.1 * ts, t_end], [0, 1, 1, 0], t, "inOutSine")
    bow = wpos[:, la[2]] + (bow - wpos[:, la[2]]) * a
    rh = wpos[:, ra[2]] + (rh - wpos[:, ra[2]]) * a
    # 내릴 때 손이 어깨 바로 옆을 지나면 팔꿈치가 뒤집힌다. 바깥-앞쪽으로 부푼 호를 그리며 내린다(호의 원칙).
    rh = rh + (np.sin(np.pi * (1 - a)) * (t[:, None] > t_ft)) * np.array([0.55, 0.0, -0.45]) * arm
    apply_ik(clip, la, bow, w, np.array([-0.2, -0.4, 1.0]) * (1 - a) + np.array([-0.5, -1.0, 0.1]) * a, seed=True)
    apply_ik(clip, ra, rh, w, np.array([0.3, -0.3, 1.0]) * (1 - a) + np.array([0.6, 0.05, 1.0]) * a, seed=True)
    clip = principles.follow_through(clip, ["head"], 5.0 / ts, 0.6)
    clip.phases = [game.Phase("windup", 0, t_rel), game.Phase("active", t_rel, t_ft), game.Phase("recovery", t_ft, clip.length)]
    clip.mark(t_raise * 0.9, "Nock").mark(t_raise, "DrawStart").mark(t_full, "FullDraw").mark(t_rel, "Release")
    clip.mark(t_ft + (clip.length - t_ft) * 0.4, "Cancel")
    clip.meta.update({"kind": "ranged", "action": True, "main": [skel.names[ra[0]]], "effector": skel.names[ra[2]], "anticipation_by_design": True, "priority": "Action"})
    return clip


def slam(skel: Skeleton, fps: float = 30.0, telegraph: float = 0.7, name: str | None = None) -> Clip:
    """보스 내려찍기: 두 주먹을 머리 위로 천천히 들고(예고) → 잠깐 멈춤 → 빠르게 내리침 → 히트스톱 → 긴 회복.

    telegraph(초)는 플레이어가 피할 틈이다(0.5~1.0 권장). 마커: ActiveStart, Impact, ActiveEnd, Cancel.
    """
    ts = time_scale(skel)
    L = leg_len(skel)
    stand = _stand(skel, 1.0)
    up = stand.copy().hips(dy=0.02 * L, dz=0.10 * L).torso(x=26)
    up.look(x=-10)
    up.set("jaw", "C", x=22)
    down = stand.copy().hips(dy=-0.34 * L, dz=-0.16 * L, x=-10).torso(x=-52)
    down.look(x=38)
    down.set("jaw", "C", x=6)
    for s in ("L", "R"):
        o = 1.0 if s == "R" else 0.94  # 좌우를 조금 다르게(쌍둥이 자세 피하기)
        up.set("upper_arm", s, x=165 * o, z=16 + 60 * (1 - o)).set("lower_arm", s, x=38 + 100 * (1 - o)).set("hand", s, x=20)
        down.set("upper_arm", s, x=58 * o, z=4 + 80 * (1 - o)).set("lower_arm", s, x=8 + 120 * (1 - o)).set("hand", s, x=-10)
    settle = principles.blend_pose(down, stand, 0.25)
    t_up = telegraph * 0.8
    t_hold = telegraph
    t_hit = t_hold + 0.11 * ts
    kc = KeyClip(skel, name or f"{skel.name}_slam")
    kc.key(0, stand).key(t_up, up, "inOutCubic", "raise").key(t_hold, principles.blend_pose(stand, up, 1.06), "outSine", "top")
    kc.key(t_hit, down, "inQuart", "impact").key(t_hit + 0.30 * ts, settle, "outCubic", "settle").key(t_hit + 1.0 * ts, stand, "inOutSine", "end")
    kc = principles.anticipation(kc, 0, amount=0.12, duration=0.16 * ts, ease="outSine")
    shift = 0.16 * ts
    t_hold, t_hit = t_hold + shift, t_hit + shift
    clip = kc.sample(fps)
    clip = principles.overlap(clip, ["lower_arm", "hand"], delay=0.03 * ts)
    pin_feet(clip)
    # 주먹이 바닥을 치도록 팔을 IK 로 맞춘다(내려친 뒤 잠시 동안)
    wpos, _ = clip.fk()
    w = _keyed([0, t_hit - 0.05 * ts, t_hit, t_hit + 0.22 * ts, t_hit + 0.6 * ts], [0, 0, 1, 1, 0], clip.times, "inOutSine")
    for s in ("L", "R"):
        ch = ik.limb(skel, "arm", s)
        fb = skel.joints[ch[2]].box
        fist_h = (fb["size"][1] - 0.0) if fb else 0.2 * L
        f_hit = clip.frame_of(t_hit)
        tg = wpos[f_hit, ch[2]].copy()
        tg[1] = fist_h * 0.92
        pole = np.array([-0.6 if s == "L" else 0.6, 0.2, 1.0])
        before = (clip.rot.copy(), clip.pos.copy())
        for _ in range(3):  # 주먹 상자가 땅을 뚫으면 목표를 그만큼 올려 다시 푼다
            clip.rot, clip.pos = before[0].copy(), before[1].copy()
            apply_ik(clip, ch, tg, w, pole)
            if not fb:
                break
            k = skel.box_joints().index(ch[2])
            low = skel.box_corners(clip.rot, clip.pos)[w > 0.5, k, :, 1].min()
            if low > -0.02:
                break
            tg[1] -= low
        lift_limb_above_ground(clip, ch, pole)
    clip = principles.follow_through(clip, ["head", "jaw"], 3.0 / ts, 0.5)
    clip = principles.drag(clip, "tail", 1.6 / ts, 0.4)
    amt = _keyed([0, t_hit - 0.02, t_hit, t_hit + 0.2 * ts, t_hit + 0.5 * ts], [1, 1.08, 0.72, 1.05, 1.0], clip.times, "outCubic")
    clip = principles.squash_stretch(clip, skel.roles("hand"), amt)
    clip = principles.squash_stretch(clip, skel.roles("chest"), 1 + (amt - 1) * 0.3)
    game.mark_phases(clip, t_hold, t_hit + 0.06 * ts)
    clip.mark(t_hit, "Impact", "ground")
    clip = game.hitstop(clip, t_hit, frames=4)
    clip.meta.update({"kind": "slam", "action": True, "enemy": True, "main": [skel.names[skel.role("upper_arm", "R")]], "effector": skel.names[skel.role("hand", "R")], "priority": "Action"})
    return clip


def roar(skel: Skeleton, fps: float = 30.0, sustain: float = 0.9, name: str | None = None) -> Clip:
    """포효: 숨을 들이쉬며 움츠림(예비) → 가슴을 내밀고 턱을 벌려 울부짖음(떨림) → 가라앉음. 마커: RoarStart, RoarEnd."""
    ts = time_scale(skel)
    L = leg_len(skel)
    hunch = 1.0 if skel.roles("tail") else 0.3
    stand = _stand(skel, hunch)
    out = stand.copy().hips(dy=-0.10 * L, dz=-0.10 * L, x=-6).torso(x=14)
    out.look(x=-14)
    out.set("jaw", "C", x=36)
    for s in ("L", "R"):
        o = 1.0 if s == "R" else 0.85
        out.set("upper_arm", s, x=-34 * o, z=52 + 40 * (1 - o)).set("lower_arm", s, x=46 * o).set("hand", s, x=-25)
    kc = KeyClip(skel, name or f"{skel.name}_roar")
    kc.key(0, stand, name="start").key(0.16 * ts, out, "outBack", "roar").key(0.16 * ts + sustain * ts, out, "linear", "sustain").key(0.16 * ts + sustain * ts + 0.5 * ts, stand, "inOutSine", "end")
    kc = principles.anticipation(kc, "start", amount=0.45, duration=0.42 * ts, ease="inOutSine", hold=0.05 * ts)
    t0 = kc.keys[kc.find("roar")].t
    t1 = kc.keys[kc.find("sustain")].t
    clip = kc.sample(fps)
    pin_feet(clip)
    # 울부짖는 동안 머리·가슴·턱이 떤다(여러 사인을 더한 고정된 떨림)
    t = clip.times
    env = _keyed([0, t0 - 0.02, t0 + 0.08 * ts, t1, t1 + 0.2 * ts], [0, 0, 1, 0.8, 0], t, "inOutSine")
    sem = skel.local_to_sem(clip.rot)
    for role, amp, f0 in (("head", 3.2, 13.0), ("chest", 1.4, 11.0), ("jaw", 4.5, 17.0), ("upper_arm", 2.0, 9.0)):
        for k, j in enumerate(skel.roles(role)):
            a = amp * env * np.sin(2 * np.pi * f0 / ts * t + 1.7 * k)
            b = amp * 0.6 * env * np.sin(2 * np.pi * f0 * 1.31 / ts * t + 0.6 + k)
            sem[:, j] = mx.qmul(mx.q_euler(a, b, 0 * a), sem[:, j])
    clip.rot = mx.q_continuous(skel.sem_to_local(sem))
    if skel.roles("tail"):
        clip = principles.drag(clip, "tail", 1.6 / ts, 0.4)
    clip = principles.squash_stretch(clip, skel.roles("chest"), _keyed([0, t0 - 0.05 * ts, t0 + 0.1 * ts, t1, clip.length], [1, 0.93, 1.1, 1.06, 1], t, "inOutSine"))
    clip.phases = [game.Phase("windup", 0, t0), game.Phase("active", t0, t1), game.Phase("recovery", t1, clip.length)]
    clip.mark(t0, "RoarStart").mark(t1, "RoarEnd")
    clip.meta.update({"kind": "roar", "action": True, "enemy": True, "main": [skel.names[(skel.roles("chest") or [0])[0]]], "priority": "Action"})
    return clip


# ---------- 소품 ----------
def prop_swing(skel: Skeleton, joint: str | None = None, angle: float = 95.0, axis: str = "y", duration: float = 0.6, fps: float = 30.0, name: str | None = None) -> Clip:
    """문·레버·뚜껑: 살짝 반대로 움직였다가(예비) 열리고, 조금 넘쳤다가 멈춘다(outBack)."""
    j = joint or skel.names[skel.roles("prop")[0]]
    a = Pose(skel)
    b = Pose(skel).set(j, **{axis: angle})
    kc = KeyClip(skel, name or f"{skel.name}_open")
    kc.key(0, a, name="closed").key(duration, b, "outBack", "open").key(duration + 0.1, b, "linear")
    kc = principles.anticipation(kc, "closed", amount=0.04, duration=0.1, ease="outSine")
    clip = kc.sample(fps)
    clip.mark(0.1, "Open").mark(0.1 + duration * 0.8, "Opened")
    clip.meta.update({"kind": "prop", "action": True, "main": [j], "priority": "Action", "hold_last": True})
    return clip


GENERATORS = {
    "idle": idle,
    "walk": walk,
    "run": run,
    "jump": jump,
    "hit": hit,
    "death": death,
    "melee": melee,
    "bow_shot": bow_shot,
    "slam": slam,
    "roar": roar,
    "quadruped_walk": lambda sk, **kw: quadruped_gait(sk, kind="walk", **kw),
    "quadruped_trot": lambda sk, **kw: quadruped_gait(sk, kind="trot", **kw),
    "prop_open": prop_swing,
}
