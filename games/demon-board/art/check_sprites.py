"""2D 그림 자료(src/shared/Sprites/*.luau) 검사. 문제가 있으면 끝 코드 1.

실행 (저장소 뿌리에서): asset-studio/.venv/bin/python games/demon-board/art/check_sprites.py
보는 것: 약속한 이름이 모두 있는가 / 남는 파일이 없는가 / 크기·프레임 수·fps / 사각형 수 한도 / 색이 양식의 팔레트 안인가 /
        사각형이 그림 밖으로 나가거나 서로 겹치지 않는가 / 걷는 프레임이 정말 다른가 / sprites.json 과 맞는가 / stylua 가 건드리지 않는가
"""
import json
import os
import shutil
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
ROOT = os.path.dirname(os.path.dirname(GAME))
sys.path.insert(0, os.path.join(ROOT, "asset-studio", "image"))
import mosaic as mz  # noqa: E402

DIR = os.path.join(GAME, "src", "shared", "Sprites")
LIMIT = {(8, 8): 60, (16, 16): 60, (24, 24): 120, (16, 32): 120, (32, 16): 120, (32, 44): 200, (48, 48): 300}

# 이름 -> (너비, 높이, 프레임 수)
WANT = {}
for k in ("Arrow", "Cannon", "Magic", "Sniper"):
    for lv in (1, 3, 5):
        WANT[f"Tower{k}{lv}"] = (16, 16, 1)
for n in ("Wall", "WallBroken", "TileGround1", "TileGround2", "TileGround3", "TilePath", "Target", "Eye",
          "IconGold", "IconHeart", "IconWave", "IconSell", "IconUpgrade", "IconReady", "Parry", "Shard"):
    WANT[n] = (16, 16, 1)
for n in ("Grunt", "Armor", "Runner", "Shield", "Breaker"):
    WANT["Enemy" + n] = (16, 16, 2)
for n in ("ShotArrow", "ShotBall", "ShotMagic", "ShotSnipe"):
    WANT[n] = (8, 8, 1)
WANT.update({"EnemyDemonKing": (24, 24, 2), "EnemyLieutenant": (24, 24, 2), "Gate": (16, 32, 1), "Castle": (16, 32, 1), "Boom": (16, 16, 3),
             "Coin": (8, 8, 2), "Spark": (8, 8, 3), "Lightning": (16, 32, 2), "PerfectStamp": (32, 16, 1)})
for n in ("Calm", "Smirk", "Angry", "Defeated", "Flinch"):
    WANT["Demon" + n] = (48, 48, 1)
for n in ("Common", "Rare", "Epic", "Legend"):
    WANT["Card" + n] = (32, 44, 1)
for i in range(1, 16):
    WANT[f"CardIcon{i:02d}"] = (16, 16, 1)
for i in range(1, 13):
    WANT[f"TreeIcon{i:02d}"] = (16, 16, 1)
WALK = [n for n in WANT if n.startswith("Enemy")]


def main():
    bad = []
    kit = {tuple(c[1:4]) for c in json.load(open(os.path.join(HERE, "kits", "demon-kit.json"), encoding="utf-8"))["palette"]}
    have = {f[:-5] for f in os.listdir(DIR) if f.endswith(".luau")}
    for n in sorted(set(WANT) - have):
        bad.append(f"{n}: 파일이 없다")
    for n in sorted(have - set(WANT)):
        bad.append(f"{n}: 약속에 없는 파일이다")
    listed = {s["name"]: s for s in json.load(open(os.path.join(HERE, "sprites.json"), encoding="utf-8"))}
    total = 0
    for n in sorted(have & set(WANT)):
        path = os.path.join(DIR, n + ".luau")
        text = open(path, encoding="utf-8").read()
        if "-- stylua: ignore" not in text.split("return")[0]:
            bad.append(f"{n}: 머리에 '-- stylua: ignore' 가 없다")
        d = mz.parse_luau(text)
        w, h, fr = WANT[n]
        if d.get("name") != n:  # format·version 은 parse_luau 가 본다
            bad.append(f"{n}: name 이 파일 이름과 다르다")
        if (d["w"], d["h"]) != (w, h):
            bad.append(f"{n}: 크기 {d['w']}x{d['h']}, 약속은 {w}x{h}")
        if len(d["frames"]) != fr:
            bad.append(f"{n}: 프레임 {len(d['frames'])}개, 약속은 {fr}개")
        if fr > 1 and not d.get("fps"):
            bad.append(f"{n}: 여러 프레임인데 fps 가 없다")
        for c in d["palette"]:
            if tuple(c) not in kit:
                bad.append(f"{n}: 양식에 없는 색 {tuple(c)}")
        grids = []
        most = 0
        for fi, rects in enumerate(d["frames"]):
            g = np.full((h, w), 0, int)
            most = max(most, len(rects))
            for x, y, rw, rh, ci in rects:  # 범위는 parse_luau 가 이미 본다
                if g[y : y + rh, x : x + rw].any():
                    bad.append(f"{n}: 프레임 {fi + 1} 의 사각형이 겹친다 {(x, y, rw, rh, ci)}")
                    break
                g[y : y + rh, x : x + rw] = ci
            grids.append(g)
            if not g.any():
                bad.append(f"{n}: 프레임 {fi + 1} 이 비었다")
        total += most
        if most > LIMIT[(w, h)]:
            bad.append(f"{n}: 사각형 {most}개, 한도 {LIMIT[(w, h)]}")
        if n in WALK and len(grids) == 2:
            diff = int((grids[0] != grids[1]).sum())
            if diff < 8:
                bad.append(f"{n}: 걷는 두 프레임이 거의 같다(다른 칸 {diff}개)")
        s = listed.get(n)
        if not s or (s["w"], s["h"], s["frames"], s["rects"], s["bytes"]) != (w, h, len(d["frames"]), most, len(text.encode("utf-8"))):
            bad.append(f"{n}: sprites.json 의 기록과 다르다")
    if shutil.which("stylua"):
        r = subprocess.run(["stylua", "--check", DIR], capture_output=True, text=True, cwd=GAME)
        if r.returncode:
            bad.append("stylua --check 가 고칠 곳을 찾았다: " + (r.stdout + r.stderr).strip()[:300])
    else:
        print("stylua 가 없어 그 검사는 건너뛴다")
    print(f"그림 {len(have)}종(약속 {len(WANT)}종), 사각형 합계 {total}")
    for b in bad:
        print("  [문제]", b)
    print("모두 통과" if not bad else f"문제 {len(bad)}건")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
