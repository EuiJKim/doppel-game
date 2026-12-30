"""내장 골격 JSON 을 만든다.  실행: python -m rig.make_builtin

치수의 근거
- r15: 관절·파트 이름과 계층은 로블록스 문서로 확인했다(README 참고). 치수(스터드)는
  블록 아바타에 맞춘 어림값이다. 실제 캐릭터는 체형마다 다르므로, 정확한 값이 필요하면
  런타임에서 관절의 C0/C1 을 읽어야 한다.
- smplx: 관절 이름은 공개 저장소의 joint_names.py 로 확인했다. 뼈 길이는 SMPL-X 모델
  파일에서 온 것이 아니라 이 저장소에서 따로 정한 사람 비례 어림값이다.
- 나머지: 이 저장소에서 새로 정했다.
"""
from __future__ import annotations

import numpy as np

from . import mathx as mx
from .skeleton import BUILTIN_DIR, Joint, Skeleton

LIMITS = {
    "spine": {"x": [-60, 45], "y": [-50, 50], "z": [-40, 40]},
    "chest": {"x": [-60, 45], "y": [-50, 50], "z": [-40, 40]},
    "neck": {"x": [-60, 60], "y": [-80, 80], "z": [-45, 45]},
    "head": {"x": [-60, 60], "y": [-80, 80], "z": [-45, 45]},
    "jaw": {"x": [-5, 60], "y": [-10, 10], "z": [-10, 10]},
    "upper_arm": {"x": [-100, 190], "y": [-100, 100], "z": [-60, 180]},
    "lower_arm": {"x": [-5, 155], "y": [-90, 90], "z": [-15, 15]},
    "hand": {"x": [-80, 80], "y": [-80, 80], "z": [-80, 80]},
    "upper_leg": {"x": [-50, 130], "y": [-50, 50], "z": [-35, 70]},
    "lower_leg": {"x": [-155, 5], "y": [-25, 25], "z": [-22, 22]},
    "foot": {"x": [-65, 65], "y": [-35, 35], "z": [-35, 35]},
    "front_upper_leg": {"x": [-90, 90], "y": [-30, 30], "z": [-35, 50]},
    "front_lower_leg": {"x": [-140, 140], "y": [-20, 20], "z": [-10, 10]},
    "front_foot": {"x": [-90, 90], "y": [-35, 35], "z": [-35, 35]},
    "tail": {"x": [-70, 70], "y": [-70, 70], "z": [-40, 40]},
}


def _limits(role, side):
    lim = LIMITS.get(role)
    if not lim:
        return {}
    out = {k: list(v) for k, v in lim.items()}
    if side == "L":  # 왼쪽은 y·z 축 범위를 뒤집는다(벌리기·비틀기 방향이 반대)
        for ax in ("y", "z"):
            lo, hi = out[ax]
            out[ax] = [-hi, -lo]
    return out


def J(name, parent, offset, role="", side="C", part=None, box=None, tip=None, neutral=None, limits=None):
    return Joint(
        name=name,
        parent=parent,
        offset=np.array(offset, dtype=float),
        rest_rot=mx.qid(),
        role=role,
        side=side,
        part=part or name,
        box=box,
        tip=np.array(tip, dtype=float) if tip is not None else None,
        neutral=np.array(neutral, dtype=float) if neutral is not None else mx.qid(),
        limits=_limits(role, side) if limits is None else limits,
    )


def box(size, center=(0, 0, 0)):
    return {"size": list(map(float, size)), "center": list(map(float, center))}


def pair(joints, left, right):
    by = {j.name: j for j in joints}
    by[left].mirror, by[right].mirror = right, left


def r15() -> Skeleton:
    js = [
        J("Root", None, (0, 2.0, 0), "hips", part="LowerTorso", box=box((2, 0.4, 1), (0, 0.2, 0)), limits={}),
        J("Waist", "Root", (0, 0.4, 0), "chest", part="UpperTorso", box=box((2, 1.6, 1), (0, 0.8, 0))),
        J("Neck", "Waist", (0, 1.6, 0), "head", part="Head", box=box((1.2, 1.2, 1.2), (0, 0.6, 0)), tip=(0, 1.2, 0)),
    ]
    for s, sx in (("Left", -1), ("Right", 1)):
        sd = s[0]
        js += [
            J(f"{s}Shoulder", "Waist", (1.35 * sx, 1.4, 0), "upper_arm", sd, f"{s}UpperArm", box((0.7, 1.0, 0.7), (0, -0.3, 0))),
            J(f"{s}Elbow", f"{s}Shoulder", (0, -0.7, 0), "lower_arm", sd, f"{s}LowerArm", box((0.65, 0.9, 0.65), (0, -0.35, 0))),
            J(f"{s}Wrist", f"{s}Elbow", (0, -0.7, 0), "hand", sd, f"{s}Hand", box((0.6, 0.35, 0.6), (0, -0.17, 0)), tip=(0, -0.3, 0)),
            J(f"{s}Hip", "Root", (0.5 * sx, 0, 0), "upper_leg", sd, f"{s}UpperLeg", box((0.8, 1.05, 0.8), (0, -0.4, 0))),
            J(f"{s}Knee", f"{s}Hip", (0, -0.85, 0), "lower_leg", sd, f"{s}LowerLeg", box((0.7, 1.0, 0.7), (0, -0.4, 0))),
            J(f"{s}Ankle", f"{s}Knee", (0, -0.85, 0), "foot", sd, f"{s}Foot", box((0.7, 0.3, 1.0), (0, -0.15, -0.1)), tip=(0, -0.15, -0.4)),
        ]
    for n in ("Shoulder", "Elbow", "Wrist", "Hip", "Knee", "Ankle"):
        pair(js, f"Left{n}", f"Right{n}")
    meta = {
        "units": "studs",
        "forward": "-Z",
        "up": "+Y",
        "description": "로블록스 R15. 관절 이름은 Motor6D 이름, part 는 Motor6D.Part1(움직이는 파트) 이름.",
        "root_part": {"name": "HumanoidRootPart", "center": [0, 3.0, 0], "size": [2, 2, 1]},
        "dimension_source": "블록 아바타 어림값(미확인). 이름·계층만 문서로 확인.",
    }
    return Skeleton("r15", js, meta)


SMPLX_NAMES = [
    "pelvis", "left_hip", "right_hip", "spine1", "left_knee", "right_knee", "spine2", "left_ankle",
    "right_ankle", "spine3", "left_foot", "right_foot", "neck", "left_collar", "right_collar", "head",
    "left_shoulder", "right_shoulder", "left_elbow", "right_elbow", "left_wrist", "right_wrist", "jaw",
    "left_eye_smplhf", "right_eye_smplhf",
    "left_index1", "left_index2", "left_index3", "left_middle1", "left_middle2", "left_middle3",
    "left_pinky1", "left_pinky2", "left_pinky3", "left_ring1", "left_ring2", "left_ring3",
    "left_thumb1", "left_thumb2", "left_thumb3",
    "right_index1", "right_index2", "right_index3", "right_middle1", "right_middle2", "right_middle3",
    "right_pinky1", "right_pinky2", "right_pinky3", "right_ring1", "right_ring2", "right_ring3",
    "right_thumb1", "right_thumb2", "right_thumb3",
]  # 「확인」 vchoutas/smplx smplx/joint_names.py 의 JOINT_NAMES 앞 55개(모델 관절)

# 「미확인」 부모 번호는 모델 파일(kintree_table)에 들어 있어 직접 확인하지 못했다. 널리 알려진 값이다.
SMPLX_PARENTS = [
    -1, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 9, 9, 12, 13, 14, 16, 17, 18, 19, 15, 15, 15,
    20, 25, 26, 20, 28, 29, 20, 31, 32, 20, 34, 35, 20, 37, 38,
    21, 40, 41, 21, 43, 44, 21, 46, 47, 21, 49, 50, 21, 52, 53,
]

SMPLX_ROLE = {
    "pelvis": "hips", "spine1": "spine", "spine2": "spine", "spine3": "chest", "neck": "neck", "head": "head",
    "jaw": "jaw", "collar": "collar", "shoulder": "upper_arm", "elbow": "lower_arm", "wrist": "hand",
    "hip": "upper_leg", "knee": "lower_leg", "ankle": "foot", "foot": "toe",
}


def smplx() -> Skeleton:
    k = 3.0  # 미터 어림값 → 스터드(키 약 5.2 스터드)
    # 왼쪽 기준 오프셋(미터, 로블록스 축: 왼쪽 = -X, 앞 = -Z). 이 저장소에서 정한 어림 비례다.
    off = {
        "pelvis": (0, 0.973, 0), "hip": (-0.09, -0.08, 0), "spine1": (0, 0.11, 0), "knee": (0, -0.40, 0),
        "spine2": (0, 0.13, 0), "ankle": (0, -0.41, 0), "spine3": (0, 0.06, 0), "foot": (0, -0.06, -0.12),
        "neck": (0, 0.21, 0), "collar": (-0.05, 0.12, 0), "head": (0, 0.09, 0), "shoulder": (-0.12, 0.03, 0),
        "elbow": (-0.26, 0, 0), "wrist": (-0.25, 0, 0), "jaw": (0, 0.0, -0.03), "eye_smplhf": (-0.03, 0.07, -0.07),
        "index1": (-0.10, 0, -0.025), "index2": (-0.03, 0, 0), "index3": (-0.025, 0, 0),
        "middle1": (-0.10, 0, 0), "middle2": (-0.032, 0, 0), "middle3": (-0.027, 0, 0),
        "pinky1": (-0.09, 0, 0.04), "pinky2": (-0.022, 0, 0), "pinky3": (-0.018, 0, 0),
        "ring1": (-0.095, 0, 0.02), "ring2": (-0.03, 0, 0), "ring3": (-0.025, 0, 0),
        "thumb1": (-0.04, -0.01, -0.03), "thumb2": (-0.03, 0, -0.012), "thumb3": (-0.027, 0, -0.008),
    }
    boxes = {
        "pelvis": box((0.9, 0.5, 0.6), (0, 0.05, 0)), "spine1": box((0.85, 0.4, 0.55), (0, 0.2, 0)),
        "spine2": box((0.9, 0.3, 0.6), (0, 0.1, 0)), "spine3": box((1.0, 0.7, 0.6), (0, 0.3, 0)),
        "neck": box((0.3, 0.3, 0.3), (0, 0.12, 0)), "head": box((0.55, 0.7, 0.6), (0, 0.3, -0.03)),
        "shoulder": box((0.78, 0.3, 0.3), (-0.39, 0, 0)), "elbow": box((0.75, 0.25, 0.25), (-0.37, 0, 0)),
        "wrist": box((0.3, 0.1, 0.25), (-0.15, 0, 0)), "hip": box((0.4, 1.2, 0.4), (0, -0.6, 0)),
        "knee": box((0.33, 1.23, 0.33), (0, -0.6, 0)), "ankle": box((0.3, 0.2, 0.75), (0, -0.15, -0.15)),
    }
    tips = {"head": (0, 0.5, 0), "foot": (0, 0, -0.2), "jaw": (0, -0.1, -0.2), "eye_smplhf": (0, 0, -0.05)}
    js = []
    for i, name in enumerate(SMPLX_NAMES):
        side, base = "C", name
        if name.startswith("left_"):
            side, base = "L", name[5:]
        elif name.startswith("right_"):
            side, base = "R", name[6:]
        o = np.array(off[base], dtype=float) * k
        b = boxes.get(base)
        tip = tips.get(base)
        if base.endswith("3") and base[:-1] in ("index", "middle", "pinky", "ring", "thumb"):
            tip = (-0.02, 0, 0)
        tip = None if tip is None else np.array(tip, dtype=float) * k
        if side == "R":
            o = o * [-1, 1, 1]
            if b:
                b = box(b["size"], (-b["center"][0], b["center"][1], b["center"][2]))
            if tip is not None:
                tip = tip * [-1, 1, 1]
        neutral = None
        if base == "shoulder":  # T 자세 → 차렷: 왼팔은 +Z 축으로 +90°, 오른팔은 -90°
            neutral = mx.q_euler(z=90.0 if side == "L" else -90.0)
        parent = SMPLX_NAMES[SMPLX_PARENTS[i]] if SMPLX_PARENTS[i] >= 0 else None
        role = SMPLX_ROLE.get(base, "finger" if base[-1] in "123" else "")
        js.append(J(name, parent, o, role, side, name, b, tip, neutral, limits={} if role in ("hips", "finger", "collar", "toe", "") else None))
    for name in SMPLX_NAMES:
        if name.startswith("left_"):
            pair(js, name, "right_" + name[5:])
    meta = {
        "units": "studs",
        "forward": "-Z",
        "up": "+Y",
        "description": "SMPL-X v1.1 의 관절 이름·계층만 담았다. 휴지 자세는 T 자세. 뼈 길이는 이 저장소의 어림값이며 SMPL-X 모델 데이터가 아니다.",
        "source_basis": "SMPL-X 원래 축은 +Y 위, +Z 앞, +X 가 몸의 왼쪽이다. 이 파일은 로블록스 축으로 바꿔 적었다(Y 축 180° 회전).",
        "license_note": "SMPL-X 모델·데이터는 비상업 연구용 라이선스다. 이 파일에는 관절 이름과 계층만 있고 모델 파일·형태 데이터는 없다.",
    }
    return Skeleton("smplx", js, meta)


def biped_creature() -> Skeleton:
    js = [
        J("Root", None, (0, 6.0, 0), "hips", part="Hips", box=box((4.5, 2, 3), (0, 0.5, 0)), limits={}),
        J("Spine", "Root", (0, 1.5, 0), "spine", part="Belly", box=box((5, 2.5, 3.2), (0, 1.2, 0))),
        J("Chest", "Spine", (0, 2.5, 0), "chest", part="Chest", box=box((7, 3.5, 4), (0, 1.6, -0.2))),
        J("Neck", "Chest", (0, 3.3, -0.5), "neck", part="NeckPart", box=box((1.8, 1.0, 1.8), (0, 0.4, 0))),
        J("Head", "Neck", (0, 0.9, -0.3), "head", part="HeadPart", box=box((2.6, 2.2, 2.8), (0, 1.0, -0.3)), tip=(0, 2, 0)),
        J("Jaw", "Head", (0, 0.3, -0.4), "jaw", part="JawPart", box=box((2.2, 0.6, 2.2), (0, -0.3, -0.8)), tip=(0, 0, -2)),
        J("Tail1", "Root", (0, 0.4, 1.5), "tail", part="TailA", box=box((1.6, 1.6, 2.6), (0, 0, 1.2))),
        J("Tail2", "Tail1", (0, 0, 2.4), "tail", part="TailB", box=box((1.2, 1.2, 2.4), (0, 0, 1.1))),
        J("Tail3", "Tail2", (0, 0, 2.2), "tail", part="TailC", box=box((0.8, 0.8, 2.2), (0, 0, 1.1)), tip=(0, 0, 2.2)),
    ]
    for s, sx in (("Left", -1), ("Right", 1)):
        sd = s[0]
        js += [
            J(f"{s}Shoulder", "Chest", (4.2 * sx, 2.6, 0), "upper_arm", sd, f"{s}UpperArm", box((2.2, 4.2, 2.2), (0, -1.9, 0))),
            J(f"{s}Elbow", f"{s}Shoulder", (0, -4.0, 0), "lower_arm", sd, f"{s}LowerArm", box((2.6, 4.4, 2.6), (0, -2.0, 0))),
            J(f"{s}Wrist", f"{s}Elbow", (0, -4.2, 0), "hand", sd, f"{s}Fist", box((3.2, 2.6, 3.2), (0, -1.2, 0)), tip=(0, -2.4, 0)),
            J(f"{s}Hip", "Root", (1.6 * sx, 0, 0), "upper_leg", sd, f"{s}UpperLeg", box((2.2, 3.2, 2.4), (0, -1.4, 0))),
            J(f"{s}Knee", f"{s}Hip", (0, -2.9, 0), "lower_leg", sd, f"{s}LowerLeg", box((2.0, 2.2, 2.0), (0, -1.0, 0))),
            J(f"{s}Ankle", f"{s}Knee", (0, -2.5, 0), "foot", sd, f"{s}Foot", box((2.4, 0.6, 3.4), (0, -0.3, -0.5)), tip=(0, -0.2, -1.5)),
        ]
    for n in ("Shoulder", "Elbow", "Wrist", "Hip", "Knee", "Ankle"):
        pair(js, f"Left{n}", f"Right{n}")
    meta = {"units": "studs", "forward": "-Z", "up": "+Y", "description": "큰 두 발 보스. 팔이 길고 꼬리와 턱이 있다. 키 약 16 스터드."}
    return Skeleton("biped-creature", js, meta)


def quadruped() -> Skeleton:
    js = [
        J("Root", None, (0, 3.0, 1.6), "hips", part="Hips", box=box((1.6, 1.5, 1.8), (0, 0, 0)), limits={}),
        J("Spine", "Root", (0, 0, -1.0), "spine", part="Belly", box=box((1.7, 1.6, 1.8), (0, 0, -0.8))),
        J("Chest", "Spine", (0, 0, -1.6), "chest", part="Chest", box=box((1.9, 1.8, 1.6), (0, 0, -0.5))),
        J("Neck", "Chest", (0, 0.5, -1.1), "neck", part="NeckPart", box=box((1.0, 1.0, 1.4), (0, 0.3, -0.5))),
        J("Head", "Neck", (0, 0.7, -1.0), "head", part="HeadPart", box=box((1.2, 1.1, 1.6), (0, 0.1, -0.6)), tip=(0, 0, -1.4)),
        J("Jaw", "Head", (0, -0.3, -0.5), "jaw", part="JawPart", box=box((0.9, 0.3, 1.1), (0, -0.1, -0.5)), tip=(0, 0, -1)),
        J("Tail1", "Root", (0, 0.4, 0.9), "tail", part="TailA", box=box((0.5, 0.5, 1.0), (0, 0, 0.5))),
        J("Tail2", "Tail1", (0, 0, 1.0), "tail", part="TailB", box=box((0.4, 0.4, 1.0), (0, 0, 0.5))),
        J("Tail3", "Tail2", (0, 0, 1.0), "tail", part="TailC", box=box((0.3, 0.3, 1.0), (0, 0, 0.5)), tip=(0, 0, 1.0)),
    ]
    for s, sx in (("Left", -1), ("Right", 1)):
        sd = s[0]
        js += [
            J(f"Front{s}Shoulder", "Chest", (0.7 * sx, -0.5, -0.4), "front_upper_leg", sd, f"Front{s}UpperLeg", box((0.6, 1.4, 0.7), (0, -0.6, 0))),
            J(f"Front{s}Elbow", f"Front{s}Shoulder", (0, -1.2, 0), "front_lower_leg", sd, f"Front{s}LowerLeg", box((0.5, 1.2, 0.5), (0, -0.55, 0))),
            J(f"Front{s}Wrist", f"Front{s}Elbow", (0, -1.1, 0), "front_foot", sd, f"Front{s}Paw", box((0.6, 0.2, 0.8), (0, -0.1, -0.1)), tip=(0, -0.1, -0.4)),
            J(f"Back{s}Hip", "Root", (0.7 * sx, -0.5, 0.3), "upper_leg", sd, f"Back{s}UpperLeg", box((0.6, 1.4, 0.8), (0, -0.6, 0))),
            J(f"Back{s}Knee", f"Back{s}Hip", (0, -1.2, 0), "lower_leg", sd, f"Back{s}LowerLeg", box((0.5, 1.2, 0.5), (0, -0.55, 0))),
            J(f"Back{s}Ankle", f"Back{s}Knee", (0, -1.1, 0), "foot", sd, f"Back{s}Paw", box((0.6, 0.2, 0.8), (0, -0.1, -0.1)), tip=(0, -0.1, -0.4)),
        ]
    for n in ("FrontShoulder", "FrontElbow", "FrontWrist", "BackHip", "BackKnee", "BackAnkle"):
        a = n.replace("Front", "Front{}").replace("Back", "Back{}")
        pair(js, a.format("Left"), a.format("Right"))
    meta = {"units": "studs", "forward": "-Z", "up": "+Y", "description": "네 발 짐승(늑대 크기). 앞다리는 front_* 역할, 뒷다리는 다리 역할."}
    return Skeleton("quadruped", js, meta)


def props() -> list[Skeleton]:
    m = {"units": "studs", "forward": "-Z", "up": "+Y"}
    door = Skeleton(
        "prop-door",
        [
            J("Frame", None, (0, 0, 0), "prop_base", part="Frame", box=box((4.6, 7.4, 0.5), (0, 3.7, 0)), limits={}),
            J("Hinge", "Frame", (-2, 0, 0), "prop", part="Door", box=box((4, 7, 0.3), (2, 3.5, 0)), tip=(4, 0, 0), limits={"x": [0, 0], "y": [-110, 110], "z": [0, 0]}),
        ],
        {**m, "description": "문. Hinge 가 Y 축으로 돈다."},
    )
    lever = Skeleton(
        "prop-lever",
        [
            J("Base", None, (0, 0, 0), "prop_base", part="Base", box=box((1.2, 0.5, 2), (0, 0.25, 0)), limits={}),
            J("Pivot", "Base", (0, 0.5, 0), "prop", part="Handle", box=box((0.3, 2, 0.3), (0, 1, 0)), tip=(0, 2, 0), limits={"x": [-50, 50], "y": [0, 0], "z": [0, 0]}),
        ],
        {**m, "description": "레버. Pivot 이 X 축으로 돈다."},
    )
    chest = Skeleton(
        "prop-chest",
        [
            J("Base", None, (0, 0, 0), "prop_base", part="Base", box=box((3, 1.6, 2), (0, 0.8, 0)), limits={}),
            J("LidHinge", "Base", (0, 1.6, 1.0), "prop", part="Lid", box=box((3, 0.6, 2), (0, 0.3, -1.0)), tip=(0, 0, -2), limits={"x": [0, 120], "y": [0, 0], "z": [0, 0]}),
        ],
        {**m, "description": "보물 상자. LidHinge 가 X 축으로 돈다(뚜껑이 뒤로 열린다)."},
    )
    return [door, lever, chest]


def main():
    BUILTIN_DIR.mkdir(exist_ok=True)
    for sk in [r15(), smplx(), biped_creature(), quadruped(), *props()]:
        problems = sk.validate()
        if problems:
            raise SystemExit(f"{sk.name}: {problems}")
        sk.save(BUILTIN_DIR / f"{sk.name}.json")
        print(f"{sk.name}: 관절 {len(sk)}개, 키 {sk.height():.2f}")


if __name__ == "__main__":
    main()
