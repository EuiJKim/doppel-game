"""명령줄 도구.  asset-studio 폴더에서:  .venv/bin/python -m anim <명령> ...

  list                                  생성기와 내장 골격 목록
  make <생성기> --rig r15 -o out/dir    만들기 → 굽기(.luau) + 검사(.lint.json) [+ --gif --sheet --bvh --fbx --json]
  lint <구운 .luau> --rig r15           구운 자료를 검사
  preview <구운 .luau> --rig r15 -o x   구운 자료를 GIF/PNG 로
  samples                               견본 전부 다시 만들기(anim/samples)
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import rig

from . import bake, export, generators, lint, preview


def make(args):
    sk = rig.load(args.rig)
    kw = {}
    if args.speed is not None:
        kw["speed"] = args.speed
    if args.fps:
        kw["fps"] = args.fps
    clip = generators.GENERATORS[args.generator](sk, **kw)
    if args.name:
        clip.name = args.name
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    data = bake.bake(clip, reduce=not args.dense)
    size = bake.write(data, out / f"{clip.name}.luau")
    res = lint.lint(clip)
    (out / f"{clip.name}.lint.json").write_text(json.dumps(res, ensure_ascii=False, indent=1), encoding="utf-8")
    print(lint.report(res))
    print(f"  → {out / (clip.name + '.luau')} ({size} 바이트)")
    if args.gif:
        preview.gif(clip, out / f"{clip.name}.gif")
    if args.sheet:
        preview.sheet(clip, out / f"{clip.name}.png")
    if args.bvh:
        export.to_bvh(clip, out / f"{clip.name}.bvh")
    if args.fbx:
        export.to_fbx(clip, out / f"{clip.name}.fbx")
    if args.json:
        export.to_json(clip, out / f"{clip.name}.json")


def main(argv=None):
    ap = argparse.ArgumentParser(prog="anim", description="애니메이션 만들기·굽기·검사")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list")
    m = sub.add_parser("make")
    m.add_argument("generator", choices=sorted(generators.GENERATORS))
    m.add_argument("--rig", default="r15")
    m.add_argument("-o", "--out", default="anim/out")
    m.add_argument("--name")
    m.add_argument("--speed", type=float)
    m.add_argument("--fps", type=float)
    m.add_argument("--dense", action="store_true", help="키를 줄이지 않고 모든 프레임을 적는다")
    for f in ("gif", "sheet", "bvh", "fbx", "json"):
        m.add_argument(f"--{f}", action="store_true")
    ln = sub.add_parser("lint")
    ln.add_argument("file")
    ln.add_argument("--rig")
    pv = sub.add_parser("preview")
    pv.add_argument("file")
    pv.add_argument("--rig")
    pv.add_argument("-o", "--out", default="anim/out/preview")
    sub.add_parser("samples")
    a = ap.parse_args(argv)
    if a.cmd == "list":
        print("생성기:", ", ".join(sorted(generators.GENERATORS)))
        print("골격:", ", ".join(rig.builtin_names()))
    elif a.cmd == "make":
        make(a)
    elif a.cmd in ("lint", "preview"):
        data = bake.read(a.file)
        clip = bake.to_clip(data, rig.load(a.rig or data["rig"]))
        if a.cmd == "lint":
            print(lint.report(lint.lint(clip)))
        else:
            preview.gif(clip, a.out + ".gif")
            preview.sheet(clip, a.out + ".png")
            print(a.out + ".gif", a.out + ".png")
    elif a.cmd == "samples":
        from . import make_samples

        make_samples.main()


if __name__ == "__main__":
    main()
