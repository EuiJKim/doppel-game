"""조각 검사. 크기·원점·파트 수·딛는 면·Luau 형식을 본다.

실행 (저장소 뿌리에서):
    PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/popup-book/art/check_pieces.py
문제가 있으면 목록을 찍고 종료 코드 1 로 끝난다.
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

THIN_Z = 2.0  # 얇은 조각의 z 두께 한도


def check_one(spec, kit) -> list[str]:
    out = []
    name = spec["name"]
    lo, hi = kit.bounds()
    size = hi - lo
    tx, ty, tz = spec["target"]
    tol = spec["tol"]
    for axis, target, got in (("x", tx, size[0]), ("y", ty, size[1]), ("z", tz, size[2])):
        if target is None:
            continue
        if abs(got - target) > tol * target + 1e-6:
            out.append(f"{name}: {axis} 크기 {got:.2f} 가 목표 {target} 에서 {tol * 100:.0f}% 넘게 벗어난다")
    n = len(kit.parts)
    if n > spec["max_parts"]:
        out.append(f"{name}: 파트 {n}개 > 한도 {spec['max_parts']}")
    if n < 2:
        out.append(f"{name}: 파트가 {n}개뿐이다")
    origin = spec["origin"]
    if origin in ("base", "center_flat", "root"):
        if abs(lo[1]) > 0.02:
            out.append(f"{name}: 바닥이 y={lo[1]:.3f} (0 이어야 한다)")
    if origin in ("base", "center_flat", "center", "book"):
        if abs(lo[0] + hi[0]) / 2 > 0.05 * size[0]:
            out.append(f"{name}: x 가운데가 {(lo[0] + hi[0]) / 2:.2f} 로 치우쳤다")
    if origin == "root" and abs(lo[0]) > 0.7:
        out.append(f"{name}: 뿌리가 x={lo[0]:.2f} (0 근처여야 한다)")
    if origin == "center" and abs(lo[1] + hi[1]) / 2 > 0.05 * size[1]:
        out.append(f"{name}: y 가운데가 치우쳤다")
    if tz is None:
        if size[2] > THIN_Z or max(abs(lo[2]), abs(hi[2])) > THIN_Z:
            out.append(f"{name}: 얇은 조각인데 z 가 {lo[2]:.2f}~{hi[2]:.2f}")
    elif abs(lo[2] + hi[2]) / 2 > 0.06 * size[2]:
        out.append(f"{name}: z 가운데가 {(lo[2] + hi[2]) / 2:.2f} 로 치우쳤다")
    for p in kit.parts:
        if p["shape"] == "CornerWedge":
            out.append(f"{name}: CornerWedge 를 쓴다({p['name']})")
        if p["material"] != "SmoothPlastic":
            out.append(f"{name}: 재질이 {p['material']} ({p['name']})")
        if p["collide"] != p["name"].startswith("Solid"):
            out.append(f"{name}: 충돌 약속 위반 ({p['name']} canCollide={p['collide']})")
    solids = [p for p in kit.parts if p["collide"]]
    if spec["solid"]:
        if not solids:
            out.append(f"{name}: 딛는 조각인데 충돌 파트가 없다")
        else:
            pts = np.vstack([kit._world_points(p) for p in solids])
            depth = pts[:, 2].max() - pts[:, 2].min()
            if depth < 6 - 1e-6:
                out.append(f"{name}: 딛는 덩어리의 깊이가 {depth:.1f} < 6")
            # 가장 높은 충돌 파트는 축에 맞춘 상자거나(윗면 평평) 눕힌 판이어야 한다
            top = max(solids, key=lambda p: kit._world_points(p)[:, 1].max())
            w = kit._world_points(top)
            ymax = w[:, 1].max()
            flat = w[np.abs(w[:, 1] - ymax) < 1e-6]
            area = (flat[:, 0].max() - flat[:, 0].min()) * (flat[:, 2].max() - flat[:, 2].min()) if len(flat) >= 3 else 0.0
            if area < 16:
                out.append(f"{name}: 가장 높은 충돌 파트({top['name']})의 윗면이 평평하지 않다(넓이 {area:.1f})")
    elif solids:
        out.append(f"{name}: 딛는 조각이 아닌데 충돌 파트가 있다")
    over = validate.coplanar_overlaps(kit)
    if over:
        txt = ", ".join(f"{kit.parts[a]['name']}#{a}~{kit.parts[b]['name']}#{b}({ar:.2f})" for a, b, ar in over[:4])
        out.append(f"{name}: 같은 평면에 겹친 면 {len(over)}곳: {txt}")
    rep = validate.check_kit(kit)
    for i in rep.issues:
        if i.level == "error":
            out.append(f"{name}: {i.message}")
    return out


def main():
    kits = P.build_all()
    problems = []
    for spec in P.PIECES:
        problems += check_one(spec, kits[spec["name"]])
    names = [s["name"] for s in P.PIECES]
    if len(set(names)) != len(names):
        problems.append("조각 이름이 겹친다")
    # 써 둔 파일이 지금 코드와 같은지
    listed = json.load(open(os.path.join(P.HERE, "pieces.json"), encoding="utf-8"))
    if [r["name"] for r in listed] != names:
        problems.append("pieces.json 의 목록이 코드와 다르다. pieces.py 를 다시 돌려라")
    for name in names:
        path = os.path.join(P.PIECES_DIR, f"{name}.luau")
        want = P.module_text(kits[name])
        if not os.path.exists(path) or open(path, encoding="utf-8").read() != want:
            problems.append(f"{name}.luau 가 없거나 코드와 다르다. pieces.py 를 다시 돌려라")
    extra = sorted(set(f[:-5] for f in os.listdir(P.PIECES_DIR) if f.endswith(".luau")) - set(names) - {"DragonRig"})
    if extra:
        problems.append(f"목록에 없는 모듈: {extra}")
    if shutil.which("stylua"):
        cfg = os.path.join(P.GAME, "stylua.toml")
        cmd = ["stylua", "--check"] + (["--config-path", cfg] if os.path.exists(cfg) else []) + [P.PIECES_DIR]
        r = subprocess.run(cmd, capture_output=True, text=True)
        if r.returncode != 0:
            problems.append("stylua 형식이 맞지 않는다:\n" + (r.stdout + r.stderr)[:800])
    else:
        print("(stylua 가 없어 형식 검사를 건너뛴다)")
    total = sum(len(k.parts) for k in kits.values())
    print(f"조각 {len(names)}종, 파트 {total}개")
    if problems:
        print("\n".join("  - " + p for p in problems))
        return 1
    print("모두 통과")
    return 0


if __name__ == "__main__":
    sys.exit(main())
