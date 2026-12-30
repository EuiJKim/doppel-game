"""쿼터니언·벡터 수학. 쿼터니언은 [x, y, z, w] 순서의 numpy 배열이다.

좌표계는 로블록스와 같다: +Y 위, 캐릭터는 -Z 를 본다, +X 가 캐릭터의 오른쪽.
모든 함수는 앞쪽 차원으로 묶음(batch)을 받는다.
"""
from __future__ import annotations

import numpy as np

EPS = 1e-9


def qid(shape=()):
    q = np.zeros(tuple(np.atleast_1d(shape)) + (4,) if shape != () else (4,), dtype=float)
    q[..., 3] = 1.0
    return q


def qnorm(q):
    q = np.asarray(q, dtype=float)
    n = np.linalg.norm(q, axis=-1, keepdims=True)
    return q / np.maximum(n, EPS)


def qmul(a, b):
    a = np.asarray(a, dtype=float)
    b = np.asarray(b, dtype=float)
    ax, ay, az, aw = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    bx, by, bz, bw = b[..., 0], b[..., 1], b[..., 2], b[..., 3]
    return np.stack(
        [
            aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw,
            aw * bw - ax * bx - ay * by - az * bz,
        ],
        axis=-1,
    )


def qconj(q):
    q = np.asarray(q, dtype=float)
    return q * np.array([-1.0, -1.0, -1.0, 1.0])


def qrot(q, v):
    """벡터 v 를 q 로 돌린다."""
    q = np.asarray(q, dtype=float)
    v = np.asarray(v, dtype=float)
    u = q[..., :3]
    w = q[..., 3:4]
    t = 2.0 * np.cross(u, v)
    return v + w * t + np.cross(u, t)


def q_axis_angle(axis, angle):
    """축(단위 벡터가 아니어도 됨)과 각(라디안)으로 쿼터니언을 만든다."""
    axis = np.asarray(axis, dtype=float)
    angle = np.asarray(angle, dtype=float)
    n = np.linalg.norm(axis, axis=-1, keepdims=True)
    a = axis / np.maximum(n, EPS)
    h = angle[..., None] * 0.5
    return np.concatenate([a * np.sin(h), np.cos(h)], axis=-1)


def q_from_rotvec(r):
    r = np.asarray(r, dtype=float)
    ang = np.linalg.norm(r, axis=-1)
    small = ang < 1e-8
    safe = np.where(small, 1.0, ang)
    s = np.where(small, 0.5, np.sin(safe * 0.5) / safe)
    return np.concatenate([r * s[..., None], np.cos(ang * 0.5)[..., None]], axis=-1)


def q_to_rotvec(q):
    q = qnorm(q)
    q = np.where(q[..., 3:4] < 0, -q, q)
    v = q[..., :3]
    s = np.linalg.norm(v, axis=-1)
    ang = 2.0 * np.arctan2(s, q[..., 3])
    k = np.where(s < 1e-8, 2.0, ang / np.maximum(s, EPS))
    return v * k[..., None]


def q_euler(x=0.0, y=0.0, z=0.0, degrees=True):
    """의미 오일러각 → 쿼터니언. 순서는 Y(좌우 돌기) · X(앞뒤 숙이기) · Z(옆으로 기울기)."""
    if degrees:
        x, y, z = np.radians(x), np.radians(y), np.radians(z)
    qx = q_axis_angle([1.0, 0.0, 0.0], x)
    qy = q_axis_angle([0.0, 1.0, 0.0], y)
    qz = q_axis_angle([0.0, 0.0, 1.0], z)
    return qmul(qy, qmul(qx, qz))


def q_between(u, v):
    """u 를 v 방향으로 돌리는 가장 짧은 회전."""
    u = np.asarray(u, dtype=float)
    v = np.asarray(v, dtype=float)
    u = u / max(np.linalg.norm(u), EPS)
    v = v / max(np.linalg.norm(v), EPS)
    d = float(np.dot(u, v))
    if d > 1.0 - 1e-10:
        return qid()
    if d < -1.0 + 1e-10:
        a = np.cross(u, [1.0, 0.0, 0.0])
        if np.linalg.norm(a) < 1e-6:
            a = np.cross(u, [0.0, 0.0, 1.0])
        return q_axis_angle(a, np.pi)
    c = np.cross(u, v)
    return qnorm(np.array([c[0], c[1], c[2], 1.0 + d]))


def q_slerp(a, b, t):
    """구면 선형 보간. 런타임(Luau)과 같은 식을 쓴다: 짧은 길, 가까우면 nlerp."""
    a = np.asarray(a, dtype=float)
    b = np.asarray(b, dtype=float)
    t = np.asarray(t, dtype=float)[..., None]
    d = np.sum(a * b, axis=-1, keepdims=True)
    b = np.where(d < 0, -b, b)
    d = np.abs(d)
    near = d > 0.9995
    th = np.arccos(np.clip(d, -1.0, 1.0))
    s = np.sin(th)
    s_safe = np.where(near, 1.0, s)
    wa = np.where(near, 1.0 - t, np.sin((1.0 - t) * th) / s_safe)
    wb = np.where(near, t, np.sin(t * th) / s_safe)
    return qnorm(wa * a + wb * b)


def q_pow(q, k):
    """q 를 k 배 한 회전(같은 축, 각만 k 배). k 는 음수나 1 초과도 된다."""
    return q_from_rotvec(q_to_rotvec(q) * np.asarray(k, dtype=float)[..., None])


def q_angle(a, b):
    """두 회전 사이의 각(라디안)."""
    d = np.abs(np.sum(np.asarray(a) * np.asarray(b), axis=-1))
    return 2.0 * np.arccos(np.clip(d, 0.0, 1.0))


def q_continuous(q):
    """시간축(첫 차원)을 따라 부호를 맞춰 이웃 표본이 같은 반구에 있게 한다."""
    q = np.array(q, dtype=float)
    for i in range(1, q.shape[0]):
        d = np.sum(q[i] * q[i - 1], axis=-1, keepdims=True)
        q[i] = np.where(d < 0, -q[i], q[i])
    return q


def q_to_matrix(q):
    q = qnorm(q)
    x, y, z, w = q[..., 0], q[..., 1], q[..., 2], q[..., 3]
    m = np.empty(q.shape[:-1] + (3, 3))
    m[..., 0, 0] = 1 - 2 * (y * y + z * z)
    m[..., 0, 1] = 2 * (x * y - z * w)
    m[..., 0, 2] = 2 * (x * z + y * w)
    m[..., 1, 0] = 2 * (x * y + z * w)
    m[..., 1, 1] = 1 - 2 * (x * x + z * z)
    m[..., 1, 2] = 2 * (y * z - x * w)
    m[..., 2, 0] = 2 * (x * z - y * w)
    m[..., 2, 1] = 2 * (y * z + x * w)
    m[..., 2, 2] = 1 - 2 * (x * x + y * y)
    return m


def q_from_matrix(m):
    m = np.asarray(m, dtype=float)
    t = m[0, 0] + m[1, 1] + m[2, 2]
    if t > 0:
        s = np.sqrt(t + 1.0) * 2
        q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, 0.25 * s]
    elif m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = np.sqrt(1.0 + m[0, 0] - m[1, 1] - m[2, 2]) * 2
        q = [0.25 * s, (m[0, 1] + m[1, 0]) / s, (m[0, 2] + m[2, 0]) / s, (m[2, 1] - m[1, 2]) / s]
    elif m[1, 1] > m[2, 2]:
        s = np.sqrt(1.0 + m[1, 1] - m[0, 0] - m[2, 2]) * 2
        q = [(m[0, 1] + m[1, 0]) / s, 0.25 * s, (m[1, 2] + m[2, 1]) / s, (m[0, 2] - m[2, 0]) / s]
    else:
        s = np.sqrt(1.0 + m[2, 2] - m[0, 0] - m[1, 1]) * 2
        q = [(m[0, 2] + m[2, 0]) / s, (m[1, 2] + m[2, 1]) / s, 0.25 * s, (m[1, 0] - m[0, 1]) / s]
    return qnorm(np.array(q))


def euler_matrix(order, angles):
    """BVH 용: 주어진 축 순서('ZXY' 등)로 회전을 곱한 쿼터니언. 각은 도."""
    q = qid()
    ax = {"X": [1.0, 0, 0], "Y": [0, 1.0, 0], "Z": [0, 0, 1.0]}
    for c, a in zip(order, angles):
        q = qmul(q, q_axis_angle(ax[c], np.radians(a)))
    return q


def q_to_euler_zxy(q):
    """쿼터니언 → Z·X·Y 순서 오일러각(도). R = Rz * Rx * Ry."""
    m = q_to_matrix(q)
    sx = np.clip(m[2, 1], -1.0, 1.0)
    x = np.arcsin(sx)
    if abs(sx) < 0.999999:
        z = np.arctan2(-m[0, 1], m[1, 1])
        y = np.arctan2(-m[2, 0], m[2, 2])
    else:
        z = np.arctan2(m[1, 0], m[0, 0])
        y = 0.0
    return np.degrees([z, x, y])


def lerp(a, b, t):
    return a + (b - a) * t
