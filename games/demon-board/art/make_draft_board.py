"""임시 판 장면을 짠다(게임 쪽 장면이 나오기 전에 그림을 한 화면에서 보려고). 16×9 칸.

실행: asset-studio/.venv/bin/python games/demon-board/art/make_draft_board.py  ->  art/scenes_draft/board_*_draft.json (지금은 지웠다. 게임 쪽 장면 docs/scenes 가 생겼다)
"""
import json
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
COLS, ROWS = 16, 9
# 미로: W 벽, B 부서진 벽, a c m s 탑(화살·대포·마법·저격), 숫자는 단계(1/3/5)
MAZE = [
    "................",
    "..WWWWa1.WWWW...",
    "..W......W..m3..",
    "..W.c1WWWW.WW.W.",
    "......W.....W.W.",
    "..WWW.W.s5W.W.W.",
    "..a3W...WWW.B.W.",
    "....WWWc5.....W.",
    "..........m1WWW.",
]
PATH = [(1, 4), (2, 4), (3, 4), (4, 4), (5, 4), (5, 5), (5, 6), (6, 6), (7, 6), (7, 5), (7, 4), (8, 4), (9, 4), (10, 4), (11, 4), (11, 5), (11, 6), (11, 7), (12, 7), (13, 7), (13, 6)]
KIND = {"a": "Arrow", "c": "Cannon", "m": "Magic", "s": "Sniper"}


def board(name, mode):
    rnd = random.Random(7)
    L, T = [], []
    for y in range(ROWS):
        for x in range(COLS):
            L.append({"sprite": rnd.choice(["TileGround1", "TileGround1", "TileGround2", "TileGround3"]), "x": x, "y": y})
    for x, y in PATH:
        L.append({"sprite": "TilePath", "x": x, "y": y})
    towers = []
    for y, row in enumerate(MAZE):
        x = 0
        while x < len(row):
            ch = row[x]
            if ch == "W":
                L.append({"sprite": "Wall", "x": x, "y": y})
            elif ch == "B":
                L.append({"sprite": "WallBroken", "x": x, "y": y})
            elif ch in KIND:
                lv = row[x + 1]
                L.append({"sprite": f"Tower{KIND[ch]}{lv}", "x": x, "y": y})
                towers.append((x, y, KIND[ch]))
            x += 1
    L.append({"sprite": "Gate", "x": 0, "y": 3})
    L.append({"sprite": "Castle", "x": 15, "y": 3})
    if mode == "raid":
        kinds = ["EnemyGrunt"] * 9 + ["EnemyArmor"] * 4 + ["EnemyRunner"] * 3 + ["EnemyShield"] * 2 + ["EnemyBreaker"] * 2
        for i, k in enumerate(kinds):  # 적 20마리가 길을 따라 줄지어 간다
            t = (i * 0.97) % (len(PATH) - 1)
            a, b = PATH[int(t)], PATH[int(t) + 1]
            f = t - int(t)
            L.append({"sprite": k, "x": a[0] + (b[0] - a[0]) * f + rnd.uniform(-0.15, 0.15), "y": a[1] + (b[1] - a[1]) * f + rnd.uniform(-0.15, 0.15), "frame": i % 2})
        L.append({"sprite": "EnemyLieutenant", "x": 1.6, "y": 3.3, "frame": 0})
        L += [{"sprite": "ShotArrow", "x": 6.9, "y": 2.2}, {"sprite": "ShotBall", "x": 5.2, "y": 3.9}, {"sprite": "ShotMagic", "x": 11.6, "y": 3.2},
              {"sprite": "ShotSnipe", "x": 9.3, "y": 5.0}, {"sprite": "Boom", "x": 6.6, "y": 5.6, "frame": 1}, {"sprite": "Boom", "x": 9.7, "y": 3.7, "frame": 2},
              {"sprite": "Coin", "x": 7.3, "y": 5.2}, {"sprite": "Coin", "x": 10.2, "y": 3.4, "frame": 1}, {"sprite": "Spark", "x": 8.0, "y": 3.6, "frame": 1},
              {"sprite": "Parry", "x": 12.2, "y": 6.0}, {"sprite": "Lightning", "x": 3.2, "y": 2.4, "frame": 1}]
        T += [{"text": "습격 5 / 부관", "x": 6.2, "y": -0.8, "size": 13, "color": [240, 86, 63]}, {"text": "연속 12", "x": 13.2, "y": 9.15, "size": 12, "color": [242, 179, 61]}]
    else:  # 읽기와 선언: 붉은 눈이 훑고 표적이 찍힌다
        for x, y, k in towers:
            if k in ("Arrow", "Cannon"):
                L.append({"sprite": "Target", "x": x, "y": y})
        L += [{"sprite": "Eye", "x": 6.5, "y": 0.0, "scale": 2}, {"sprite": "DemonSmirk", "x": 16.4, "y": 0.2, "scale": 1}]
        T += [{"text": "\"화살탑이 셋이라… 철갑으로 밟아 주마.\"", "x": 0.4, "y": 9.2, "size": 13, "color": [253, 230, 138]}]
    L += [{"sprite": "IconGold", "x": 0.1, "y": -1.1}, {"sprite": "IconHeart", "x": 3.1, "y": -1.1}, {"sprite": "IconWave", "x": 12.1, "y": -1.1}, {"sprite": "IconReady", "x": 14.9, "y": 9.1}]
    T += [{"text": "120", "x": 1.2, "y": -0.85, "size": 13}, {"text": "20", "x": 4.2, "y": -0.85, "size": 13}, {"text": "5/10", "x": 13.2, "y": -0.85, "size": 13}]
    if mode == "raid":  # 아래 줄: 지을 수 있는 것들(선언 장면에서는 그 자리에 마왕의 말이 온다)
        for i, n in enumerate(["TowerArrow1", "TowerCannon1", "TowerMagic1", "TowerSniper1", "Wall", "IconUpgrade", "IconSell"]):
            L.append({"sprite": n, "x": 0.2 + i * 1.25, "y": 9.15})
    return {"name": name, "cols": COLS, "rows": ROWS, "cell": 16, "margin": [0.3, 1.3, 3.6 if mode != "raid" else 0.3, 1.4], "layers": L, "texts": T}


def cards():
    L, T = [], []
    icons = ["CardIcon01", "CardIcon07", "CardIcon15", "CardIcon06"]
    tags = {"CardCommon": (7, 5), "CardRare": (7, 5), "CardEpic": (7, 8), "CardLegend": (8, 9)}
    for i, (frame, icon) in enumerate(zip(tags, icons)):
        x = 0.5 + i * 2.4
        L.append({"sprite": frame, "x": x, "y": 0.3})
        px, py = tags[frame]
        L.append({"sprite": icon, "x": x + (px + 1) / 16, "y": 0.3 + (py + 1) / 16})
    for i in range(12):
        L.append({"sprite": f"TreeIcon{i + 1:02d}", "x": 0.5 + (i % 6) * 1.3, "y": 3.6 + (i // 6) * 1.3})
    for i in range(15):
        L.append({"sprite": f"CardIcon{i + 1:02d}", "x": 0.5 + (i % 8) * 1.2, "y": 6.4 + (i // 8) * 1.2})
    L += [{"sprite": "PerfectStamp", "x": 10.6, "y": 0.4, "scale": 2}, {"sprite": "Shard", "x": 10.6, "y": 3.0}, {"sprite": "DemonFlinch", "x": 12.6, "y": 5.6}, {"sprite": "DemonAngry", "x": 9.4, "y": 5.6}]
    T += [{"text": "완벽 방어", "x": 11.6, "y": 2.6, "size": 13, "color": [253, 230, 138]}, {"text": "+3", "x": 11.7, "y": 3.2, "size": 13, "color": [127, 227, 210]}]
    return {"name": "board_cards_draft", "cols": 16, "rows": 9, "cell": 16, "bg": [42, 27, 61], "layers": L, "texts": T}


if __name__ == "__main__":
    out = os.path.join(HERE, "scenes_draft")
    os.makedirs(out, exist_ok=True)
    for sc in (board("board_raid_draft", "raid"), board("board_declare_draft", "declare"), cards()):
        with open(os.path.join(out, sc["name"] + ".json"), "w", encoding="utf-8") as fh:
            json.dump(sc, fh, ensure_ascii=False)
            fh.write("\n")
        print(sc["name"], len(sc["layers"]))
