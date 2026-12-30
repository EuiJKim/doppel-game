"""종이 용: 골격 정의와 동작. asset-studio 의 rig·anim 도구로 만들고 굽는다.

실행 (저장소 뿌리에서):
    PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/popup-book/art/dragon.py [--gif]

만드는 것:
    art/dragon_rig.json                       골격 정의 (doppel-rig)
    src/shared/Pieces/DragonRig.luau          런타임용 골격 + 관절마다 붙는 조각
    src/shared/DragonAnims/<이름>.luau        구운 동작 (doppel-anim)
    art/dragon_lint.json                      동작 검사 결과
    docs/preview/dragon_<이름>.gif            (--gif) 조각을 입힌 미리보기

용의 좌표: 몸통 바닥 가운데가 원점. +Y 가 위, 용은 +Z(보는 사람 쪽)를 본다.
회전의 뜻(쉬는 자세 기준, 도): x = +면 앞(+Z)으로 숙임, y = +면 위에서 보아 반시계, z = +면 +X 쪽 끝이 올라감.
왼쪽 날개(WingL)는 y·z 부호가 저절로 뒤집힌다(오른쪽과 같은 값을 주면 좌우 대칭으로 움직인다).
"""

from __future__ import annotations

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pieces as P  # noqa: E402
from anim import bake, lint, principles  # noqa: E402
from anim.clip import Clip, KeyClip, Phase, Pose  # noqa: E402
from mesh import export as mesh_export  # noqa: E402
from rig import mathx as mx  # noqa: E402
from rig.skeleton import Skeleton  # noqa: E402

RIG_JSON = os.path.join(P.HERE, "dragon_rig.json")
ANIM_DIR = os.path.join(P.GAME, "src", "shared", "DragonAnims")
FPS = 30.0
NECK_LEN = 8.0
COLLAPSED = 0.15  # 접힌 목 마디의 높이 배율
NECKS = ["Neck1", "Neck2", "Neck3"]
FOLD_ORDER = ["Neck3", "Neck2", "Neck1"]  # 탭을 당길 때마다 위에서부터 접힌다


def qx(deg):
    return [round(float(v), 6) for v in mx.q_axis_angle([1.0, 0, 0], math.radians(deg))]


def qy(deg):
    return [round(float(v), 6) for v in mx.q_axis_angle([0, 1.0, 0], math.radians(deg))]


WIDE = {"x": [-200, 200], "y": [-120, 120], "z": [-120, 120]}

RIG = {
    "format": "doppel-rig",
    "version": 1,
    "name": "paper-dragon",
    "units": "studs",
    "forward": "+Z",
    "up": "+Y",
    "description": "종이 용. 몸통-목 마디 3개-머리, 날개 2, 꼬리 2. 책등에서 솟아 +Z 를 본다.",
    "joints": [
        {"name": "Body", "parent": None, "offset": [0, 0, 0], "role": "hips", "side": "C", "part": "DragonBody", "box": {"size": [11.4, 12, 11.4], "center": [0, 6, 0]}},
        {"name": "Neck1", "parent": "Body", "offset": [0, 12, 1.5], "rest_rot": qx(20), "role": "neck", "side": "C", "part": "DragonNeck1", "limits": WIDE, "box": {"size": [7.6, 8, 7.6], "center": [0, 4, 0]}},
        {"name": "Neck2", "parent": "Neck1", "offset": [0, NECK_LEN, 0], "rest_rot": qx(20), "role": "neck", "side": "C", "part": "DragonNeck2", "limits": WIDE, "box": {"size": [7.6, 8, 7.6], "center": [0, 4, 0]}},
        {"name": "Neck3", "parent": "Neck2", "offset": [0, NECK_LEN, 0], "rest_rot": qx(20), "role": "neck", "side": "C", "part": "DragonNeck3", "limits": WIDE, "box": {"size": [7.6, 8, 7.6], "center": [0, 4, 0]}},
        {"name": "Head", "parent": "Neck3", "offset": [0, NECK_LEN, 0], "rest_rot": qx(-45), "role": "head", "side": "C", "part": "DragonHead", "limits": WIDE, "box": {"size": [8, 8, 15], "center": [0, 3, 4]}, "tip": [0, 2.5, 11.5]},
        {"name": "WingR", "parent": "Body", "offset": [6, 9.6, -2.5], "role": "upper_arm", "side": "R", "mirror": "WingL", "part": "DragonWingR", "limits": WIDE, "box": {"size": [33, 24, 0.8], "center": [16.5, 8.1, 0]}, "tip": [32.4, 15.0, 0]},
        {"name": "WingL", "parent": "Body", "offset": [-6, 9.6, -2.5], "rest_rot": qy(180), "role": "upper_arm", "side": "L", "mirror": "WingR", "part": "DragonWingL", "limits": WIDE, "box": {"size": [33, 24, 0.8], "center": [16.5, 8.1, 0]}, "tip": [32.4, 15.0, 0]},
        {"name": "Tail1", "parent": "Body", "offset": [0, 3.2, -6], "role": "tail", "side": "C", "part": "DragonTail1", "limits": WIDE, "box": {"size": [6.1, 6.1, 6.4], "center": [0, 0, -3.2]}},
        {"name": "Tail2", "parent": "Tail1", "offset": [0, 0, -6.4], "role": "tail", "side": "C", "part": "DragonTail2", "limits": WIDE, "box": {"size": [6, 6, 14], "center": [0, 0, -7]}, "tip": [0, 0, -14]},
    ],
}

# 관절마다 붙는 조각. cf 는 관절 틀에서 본 조각 원점(숫자 12개), scale 은 조각 배율.
I3 = [1, 0, 0, 0, 1, 0, 0, 0, 1]
PIECE_AT = {
    "Body": ("DragonBody", [0, 0, 0] + I3, 1.0),
    "Neck1": ("DragonNeck", [0, 0, 0] + I3, 1.0),
    "Neck2": ("DragonNeck", [0, 0, 0] + I3, 1.0),
    "Neck3": ("DragonNeck", [0, 0, 0] + I3, 1.0),
    "Head": ("DragonHead", [0, -1.0, 3.5] + I3, 1.0),
    "WingR": ("DragonWing", [0, -3.9, 0] + I3, 1.5),
    "WingL": ("DragonWing", [0, -3.9, 0] + I3, 1.5),
    # 꼬리 첫 마디는 목 마디 조각을 눕혀 쓴다: 조각의 +Y -> -Z, 배(+Z) -> -Y
    "Tail1": ("DragonNeck", [0, 0, 0, -1, 0, 0, 0, 0, -1, 0, -1, 0], 0.8),
    "Tail2": ("DragonTail", [0, -3.0, -7.0] + I3, 1.0),
}


def skeleton() -> Skeleton:
    sk = Skeleton.from_dict(RIG)
    problems = sk.validate()
    if problems:
        raise SystemExit("골격 정의가 잘못됐다: " + "; ".join(problems))
    return sk


# ------------------------------------------------------------------ 자세 도우미


def pose(sk, body=0.0, neck=(0.0, 0.0, 0.0), head=0.0, yaw=0.0, wing=(0.0, 0.0), wing_l=None, tail=(0.0, 0.0), tail_y=0.0, root=(0.0, 0.0, 0.0), head_roll=0.0) -> Pose:
    """용의 자세. neck 은 마디 셋의 숙임(x), yaw 는 목 전체의 좌우 돌림, wing 은 (올림 z, 뒤로 젖힘 y)."""
    p = Pose(sk)
    p.root = np.array(root, float)
    p.set("Body", x=body)
    for n, a in zip(NECKS, neck):
        p.set(n, x=a, y=yaw / 4)
    p.set("Head", x=head, y=yaw / 4, z=head_roll)
    p.set("WingR", z=wing[0], y=wing[1])
    wl = wing if wing_l is None else wing_l
    p.set("WingL", z=wl[0], y=wl[1])
    p.set("Tail1", x=tail[0], y=tail_y)
    p.set("Tail2", x=tail[1], y=tail_y * 1.4)
    return p


def head_low_point(sk: Skeleton, p: Pose):
    """머리 상자의 가장 낮은 점 (y, 그 점의 z)."""
    rot, pos = p.local()
    corners = sk.box_corners(rot[None], pos[None])[0]
    b = sk.box_joints().index(sk.idx("Head"))
    c = corners[b]
    i = int(np.argmin(c[:, 1]))
    return float(c[i, 1]), float(c[i, 2]), c.mean(axis=0)


def collapse_tracks(clip: Clip, joint: str, s):
    """목 마디 joint 의 높이 배율 s(프레임별)를 넣는다. 위에 얹힌 관절은 줄어든 만큼 내려온다.

    크기 트랙은 관절 틀의 축별 배율이다(납작해질 때 옆으로 조금 퍼진다). 다음 관절의 위치 트랙이 틈을 메운다.
    """
    sk = clip.skel
    j = sk.idx(joint)
    s = np.broadcast_to(np.asarray(s, float), (clip.n,))
    wide = 1.0 + 0.10 * (1.0 - np.clip(s, 0, 1))
    clip.scale[:, j] = np.stack([wide, s, wide], axis=-1)
    for c in sk.children(j):
        drop = np.stack([0 * s, -NECK_LEN * (1 - s), 0 * s], axis=-1)
        clip.pos[:, c] = mx.qrot(mx.qconj(sk.rest_rots[c]), drop)
    return clip


def keyed(times, values, t, ease="inOutSine"):
    from anim.generators import _keyed

    return _keyed(times, values, t, ease)


# ------------------------------------------------------------------ 동작


def idle(sk) -> Clip:
    """대기: 숨쉬기, 목이 천천히 둘러보고, 날개가 살짝 흔들린다. 4초 반복.

    모든 값이 쉬는 자세로부터의 차이라서, 다른 자세 위에 덧입히는(additive) 재생에도 그대로 쓸 수 있다.
    """
    length = 4.0
    n = int(round(length * FPS)) + 1
    t = np.arange(n) / FPS
    w = 2 * np.pi / length
    sem = sk.identity(n)

    def put(name, x=0.0, y=0.0, z=0.0):
        j = sk.idx(name)
        s = -1.0 if sk.joints[j].side == "L" else 1.0
        z0 = np.zeros(n)
        sem[:, j] = mx.q_euler(x + z0, y * s + z0, z * s + z0)

    breath = np.sin(w * t)  # 한 번 숨쉬기
    put("Body", x=-1.6 * breath)
    # 목은 몸보다 조금씩 늦게 따라온다(겹침). 좌우 둘러보기는 숨의 절반 빠르기
    for k, name in enumerate(NECKS):
        ph = 0.35 * (k + 1)
        put(name, x=2.2 * np.sin(w * t - ph), y=3.0 * np.sin(w * t / 1 - ph + 1.2), z=0.8 * np.sin(2 * w * t - ph))
    put("Head", x=-3.0 * np.sin(w * t - 1.5), y=4.0 * np.sin(w * t - 1.5 + 1.2), z=1.5 * np.sin(w * t - 0.4))
    # 날개: 좌우가 똑같지 않게 위상과 크기를 조금 달리한다(쌍둥이 자세 피하기)
    put("WingR", z=5.0 * np.sin(w * t - 0.6) + 1.5 * np.sin(2 * w * t), y=3.0 * np.sin(w * t - 1.0))
    put("WingL", z=4.4 * np.sin(w * t - 0.9) + 1.5 * np.sin(2 * w * t + 0.7), y=2.6 * np.sin(w * t - 1.4))
    put("Tail1", y=6.0 * np.sin(w * t + 0.4), x=1.0 * np.sin(2 * w * t))
    put("Tail2", y=9.0 * np.sin(w * t - 0.4), x=2.0 * np.sin(2 * w * t - 0.5))
    clip = Clip(sk, mx.q_continuous(sk.sem_to_local(sem)), None, None, FPS, True, "Idle")
    clip.pos[:, sk.idx("Body"), 1] = 0.12 * (1 - np.cos(w * t)) / 2  # 숨을 들이쉴 때 살짝 부푼다
    clip.rot[-1], clip.pos[-1] = clip.rot[0], clip.pos[0]
    clip.meta.update({"kind": "dragon_idle", "priority": "Idle"})
    return clip


def slam(sk) -> Clip:
    """내려찍기: 움찔(예비) → 몸을 뒤로 젖혀 머리를 높이 듦 → 1.2초에 타격 → 눌렸다 튀어 오름 → 회복.

    마커 Hit(와 같은 시각의 Impact)가 정확히 1.2초에 온다. 값에는 머리가 닿는 자리(용 좌표 "x,y,z")를 적는다.
    """
    T_HIT = 1.2
    rest = pose(sk)
    up = pose(sk, body=-10, neck=(-24, -30, -26), head=22, wing=(38, -12), wing_l=(33, -16), tail=(8, 14))

    def down_pose(n1):
        return pose(sk, body=13, neck=(n1, 22, 4), head=24, wing=(-22, 26), wing_l=(-26, 22), tail=(-6, -10))

    # 머리가 쪽 표면에 딱 닿게 첫 목 마디의 각을 찾는다(이분법)
    lo, hi = 0.0, 60.0
    for _ in range(40):
        mid = (lo + hi) / 2
        if head_low_point(sk, down_pose(mid))[0] > 0.15:
            lo = mid
        else:
            hi = mid
    down = down_pose(hi)
    _, _, centre = head_low_point(sk, down)
    settle = principles.blend_pose(down, rest, 0.3)
    kc = KeyClip(sk, "Slam")
    kc.key(0, rest, name="start")
    kc.key(0.62, up, "inOutCubic", "raise")
    kc.key(0.80, principles.blend_pose(rest, up, 1.07), "outSine", "top")
    kc.key(0.95, down, "inQuart", "impact")
    kc.key(1.13, principles.blend_pose(down, rest, 0.12), "outQuad", "squash")
    kc.key(1.45, settle, "outCubic", "settle")
    kc.key(2.45, rest, "inOutSine", "end")
    # 예비 동작: 들기 전에 반대(앞·아래)로 살짝 움찔한다. 뒤의 키가 0.25초 밀려 타격이 1.2초가 된다
    kc = principles.anticipation(kc, "start", amount=0.14, duration=0.25, ease="outSine")
    assert abs(kc.keys[kc.find("impact")].t - T_HIT) < 1e-6
    clip = kc.sample(FPS)
    clip = principles.overlap(clip, ["WingL"], delay=0.06)  # 왼쪽 날개가 두 프레임 늦다(쌍둥이 자세 피하기)
    clip = principles.follow_through(clip, ["WingR", "WingL"], 2.6, 0.5)
    clip = principles.drag(clip, "tail", 1.8, 0.45)
    clip.phases = [Phase("windup", 0.0, T_HIT - 0.07), Phase("active", T_HIT - 0.07, T_HIT + 0.13), Phase("recovery", T_HIT + 0.13, clip.length)]
    clip.mark(0.0, "Telegraph").mark(T_HIT - 0.07, "ActiveStart")
    clip.mark(T_HIT, "Hit", f"{centre[0]:.1f},0,{centre[2]:.1f}")  # 게임 코드가 읽는 이름
    clip.mark(T_HIT, "Impact", f"{centre[0]:.1f},0,{centre[2]:.1f}")
    clip.mark(T_HIT + 0.13, "ActiveEnd").mark(1.75, "Cancel")
    clip.meta.update({"kind": "slam", "action": True, "enemy": True, "main": ["Neck1"], "effector": "Head", "priority": "Action"})
    return clip


def wind(sk) -> Clip:
    """종이 바람: 숨을 크게 들이쉬며 뒤로 젖힘 → 머리를 내밀고 내뿜음(떨림) → 가라앉음.

    마커: InhaleStart(0), Blow(내뿜기 시작. BlowStart 도 같은 시각), BlowEnd. 바람은 +Z 로 분다.
    """
    rest = pose(sk)
    inhale = pose(sk, body=-12, neck=(-16, -18, -12), head=-18, wing=(30, -22), wing_l=(26, -26), tail=(10, 12), root=(0, 0.4, 0))
    blow = pose(sk, body=9, neck=(14, 16, 12), head=4, wing=(-6, 34), wing_l=(-10, 30), tail=(-6, -8))
    kc = KeyClip(sk, "Wind")
    kc.key(0, rest, name="start")
    kc.key(0.75, inhale, "inOutCubic", "inhale")
    kc.key(0.95, principles.blend_pose(rest, inhale, 1.06), "outSine", "full")
    kc.key(1.13, blow, "outBack", "blow")
    kc.key(2.33, principles.blend_pose(blow, rest, 0.12), "linear", "sustain")
    kc.key(3.1, rest, "inOutSine", "end")
    t0, t1 = 1.13, 2.33
    clip = kc.sample(FPS)
    t = clip.times
    env = keyed([0, t0 - 0.04, t0 + 0.12, t1, t1 + 0.25], [0, 0, 1, 0.8, 0], t)
    sem = sk.local_to_sem(clip.rot)
    for name, amp, f0 in (("Head", 2.6, 12.0), ("Neck3", 1.2, 10.0), ("WingR", 3.0, 8.0), ("WingL", 3.0, 8.6)):
        j = sk.idx(name)
        a = amp * env * np.sin(2 * np.pi * f0 * t + 0.9 * j)
        b = amp * 0.6 * env * np.sin(2 * np.pi * f0 * 1.31 * t + 0.4)
        sem[:, j] = mx.qmul(mx.q_euler(a, b, 0 * a), sem[:, j])
    clip.rot = mx.q_continuous(sk.sem_to_local(sem))
    clip = principles.overlap(clip, ["WingL"], delay=0.06)
    clip = principles.drag(clip, "tail", 1.6, 0.45)
    # 들이쉴 때 몸통이 부풀고(늘어남) 내뿜을 때 눌린다
    clip = principles.squash_stretch(clip, ["Body"], keyed([0, 0.75, 0.95, t0 + 0.1, t1, clip.length], [1, 1.07, 1.09, 0.93, 0.96, 1], t))
    clip.phases = [Phase("windup", 0, t0), Phase("active", t0, t1), Phase("recovery", t1, clip.length)]
    clip.mark(0.0, "InhaleStart").mark(t0, "Blow", "0,0,1").mark(t0, "BlowStart", "0,0,1").mark(t1, "BlowEnd")
    clip.meta.update({"kind": "roar", "action": True, "enemy": True, "main": ["Neck1"], "priority": "Action"})
    return clip


def stage_scales(stage: int) -> dict[str, float]:
    """탭을 stage 개 당긴 뒤의 목 마디 높이 배율."""
    return {name: (COLLAPSED if k < stage else 1.0) for k, name in enumerate(FOLD_ORDER)}


def fold_segment(sk, stage: int) -> Clip:
    """마디 접힘: 탭이 당겨지면 목 마디 하나가 주름처럼 납작하게 접힌다. 끝 자세를 유지한다(holdLast).

    stage 번째 탭(1~3). 시작 자세는 앞 단계까지 접힌 모습이다.
    먼저 움찔 늘어났다가(예비) 빠르게 눌리고, 조금 지나쳤다가 자리를 잡는다. 머리와 날개가 놀라 젖혀진다.
    """
    rest = pose(sk)
    jolt = pose(sk, body=-5, neck=(-7, -9, -8), head=-16, wing=(26, -10), wing_l=(20, -14), tail=(6, 10), head_roll=6)
    sag = pose(sk, body=3, neck=(4, 5, 4), head=10, wing=(-8, 8), wing_l=(-10, 6))
    kc = KeyClip(sk, f"FoldSegment{stage}")
    kc.key(0, rest, name="start").key(0.16, jolt, "outCubic", "jolt").key(0.50, sag, "inOutCubic", "sag").key(1.0, rest, "inOutSine", "end")
    clip = kc.sample(FPS)
    clip = principles.follow_through(clip, ["WingR", "WingL"], 3.0, 0.45)
    clip = principles.drag(clip, "tail", 2.0, 0.45)
    t = clip.times
    before, after = stage_scales(stage - 1), stage_scales(stage)
    target = FOLD_ORDER[stage - 1]
    for name in NECKS:
        if name == target:
            s = keyed([0, 0.10, 0.30, 0.42, 0.60, 1.0], [1.0, 1.10, COLLAPSED * 0.6, COLLAPSED * 1.35, COLLAPSED * 0.92, COLLAPSED], t, "outCubic")
        else:
            s = np.full(clip.n, after[name])
            assert before[name] == after[name]
        collapse_tracks(clip, name, s)
    clip.mark(0.10, "FoldStart", target).mark(0.30, "Folded", target)
    clip.meta.update({"kind": "fold", "reaction": True, "priority": "Action", "hold_last": True})
    return clip


def fold_away(sk) -> Clip:
    """완전히 접혀 책 속으로: 목이 모두 접힌 모습에서 시작한다.

    솟구쳐 버팀(예비) → 날개를 접고 머리를 숙임 → 몸통 주름이 눌림 → 책등을 축으로 뒤로 눕고 쪽 아래로 가라앉는다.
    마커: Tuck(날개 접기 시작), Flat(누움), Hidden(쪽 아래로 사라짐. 이때 숨기면 된다). 끝 자세를 유지한다.
    """
    start = pose(sk)
    rear = pose(sk, body=8, neck=(6, 6, 6), head=-20, wing=(40, -14), wing_l=(36, -18), tail=(10, 16), root=(0, 0.6, 0))
    tuck = pose(sk, body=4, neck=(8, 10, 10), head=38, wing=(-70, 62), wing_l=(-66, 66), tail=(0, 0))
    flat = pose(sk, body=-88, neck=(-18, -18, -18), head=30, wing=(-84, 80), wing_l=(-82, 82), tail=(80, 6), root=(0, -7.0, -2.0))
    gone = pose(sk, body=-90, neck=(-20, -20, -20), head=30, wing=(-84, 80), wing_l=(-82, 82), tail=(84, 4), root=(0, -26.0, -2.0))
    kc = KeyClip(sk, "FoldAway")
    kc.key(0, start, name="start")
    kc.key(0.30, rear, "outCubic", "rear")
    kc.key(0.95, tuck, "inOutCubic", "tuck")
    kc.key(1.75, flat, "inOutCubic", "flat")
    kc.key(1.95, principles.blend_pose(flat, tuck, 0.03), "outSine", "bounce")
    kc.key(2.6, gone, "inCubic", "gone")
    clip = kc.sample(FPS)
    clip = principles.overlap(clip, ["WingL"], delay=0.05)
    t = clip.times
    for name in NECKS:
        collapse_tracks(clip, name, np.full(clip.n, COLLAPSED))
    # 몸통 주름이 눌린다. 몸에 붙은 관절은 줄어든 만큼 내려온다
    s = keyed([0, 0.30, 0.95, 1.6, clip.length], [1.0, 1.06, 0.8, 0.32, 0.3], t, "inOutSine")
    b = sk.idx("Body")
    clip.scale[:, b] = np.stack([1 + 0.08 * (1 - s), s, 1 + 0.08 * (1 - s)], axis=-1)
    for c in sk.children(b):
        off = sk.offsets[c]
        drop = np.stack([0 * s, -off[1] * (1 - s), 0 * s], axis=-1)
        clip.pos[:, c] = clip.pos[:, c] + mx.qrot(mx.qconj(sk.rest_rots[c]), drop)
    clip.phases = [Phase("windup", 0, 0.30), Phase("active", 0.30, 1.75), Phase("recovery", 1.75, clip.length)]
    clip.mark(0.30, "Tuck").mark(1.75, "Flat").mark(2.45, "Hidden")
    clip.meta.update({"kind": "fold", "action": True, "main": ["Body"], "priority": "Override", "hold_last": True, "anticipation_by_design": False})
    return clip


def all_clips(sk) -> list[Clip]:
    return [idle(sk), slam(sk), wind(sk), fold_segment(sk, 1), fold_segment(sk, 2), fold_segment(sk, 3), fold_away(sk)]


# ------------------------------------------------------------------ 쓰기


def rig_table(sk: Skeleton) -> dict:
    """런타임용 골격 표. roblox-runtime-anim 의 "doppel-rig-rt" 에 조각 자리(pieces)와 접힘 정보(fold)를 더했다."""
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
        piece, cf, scale = PIECE_AT[j.name]
        d["piece"] = piece
        d["pieceCFrame"] = cf
        d["pieceScale"] = scale
        joints.append(d)
    return {
        "format": "doppel-rig-rt",
        "version": 1,
        "name": sk.name,
        "forward": "+Z",
        "joints": joints,
        "fold": {"order": FOLD_ORDER, "collapsed": COLLAPSED, "segmentLength": NECK_LEN},
        "anims": ["Idle", "Slam", "Wind", "FoldSegment1", "FoldSegment2", "FoldSegment3", "FoldAway"],
    }


def write_all(sk, clips):
    with open(RIG_JSON, "w", encoding="utf-8") as fh:
        json.dump(sk.to_dict(), fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    head = "-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/popup-book/art/dragon.py)\n-- stylua: ignore\n"
    with open(os.path.join(P.PIECES_DIR, "DragonRig.luau"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(head + "return " + mesh_export.to_luau(rig_table(sk)) + "\n")
    os.makedirs(ANIM_DIR, exist_ok=True)
    results = []
    for c in clips:
        data = bake.bake(c)
        text = bake.to_luau(data).replace("\nreturn ", "\n-- stylua: ignore\nreturn ", 1)
        path = os.path.join(ANIM_DIR, f"{c.name}.luau")
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        back = bake.to_clip(bake.read(path), sk)  # 쓴 것을 다시 읽어 본다
        err = float(np.degrees(mx.q_angle(back.rot, c.rot)).max())
        res = lint.lint(c)
        res["bytes"] = len(text.encode("utf-8"))
        res["roundtrip_deg"] = round(err, 3)
        res["markers"] = [{"t": round(m.t, 4), "name": m.name, "value": m.value} for m in c.markers]
        results.append(res)
        print(lint.report(res))
        print(f"  -> {c.name}.luau {res['bytes']} 바이트, 다시 읽은 오차 {err:.2f}도")
    with open(os.path.join(P.HERE, "dragon_lint.json"), "w", encoding="utf-8") as fh:
        json.dump(results, fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    return results


# ------------------------------------------------------------------ 미리보기 (조각을 입혀 Cycles 로)


def posed_kit(sk: Skeleton, rot, pos, scale):
    """한 프레임의 용을 파트 조합으로. 게임의 재생기가 해야 하는 계산과 같다."""
    from mesh.parts import Kit

    wpos, wrot = sk.fk(rot, pos)
    out = Kit("dragon")
    for i, j in enumerate(sk.joints):
        name, cf, ps = PIECE_AT[j.name]
        kit = P.build(name)
        pr, pp = np.array(cf[3:], float).reshape(3, 3), np.array(cf[:3], float)
        jr = mx.q_to_matrix(wrot[i])
        s = np.asarray(scale[i], float)
        for part in kit.parts:
            q = dict(part)
            local_pos = (pr @ (part["pos"] * ps) + pp) * s
            lr = pr @ part["rot"]
            # 크기 트랙: 관절 틀의 축별 배율. 파트의 각 축이 관절의 어느 축을 향하는지 보고 크기를 줄인다
            size = [float(part["size"][a] * ps * np.linalg.norm(s * lr[:, a])) for a in range(3)]
            q["pos"] = jr @ local_pos + wpos[i]
            q["rot"] = jr @ lr
            q["size"] = size
            out.parts.append(q)
    return out


def stage_kit(extra=None):
    """미리보기 무대: 쪽 종이와 키 5 짜리 탐험가 대역."""
    from mesh.parts import Kit

    k = Kit("stage")
    k.block((120, 1, 90), (0, -0.5, 12), color=P.CREAM, material="SmoothPlastic")
    k.block((112, 0.1, 82), (0, 0.05, 12), color=(108, 160, 96), material="SmoothPlastic")
    k.block((2, 2.4, 1), (10, 1.3, 34), color=P.TEAL, material="SmoothPlastic")
    k.block((2.2, 2.2, 2.2), (10, 3.6, 34), color=(244, 220, 190), material="SmoothPlastic")
    k.block((3.2, 0.5, 3.2), (10, 4.9, 34), color=P.MUSTARD, material="SmoothPlastic")
    return k


CAMERA = {"pos": [78, 40, 92], "look": [0, 15, 8], "fov": 34}


def frame_image(sk, clip, f, size=(300, 225), samples=6):
    from render_scene import render_kit

    kit = stage_kit()
    d = posed_kit(sk, clip.rot[f], clip.pos[f], clip.scale[f])
    kit.parts += d.parts
    return render_kit(kit, CAMERA, size=size, samples=samples)


def make_gif(sk, clip, path, step=3, size=(300, 225), colors=48):
    from PIL import Image

    idx = list(range(0, clip.n - 1 if clip.loop else clip.n, step))
    frames = [frame_image(sk, clip, f, size) for f in idx]
    both = Image.new("RGB", (size[0] * 2, size[1]))  # 첫 프레임과 가운데 프레임에서 색을 고른다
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


def main(argv):
    sk = skeleton()
    clips = all_clips(sk)
    write_all(sk, clips)
    if "--still" in argv:
        from render_scene import save_jpg

        out = os.path.join(P.HERE, "out", "dragon_still.jpg")
        c = clips[0]
        save_jpg(frame_image(sk, c, 0, (900, 675), 16), out)
        print(out)
    if "--gif" in argv:
        only = [a for a in argv if not a.startswith("--")]
        for c in clips:
            if only and c.name not in only:
                continue
            path = os.path.join(P.GAME, "docs", "preview", f"dragon_{c.name}.gif")
            n = make_gif(sk, c, path, step=4 if c.loop else 3)
            print(f"  {path} ({n // 1024} KB)")


if __name__ == "__main__":
    main(sys.argv[1:])
