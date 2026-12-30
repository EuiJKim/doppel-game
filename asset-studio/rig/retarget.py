"""골격 간 리타게팅.

방법(세계 회전 옮기기)
1. 원본의 각 관절에서 "중립 자세(차렷) 대비 세계 회전 변화량" G 를 구한다.
2. 대상 관절의 세계 회전 = G(대응 원본 관절) * 대상의 중립 세계 회전.
3. 부모부터 차례로 Transform(로컬) 회전으로 바꾼다.

세계 회전을 옮기므로 원본에만 있는 중간 관절(척추 여러 마디, 쇄골)은 저절로 합쳐진다.
휴지 자세가 다른 것(T 자세 ↔ 차렷)은 각 골격의 neutral 값이 흡수한다.
neutral 이 없는 골격(BVH 에서 읽은 것)은 estimate_neutral 로 추정한다.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np

from . import mathx as mx
from .skeleton import Skeleton

MAP_DIR = Path(__file__).parent / "maps"

_SMPLX_R15 = {"Root": "pelvis", "Waist": "spine3", "Neck": "head"}
for _s, _l in (("Left", "left"), ("Right", "right")):
    _SMPLX_R15.update(
        {
            f"{_s}Shoulder": f"{_l}_shoulder",
            f"{_s}Elbow": f"{_l}_elbow",
            f"{_s}Wrist": f"{_l}_wrist",
            f"{_s}Hip": f"{_l}_hip",
            f"{_s}Knee": f"{_l}_knee",
            f"{_s}Ankle": f"{_l}_ankle",
        }
    )

BUILTIN_MAPS = {
    # (원본, 대상): {"map": {대상 관절: 원본 관절}, "spread": [[대상 사슬…]]}
    ("smplx", "r15"): {"map": _SMPLX_R15, "spread": []},
    ("r15", "smplx"): {
        "map": {v: k for k, v in _SMPLX_R15.items()},
        "spread": [["spine1", "spine2", "spine3"], ["neck", "head"]],
    },
}


def role_map(src: Skeleton, dst: Skeleton) -> dict:
    """역할 태그와 좌우가 같은 관절끼리 잇는다(같은 역할이 여럿이면 순서대로)."""
    out = {}
    roles = {(j.role, j.side) for j in dst.joints if j.role}
    for role, side in roles:
        d, s = dst.roles(role, side), src.roles(role, side)
        if not s:
            continue
        for k, di in enumerate(d):
            # 대상 사슬이 더 짧으면 원본의 마지막 마디를 끝에 맞춘다(세계 회전이 합쳐진다)
            si = s[-1] if k == len(d) - 1 else s[min(k, len(s) - 1)]
            out[dst.names[di]] = src.names[si]
    return out


def find_map(src: Skeleton, dst: Skeleton) -> dict:
    key = (src.name, dst.name)
    if key in BUILTIN_MAPS:
        return BUILTIN_MAPS[key]
    return {"map": role_map(src, dst), "spread": []}


def load_map(path) -> dict:
    d = json.loads(Path(path).read_text(encoding="utf-8"))
    return {"map": d["map"], "spread": d.get("spread", [])}


def estimate_neutral(src: Skeleton, dst: Skeleton, mapping: dict) -> Skeleton:
    """src 의 중립 자세를 dst 의 중립 자세와 뼈 방향이 같아지도록 추정해 새 Skeleton 을 준다.

    대응된 관절 중 "대응된 자식이 하나뿐인" 관절(팔·다리)만 맞춘다. 몸통은 건드리지 않는다.
    """
    from . import ik

    m = mapping["map"]
    neutral = src.neutral.copy()
    for dj in dst.joints:
        if dj.name not in m:
            continue
        di = dst.idx(dj.name)
        kids = [k for k in dst.children(di) if dst.names[k] in m]
        if len(kids) != 1 or dj.role in ("hips", "spine", "chest"):
            continue
        si, sk = src.idx(m[dj.name]), src.idx(m[dst.names[kids[0]]])
        wpos, _ = src.fk(neutral)
        d_src = wpos[sk] - wpos[si]
        d_dst = dst.neutral_pos[kids[0]] - dst.neutral_pos[di]
        if np.linalg.norm(d_src) < 1e-6 or np.linalg.norm(d_dst) < 1e-6:
            continue
        ik.rotate_world(src, neutral, None, si, mx.q_between(d_src, d_dst))
    d = src.to_dict()
    for jd, q in zip(d["joints"], neutral):
        jd["neutral"] = [float(x) for x in q]
    return Skeleton.from_dict(d)


def retarget(src: Skeleton, dst: Skeleton, rot, pos=None, mapping: dict | None = None, root_scale: float | None = None):
    """src 의 Transform 회전 rot(n,Js,4)·위치 pos(n,Js,3) → dst 의 (rot, pos).

    mapping 이 없으면 내장 대응표나 역할 태그로 만든다.
    """
    mapping = mapping or find_map(src, dst)
    m = mapping["map"]
    rot = np.asarray(rot, dtype=float)
    single = rot.ndim == 2
    if single:
        rot = rot[None]
        pos = None if pos is None else np.asarray(pos)[None]
    n = rot.shape[0]
    wpos_s, wrot_s = src.fk(rot, pos)
    g = mx.qmul(wrot_s, mx.qconj(src.frame))  # 중립 대비 세계 회전 변화량

    nd = len(dst)
    out = np.zeros((n, nd, 4))
    wrot_d = np.zeros((n, nd, 4))
    for j in range(nd):
        p = dst.parents[j]
        base = np.broadcast_to(dst.rest_rots[j], (n, 4)) if p < 0 else mx.qmul(wrot_d[:, p], dst.rest_rots[j])
        name = dst.names[j]
        if name in m and src.has(m[name]):
            w = mx.qmul(g[:, src.idx(m[name])], dst.frame[j])
        else:
            w = mx.qmul(base, dst.neutral[j])
        wrot_d[:, j] = mx.qnorm(w)
        out[:, j] = mx.qnorm(mx.qmul(mx.qconj(base), w))

    # 척추 나누기: 사슬의 마지막 마디가 받은 회전을 마디 수로 고르게 나눈다
    for chain in mapping.get("spread", []):
        ids = [dst.idx(c) for c in chain if dst.has(c)]
        if len(ids) < 2:
            continue
        sem = dst.local_to_sem(out)
        part = mx.q_pow(sem[:, ids[-1]], np.full(n, 1.0 / len(ids)))
        for i in ids:
            sem[:, i] = part
        out = dst.sem_to_local(sem)

    # 뿌리 위치: 중립 대비 이동량을 엉덩이 높이 비율로 줄이거나 늘린다
    pos_d = np.zeros((n, nd, 3))
    rs = next((i for i, p in enumerate(src.parents) if p < 0))
    rd = next((i for i, p in enumerate(dst.parents) if p < 0))
    if root_scale is None:
        hs, hd = src.neutral_pos[rs][1], dst.neutral_pos[rd][1]
        root_scale = hd / hs if abs(hs) > 1e-6 and abs(hd) > 1e-6 else 1.0
    disp = (wpos_s[:, rs] - src.neutral_pos[rs]) * root_scale
    pos_d[:, rd] = mx.qrot(mx.qconj(dst.rest_rots[rd]), disp)
    out = mx.q_continuous(out)
    if single:
        return out[0], pos_d[0]
    return out, pos_d


# ---------- SMPL-X 형식 포즈(.npz) ----------
SMPLX_SCALE = 3.0  # 미터 → 스터드. 내장 smplx 골격의 배율과 같다.


def load_smplx_npz(path, up: str = "y"):
    """SMPL-X 형식 포즈 파일을 내장 smplx 골격의 (rot, pos, fps) 로 읽는다.

    받는 키
    - 'poses' (n,165) + 'trans' (n,3) [+ 'mocap_frame_rate' | 'mocap_framerate']
    - 또는 'global_orient','body_pose','jaw_pose','leye_pose','reye_pose',
      'left_hand_pose','right_hand_pose','transl' (없는 것은 0)
    값은 관절별 축-각(라디안)이다. up='z' 면 Z 가 위인 자료로 보고 세운다.
    모델 파일은 쓰지 않는다. 형태(betas)는 무시한다.
    """
    d = np.load(path, allow_pickle=False)
    if "poses" in d:
        poses = np.asarray(d["poses"], dtype=float)
        n = poses.shape[0]
        full = np.zeros((n, 165))
        full[:, : min(165, poses.shape[1])] = poses[:, :165]
        trans = np.asarray(d["trans"], dtype=float) if "trans" in d else np.zeros((n, 3))
    else:
        go = np.asarray(d["global_orient"], dtype=float).reshape(-1, 3)
        n = go.shape[0]
        parts = [go]
        for key, w in (("body_pose", 63), ("jaw_pose", 3), ("leye_pose", 3), ("reye_pose", 3), ("left_hand_pose", 45), ("right_hand_pose", 45)):
            parts.append(np.asarray(d[key], dtype=float).reshape(n, -1)[:, :w] if key in d and np.asarray(d[key]).size == n * w else np.zeros((n, w)))
        full = np.concatenate(parts, axis=1)
        trans = np.asarray(d["transl"], dtype=float).reshape(n, 3) if "transl" in d else np.zeros((n, 3))
    fps = 30.0
    for key in ("mocap_frame_rate", "mocap_framerate", "fps"):
        if key in d:
            fps = float(d[key])
    rv = full.reshape(n, 55, 3)
    q = mx.q_from_rotvec(rv)
    if up == "z":  # Z-위 → Y-위: X 축으로 -90°
        fix = mx.q_axis_angle([1.0, 0, 0], -np.pi / 2)
        q[:, 0] = mx.qmul(fix, q[:, 0])
        trans = mx.qrot(fix, trans)
    # SMPL-X 축(+Z 앞, +X 왼쪽) → 로블록스 축(-Z 앞, +X 오른쪽): Y 축 180°
    b = mx.q_axis_angle([0, 1.0, 0], np.pi)
    q = mx.qmul(b, mx.qmul(q, mx.qconj(b)))
    pos = np.zeros((n, 55, 3))
    t = mx.qrot(b, trans) * SMPLX_SCALE
    pos[:, 0] = t - t[0] * [1, 0, 1]  # 수평 위치는 첫 프레임을 원점으로
    pos[:, 0, 1] = t[:, 1] - np.min(t[:, 1])  # 높이는 가장 낮은 프레임을 0 으로(바닥 높이를 모르므로 어림)
    return mx.q_continuous(mx.qnorm(q)), pos, fps


def save_smplx_npz(path, rot, pos=None, fps: float = 30.0):
    """내장 smplx 골격의 Transform → SMPL-X 형식 .npz ('poses','trans','mocap_frame_rate')."""
    rot = np.asarray(rot, dtype=float)
    n = rot.shape[0]
    b = mx.q_axis_angle([0, 1.0, 0], np.pi)
    q = mx.qmul(mx.qconj(b), mx.qmul(rot, b))
    poses = mx.q_to_rotvec(q).reshape(n, 165)
    trans = np.zeros((n, 3)) if pos is None else mx.qrot(mx.qconj(b), np.asarray(pos)[:, 0]) / SMPLX_SCALE
    np.savez(path, poses=poses, trans=trans, mocap_frame_rate=np.array(fps))
