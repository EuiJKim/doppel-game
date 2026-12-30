"""곡선: 이징 모음, 큐빅 베지어, 에르미트, squad, 스프링.

EASINGS 의 순서(번호)는 런타임(roblox-runtime-anim/src/Easing.luau)과 같아야 한다.
구운 자료는 이징을 번호로 적는다.
"""
from __future__ import annotations

import math

import numpy as np

from rig import mathx as mx

_C1 = 1.70158
_C2 = _C1 * 1.525
_C3 = _C1 + 1.0


def _out_bounce(t):
    n1, d1 = 7.5625, 2.75
    if t < 1 / d1:
        return n1 * t * t
    if t < 2 / d1:
        t -= 1.5 / d1
        return n1 * t * t + 0.75
    if t < 2.5 / d1:
        t -= 2.25 / d1
        return n1 * t * t + 0.9375
    t -= 2.625 / d1
    return n1 * t * t + 0.984375


def _in_out(p):
    return lambda t: (2 ** (p - 1)) * t**p if t < 0.5 else 1 - ((-2 * t + 2) ** p) / 2


EASINGS = [
    ("linear", lambda t: t),
    ("inQuad", lambda t: t * t),
    ("outQuad", lambda t: 1 - (1 - t) * (1 - t)),
    ("inOutQuad", _in_out(2)),
    ("inCubic", lambda t: t**3),
    ("outCubic", lambda t: 1 - (1 - t) ** 3),
    ("inOutCubic", _in_out(3)),
    ("inQuart", lambda t: t**4),
    ("outQuart", lambda t: 1 - (1 - t) ** 4),
    ("inOutQuart", _in_out(4)),
    ("inSine", lambda t: 1 - math.cos(t * math.pi / 2)),
    ("outSine", lambda t: math.sin(t * math.pi / 2)),
    ("inOutSine", lambda t: -(math.cos(math.pi * t) - 1) / 2),
    ("inExpo", lambda t: 0.0 if t <= 0 else 2 ** (10 * t - 10)),
    ("outExpo", lambda t: 1.0 if t >= 1 else 1 - 2 ** (-10 * t)),
    ("inOutExpo", lambda t: 0.0 if t <= 0 else 1.0 if t >= 1 else (2 ** (20 * t - 10)) / 2 if t < 0.5 else (2 - 2 ** (-20 * t + 10)) / 2),
    ("inBack", lambda t: _C3 * t**3 - _C1 * t * t),
    ("outBack", lambda t: 1 + _C3 * (t - 1) ** 3 + _C1 * (t - 1) ** 2),
    ("inOutBack", lambda t: ((2 * t) ** 2 * ((_C2 + 1) * 2 * t - _C2)) / 2 if t < 0.5 else ((2 * t - 2) ** 2 * ((_C2 + 1) * (t * 2 - 2) + _C2) + 2) / 2),
    ("outElastic", lambda t: 0.0 if t <= 0 else 1.0 if t >= 1 else 2 ** (-10 * t) * math.sin((t * 10 - 0.75) * (2 * math.pi / 3)) + 1),
    ("outBounce", _out_bounce),
    ("hold", lambda t: 1.0 if t >= 1 else 0.0),
    ("smoothstep", lambda t: t * t * (3 - 2 * t)),
    ("smootherstep", lambda t: t * t * t * (t * (t * 6 - 15) + 10)),
    ("inQuint", lambda t: t**5),
    ("outQuint", lambda t: 1 - (1 - t) ** 5),
    ("inOutQuint", _in_out(5)),
]
EASE_ID = {name: i for i, (name, _) in enumerate(EASINGS)}
EASE_FN = {name: fn for name, fn in EASINGS}


def ease(name_or_id, t: float) -> float:
    """이징 값. t 는 0~1 로 자른다."""
    t = 0.0 if t < 0 else 1.0 if t > 1 else float(t)
    fn = EASINGS[name_or_id][1] if isinstance(name_or_id, int) else EASE_FN[name_or_id]
    return float(fn(t))


def ease_array(name, t):
    return np.array([ease(name, x) for x in np.atleast_1d(t)])


def cubic_bezier(x1, y1, x2, y2):
    """CSS 식 큐빅 베지어 이징 함수를 만든다(끝점은 (0,0), (1,1))."""

    def bx(s):
        return 3 * (1 - s) ** 2 * s * x1 + 3 * (1 - s) * s * s * x2 + s**3

    def by(s):
        return 3 * (1 - s) ** 2 * s * y1 + 3 * (1 - s) * s * s * y2 + s**3

    def f(t):
        t = min(1.0, max(0.0, t))
        lo, hi = 0.0, 1.0
        for _ in range(40):  # x 가 단조 증가이므로 이분법으로 푼다
            mid = (lo + hi) / 2
            if bx(mid) < t:
                lo = mid
            else:
                hi = mid
        return by((lo + hi) / 2)

    return f


def bezier_point(p0, p1, p2, p3, t):
    """큐빅 베지어 곡선 위의 점."""
    p0, p1, p2, p3 = (np.asarray(p, dtype=float) for p in (p0, p1, p2, p3))
    u = 1 - t
    return u**3 * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t**3 * p3


def hermite(p0, m0, p1, m1, t):
    """큐빅 에르미트. m0, m1 은 구간 길이를 1 로 본 접선."""
    p0, m0, p1, m1 = (np.asarray(p, dtype=float) for p in (p0, m0, p1, m1))
    t2, t3 = t * t, t * t * t
    return (2 * t3 - 3 * t2 + 1) * p0 + (t3 - 2 * t2 + t) * m0 + (-2 * t3 + 3 * t2) * p1 + (t3 - t2) * m1


def catmull_rom(pm, p0, p1, pn, t):
    """네 점을 지나는 매끄러운 곡선의 p0~p1 구간."""
    pm, p0, p1, pn = (np.asarray(p, dtype=float) for p in (pm, p0, p1, pn))
    return hermite(p0, (p1 - pm) / 2, p1, (pn - p0) / 2, t)


def _qlog(q):
    return mx.q_to_rotvec(q) * 0.5


def _qexp(v):
    return mx.q_from_rotvec(np.asarray(v) * 2.0)


def squad_control(qm, q0, qn):
    """squad 의 안쪽 제어 쿼터니언."""
    inv = mx.qconj(q0)
    a = _qlog(mx.qmul(inv, _align(q0, qn)))
    b = _qlog(mx.qmul(inv, _align(q0, qm)))
    return mx.qmul(q0, _qexp(-(a + b) / 4.0))


def _align(ref, q):
    return np.where(np.sum(np.asarray(ref) * np.asarray(q), axis=-1, keepdims=True) < 0, -np.asarray(q), q)


def squad(qm, q0, q1, qn, t):
    """네 회전을 지나는 매끄러운 보간의 q0~q1 구간(구면 큐빅)."""
    q1 = _align(q0, q1)
    qm = _align(q0, qm)
    qn = _align(q1, qn)
    s0, s1 = squad_control(qm, q0, q1), squad_control(q0, q1, qn)
    t = np.asarray(t, dtype=float)
    return mx.q_slerp(mx.q_slerp(q0, q1, t), mx.q_slerp(s0, s1, t), 2 * t * (1 - t))


def spring_step(x, v, goal, freq_hz: float, damping: float, dt: float):
    """감쇠 스프링의 정확한 한 걸음. 런타임 Spring.luau 와 같은 식이다.

    damping = 1 이면 임계 감쇠(넘치지 않고 가장 빨리 멈춤), 1 보다 작으면 넘쳤다가 돌아온다.
    """
    w = 2 * math.pi * freq_hz
    y = x - goal
    if damping < 1 - 1e-6:
        wd = w * math.sqrt(1 - damping * damping)
        e = math.exp(-damping * w * dt)
        c, s = math.cos(wd * dt), math.sin(wd * dt)
        nx = goal + e * (y * c + ((v + damping * w * y) / wd) * s)
        nv = e * (v * c - ((damping * w * v + w * w * y) / wd) * s)
    elif damping <= 1 + 1e-6:
        e = math.exp(-w * dt)
        j = v + w * y
        nx = goal + e * (y + j * dt)
        nv = e * (v - j * w * dt)
    else:
        r = math.sqrt(damping * damping - 1)
        r1, r2 = -w * (damping - r), -w * (damping + r)
        c2 = (v - r1 * y) / (r2 - r1)
        c1 = y - c2
        e1, e2 = math.exp(r1 * dt), math.exp(r2 * dt)
        nx = goal + c1 * e1 + c2 * e2
        nv = c1 * r1 * e1 + c2 * r2 * e2
    return nx, nv


def spring_filter(target, fps: float, freq_hz: float, damping: float, loop: bool = False, passes: int = 3):
    """신호(첫 차원이 시간)를 스프링으로 따라가게 한 결과. loop 면 여러 바퀴 돌려 이음매를 맞춘다."""
    target = np.asarray(target, dtype=float)
    n = target.shape[0]
    dt = 1.0 / fps
    x = target[0].copy()
    v = np.zeros_like(x)
    out = np.empty_like(target)
    out[0] = x
    reps = passes if loop else 1
    for rep in range(reps):
        rng = range(1, n) if not loop else range(0, n - 1)
        for i in rng:
            if loop:
                x, v = spring_step(x, v, target[i + 1], freq_hz, damping, dt)
                out[i + 1] = x
            else:
                x, v = spring_step(x, v, target[i], freq_hz, damping, dt)
                out[i] = x
        if loop:
            out[0] = out[n - 1]
    return out
