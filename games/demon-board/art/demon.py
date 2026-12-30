"""3D 마왕: 골격과 동작. asset-studio 의 rig·anim 도구로 만들고 굽는다.

실행 (저장소 뿌리에서):
    PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/demon-board/art/demon.py [--still] [--gif [동작이름 ...]]

만드는 것:
    art/demon_rig.json                        골격 정의 (doppel-rig)
    src/shared/Pieces/DemonRig.luau           런타임용 골격 + 관절마다 붙는 조각
    src/shared/DemonAnims/<이름>.luau         구운 동작 (doppel-anim v1)
    art/demon_lint.json                       동작 검사 결과
    docs/preview/demon_<이름>.gif             (--gif) 조각을 입힌 미리보기
    docs/preview/demon_poses.jpg              (--still) 동작마다 대표 자세

골격은 asset-studio/rig/builtin/biped-creature.json 그대로다. 다만 꼬리 세 마디(Tail1~3)를 등 뒤의 망토 세 마디로 옮겼다:
    Tail1 의 부모를 Root 에서 Chest 로 바꾸고, 세 마디가 아래로 늘어지게 offset 을 바꿨다. 관절 이름과 역할(tail)은 그대로다.
마왕은 -Z 를 본다. 원점은 두 발 사이 바닥. 키는 뿔 끝까지 약 21 스터드.
자세의 각(도): x = 앞으로 드는 쪽(팔·다리), 몸통은 -x 가 숙임. y = 왼쪽으로 돌기. z = 옆으로 벌리기(왼쪽 관절은 저절로 뒤집힌다).
"""

from __future__ import annotations

import copy
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pieces as P  # noqa: E402
from anim import bake, game, lint, principles  # noqa: E402
from anim.clip import Clip, KeyClip, Phase, Pose  # noqa: E402
from anim.generators import _keyed, pin_feet  # noqa: E402
from mesh import export as mesh_export  # noqa: E402
from rig import mathx as mx  # noqa: E402
from rig.skeleton import Skeleton  # noqa: E402

RIG_JSON = os.path.join(P.HERE, "demon_rig.json")
ANIM_DIR = os.path.join(P.GAME, "src", "shared", "DemonAnims")
BUILTIN = os.path.join(P.HERE, "..", "..", "..", "asset-studio", "rig", "builtin", "biped-creature.json")
FPS = 30.0
ANIMS = ["Idle", "Declare", "Laugh", "Rage", "Defeated", "Flinch", "Slam"]
CAPE = ["Tail1", "Tail2", "Tail3"]

PIECE_OF = {
    "Root": "DemonHips", "Spine": "DemonBelly", "Chest": "DemonChest", "Neck": "DemonNeck", "Head": "DemonHead", "Jaw": "DemonJaw",
    "Tail1": "DemonCapeA", "Tail2": "DemonCapeB", "Tail3": "DemonCapeC",
    "LeftShoulder": "DemonUpperArm", "LeftElbow": "DemonLowerArm", "LeftWrist": "DemonFist",
    "RightShoulder": "DemonUpperArm", "RightElbow": "DemonLowerArm", "RightWrist": "DemonFist",
    "LeftHip": "DemonUpperLeg", "LeftKnee": "DemonLowerLeg", "LeftAnkle": "DemonFoot",
    "RightHip": "DemonUpperLeg", "RightKnee": "DemonLowerLeg", "RightAnkle": "DemonFoot",
}  # fmt: skip
I3 = [1, 0, 0, 0, 1, 0, 0, 0, 1]


def rig_dict() -> dict:
    d = copy.deepcopy(json.load(open(BUILTIN, encoding="utf-8")))
    d["name"] = "demon-king"
    d["description"] = "마왕. biped-creature 에서 꼬리 세 마디를 등 뒤 망토 세 마디로 옮긴 골격. 키 약 21 스터드(뿔 끝)."
    cape = {
        "Tail1": dict(parent="Chest", offset=[0.0, 2.9, 2.35], box={"size": [7.0, 4.1, 0.5], "center": [0.0, -2.05, 0.0]}, part="CapeA"),
        "Tail2": dict(offset=[0.0, -4.0, 0.25], box={"size": [8.2, 4.1, 0.5], "center": [0.0, -2.05, 0.0]}, part="CapeB"),
        "Tail3": dict(offset=[0.0, -4.0, 0.25], box={"size": [9.4, 3.4, 0.5], "center": [0.0, -1.7, 0.0]}, tip=[0.0, -4.6, 0.0], part="CapeC"),
    }
    for j in d["joints"]:
        if j["name"] in cape:
            j.update(cape[j["name"]])
            j["limits"] = {"x": [-80, 80], "y": [-40, 40], "z": [-40, 40]}
        # 상자를 조각의 실제 크기에 맞춘다(땅 뚫림 검사와 실루엣 점수가 이 상자를 쓴다)
        if j["name"] == "Head":
            j["box"] = {"size": [3.2, 2.6, 3.0], "center": [0.0, 1.2, -0.3]}
            j["tip"] = [0.0, 6.5, -0.3]
        if j["name"].endswith("Wrist"):
            j["box"] = {"size": [3.5, 2.5, 3.5], "center": [0.0, -1.3, 0.0]}
    # 부모가 먼저 오게 망토 마디를 Chest 뒤로 옮긴다
    names = [j["name"] for j in d["joints"]]
    tails = [d["joints"][names.index(n)] for n in CAPE]
    rest = [j for j in d["joints"] if j["name"] not in CAPE]
    at = [j["name"] for j in rest].index("Chest") + 1
    d["joints"] = rest[:at] + tails + rest[at:]
    return d


def skeleton() -> Skeleton:
    sk = Skeleton.from_dict(rig_dict())
    problems = sk.validate()
    if problems:
        raise SystemExit("골격 정의가 잘못됐다: " + "; ".join(problems))
    return sk


# ------------------------------------------------------------------ 자세


def stand(sk) -> Pose:
    """기본 선 자세: 가슴을 편 채 조금 숙이고, 큰 손이 몸에서 떨어져 있다."""
    p = Pose(sk)
    p.torso(x=-4)
    p.look(x=4)
    for s in ("L", "R"):
        p.set("upper_arm", s, x=4, z=9).set("lower_arm", s, x=12)
    return p


def arms(p: Pose, right=None, left=None) -> Pose:
    """팔 자세를 한 번에. (위팔 x, 위팔 z, 아래팔 x, 손 x)"""
    for s, v in (("R", right), ("L", left)):
        if v is not None:
            p.set("upper_arm", s, x=v[0], z=v[1]).set("lower_arm", s, x=v[2]).set("hand", s, x=v[3] if len(v) > 3 else 0)
    return p


def add_sem(sk, clip: Clip, tracks: dict) -> Clip:
    """관절 이름 -> (x, y, z) 각(도, 프레임별 배열)을 지금 회전 위에 더한다(의미 축). 왼쪽 관절은 y·z 가 뒤집힌다."""
    sem = sk.local_to_sem(clip.rot)
    z0 = np.zeros(clip.n)
    for name, (x, y, z) in tracks.items():
        j = sk.idx(name)
        s = -1.0 if sk.joints[j].side == "L" else 1.0
        sem[:, j] = mx.qmul(mx.q_euler(x + z0, y * s + z0, z * s + z0), sem[:, j])
    clip.rot = mx.q_continuous(sk.sem_to_local(sem))
    return clip


def cape_wave(sk, clip: Clip, amp=1.0, freq=0.5, t_env=None) -> Clip:
    """망토 흔들림: 세 마디가 아래로 갈수록 크게, 늦게 흔들린다."""
    t = clip.times
    w = 2 * np.pi * freq
    env = 1.0 if t_env is None else t_env
    tr = {}
    for k, name in enumerate(CAPE):
        ph = 0.7 * k
        tr[name] = (amp * env * (3.0 + 2.2 * k) * np.sin(w * t - ph), 0 * t, amp * env * (1.2 + 0.8 * k) * np.sin(2 * w * t - ph + 0.6))
    return add_sem(sk, clip, tr)


def finish(clip: Clip, cape_freq=2.2) -> Clip:
    """모든 동작의 마무리: 망토가 늦게 따라오고(drag), 땅을 뚫지 않게 한다."""
    clip = principles.drag(clip, "tail", cape_freq, 0.42)
    return game.keep_above_ground(clip)


# ------------------------------------------------------------------ 동작


def idle(sk) -> Clip:
    """대기: 숨쉬기, 느린 고개 돌림, 손가락 까딱임 대신 팔의 작은 흔들림, 망토 흔들림. 4초 반복."""
    length = 4.0
    n = int(round(length * FPS)) + 1
    base = stand(sk)
    rot, pos = base.local()
    clip = Clip(sk, np.repeat(rot[None], n, 0), np.repeat(pos[None], n, 0), None, FPS, True, "Idle")
    t = clip.times
    w = 2 * np.pi / length
    b = np.sin(w * t)
    z = 0 * t
    clip = add_sem(sk, clip, {
        "Spine": (-1.0 * b, 1.2 * np.sin(w * t - 0.8), z),
        "Chest": (2.4 * b, 1.6 * np.sin(w * t - 1.1), z),
        "Neck": (-1.2 * np.sin(w * t - 0.5), 3.0 * np.sin(w * t - 1.6), z),
        "Head": (-1.6 * np.sin(w * t - 0.9), 4.0 * np.sin(w * t - 1.9), 1.2 * np.sin(w * t - 0.3)),
        "Jaw": (1.5 + 1.5 * np.sin(w * t - 1.2), z, z),
        "RightShoulder": (1.5 * np.sin(w * t - 0.9), z, 2.2 * b),
        "LeftShoulder": (1.2 * np.sin(w * t - 1.3), z, 1.8 * np.sin(w * t - 0.3)),
        "RightElbow": (2.5 * np.sin(w * t - 1.5), z, z),
        "LeftElbow": (2.0 * np.sin(w * t - 1.9), z, z),
        "RightWrist": (3.0 * np.sin(2 * w * t - 0.4), z, z),
        "LeftWrist": (2.4 * np.sin(2 * w * t - 1.4), z, z),
    })  # fmt: skip
    clip = cape_wave(sk, clip, 1.0, 1 / length)
    clip.rot[-1], clip.pos[-1] = clip.rot[0], clip.pos[0]
    clip.meta.update({"kind": "idle", "priority": "Idle"})
    return clip


def declare(sk) -> Clip:
    """선언: 움츠리며 숨을 들이쉼(예비) → 오른팔로 판을 가리키고 왼팔을 펼치며 포효(떨림) → 가라앉음. 마커 "Roar"."""
    base = stand(sk)
    out = stand(sk).hips(dy=-0.25, dz=-0.5)
    out.torso(x=12, y=-10)
    out.look(x=-10, y=6)
    out.set("jaw", "C", x=38)
    arms(out, right=(84, 8, 6, -18), left=(-22, 72, 34, -25))
    kc = KeyClip(sk, "Declare")
    kc.key(0, base, name="start")
    kc.key(0.22, out, "outBack", "roar")
    kc.key(1.45, principles.blend_pose(out, base, 0.08), "linear", "sustain")
    kc.key(2.2, base, "inOutSine", "end")
    # 예비 동작: 반대로(앞으로 숙이고 팔을 당김) 0.5초
    kc = principles.anticipation(kc, "start", amount=0.5, duration=0.5, ease="inOutSine", hold=0.06)
    t0, t1 = kc.keys[kc.find("roar")].t, kc.keys[kc.find("sustain")].t
    clip = kc.sample(FPS)
    pin_feet(clip)
    t = clip.times
    env = _keyed([0, t0 - 0.03, t0 + 0.1, t1, t1 + 0.25], [0, 0, 1, 0.8, 0], t)
    tr = {}
    for k, (name, amp, f0) in enumerate((("Head", 3.0, 12.0), ("Chest", 1.4, 10.0), ("Jaw", 4.5, 16.0), ("RightShoulder", 1.8, 9.0), ("LeftShoulder", 2.4, 8.2))):
        tr[name] = (amp * env * np.sin(2 * np.pi * f0 * t + 1.7 * k), amp * 0.6 * env * np.sin(2 * np.pi * f0 * 1.31 * t + 0.6 + k), 0 * t)
    clip = add_sem(sk, clip, tr)
    clip = cape_wave(sk, clip, 1.6, 2.4, env)
    clip = principles.follow_through(clip, ["LeftWrist", "RightWrist"], 3.0, 0.5)
    clip = finish(clip)
    clip.phases = [Phase("windup", 0, t0), Phase("active", t0, t1), Phase("recovery", t1, clip.length)]
    clip.mark(0.0, "Inhale").mark(t0, "Roar").mark(t1, "RoarEnd")
    clip.meta.update({"kind": "roar", "action": True, "enemy": True, "main": ["Chest"], "priority": "Action"})
    return clip


def laugh(sk) -> Clip:
    """비웃음: 고개를 젖히고 가슴이 들썩인다. 오른손은 허리에, 왼손은 펼친다. 2.6초."""
    base = stand(sk)
    back = stand(sk)
    back.torso(x=10, y=6)
    back.look(x=-16, y=-8)
    back.set("jaw", "C", x=24)
    arms(back, right=(-12, 26, 86, 20), left=(10, 38, 40, -30))
    kc = KeyClip(sk, "Laugh")
    kc.key(0, base, name="start")
    kc.key(0.4, back, "outCubic", "up")
    kc.key(1.9, principles.blend_pose(back, base, 0.1), "linear", "hold")
    kc.key(2.6, base, "inOutSine", "end")
    kc = principles.anticipation(kc, "start", amount=0.25, duration=0.22, ease="outSine")
    t0, t1 = kc.keys[kc.find("up")].t, kc.keys[kc.find("hold")].t
    clip = kc.sample(FPS)
    pin_feet(clip)
    t = clip.times
    env = _keyed([0, t0 - 0.05, t0 + 0.15, t1, t1 + 0.3], [0, 0, 1, 0.7, 0], t)
    ha = np.sin(2 * np.pi * 4.2 * (t - t0))  # 하, 하, 하
    clip = add_sem(sk, clip, {
        "Chest": (4.5 * env * ha, 0 * t, 0 * t),
        "Spine": (-2.0 * env * ha, 0 * t, 0 * t),
        "Head": (3.0 * env * np.sin(2 * np.pi * 4.2 * (t - t0) - 0.9), 0 * t, 1.5 * env * np.sin(2 * np.pi * 2.1 * (t - t0))),
        "Jaw": (9.0 * env * np.maximum(ha, -0.2), 0 * t, 0 * t),
        "RightShoulder": (0 * t, 0 * t, 3.5 * env * np.sin(2 * np.pi * 4.2 * (t - t0) - 0.5)),
        "LeftShoulder": (0 * t, 0 * t, 4.5 * env * np.sin(2 * np.pi * 4.2 * (t - t0) - 1.1)),
    })  # fmt: skip
    clip.pos[:, sk.idx("Root"), 1] += 0.12 * env * np.maximum(ha, 0)
    clip = cape_wave(sk, clip, 1.2, 4.2, env)
    clip = finish(clip)
    clip.mark(t0, "LaughStart").mark(t1, "LaughEnd")
    clip.meta.update({"kind": "emote", "priority": "Action", "anticipation_by_design": True})
    return clip


def _stomp_pose(sk, side: str, up: bool) -> Pose:
    o = "L" if side == "R" else "R"
    p = stand(sk)
    lean = 1.0 if side == "R" else -1.0
    if up:
        p.hips(dx=-0.35 * lean, dy=0.1)
        p.torso(x=8, z=-5 * lean)
        p.look(x=-6)
        p.set("upper_leg", side, x=62, z=6).set("lower_leg", side, x=-84).set("foot", side, x=-12)
        arms(p, right=(46, 44, 108, 10), left=(52, 40, 100, 10))
        p.set("jaw", "C", x=14)
    else:
        p.hips(dx=0.2 * lean, dy=-0.55)
        p.torso(x=-15, z=3 * lean)
        p.look(x=10)
        p.set("upper_leg", side, x=24, z=10).set("lower_leg", side, x=-30)
        p.set("upper_leg", o, x=16).set("lower_leg", o, x=-26)
        arms(p, right=(-6, 34, 88, -20), left=(-10, 30, 94, -20))
        p.set("jaw", "C", x=30)
    return p


def rage(sk) -> Clip:
    """분노: 주먹을 치켜들고 오른발, 왼발을 차례로 구른다. 마커 "Stomp" 두 번(값 R, L). 2.5초."""
    base = stand(sk)
    kc = KeyClip(sk, "Rage")
    kc.key(0, base, name="start")
    kc.key(0.42, _stomp_pose(sk, "R", True), "outCubic", "upR")
    kc.key(0.60, _stomp_pose(sk, "R", False), "inQuart", "hitR")
    kc.key(0.80, principles.blend_pose(_stomp_pose(sk, "R", False), base, 0.5), "outQuad", "reboundR")
    kc.key(1.22, _stomp_pose(sk, "L", True), "inOutCubic", "upL")
    kc.key(1.40, _stomp_pose(sk, "L", False), "inQuart", "hitL")
    kc.key(1.62, principles.blend_pose(_stomp_pose(sk, "L", False), base, 0.5), "outQuad", "reboundL")
    kc.key(2.5, base, "inOutSine", "end")
    clip = kc.sample(FPS)
    t = clip.times
    env = _keyed([0, 0.2, 0.5, 1.7, 2.3], [0, 0.4, 1, 1, 0], t)
    clip = add_sem(sk, clip, {
        "RightElbow": (5.0 * env * np.sin(2 * np.pi * 9.0 * t), 0 * t, 0 * t),
        "LeftElbow": (5.0 * env * np.sin(2 * np.pi * 8.3 * t + 1.0), 0 * t, 0 * t),
        "Head": (2.0 * env * np.sin(2 * np.pi * 11.0 * t), 2.5 * env * np.sin(2 * np.pi * 7.0 * t + 0.4), 0 * t),
    })  # fmt: skip
    clip = principles.follow_through(clip, ["Head"], 3.5, 0.5)
    clip = finish(clip, 2.6)
    clip.phases = [Phase("windup", 0, 0.60), Phase("active", 0.60, 1.62), Phase("recovery", 1.62, clip.length)]
    clip.mark(0.60, "Stomp", "R").mark(1.40, "Stomp", "L")
    clip.meta.update({"kind": "stomp", "action": True, "enemy": True, "main": ["RightHip"], "priority": "Action"})
    return clip


def defeated(sk) -> Clip:
    """패배: 뒤로 휘청 → 무릎이 꺾임 → 주저앉아 고개를 떨군다. 끝 자세를 유지한다(holdLast). 마커 "Kneel"."""
    base = stand(sk)
    rec = stand(sk).hips(dy=-0.2, dz=0.7)
    rec.torso(x=18, y=-8)
    rec.look(x=-14, y=10)
    rec.set("jaw", "C", x=26)
    arms(rec, right=(38, 34, 40), left=(26, 46, 30))
    buckle = stand(sk).hips(dy=-1.6, dz=0.2)
    buckle.torso(x=-12, y=6)
    buckle.look(x=14)
    for s, o in (("R", 1.0), ("L", 0.8)):
        buckle.set("upper_leg", s, x=44 * o).set("lower_leg", s, x=-78 * o).set("foot", s, x=18)
    arms(buckle, right=(14, 22, 46), left=(18, 26, 38))
    sit = stand(sk).hips(dy=-3.35, dz=0.9)
    sit.torso(x=-30, y=4)
    sit.look(x=34, y=-6, z=6)
    sit.set("jaw", "C", x=10)
    for s, o in (("R", 1.0), ("L", 0.92)):
        sit.set("upper_leg", s, x=58 * o, z=14).set("lower_leg", s, x=-146 * o).set("foot", s, x=42)
    arms(sit, right=(26, 14, 8, 30), left=(20, 20, 14, 30))
    slump = sit.copy()
    slump.torso(x=-36, y=4)
    slump.look(x=40, y=-6, z=8)
    kc = KeyClip(sk, "Defeated")
    kc.key(0, base, name="start")
    kc.key(0.18, rec, "outQuart", "recoil")
    kc.key(0.75, buckle, "inOutSine", "buckle")
    kc.key(1.2, sit, "inQuad", "kneel")
    kc.key(1.36, principles.blend_pose(sit, buckle, 0.07), "outQuad", "bounce")
    kc.key(1.9, slump, "inOutSine", "slump")
    kc.key(2.6, slump, "linear", "end")
    clip = kc.sample(FPS)
    clip = principles.follow_through(clip, ["Head", "LeftWrist", "RightWrist", "Jaw"], 3.0, 0.45)
    clip = finish(clip, 1.8)
    clip.mark(0.0, "Defeat").mark(1.2, "Kneel")
    clip.meta.update({"kind": "death", "reaction": True, "priority": "Override", "hold_last": True})
    return clip


def flinch(sk) -> Clip:
    """움찔: 받아침을 당했을 때. 몸을 뒤로 빼고 고개를 돌리며 오른팔로 막는다. 0.7초."""
    base = stand(sk)
    hit = stand(sk).hips(dz=0.45, dy=-0.15)
    hit.torso(x=13, y=-12, z=4)
    hit.look(x=-8, y=-20, z=-6)
    hit.set("jaw", "C", x=16)
    arms(hit, right=(58, 18, 104, -10), left=(-14, 38, 30, 0))
    kc = KeyClip(sk, "Flinch")
    kc.key(0, base, name="start")
    kc.key(0.10, hit, "outQuart", "hit")
    kc.key(0.24, principles.blend_pose(hit, base, 0.15), "outSine", "hold")
    kc.key(0.7, base, "inOutSine", "end")
    clip = kc.sample(FPS)
    pin_feet(clip)
    clip = principles.follow_through(clip, ["Head", "LeftWrist"], 4.0, 0.5)
    clip = finish(clip, 3.0)
    clip.mark(0.0, "Flinch")
    clip.meta.update({"kind": "hit", "reaction": True, "priority": "Action"})
    return clip


def slam(sk) -> Clip:
    """내리침: 오른 주먹을 머리 위로 들었다가 옆의 팔걸이 높이로 내리친다. 마커 "Hit"(값은 주먹 자리 "x,y,z"). 1.7초."""
    base = stand(sk)
    up = stand(sk).hips(dy=0.15)
    up.torso(x=10, y=10, z=-6)
    up.look(x=-8, y=-10)
    up.set("jaw", "C", x=18)
    arms(up, right=(30, 150, 34, -20), left=(-10, 30, 40))
    down = stand(sk).hips(dy=-0.5, dx=0.3)
    down.torso(x=-14, y=-8, z=8)
    down.look(x=8, y=-14)
    down.set("jaw", "C", x=30)
    arms(down, right=(10, 34, 44, -10), left=(-24, 36, 60))
    kc = KeyClip(sk, "Slam")
    kc.key(0, base, name="start")
    kc.key(0.46, up, "inOutCubic", "raise")
    kc.key(0.58, principles.blend_pose(base, up, 1.06), "outSine", "top")
    kc.key(0.70, down, "inQuart", "impact")
    kc.key(0.86, principles.blend_pose(down, base, 0.18), "outQuad", "squash")
    kc.key(1.7, base, "inOutSine", "end")
    kc = principles.anticipation(kc, "start", amount=0.15, duration=0.18, ease="outSine")
    t_hit = kc.keys[kc.find("impact")].t
    clip = kc.sample(FPS)
    pin_feet(clip)
    clip = principles.follow_through(clip, ["Head", "LeftWrist"], 3.2, 0.5)
    clip = finish(clip, 2.4)
    f = clip.frame_of(t_hit)
    wpos, _ = sk.fk(clip.rot[f], clip.pos[f])
    fist = wpos[sk.idx("RightWrist")]
    clip.phases = [Phase("windup", 0, t_hit - 0.06), Phase("active", t_hit - 0.06, t_hit + 0.12), Phase("recovery", t_hit + 0.12, clip.length)]
    clip.mark(0.0, "Telegraph").mark(t_hit, "Hit", f"{fist[0]:.1f},{fist[1] - 2.5:.1f},{fist[2]:.1f}")
    clip.meta.update({"kind": "slam", "action": True, "enemy": True, "main": ["RightShoulder"], "effector": "RightWrist", "priority": "Action"})
    return clip


def all_clips(sk) -> list:
    return [idle(sk), declare(sk), laugh(sk), rage(sk), defeated(sk), flinch(sk), slam(sk)]


# ------------------------------------------------------------------ 쓰기


def rig_table(sk: Skeleton) -> dict:
    """런타임용 골격 표. "doppel-rig-rt" 에 관절마다 붙는 조각(piece, pieceCFrame, pieceScale)을 더했다(popup-book 의 DragonRig 와 같은 꼴)."""
    joints = []
    for j in sk.joints:
        d = {"name": j.name, "part": j.part or j.name}
        if j.parent:
            d["parent"] = j.parent
        d["offset"] = [round(float(x), 5) for x in j.offset]
        if abs(j.rest_rot[3]) < 0.999999:
            d["rot"] = [round(float(x), 6) for x in j.rest_rot]
        if j.box:
            d["size"] = j.box["size"]
            d["center"] = j.box.get("center", [0, 0, 0])
        d["side"] = j.side
        if j.role:
            d["role"] = j.role
        d["piece"] = PIECE_OF[j.name]
        d["pieceCFrame"] = [0, 0, 0] + I3
        d["pieceScale"] = 1.0
        joints.append(d)
    return {"format": "doppel-rig-rt", "version": 1, "name": sk.name, "forward": "-Z", "height": 20.7, "joints": joints, "anims": ANIMS}


def write_all(sk, clips):
    with open(RIG_JSON, "w", encoding="utf-8") as fh:
        json.dump(sk.to_dict(), fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    head = "-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/demon.py)\n-- stylua: ignore\n"
    with open(os.path.join(P.PIECES_DIR, "DemonRig.luau"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(head + "return " + mesh_export.to_luau(rig_table(sk)) + "\n")
    os.makedirs(ANIM_DIR, exist_ok=True)
    results = []
    for c in clips:
        data = bake.bake(c)
        text = bake.to_luau(data).replace("\nreturn ", "\n-- stylua: ignore\nreturn ", 1)
        path = os.path.join(ANIM_DIR, f"{c.name}.luau")
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        back = bake.to_clip(bake.read(path), sk)
        err = float(np.degrees(mx.q_angle(back.rot, c.rot)).max())
        res = lint.lint(c)
        res["bytes"] = len(text.encode("utf-8"))
        res["roundtrip_deg"] = round(err, 3)
        res["markers"] = [{"t": round(m.t, 4), "name": m.name, "value": m.value} for m in c.markers]
        results.append(res)
        print(lint.report(res))
        print(f"  -> {c.name}.luau {res['bytes']} 바이트, 다시 읽은 오차 {err:.2f}도")
    with open(os.path.join(P.HERE, "demon_lint.json"), "w", encoding="utf-8") as fh:
        json.dump(results, fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    return results


# ------------------------------------------------------------------ 미리보기

_kits: dict = {}


def posed_kit(sk: Skeleton, rot, pos, at=(0.0, 0.0, 0.0)):
    """한 프레임의 마왕을 파트 조합으로. 게임의 재생기가 해야 하는 계산과 같다: 관절의 세계 틀 × 조각의 파트."""
    from mesh.parts import Kit

    wpos, wrot = sk.fk(rot, pos)
    out = Kit("demon")
    for i, j in enumerate(sk.joints):
        name = PIECE_OF[j.name]
        if name not in _kits:
            _kits[name] = P.build(name)
        jr = mx.q_to_matrix(wrot[i])
        for part in _kits[name].parts:
            q = dict(part)
            q["pos"] = jr @ part["pos"] + wpos[i] + np.array(at, float)
            q["rot"] = jr @ part["rot"]
            out.parts.append(q)
    return out


def stage_kit():
    """미리보기 무대: 바닥과 왕좌."""
    from mesh.parts import Kit

    k = Kit("stage")
    k.add(P.build("ThroneRoomFloor"), (0, -1.2, 6))
    k.add(P.build("Throne"), (0, 0, 13))
    return k


CAMERA = {"pos": [-17, 13, -40], "look": [0, 9.5, 2], "fov": 32}


def frame_image(sk, clip, f, size=(320, 300), samples=6):
    from render3d import render_kit

    kit = stage_kit()
    kit.parts += posed_kit(sk, clip.rot[f], clip.pos[f]).parts
    return render_kit(kit, CAMERA, size=size, samples=samples, sun=(58, 205), ambient=0.7)


def make_gif(sk, clip, path, step=3, size=(320, 300), colors=56):
    from PIL import Image

    idx = list(range(0, clip.n - 1 if clip.loop else clip.n, step))
    frames = [frame_image(sk, clip, f, size) for f in idx]
    both = Image.new("RGB", (size[0] * 2, size[1]))
    both.paste(frames[0], (0, 0))
    both.paste(frames[len(frames) // 2], (size[0], 0))
    pal = both.quantize(colors, dither=Image.Dither.NONE)
    ims = [fr.quantize(palette=pal, dither=Image.Dither.NONE) for fr in frames]
    dur = [int(round(1000 * step / clip.fps))] * len(ims)
    if not clip.loop:
        dur[-1] = 900
    os.makedirs(os.path.dirname(path), exist_ok=True)
    ims[0].save(path, save_all=True, append_images=ims[1:], duration=dur, loop=0, optimize=True, disposal=1)
    return os.path.getsize(path)


POSE_AT = {"Idle": 0.0, "Declare": 0.95, "Laugh": 0.9, "Rage": 0.42, "Defeated": 2.4, "Flinch": 0.12, "Slam": 0.60}


def main(argv):
    sk = skeleton()
    clips = all_clips(sk)
    write_all(sk, clips)
    if "--still" in argv:
        from PIL import Image, ImageDraw

        from render3d import save_jpg

        tiles = []
        for c in clips:
            im = frame_image(sk, c, c.frame_of(POSE_AT[c.name]), (400, 380), 12)
            ImageDraw.Draw(im).text((8, 6), c.name, fill=(253, 230, 138))
            tiles.append(im)
        cols = 4
        sheet = Image.new("RGB", (400 * cols, 380 * 2), (18, 12, 28))
        for i, im in enumerate(tiles):
            sheet.paste(im, ((i % cols) * 400, (i // cols) * 380))
        out = os.path.join(P.GAME, "docs", "preview", "demon_poses.jpg")
        print(out, save_jpg(sheet, out, long_side=1600) // 1024, "KB")
    if "--gif" in argv:
        only = [a for a in argv if not a.startswith("--")]
        for c in clips:
            if only and c.name not in only:
                continue
            path = os.path.join(P.GAME, "docs", "preview", f"demon_{c.name}.gif")
            n = make_gif(sk, c, path, step=4 if c.loop else 3)
            print(f"  {path} ({n // 1024} KB)")


if __name__ == "__main__":
    main(sys.argv[1:])
