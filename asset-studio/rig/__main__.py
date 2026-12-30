"""명령줄 도구.  asset-studio 폴더에서:  .venv/bin/python -m rig <명령> ...

  list                                   내장 골격 목록
  info <골격>                            관절 표
  preview <골격> -o out.png              상자 인형 그림
  fbx <골격> -o out.fbx                  아마추어를 FBX 로
  luau <골격> -o Rig.luau                런타임용 골격 자료(RigBuilder·CFrame 재생용)
  retarget <입력 .bvh|.npz> --src smplx --dst r15 -o out.bvh [--map 대응표.json] [--basis zforward] [--scale 1] [--up z]
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from .skeleton import Skeleton

import numpy as np

from . import bvh, load, builtin_names, preview, retarget
from .luau_export import rig_to_luau


def main(argv=None):
    ap = argparse.ArgumentParser(prog="rig", description="골격 도구")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list")
    for name in ("info", "preview", "fbx", "luau"):
        p = sub.add_parser(name)
        p.add_argument("rig")
        if name != "info":
            p.add_argument("-o", "--out", required=True)
    r = sub.add_parser("retarget")
    r.add_argument("input")
    r.add_argument("--src", default="smplx")
    r.add_argument("--dst", default="r15")
    r.add_argument("--map")
    r.add_argument("--basis", default="roblox", choices=list(bvh.BASES))
    r.add_argument("--scale", type=float, default=1.0)
    r.add_argument("--up", default="y", choices=["y", "z"])
    r.add_argument("-o", "--out", required=True)
    a = ap.parse_args(argv)
    if a.cmd == "list":
        for n in builtin_names():
            sk = load(n)
            print(f"{n:16s} 관절 {len(sk):3d}개  키 {sk.height():5.2f}  {sk.meta.get('description', '')}")
    elif a.cmd == "info":
        sk = load(a.rig)
        for i, j in enumerate(sk.joints):
            print(f"{i:3d} {j.name:22s} 부모={j.parent or '-':18s} 역할={j.role or '-':16s} {j.side} 파트={j.part}")
    elif a.cmd == "preview":
        sk = load(a.rig)
        from PIL import Image

        ims = [preview.render_frame(sk, sk.neutral, view=v, size=(320, 320), label=f"{sk.name} {v}") for v in ("side", "front", "three")]
        w = Image.new("RGB", (960, 320), "white")
        for k, im in enumerate(ims):
            w.paste(im, (k * 320, 0))
        w.save(a.out)
    elif a.cmd == "fbx":
        from . import fbx_export

        fbx_export.export_fbx(load(a.rig), a.out)
    elif a.cmd == "luau":
        Path(a.out).write_text(rig_to_luau(load(a.rig)), encoding="utf-8")
    elif a.cmd == "retarget":
        dst = load(a.dst)
        if a.input.endswith(".npz"):
            src = load("smplx")
            rot, pos, fps = retarget.load_smplx_npz(a.input, up=a.up)
        else:
            src, rot, pos, fps = bvh.read(a.input, basis=a.basis, scale=a.scale)
            if a.src:
                # 파일의 뼈대(길이·휴지 자세)는 그대로 두고, 이름이 같은 관절에 역할·좌우·중립 정보를 입힌다
                ref = load(a.src)
                d = src.to_dict()
                rd = {j["name"]: j for j in ref.to_dict()["joints"]}
                for j in d["joints"]:
                    r = rd.get(j["name"])
                    if r:
                        for k in ("role", "side", "mirror", "limits", "part", "neutral"):
                            if k in r:
                                j[k] = r[k]
                d["name"] = ref.name
                order = [j["name"] for j in d["joints"]]
                src2 = Skeleton.from_dict(d)
                idx = [order.index(n) for n in src2.names]
                rot, pos = rot[:, idx], pos[:, idx]
                src = src2
        mapping = retarget.load_map(a.map) if a.map else retarget.find_map(src, dst)
        if not a.input.endswith(".npz") and not any(np.abs(j.neutral[:3]).max() > 0 for j in src.joints):
            src = retarget.estimate_neutral(src, dst, mapping)
        r2, p2 = retarget.retarget(src, dst, rot, pos, mapping)
        if a.out.endswith(".bvh"):
            bvh.write(a.out, dst, r2, p2, fps)
        else:
            np.savez(a.out, rot=r2, pos=p2, fps=fps, joints=np.array(dst.names))
        print(f"{len(r2)} 프레임, {fps:.1f} fps → {a.out} (대응된 관절 {len([k for k in mapping['map'] if dst.has(k)])}/{len(dst)})")


if __name__ == "__main__":
    main()
