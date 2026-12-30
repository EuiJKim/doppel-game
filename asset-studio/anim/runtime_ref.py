"""런타임(AnimPlayer.luau)의 섞기 계산을 파이썬으로 똑같이 적은 기준 구현. 교차 시험의 기대값을 만든다."""
from __future__ import annotations

import math

from . import bake

PRIORITY = {"Core": 0, "Idle": 1, "Movement": 2, "Action": 3, "Override": 4}


def _norm(q):
    m = math.sqrt(sum(x * x for x in q))
    return [0, 0, 0, 1] if m < 1e-12 else [x / m for x in q]


def _mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return [aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz]


def _dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def mix(layers: list[dict], position_scale: float = 1.0, base: dict | None = None) -> dict:
    """layers: [{"data": 구운 자료, "time": 초, "weight": w, "priority": 숫자?, "additive": bool?}] (재생한 순서)

    돌려주는 값: {관절: [px,py,pz, qx,qy,qz,qw, sx,sy,sz]}
    base: {관절: [px,py,pz,qx,qy,qz,qw]} — 얹기 모드의 바탕(없으면 회전 없음)
    """
    items = []
    for order, layer in enumerate(layers):
        d = layer["data"]
        pr = layer.get("priority")
        if pr is None:
            pr = d["priority"]
        if isinstance(pr, str):
            pr = PRIORITY[pr]
        items.append({"d": d, "t": layer["time"], "w": layer["weight"], "pr": pr, "add": layer.get("additive", d.get("additive", False)), "order": order})
    items.sort(key=lambda x: (-x["pr"], x["order"]))
    acc: dict[str, dict] = {}

    def touch(j):
        if j not in acc:
            acc[j] = {"q": [0.0, 0.0, 0.0, 0.0], "p": [0.0, 0.0, 0.0], "s": [0.0, 0.0, 0.0], "r": 1.0}
        return acc[j]

    i = 0
    while i < len(items):
        pr = items[i]["pr"]
        group: dict[str, dict] = {}
        while i < len(items) and items[i]["pr"] == pr:
            it = items[i]
            i += 1
            if it["w"] <= 0 or it["add"]:
                continue
            ev = bake.evaluate(it["d"], it["t"])
            for j, o in ev.items():
                g = group.setdefault(j, {"w": 0.0, "q": [0.0] * 4, "p": [0.0] * 3, "s": [0.0] * 3})
                q = o.get("rot", [0, 0, 0, 1])
                if g["w"] > 0 and _dot(g["q"], q) < 0:
                    q = [-x for x in q]
                p = o.get("pos", [0, 0, 0])
                s = o.get("size", [1, 1, 1])
                w = it["w"]
                g["q"] = [a + w * b for a, b in zip(g["q"], q)]
                g["p"] = [a + w * b for a, b in zip(g["p"], p)]
                g["s"] = [a + w * b for a, b in zip(g["s"], s)]
                g["w"] += w
        for j, g in group.items():
            a = touch(j)
            if a["r"] > 1e-6:
                level = min(1.0, g["w"])
                k = a["r"] * level
                q = _norm(g["q"])
                if _dot(a["q"], q) < 0:
                    q = [-x for x in q]
                a["q"] = [x + k * y for x, y in zip(a["q"], q)]
                a["p"] = [x + k * y / g["w"] for x, y in zip(a["p"], g["p"])]
                a["s"] = [x + k * y / g["w"] for x, y in zip(a["s"], g["s"])]
                a["r"] *= 1 - level
    for it in items:
        if it["add"] and it["w"] > 0:
            for tr in it["d"]["tracks"]:
                touch(tr["joint"])
    for j, a in acc.items():
        b = (base or {}).get(j, [0, 0, 0, 0, 0, 0, 1])
        bq = b[3:]
        if _dot(a["q"], bq) < 0:
            bq = [-x for x in bq]
        r = a["r"]
        a["q"] = _norm([x + r * y for x, y in zip(a["q"], bq)])
        a["p"] = [x * position_scale + r * y for x, y in zip(a["p"], b[:3])]
        a["s"] = [x + r for x in a["s"]]
    for it in items:
        if it["add"] and it["w"] > 0:
            ev = bake.evaluate(it["d"], it["t"])
            w = it["w"]
            for j, o in ev.items():
                a = acc[j]
                if "rot" in o:
                    a["q"] = _mul(bake._slerp([0, 0, 0, 1], o["rot"], w), a["q"])
                if "pos" in o:
                    a["p"] = [x + w * y * position_scale for x, y in zip(a["p"], o["pos"])]
                if "size" in o:
                    a["s"] = [x * (1 + (y - 1) * w) for x, y in zip(a["s"], o["size"])]
    return {j: a["p"] + a["q"] + a["s"] for j, a in acc.items()}
