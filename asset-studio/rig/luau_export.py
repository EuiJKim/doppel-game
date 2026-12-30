"""골격을 런타임(Luau)용 자료 모듈로 쓴다. RigBuilder(파트 조립)와 CFrame 재생 모드가 읽는다."""
from __future__ import annotations

from .skeleton import Skeleton


def _n(v) -> str:
    s = f"{float(v):.5f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def _v(a) -> str:
    return "{" + ",".join(_n(x) for x in a) + "}"


def rig_to_luau(skel: Skeleton) -> str:
    """형식 "doppel-rig-rt" v1. joints 는 부모가 먼저 오는 순서다."""
    lines = [
        "-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (asset-studio/rig 의 luau_export)",
        "return {",
        '\tformat = "doppel-rig-rt",',
        "\tversion = 1,",
        f'\tname = "{skel.name}",',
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
        lines.append("\t\t{ " + ", ".join(f) + " },")
    lines += ["\t},", "}", ""]
    return "\n".join(lines)
