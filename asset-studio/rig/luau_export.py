"""골격을 런타임(Luau)용 자료 모듈로 쓴다. RigBuilder(파트 조립)와 CFrame 재생 모드가 읽는다."""
from __future__ import annotations

import json
import re

import numpy as np

from .skeleton import Skeleton

RESERVED = set("and break do else elseif end false for function if in local nil not or repeat return then true until while".split())
RIG_FIELDS = {"format", "version", "name", "joints"}
JOINT_FIELDS = {"name", "part", "parent", "offset", "rot", "size", "center", "side", "role"}


def _n(v) -> str:
    s = f"{float(v):.5f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def _v(a) -> str:
    return "{" + ",".join(_n(x) for x in a) + "}"


def _key(k) -> str:
    if not isinstance(k, str):
        raise TypeError(f"추가 필드의 이름은 글자여야 한다: {k!r}")
    return k if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", k) and k not in RESERVED else f"[{json.dumps(k, ensure_ascii=False)}]"


def _value(v) -> str:
    """추가 필드의 값 → 한 줄짜리 Luau 글자. 글자·수·불·목록·사전(열쇠는 글자)·numpy 값을 받는다."""
    if isinstance(v, np.ndarray):
        v = v.tolist()
    if isinstance(v, (bool, np.bool_)):
        return "true" if v else "false"
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, (int, np.integer)):
        return str(int(v))
    if isinstance(v, (float, np.floating)):
        if not np.isfinite(v):
            raise ValueError("추가 필드에 NaN/무한대가 있다")
        s = f"{float(v):.6f}".rstrip("0").rstrip(".")
        return "0" if s == "-0" else s
    if isinstance(v, (list, tuple)):
        return "{" + ",".join(_value(x) for x in v) + "}"
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{_key(k)} = {_value(x)}" for k, x in v.items()) + " }" if v else "{}"
    raise TypeError(f"추가 필드에 쓸 수 없는 값: {type(v).__name__}")


def _split_extra(skel: Skeleton, extra: dict | None):
    extra = extra or {}
    unknown = set(extra) - {"rig", "joints"}
    if unknown:
        raise ValueError(f'extra 의 열쇠는 "rig" 와 "joints" 다: {sorted(unknown)}')
    whole, joints = extra.get("rig") or {}, extra.get("joints") or {}
    missing = [n for n in joints if not skel.has(n)]
    if missing:
        raise ValueError(f"extra: 골격 {skel.name} 에 없는 관절 {missing}")
    for where, fields, base in [("골격", whole, RIG_FIELDS)] + [(n, f, JOINT_FIELDS) for n, f in joints.items()]:
        clash = sorted(set(fields) & base)
        if clash:
            raise ValueError(f"extra: {where} 의 기본 필드는 덮어쓸 수 없다 {clash}")
    return whole, joints


def rig_to_luau(skel: Skeleton, extra: dict | None = None) -> str:
    """형식 "doppel-rig-rt" v1. joints 는 부모가 먼저 오는 순서다.

    extra: 게임이 쓸 추가 필드. {"rig": {골격 전체 필드}, "joints": {관절 이름: {그 관절의 필드}}}
    예: {"rig": {"forward": "+Z"}, "joints": {"Head": {"piece": "DragonHead"}}}
    기본 필드(name, offset …)를 덮어쓰거나 없는 관절을 적으면 ValueError.
    """
    whole, per_joint = _split_extra(skel, extra)
    lines = [
        "-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (asset-studio/rig 의 luau_export)",
        "-- stylua: ignore",
        "return {",
        '\tformat = "doppel-rig-rt",',
        "\tversion = 1,",
        f'\tname = "{skel.name}",',
        *(f"\t{_key(k)} = {_value(v)}," for k, v in whole.items()),
        "\tjoints = {",
    ]
    for i, j in enumerate(skel.joints):
        f = [f'name = "{j.name}"', f'part = "{j.part or j.name}"']
        if j.parent:
            f.append(f'parent = "{j.parent}"')
        f.append(f"offset = {_v(j.offset)}")
        if abs(j.rest_rot[3]) < 0.999999:
            f.append(f"rot = {_v(j.rest_rot)}")
        if j.box:
            f.append(f"size = {_v(j.box['size'])}")
            f.append(f"center = {_v(j.box.get('center', [0, 0, 0]))}")
        f.append(f'side = "{j.side}"')
        if j.role:
            f.append(f'role = "{j.role}"')
        f += [f"{_key(k)} = {_value(v)}" for k, v in per_joint.get(j.name, {}).items()]
        lines.append("\t\t{ " + ", ".join(f) + " },")
    lines += ["\t},", "}", ""]
    return "\n".join(lines)
