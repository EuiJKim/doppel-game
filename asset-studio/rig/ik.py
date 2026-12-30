"""역기구학(IK): 2관절 해석 해, 발 고정, 보는 방향.

모든 함수는 한 프레임의 Transform 회전 배열 rot(J,4) 을 그 자리에서 고친다.
pos(J,3) 는 Transform 위치(없으면 None).
"""
from __future__ import annotations

import numpy as np

from . import mathx as mx
from .skeleton import Skeleton


def set_world_rot(skel: Skeleton, rot, pos, j: int, world_q, wrot=None):
    """관절 j 의 세계 회전이 world_q 가 되도록 Transform 회전을 정한다."""
    if wrot is None:
        _, wrot = skel.fk(rot, pos)
    p = skel.parents[j]
    base = skel.rest_rots[j] if p < 0 else mx.qmul(wrot[p], skel.rest_rots[j])
    rot[j] = mx.qnorm(mx.qmul(mx.qconj(base), world_q))


def rotate_world(skel: Skeleton, rot, pos, j: int, dq):
    """관절 j 를 세계 축 기준 회전 dq 만큼 더 돌린다."""
    _, wrot = skel.fk(rot, pos)
    set_world_rot(skel, rot, pos, j, mx.qmul(dq, wrot[j]), wrot)


def two_bone(skel: Skeleton, rot, pos, upper: int, lower: int, end: int, target, pole=None) -> bool:
    """upper→lower→end 사슬의 끝(end 관절 위치)을 target 에 놓는다.

    pole 은 가운데 관절(무릎·팔꿈치)이 향할 세계 방향이다.
    닿을 수 없으면 최대로 뻗고 False 를 돌려준다.
    """
    target = np.asarray(target, dtype=float)
    wpos, _ = skel.fk(rot, pos)
    a, b, c = wpos[upper], wpos[lower], wpos[end]
    la, lb = np.linalg.norm(b - a), np.linalg.norm(c - b)
    d_raw = np.linalg.norm(target - a)
    lo, hi = abs(la - lb) + 1e-4, (la + lb) * 0.9995
    d = float(np.clip(d_raw, lo, hi))
    reached = lo <= d_raw <= hi

    # 1) 가운데 관절의 굽힘각을 맞춘다(코사인 법칙)
    ba, bc = a - b, c - b
    cos0 = np.clip(np.dot(ba, bc) / (la * lb), -1, 1)
    cos1 = np.clip((la * la + lb * lb - d * d) / (2 * la * lb), -1, 1)
    n = np.cross(ba, bc)
    if np.linalg.norm(n) < 1e-6:  # 곧게 펴져 있으면 굽힐 축을 pole 로 정한다
        hint = np.asarray(pole, dtype=float) if pole is not None else np.array([0.0, 0.0, -1.0])
        n = np.cross(bc, hint)  # 이 축으로 굽히면 가운데 관절이 pole 쪽으로 나온다(위 관절이 뒤틀리지 않는다)
        if np.linalg.norm(n) < 1e-6:
            n = np.cross(bc, [1.0, 0.0, 0.0])
    rotate_world(skel, rot, pos, lower, mx.q_axis_angle(n, np.arccos(cos1) - np.arccos(cos0)))

    # 2) 끝이 목표를 향하게 위 관절을 돌린다
    wpos, _ = skel.fk(rot, pos)
    a, c = wpos[upper], wpos[end]
    rotate_world(skel, rot, pos, upper, mx.q_between(c - a, target - a))

    # 3) 가운데 관절이 pole 쪽을 보도록 목표 축 둘레로 비튼다
    if pole is not None:
        wpos, _ = skel.fk(rot, pos)
        a, b, c = wpos[upper], wpos[lower], wpos[end]
        axis = c - a
        an = np.linalg.norm(axis)
        if an > 1e-6:
            axis = axis / an
            u = (b - a) - axis * np.dot(b - a, axis)
            pole = np.asarray(pole, dtype=float)
            v = pole - axis * np.dot(pole, axis)
            if np.linalg.norm(u) > 1e-5 and np.linalg.norm(v) > 1e-5:
                u, v = u / np.linalg.norm(u), v / np.linalg.norm(v)
                ang = np.arctan2(np.dot(np.cross(u, v), axis), np.dot(u, v))
                # 거의 곧게 펴진 사슬은 굽은 방향이 불안정하다. 굽은 정도에 비례해 비틀기를 줄여 튀지 않게 한다.
                ang *= float(np.clip(np.linalg.norm((b - a) - axis * np.dot(b - a, axis)) / (0.12 * la), 0.0, 1.0))
                rotate_world(skel, rot, pos, upper, mx.q_axis_angle(axis, ang))
    return bool(reached)


def limb(skel: Skeleton, kind: str, side: str):
    """역할 이름으로 (위, 아래, 끝) 관절 번호를 찾는다. kind: 'leg' | 'arm' | 'front_leg'."""
    names = {
        "leg": ("upper_leg", "lower_leg", "foot"),
        "arm": ("upper_arm", "lower_arm", "hand"),
        "front_leg": ("front_upper_leg", "front_lower_leg", "front_foot"),
    }[kind]
    ids = tuple(skel.role(n, side) for n in names)
    return None if None in ids else ids


def pin(skel: Skeleton, rot, pos, chain, target, pole=None, end_world_rot=None) -> bool:
    """사슬 끝을 target 에 고정하고, end_world_rot 가 있으면 끝 관절의 세계 회전도 맞춘다(발바닥 수평 등)."""
    ok = two_bone(skel, rot, pos, chain[0], chain[1], chain[2], target, pole)
    if end_world_rot is not None:
        set_world_rot(skel, rot, pos, chain[2], end_world_rot)
    return ok


def pin_frames(skel: Skeleton, rots, poss, chain, targets, pole=None, end_world_rot=None) -> int:
    """여러 프레임에 pin 을 건다. targets 는 (n,3) 또는 (3,). 닿지 못한 프레임 수를 돌려준다."""
    targets = np.broadcast_to(np.asarray(targets, dtype=float), (rots.shape[0], 3))
    miss = 0
    for f in range(rots.shape[0]):
        ok = pin(skel, rots[f], None if poss is None else poss[f], chain, targets[f], pole, end_world_rot)
        miss += 0 if ok else 1
    return miss


def look_at(skel: Skeleton, rot, pos, j: int, target, weight: float = 1.0, max_deg: float = 70.0, forward=(0.0, 0.0, -1.0)):
    """관절 j 의 앞쪽(캐릭터 축 forward)이 target(세계 좌표)을 보게 돌린다. 각도는 max_deg 로 막는다."""
    wpos, wrot = skel.fk(rot, pos)
    local_fwd = mx.qrot(mx.qconj(skel.frame[j]), np.asarray(forward, dtype=float))
    cur = mx.qrot(wrot[j], local_fwd)
    to = np.asarray(target, dtype=float) - wpos[j]
    if np.linalg.norm(to) < 1e-6:
        return
    rv = mx.q_to_rotvec(mx.q_between(cur, to))
    ang = np.linalg.norm(rv)
    if ang < 1e-9:
        return
    lim = min(ang, np.radians(max_deg)) * weight
    set_world_rot(skel, rot, pos, j, mx.qmul(mx.q_from_rotvec(rv / ang * lim), wrot[j]), wrot)
