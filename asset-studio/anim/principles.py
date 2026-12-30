"""디즈니 12원칙을 연산자로.

키프레임 단계(KeyClip 을 받아 새 KeyClip 을 준다)
    anticipation, exaggerate, timing, slow_in_out
표본 단계(Clip 을 받아 새 Clip 을 준다)
    follow_through, overlap, drag, secondary_breath, squash_stretch, arcs, retime
검사용 측정
    arc_ratio, peak_ratio

staging / appeal / solid drawing 은 연산자가 아니라 lint.py 의 검사 규칙이다.
"""
from __future__ import annotations

import warnings

import numpy as np

from rig import mathx as mx

from . import curves
from .clip import Clip, KeyClip, blend_pose


# ---------- 키프레임 단계 ----------
def anticipation(kc: KeyClip, key, amount: float = 0.2, duration: float = 0.15, ease: str = "outCubic", hold: float = 0.0) -> KeyClip:
    """예비 동작: key(번호나 이름)에서 다음 키로 가는 본 동작 앞에, 반대 방향으로 amount 만큼 움직인 키를 끼운다.

    뒤의 키는 duration(+hold) 만큼 밀린다. amount 는 본 동작 크기에 대한 비율(0.1~0.4 권장).
    """
    kc = kc.copy()
    i = kc.find(key) if isinstance(key, str) else int(key)
    a, b = kc.keys[i], kc.keys[i + 1]
    pose = blend_pose(a.pose, b.pose, -amount)
    t0 = a.t
    kc.shift(t0 + 1e-6, duration + hold)
    kc.key(t0 + duration, pose, ease, name="anticipation")
    if hold > 0:
        kc.key(t0 + duration + hold, pose, "linear", name="anticipation_hold")
    return kc


def exaggerate(kc: KeyClip, factor: float = 1.3, ref=None, keys=None) -> KeyClip:
    """과장: 기준 자세(ref, 기본은 첫 키)와의 차이를 factor 배로 늘린다."""
    kc = kc.copy()
    ref = ref or kc.keys[0].pose.copy()
    for i, k in enumerate(kc.keys):
        if keys is None or i in keys or k.name in keys:
            k.pose = blend_pose(ref, k.pose, factor)
    return kc


def timing(kc, weight: float | None = None, size_ratio: float | None = None, factor: float | None = None):
    """타이밍: 무겁거나 클수록 느리게.

    factor 를 직접 주거나, size_ratio(크기 배율)면 √size_ratio 배(진자 주기 ∝ √길이),
    weight(무게 등급 0~3)면 1 + 0.25·weight 배로 시간을 늘린다. KeyClip 과 Clip 둘 다 받는다.
    """
    if factor is None:
        factor = 1.0
        if size_ratio is not None:
            factor *= float(np.sqrt(size_ratio))
        if weight is not None:
            factor *= 1.0 + 0.25 * weight
    if isinstance(kc, Clip):
        return kc.resample(length=kc.length * factor)
    kc = kc.copy()
    for k in kc.keys:
        k.t *= factor
    for m in kc.markers:
        m.t *= factor
    for p in kc.phases:
        p.t0 *= factor
        p.t1 *= factor
    return kc


def slow_in_out(kc: KeyClip, ease: str = "inOutCubic", keys=None) -> KeyClip:
    """슬로 인·아웃: 고른 키(기본은 전부)로 들어오는 구간의 이징을 바꾼다."""
    kc = kc.copy()
    for i, k in enumerate(kc.keys):
        if keys is None or i in keys or k.name in keys:
            k.ease = ease
    return kc


# ---------- 표본 단계 ----------
def _set_world(clip: Clip, j: int, wq, wrot):
    p = clip.skel.parents[j]
    base = np.broadcast_to(clip.skel.rest_rots[j], (clip.n, 4)) if p < 0 else mx.qmul(wrot[:, p], clip.skel.rest_rots[j])
    clip.rot[:, j] = mx.qnorm(mx.qmul(mx.qconj(base), wq))


def _ids(clip: Clip, joints) -> list[int]:
    out = []
    for j in joints:
        if isinstance(j, (int, np.integer)):
            out.append(int(j))
        elif clip.skel.has(j):
            out.append(clip.skel.idx(j))
        else:
            out += clip.skel.roles(j)
    return sorted(set(out))  # 번호 순서 = 부모가 먼저


def follow_through(clip: Clip, joints, freq: float = 3.0, damping: float = 0.45, depth_falloff: float = 0.85) -> Clip:
    """따라가기: 고른 관절의 세계 방향이 스프링처럼 늦게 따라오고 넘쳤다가 돌아온다.

    freq(Hz)가 낮을수록 늦고, damping 이 작을수록 많이 넘친다. 사슬은 끝으로 갈수록 freq 가 depth_falloff 배씩 낮아진다.
    """
    clip = clip.copy()
    ids = _ids(clip, joints)
    for j in ids:
        _, wrot = clip.fk()
        depth = sum(1 for a in clip.skel.chain_to_root(j)[1:] if a in ids)
        tgt = mx.q_continuous(wrot[:, j])
        out = curves.spring_filter(tgt, clip.fps, freq * depth_falloff**depth, damping, clip.loop)
        _set_world(clip, j, mx.qnorm(out), wrot)
    clip.rot = mx.q_continuous(clip.rot)
    if clip.loop:
        clip.rot[-1] = clip.rot[0]
    return clip


def drag(clip: Clip, role: str = "tail", freq: float = 2.0, damping: float = 0.5) -> Clip:
    """끌림: 꼬리·머리카락 같은 사슬이 몸을 따라 흔들린다(follow_through 를 사슬 전체에 건 것)."""
    return follow_through(clip, clip.skel.roles(role), freq, damping, 0.8)


def overlap(clip: Clip, joints, delay: float = 0.04, per_depth: bool = True) -> Clip:
    """겹침: 고른 관절의 동작을 delay 초(사슬 깊이마다 더) 늦춘다. 몸의 부분이 같은 때 멈추지 않게 한다."""
    clip = clip.copy()
    src = clip.copy()
    ids = _ids(clip, joints)
    for j in ids:
        depth = 1 + (sum(1 for a in clip.skel.chain_to_root(j)[1:] if a in ids) if per_depth else 0)
        d = delay * depth
        for f in range(clip.n):
            t = f / clip.fps - d
            if not clip.loop:
                t = max(0.0, t)
            r, p, _ = src.sample_at(t)
            clip.rot[f, j] = r[j]
    clip.rot = mx.q_continuous(clip.rot)
    return clip


def secondary_breath(clip: Clip, rate_hz: float = 0.3, chest_deg: float = 1.5, scale: float = 0.015, shoulders_deg: float = 1.0, chest=None) -> Clip:
    """보조 동작(호흡): 가슴이 살짝 젖혀지고 부풀며 어깨가 오르내린다. 본 동작 위에 더한다.

    반복 클립이면 숨 횟수를 정수로 맞춘다.
    chest: 가슴으로 쓸 관절 이름(하나 또는 목록). 안 주면 역할이 "chest" 인 관절을 쓴다.
    그런 관절이 없으면 경고를 내고 가슴 움직임을 뺀다(어깨·머리는 역할이 있으면 움직인다).
    """
    clip = clip.copy()
    sk = clip.skel
    cycles = rate_hz * clip.length
    if clip.loop:
        cycles = max(1, round(cycles))
    ph = 2 * np.pi * cycles * np.arange(clip.n) / max(clip.n - 1, 1)
    s = (1 - np.cos(ph)) / 2  # 0(내쉼) ~ 1(들이쉼)
    sem = sk.local_to_sem(clip.rot)
    if chest is None:
        chest_ids = sk.roles("chest")
        if not chest_ids:
            warnings.warn(f"secondary_breath: 골격 {sk.name} 에 역할 'chest' 인 관절이 없어 가슴이 움직이지 않는다. chest=\"관절 이름\" 으로 대신 쓸 관절을 준다.", stacklevel=2)
    else:
        names = [chest] if isinstance(chest, str) else list(chest)
        missing = [n for n in names if not sk.has(n)]
        if missing or not names:
            raise ValueError(f"secondary_breath: 골격 {sk.name} 에 없는 관절 {missing}. 있는 관절: {sk.names}")
        chest_ids = [sk.idx(n) for n in names]
    for i in chest_ids:
        sem[:, i] = mx.qmul(mx.q_euler(chest_deg * s, 0 * s, 0 * s), sem[:, i])
        clip.scale[:, i] *= np.stack([1 + scale * s, 1 + scale * 0.3 * s, 1 + scale * 1.5 * s], axis=-1)
    for i in sk.roles("upper_arm"):
        sgn = -1.0 if sk.joints[i].side == "L" else 1.0
        sem[:, i] = mx.qmul(mx.q_euler(0 * s, 0 * s, sgn * shoulders_deg * s), sem[:, i])
    for i in sk.roles("head"):
        sem[:, i] = mx.qmul(mx.q_euler(-chest_deg * 0.7 * s, 0 * s, 0 * s), sem[:, i])
    clip.rot = mx.q_continuous(sk.sem_to_local(sem))
    return clip


def squash_stretch(clip: Clip, joints, amount, axis: str = "y") -> Clip:
    """스쿼시·스트레치: amount(프레임별 배율, 1 보다 크면 늘어남)를 축에 주고 나머지 두 축은 1/√amount 로 줄인다(부피 보존).

    결과는 clip.scale(파트 크기 배율 트랙)에 들어간다. 로블록스에서는 Transform 이 아니라 파트 Size 로 적용한다.
    """
    clip = clip.copy()
    amount = np.broadcast_to(np.asarray(amount, dtype=float), (clip.n,))
    a = "xyz".index(axis)
    s = np.empty((clip.n, 3))
    for k in range(3):
        s[:, k] = amount if k == a else 1.0 / np.sqrt(amount)
    for j in _ids(clip, joints):
        clip.scale[:, j] *= s
    return clip


def squash_from_motion(clip: Clip, joints, gain: float = 0.02, limit: float = 0.25, axis: str = "y") -> Clip:
    """뿌리의 수직 속도로 늘림(빠를수록 늘어남), 급히 멈출 때 눌림을 자동으로 만든다."""
    wpos, _ = clip.fk()
    r = next(i for i, p in enumerate(clip.skel.parents) if p < 0)
    y = wpos[:, r, 1]
    v = np.gradient(y) * clip.fps
    acc = np.gradient(v) * clip.fps
    amt = 1 + np.clip(gain * np.abs(v), 0, limit) - np.clip(gain * 0.05 * np.maximum(acc, 0) * (v < 0.5), 0, limit)
    k = np.ones(5) / 5
    amt = np.convolve(np.pad(amt, 2, mode="edge"), k, mode="valid")
    return squash_stretch(clip, joints, amt, axis)


def arcs(clip: Clip, joint, t0: float, t1: float, height: float, axis=(0.0, 1.0, 0.0)) -> Clip:
    """호: 관절의 Transform 위치가 t0~t1 동안 직선으로 움직일 때, axis 쪽으로 height 만큼 부푼 호로 바꾼다."""
    clip = clip.copy()
    j = _ids(clip, [joint])[0]
    f0, f1 = clip.frame_of(t0), clip.frame_of(t1)
    u = np.linspace(0, 1, f1 - f0 + 1)
    clip.pos[f0 : f1 + 1, j] += np.sin(np.pi * u)[:, None] * height * np.asarray(axis, dtype=float)
    return clip


def arc_path(p0, p1, height: float, up=(0.0, 1.0, 0.0)):
    """IK 목표용: p0→p1 을 height 만큼 부푼 호로 잇는 함수 f(u)."""
    p0, p1, up = np.asarray(p0, float), np.asarray(p1, float), np.asarray(up, float)
    return lambda u: p0 + (p1 - p0) * u + up * height * np.sin(np.pi * u)


def retime(clip: Clip, t0: float, t1: float, ease: str = "inOutCubic") -> Clip:
    """슬로 인·아웃(표본 단계): t0~t1 구간의 시간 흐름을 이징으로 다시 잡는다(길이는 그대로)."""
    out = clip.copy()
    f0, f1 = clip.frame_of(t0), clip.frame_of(t1)
    was_loop, clip.loop = clip.loop, False
    for f in range(f0, f1 + 1):
        u = (f - f0) / max(f1 - f0, 1)
        r, p, s = clip.sample_at(t0 + (t1 - t0) * curves.ease(ease, u))
        out.rot[f], out.pos[f], out.scale[f] = r, p, s
    clip.loop = was_loop
    out.rot = mx.q_continuous(out.rot)
    return out


# ---------- 측정 ----------
def arc_ratio(path) -> float:
    """경로 길이 ÷ 현 길이. 1 이면 직선, 클수록 휜 호."""
    path = np.asarray(path, dtype=float)
    chord = np.linalg.norm(path[-1] - path[0])
    length = np.sum(np.linalg.norm(np.diff(path, axis=0), axis=1))
    return float(length / chord) if chord > 1e-9 else float("inf")


def peak_ratio(speed) -> float:
    """최고 속도 ÷ 평균 속도. 등속이면 1, 슬로 인·아웃이면 1.5~3."""
    speed = np.asarray(speed, dtype=float)
    m = speed.mean()
    return float(speed.max() / m) if m > 1e-9 else 0.0
