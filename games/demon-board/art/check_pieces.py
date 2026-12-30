"""조각 검사: 크기, 원점, 충돌 약속, 겹친 면, 써 둔 파일과 코드가 같은지, stylua.

실행 (저장소 뿌리에서): PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/demon-board/art/check_pieces.py
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pieces as P  # noqa: E402
from mesh import validate  # noqa: E402

EXTRA_MODULES = {"DemonRig"}


def check_one(spec, kit):
    out = []
    name = spec["name"]
    lo, hi = kit.bounds()
    if not spec.get("joint"):
        if abs(lo[1]) > 0.011:
            out.append(f"{name}: 바닥이 y=0 이 아니다({lo[1]:.2f})")
        if abs(lo[0] + hi[0]) > 0.05:
            out.append(f"{name}: x 가운데가 원점이 아니다({lo[0]:.2f}~{hi[0]:.2f})")
        want = spec["size"]
        got = hi - lo
        if name in ("ThroneRoomFloor", "ThronePillar", "Throne", "Brazier", "Banner"):
            for a in (0, 1) if name != "ThroneRoomFloor" else (0, 2):
                if abs(got[a] - want[a]) > 0.6:
                    out.append(f"{name}: 크기 {['x', 'y', 'z'][a]} = {got[a]:.2f}, 약속은 {want[a]}")
    for p in kit.parts:
        if p["shape"] == "CornerWedge":
            out.append(f"{name}: CornerWedge 를 쓴다({p['name']})")
        if p["material"] != "SmoothPlastic":
            out.append(f"{name}: 재질이 {p['material']} ({p['name']})")
        if p["collide"] != p["name"].startswith("Solid"):
            out.append(f"{name}: 충돌 약속 위반 ({p['name']} canCollide={p['collide']})")
        if tuple(p["color"]) not in COLORS:
            out.append(f"{name}: 팔레트에 없는 색 {p['color']} ({p['name']})")
    solids = [p for p in kit.parts if p["collide"]]
    if spec["solid"] != bool(solids):
        out.append(f"{name}: 딛는 조각 표시와 충돌 파트가 맞지 않는다")
    if name == "Balcony":
        deck = next(p for p in kit.parts if p["name"] == "SolidDeck")
        if list(deck["size"]) != [40.0, 2.0, 14.0]:
            out.append("Balcony: 딛는 판이 40×2×14 가 아니다")
    if name == "Brazier" and not any(p["name"] == "Glow" for p in kit.parts):
        out.append("Brazier: Glow 파트가 없다")
    over = validate.coplanar_overlaps(kit)
    if over:
        txt = ", ".join(f"{kit.parts[a]['name']}#{a}~{kit.parts[b]['name']}#{b}({ar:.2f})" for a, b, ar in over[:4])
        out.append(f"{name}: 같은 평면에 겹친 면 {len(over)}곳: {txt}")
    for i in validate.check_kit(kit).issues:
        if i.level == "error":
            out.append(f"{name}: {i.message}")
    return out


def _rgb(c):
    c = np.asarray(c, float)
    return tuple(int(round(v * 255)) if c.max() <= 1.0 else int(round(v)) for v in c)


COLORS = set(P.COL.values())


def main():
    kits = P.build_all()
    for k in kits.values():
        for p in k.parts:
            p["color"] = _rgb(p["color"])
    problems = []
    for spec in P.PIECES:
        problems += check_one(spec, kits[spec["name"]])
    names = [s["name"] for s in P.PIECES]
    listed = json.load(open(os.path.join(P.HERE, "pieces.json"), encoding="utf-8"))
    if [r["name"] for r in listed] != names:
        problems.append("pieces.json 의 목록이 코드와 다르다. pieces.py 를 다시 돌려라")
    fresh = P.build_all()
    for name in names:
        path = os.path.join(P.PIECES_DIR, f"{name}.luau")
        if not os.path.exists(path) or open(path, encoding="utf-8").read() != P.module_text(fresh[name]):
            problems.append(f"{name}.luau 가 없거나 코드와 다르다. pieces.py 를 다시 돌려라")
    extra = sorted(set(f[:-5] for f in os.listdir(P.PIECES_DIR) if f.endswith(".luau")) - set(names) - EXTRA_MODULES)
    if extra:
        problems.append(f"목록에 없는 모듈: {extra}")
    if shutil.which("stylua"):
        r = subprocess.run(["stylua", "--check", P.PIECES_DIR], capture_output=True, text=True)
        if r.returncode != 0:
            problems.append("stylua 형식이 맞지 않는다:\n" + (r.stdout + r.stderr)[:800])
    print(f"조각 {len(names)}종, 파트 {sum(len(k.parts) for k in kits.values())}개")
    if problems:
        print("\n".join("  - " + p for p in problems))
        return 1
    print("모두 통과")
    return 0


if __name__ == "__main__":
    sys.exit(main())
