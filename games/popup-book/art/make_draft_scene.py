"""1쪽(숲의 문) 임시 장면. 게임 쪽 도구가 docs/scenes 를 내보내기 전에 조각을 놓아 보려고 손으로 짠 것이다.

실행: PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/popup-book/art/make_draft_scene.py
결과: art/scenes_draft/page1_draft.json, page1_draft_folding.json(반쯤 접힌 모습)
"""

from __future__ import annotations

import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
I = [1, 0, 0, 0, 1, 0, 0, 0, 1]


def cf(x, y, z, fold=0.0, yaw=0.0):
    """자리 + y 축 회전(yaw) + 접힘(fold, 도. 0=섬, 90=뒤로 누움). R = Ry(yaw) * Rx(-fold)."""
    a, b = math.radians(-fold), math.radians(yaw)
    ca, sa, cb, sb = math.cos(a), math.sin(a), math.cos(b), math.sin(b)
    rx = [[1, 0, 0], [0, ca, -sa], [0, sa, ca]]
    ry = [[cb, 0, sb], [0, 1, 0], [-sb, 0, cb]]
    r = [[sum(ry[i][k] * rx[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    return [x, y, z] + [round(v, 6) for row in r for v in row]


def part(size, pos, color, name="Part"):
    return {"name": name, "shape": "Block", "size": size, "cframe": list(pos) + I, "color": color, "material": "SmoothPlastic"}


def scene(fold=0.0, name="page1_draft"):
    def it(piece, x, z, y=0.0, yaw=0.0, scale=1.0, keep=False):
        return {"piece": piece, "cf": cf(x, y, z, 0.0 if keep else fold, yaw), "scale": scale}

    items = [it("Desk", 0, 0, keep=True), it("BookCover", 0, 0, keep=True), it("PageSheet", 0, 0, keep=True)]
    items.append({"piece": "DeskLamp", "cf": cf(-112, -3, -60), "scale": 1.0})
    # 뒷줄: 소나무 숲
    for x, z, p, s in [(-70, -46, "PineL", 1.0), (-52, -42, "PineS", 1.2), (-36, -47, "PineL", 1.1), (-18, -44, "PineS", 1.0), (2, -48, "PineL", 1.0), (20, -44, "PineL", 0.9), (70, -44, "PineL", 1.15), (56, -30, "PineS", 1.1), (74, -20, "PineS", 0.9), (-74, -24, "PineS", 1.0)]:
        items.append(it(p, x, z, scale=s))
    items += [it("RoundTree", -50, -22, scale=1.25), it("Gate", 44, -40), it("GateDoor", 44, -39.4)]
    items += [it("Rock", -30, -18), it("Rock", 26, -28, scale=0.8), it("Rock", -8, 22, scale=0.7)]
    items += [it("Bush", -66, 4, scale=1.5), it("Bush", -40, 30, scale=1.3), it("Bush", 52, 30, scale=1.6), it("Bush", 70, 8, scale=1.2), it("Bush", 22, -36, scale=1.1)]
    items += [it("Flower", -60, 12), it("Flower", -34, 36), it("Flower", 46, 38), it("Flower", 58, 36, scale=1.2), it("Flower", -20, -8)]
    items += [it("Signpost", -22, 16), it("FlapLid", -62, -8), it("StickerStar", 30, 6, y=0.0)]
    items += [it("LogBridge", 4, -6, yaw=-62), it("PullTab", -10, 44, keep=True), it("TurnTab", 70, 48, keep=True), it("Key", -62, -9.2)]
    grass = [108, 160, 96]
    river = [70, 170, 190]
    path = [226, 214, 184]
    parts = [
        part([150, 0.12, 100], [0, 0.06, 0], grass, "Grass"),
        # 접힌 강: 뒤 오른쪽에서 앞 가운데로 꺾여 내려온다
        part([12, 0.1, 44], [14, 0.14, -30], river, "River1"),
        part([12, 0.1, 40], [4, 0.14, 8], river, "River2"),
        part([12, 0.1, 30], [-4, 0.14, 38], river, "River3"),
        part([30, 0.1, 12], [9, 0.14, -8], river, "RiverBend"),
        part([8, 0.1, 30], [-34, 0.16, 20], path, "Path1"),
        part([40, 0.1, 8], [-14, 0.16, 2], path, "Path2"),
        part([8, 0.1, 40], [42, 0.16, -18], path, "Path3"),
        part([30, 0.1, 8], [30, 0.16, 2], path, "Path4"),
        part([8, 0.1, 44], [62, 0.16, 24], path, "Path5"),
        # 탐험가 대역 (키 5)
        part([2, 2.4, 1], [-34, 1.4, 26], [38, 150, 160], "HeroBody"),
        part([2.2, 2.2, 2.2], [-34, 3.7, 26], [244, 220, 190], "HeroHead"),
        part([3.2, 0.5, 3.2], [-34, 5.0, 26], [240, 185, 60], "HeroHat"),
    ]
    for i, q in enumerate(parts):  # 겹치는 바닥 종이의 높이를 조금씩 달리한다
        if q["name"].startswith(("River", "Path")):
            q["cframe"][1] += 0.012 * i
    return {"name": name, "items": items, "parts": parts, "camera": {"pos": [26, 62, 150], "look": [0, 6, -10], "fov": 38}}


if __name__ == "__main__":
    out = os.path.join(HERE, "scenes_draft")
    os.makedirs(out, exist_ok=True)
    for fold, name in ((0.0, "page1_draft"), (55.0, "page1_draft_folding")):
        with open(os.path.join(out, f"{name}.json"), "w", encoding="utf-8") as fh:
            json.dump(scene(fold, name), fh, ensure_ascii=False)
        print(name)
