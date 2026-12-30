"""명령줄 도구.  asset-studio 폴더에서:  .venv/bin/python -m mesh <명령>

  list                               만들 수 있는 모델 종류
  make <종류> [--seed N] [--tris N] [--out 폴더] [--formats fbx,glb,...] [--atlas] [--preview] [--front=+z] [--set 이름=값 ...]
  preview <종류> [--seed N] [--turntable] [--front=+z] [--out 파일.png]
  samples [--out 폴더]               견본 전부를 다시 만들고 표(samples/README.md)를 쓴다
  check <partkit.json>               파트 조합 파일 검사
  approx <종류> [--cells N]          메시를 상자 파트로 어림한 결과를 미리보기로 저장
"""

from __future__ import annotations

import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ALL_FORMATS = "fbx,glb,obj,mesh_luau,parts_luau,parts_json"


def _params(pairs):
    out = {}
    for p in pairs or []:
        k, v = p.split("=", 1)
        try:
            out[k] = json.loads(v)
        except json.JSONDecodeError:
            out[k] = v
    return out


def cmd_list(_):
    from . import build

    for k in build.GENERATORS:
        doc = (build.GENERATORS[k].__doc__ or "").strip().splitlines()[0]
        print(f"{k:10s} 기본 삼각형 {build.DEFAULT_TRIS[k]:5d}  {doc}")


def cmd_make(a):
    from . import build, export, preview, validate

    asset = build.make(a.kind, seed=a.seed, tris=a.tris, **_params(a.set))
    rm, rk = validate.check_mesh(asset.mesh), validate.check_kit(asset.kit)
    print(rm.text())
    print(rk.text())
    out = a.out or os.path.join(HERE, "out", f"{a.kind}_{a.seed}")
    done = export.export_all(asset, out, tuple(a.formats.split(",")), atlas=a.atlas)
    for fmt, (path, size) in done.items():
        print(f"  {fmt:10s} {size:8d} 바이트  {path}")
    if a.preview:
        p = os.path.join(out, "preview.png")
        preview.compare(asset.mesh, asset.kit, p, front=a.front)
        print("  미리보기  ", p)
    return 0 if (rm.ok and rk.ok) else 1


def cmd_preview(a):
    from . import build, preview

    asset = build.make(a.kind, seed=a.seed, tris=a.tris, **_params(a.set))
    out = a.out or os.path.join(HERE, "out", f"{a.kind}_{a.seed}_{'turn' if a.turntable else 'views'}.png")
    if a.turntable:
        preview.turntable(asset.mesh, out, front=a.front)
    else:
        preview.compare(asset.mesh, asset.kit, out, front=a.front)
    print(out)


def cmd_samples(a):
    from . import samples

    samples.build_all(a.out or os.path.join(HERE, "samples"))


def cmd_check(a):
    from . import validate
    from .parts import Kit

    with open(a.path, encoding="utf-8") as fh:
        kit = Kit.from_dict(json.load(fh))
    r = validate.check_kit(kit)
    print(r.text())
    return 0 if r.ok else 1


def cmd_approx(a):
    from . import approx, build, preview, validate

    asset = build.make(a.kind, seed=a.seed)
    kit = approx.voxel_kit(asset.mesh, target_cells=a.cells)
    print(validate.check_kit(kit).text())
    out = a.out or os.path.join(HERE, "out", f"{a.kind}_{a.seed}_voxel.png")
    preview.compare(asset.mesh, kit, out)
    print(out)


def main(argv=None):
    ap = argparse.ArgumentParser(prog="mesh", description="로블록스용 3D 모델 만들기·검사·내보내기")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list").set_defaults(fn=cmd_list)
    for name, fn in (("make", cmd_make), ("preview", cmd_preview), ("approx", cmd_approx)):
        p = sub.add_parser(name)
        p.add_argument("kind")
        p.add_argument("--seed", type=int, default=0)
        p.add_argument("--tris", type=int, default=None)
        p.add_argument("--out", default=None)
        p.add_argument("--set", nargs="*", default=[], help="생성기 매개변수, 예: --set height=20 tiers=4")
        p.set_defaults(fn=fn)
        if name in ("make", "preview"):
            p.add_argument("--front", choices=("-z", "+z"), default="-z", help="미리보기에서 모델의 앞이 보는 쪽. 등호로 붙여 쓴다: --front=+z")
        if name == "make":
            p.add_argument("--formats", default=ALL_FORMATS)
            p.add_argument("--atlas", action="store_true", help="면 색을 팔레트 텍스처로 옮긴다")
            p.add_argument("--preview", action="store_true")
        if name == "preview":
            p.add_argument("--turntable", action="store_true")
        if name == "approx":
            p.add_argument("--cells", type=int, default=14)
    p = sub.add_parser("samples")
    p.add_argument("--out", default=None)
    p.set_defaults(fn=cmd_samples)
    p = sub.add_parser("check")
    p.add_argument("path")
    p.set_defaults(fn=cmd_check)
    a = ap.parse_args(argv)
    return a.fn(a) or 0


if __name__ == "__main__":
    sys.exit(main())
