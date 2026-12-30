"""BVH 읽기·쓰기.

BVH 는 관절 계층과 프레임별 오일러각을 담는 글자 파일이다.
- 쓰기: 우리 골격·Transform 을 그대로 적는다(회전 순서 Z X Y, 뿌리만 위치 채널).
  휴지 회전이 있는 골격은 BVH 가 표현하지 못하므로 관절 축을 세계 축으로 바꿔 적는다.
- 읽기: 계층에서 Skeleton 을 만들고, 프레임을 Transform 회전·뿌리 위치로 돌려준다.
  좌표계 변환(basis)과 단위 배율(scale)을 줄 수 있다.
"""
from __future__ import annotations

from pathlib import Path

import numpy as np

from . import mathx as mx
from .skeleton import Joint, Skeleton


def write(path, skel: Skeleton, rot, pos=None, fps: float = 30.0, scale: float = 1.0):
    """rot (n,J,4), pos (n,J,3)|None → BVH 파일."""
    rot = np.asarray(rot, dtype=float)
    n = rot.shape[0]
    wpos_rest = skel.rest_pos
    # 세계 축으로 바꾼 관절 틀: G_j = W_j * Rrest_j⁻¹(세계 휴지 회전을 걷어 낸 값)
    _, wrot = skel.fk(rot, pos)
    wpos, _ = skel.fk(rot, pos)
    g = mx.qmul(wrot, mx.qconj(skel.rest_wrot))
    lines = ["HIERARCHY"]
    order = []

    def emit(i, depth):
        ind = "  " * depth
        p = skel.parents[i]
        off = (wpos_rest[i] - (wpos_rest[p] if p >= 0 else 0)) * scale
        lines.append(f"{ind}{'ROOT' if p < 0 else 'JOINT'} {skel.names[i]}")
        lines.append(ind + "{")
        lines.append(f"{ind}  OFFSET {off[0]:.6f} {off[1]:.6f} {off[2]:.6f}")
        if p < 0:
            lines.append(f"{ind}  CHANNELS 6 Xposition Yposition Zposition Zrotation Xrotation Yrotation")
        else:
            lines.append(f"{ind}  CHANNELS 3 Zrotation Xrotation Yrotation")
        order.append(i)
        kids = skel.children(i)
        for k in kids:
            emit(k, depth + 1)
        if not kids:
            tip = mx.qrot(skel.rest_wrot[i], skel.joints[i].tip) if skel.joints[i].tip is not None else skel.bone_dir(i) * 0.3
            tip = tip * scale
            lines.append(f"{ind}  End Site")
            lines.append(ind + "  {")
            lines.append(f"{ind}    OFFSET {tip[0]:.6f} {tip[1]:.6f} {tip[2]:.6f}")
            lines.append(ind + "  }")
        lines.append(ind + "}")

    roots = [i for i, p in enumerate(skel.parents) if p < 0]
    emit(roots[0], 0)
    lines += ["MOTION", f"Frames: {n}", f"Frame Time: {1.0 / fps:.8f}"]
    for f in range(n):
        vals = []
        for i in order:
            p = skel.parents[i]
            if p < 0:
                rp = wpos[f, i] * scale
                vals += [rp[0], rp[1], rp[2]]
                loc = g[f, i]
            else:
                loc = mx.qmul(mx.qconj(g[f, p]), g[f, i])
            vals += list(mx.q_to_euler_zxy(loc))
        lines.append(" ".join(f"{v:.5f}" for v in vals))
    Path(path).write_text("\n".join(lines) + "\n", encoding="utf-8")


BASES = {
    # 파일 좌표 → 로블록스 좌표로 가는 회전
    "roblox": mx.qid(),  # 이미 -Z 를 본다
    "zforward": mx.q_axis_angle([0, 1.0, 0], np.pi),  # +Z 를 보는 파일(흔한 모션캡처 BVH)
}


def read(path, basis: str = "roblox", scale: float = 1.0):
    """BVH → (Skeleton, rot (n,J,4), pos (n,J,3), fps).

    읽은 골격은 역할 태그가 없다. 리타게팅에는 관절 대응표가 필요하다.
    """
    toks = Path(path).read_text(encoding="utf-8", errors="replace").split()
    joints, channels, stack = [], [], []
    names_seen = set()
    cur = None
    if toks[0] != "HIERARCHY":
        raise ValueError("BVH 가 아니다")
    k = 1
    while toks[k] != "MOTION":
        t = toks[k]
        if t in ("ROOT", "JOINT"):
            name = toks[k + 1]
            if name in names_seen:
                name = f"{name}_{len(joints)}"
            names_seen.add(name)
            cur = {"name": name, "parent": stack[-1]["name"] if stack else None, "offset": np.zeros(3), "chan": [], "tip": None, "end": False}
            joints.append(cur)
            k += 2
        elif t == "End":
            cur = {"end": True, "owner": stack[-1]}
            k += 2
        elif t == "{":
            stack.append(cur)
            k += 1
        elif t == "}":
            stack.pop()
            k += 1
        elif t == "OFFSET":
            v = np.array([float(toks[k + 1]), float(toks[k + 2]), float(toks[k + 3])])
            if cur.get("end"):
                cur["owner"]["tip"] = v
            else:
                cur["offset"] = v
            k += 4
        elif t == "CHANNELS":
            c = int(toks[k + 1])
            cur["chan"] = toks[k + 2 : k + 2 + c]
            channels.append(cur)
            k += 2 + c
        else:
            k += 1
    k += 1
    assert toks[k] == "Frames:"
    n = int(toks[k + 1])
    assert toks[k + 2] == "Frame" and toks[k + 3] == "Time:"
    ft = float(toks[k + 4])
    data = np.array(toks[k + 5 :], dtype=float)
    width = sum(len(j["chan"]) for j in joints)
    data = data[: n * width].reshape(n, width)

    bq = BASES[basis]
    sk_joints = []
    for j in joints:
        tip = None if j["tip"] is None else mx.qrot(bq, j["tip"]) * scale
        sk_joints.append(Joint(name=j["name"], parent=j["parent"], offset=mx.qrot(bq, j["offset"]) * scale, rest_rot=mx.qid(), part=j["name"], tip=tip))
    skel = Skeleton(Path(path).stem, sk_joints)
    rot = skel.identity(n)
    pos = np.zeros((n, len(skel), 3))
    col = 0
    for j in joints:
        i = skel.idx(j["name"])
        q = mx.qid(n)
        p = np.zeros((n, 3))
        for ch in j["chan"]:
            v = data[:, col]
            col += 1
            if ch.endswith("position"):
                p[:, "XYZ".index(ch[0])] = v
            else:
                axis = {"X": [1.0, 0, 0], "Y": [0, 1.0, 0], "Z": [0, 0, 1.0]}[ch[0]]
                q = mx.qmul(q, mx.q_axis_angle(axis, np.radians(v)))
        # 좌표계 변환: q' = B q B⁻¹
        rot[:, i] = mx.qmul(bq, mx.qmul(q, mx.qconj(bq)))
        if any(c.endswith("position") for c in j["chan"]):
            # BVH 의 위치 채널은 오프셋을 대신한다 → Transform 위치 = 값 - 오프셋
            pos[:, i] = mx.qrot(bq, p) * scale - skel.offsets[i]
    return skel, mx.qnorm(rot), pos, 1.0 / ft
