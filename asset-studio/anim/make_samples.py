"""견본을 만든다: 굽기(.luau) + 검사(.lint.json) + 미리보기(.gif).  실행: python -m anim samples

런타임 교차 시험의 기대값(roblox-runtime-anim/tests/expected.json)과 시험용 자료(tests/fixtures)도 여기서 만든다.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np

import rig
from rig import mathx as mx
from rig.luau_export import rig_to_luau

from . import bake, curves, generators as g, lint, preview, runtime_ref
from .clip import KeyClip, Pose

HERE = Path(__file__).parent
SAMPLES = HERE / "samples"
RT_TESTS = HERE.parent / "roblox-runtime-anim" / "tests"

PLAN = [
    # (골격, 이름, 만드는 함수)
    ("r15", "r15_idle", lambda s: g.idle(s)),
    ("r15", "r15_walk", lambda s: g.walk(s)),
    ("r15", "r15_run", lambda s: g.run(s, speed=16.0)),
    ("r15", "r15_jump", lambda s: g.jump(s)),
    ("r15", "r15_bow_shot", lambda s: g.bow_shot(s)),
    ("r15", "r15_hit", lambda s: g.hit(s)),
    ("r15", "r15_melee", lambda s: g.melee(s)),
    ("r15", "r15_death", lambda s: g.death(s)),
    ("biped-creature", "boss_idle", lambda s: g.idle(s, hunch=1.0)),
    ("biped-creature", "boss_walk", lambda s: g.walk(s)),
    ("biped-creature", "boss_slam", lambda s: g.slam(s)),
    ("biped-creature", "boss_roar", lambda s: g.roar(s)),
    ("biped-creature", "boss_death", lambda s: g.death(s, forward=True)),
    ("quadruped", "wolf_walk", lambda s: g.quadruped_gait(s, kind="walk")),
    ("prop-door", "door_open", lambda s: g.prop_swing(s)),
]


def build_all():
    out = {}
    for rig_name, name, fn in PLAN:
        clip = fn(rig.load(rig_name))
        clip.name = name
        out[name] = clip
    return out


def write_samples(clips):
    SAMPLES.mkdir(exist_ok=True)
    (SAMPLES / "rigs").mkdir(exist_ok=True)
    rows = []
    for name, clip in clips.items():
        data = bake.bake(clip)
        size = bake.write(data, SAMPLES / f"{name}.luau")
        res = lint.lint(clip)
        (SAMPLES / f"{name}.lint.json").write_text(json.dumps(res, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        preview.gif(clip, SAMPLES / f"{name}.gif")
        gsize = (SAMPLES / f"{name}.gif").stat().st_size
        rows.append((name, clip.skel.name, clip.n, clip.length, res["score"], size, gsize, res["issues"]))
        print(f"{name:14s} {res['score']:3d}점  {clip.n:3d}프레임  luau {size / 1024:5.1f}KB  gif {gsize / 1024:5.1f}KB")
    for rig_name in sorted({r for r, _, _ in PLAN}):
        (SAMPLES / "rigs" / f"{rig_name.replace('-', '_')}.luau").write_text(rig_to_luau(rig.load(rig_name)), encoding="utf-8")
    lines = [
        "# 견본 목록",
        "",
        "`python -m anim samples` 가 만든다. 손으로 고치지 않는다.",
        "",
        "| 이름 | 골격 | 프레임 | 길이(초) | 검사 점수 | 구운 크기 | 지적 |",
        "|---|---|---|---|---|---|---|",
    ]
    for name, sk, n, length, score, size, _, issues in rows:
        notes = "; ".join(f"{i['rule']}({i['severity']})" for i in issues) or "없음"
        lines.append(f"| [{name}]({name}.luau) ![]({name}.gif) | {sk} | {n} | {length:.2f} | {score} | {size / 1024:.1f} KB | {notes} |")
    lines += ["", "골격 자료(런타임용): `rigs/*.luau` — RigBuilder 와 cframe 모드 재생이 읽는다.", ""]
    (SAMPLES / "README.md").write_text("\n".join(lines), encoding="utf-8")


def write_expected(clips):
    fx = RT_TESTS / "fixtures"
    fx.mkdir(parents=True, exist_ok=True)
    use = ["r15_walk", "r15_melee", "r15_jump", "r15_hit", "boss_slam"]
    datas = {}
    for name in use:
        datas[name] = bake.bake(clips[name])
        bake.write(datas[name], fx / f"{name}.luau")
    # 키프레임 + 이징을 그대로 구운 자료(모든 이징 번호를 한 번씩 쓴다)
    sk = rig.load("r15")
    kc = KeyClip(sk, "key_wave")
    names = [n for n, _ in curves.EASINGS]
    for k, e in enumerate(["linear"] + names):
        p = Pose(sk).set("upper_arm", "R", x=40 * math.sin(k * 1.3), z=30 + 25 * math.cos(k * 0.7)).set("lower_arm", "R", x=20 + 15 * math.sin(k))
        p.torso(y=10 * math.sin(k * 0.9)).hips(dy=-0.1 * (k % 3), dx=0.05 * math.sin(k))
        kc.key(k * 0.2, p, e)
    kc.meta["priority"] = "Action"
    datas["key_wave"] = bake.bake_keys(kc, fps=60)
    bake.write(datas["key_wave"], fx / "key_wave.luau")
    # 읽기-쓰기 왕복을 거친 자료로 기대값을 만든다(런타임이 읽는 것과 같은 숫자)
    datas = {k: bake.read(fx / f"{k}.luau") for k in datas}

    exp: dict = {}
    us = [i / 20 for i in range(21)]
    exp["easing"] = {"names": names, "u": us, "values": [[curves.ease(n, u) for u in us] for n in names]}
    rng = np.random.default_rng(5)
    sl = []
    for _ in range(40):
        a = rng.normal(size=4)
        b = rng.normal(size=4)
        a, b = (a / np.linalg.norm(a)).tolist(), (b / np.linalg.norm(b)).tolist()
        t = float(rng.uniform(-0.3, 1.3))
        sl.append({"a": a, "b": b, "t": t, "out": bake._slerp(a, b, t)})
    sl.append({"a": [0, 0, 0, 1], "b": [1e-4, 0, 0, 1], "t": 0.3, "out": bake._slerp([0, 0, 0, 1], bake._slerp([0, 0, 0, 1], [1e-4, 0, 0, 1], 1.0), 0.3)})
    sl[-1]["b"] = bake._slerp([0, 0, 0, 1], [1e-4, 0, 0, 1], 1.0)
    exp["slerp"] = sl
    sp = []
    for f, z, dt in ((3.0, 0.4, 1 / 60), (2.0, 1.0, 1 / 30), (5.0, 1.6, 1 / 60), (1.0, 0.2, 0.25)):
        x, v, goal = 0.3, -2.0, 1.0
        steps = []
        for _ in range(12):
            x, v = curves.spring_step(x, v, goal, f, z, dt)
            steps.append([x, v])
        sp.append({"x": 0.3, "v": -2.0, "goal": goal, "freq": f, "damping": z, "dt": dt, "steps": steps})
    exp["spring"] = sp
    cl = []
    for name, d in datas.items():
        L = d["length"]
        times = sorted({0.0, L, L * 0.5, L * 0.3333, L * 0.9, 0.0123, L - 0.004, L + 0.37, 1 / 60, 7 / 60, L * 0.61803})
        cl.append({"file": name, "times": times, "poses": [bake.evaluate(d, t) for t in times]})
    exp["clips"] = cl
    mixes = [
        {"layers": [{"file": "r15_walk", "time": 0.21, "weight": 1.0}]},
        {"layers": [{"file": "r15_walk", "time": 0.21, "weight": 0.4}]},
        {"layers": [{"file": "r15_walk", "time": 0.5, "weight": 0.6}, {"file": "r15_jump", "time": 0.25, "weight": 0.7, "priority": 2}]},
        {"layers": [{"file": "r15_walk", "time": 0.33, "weight": 1.0}, {"file": "r15_melee", "time": 0.3, "weight": 0.5}]},
        {"layers": [{"file": "r15_walk", "time": 0.1, "weight": 1.0}, {"file": "r15_melee", "time": 0.35, "weight": 1.0}, {"file": "r15_hit", "time": 0.07, "weight": 0.8, "additive": True}], "positionScale": 1.3},
        {"layers": [{"file": "r15_jump", "time": 0.32, "weight": 1.0}, {"file": "r15_hit", "time": 0.1, "weight": 1.0, "additive": True}]},
        {"layers": [{"file": "r15_melee", "time": 0.4, "weight": 0.5}], "base": {"RightShoulder": [0.1, 0.2, 0.3, 0.5, 0.5, 0.5, 0.5], "Waist": [0, 0, 0, 0, 0.3826834, 0, 0.9238795]}},
    ]
    for m in mixes:
        layers = [{**ly, "data": datas[ly["file"]]} for ly in m["layers"]]
        m["result"] = runtime_ref.mix(layers, m.get("positionScale", 1.0), m.get("base"))
    exp["mix"] = mixes
    # cframe 모드(관절 없이 파트를 직접 옮김): 보스 골격의 파트 중심 위치·회전을 파이썬 FK 로 계산해 둔다
    boss = rig.load("biped-creature")
    (fx / "boss_rig.luau").write_text(rig_to_luau(boss), encoding="utf-8")
    fk_cases = []
    for t in (0.0, 1.2, 1.75):
        ev = bake.evaluate(datas["boss_slam"], t)
        rot, pos, scl = boss.identity(), np.zeros((len(boss), 3)), np.ones((len(boss), 3))
        for jn, o in ev.items():
            i = boss.idx(jn)
            rot[i] = o.get("rot", [0, 0, 0, 1])
            pos[i] = o.get("pos", [0, 0, 0])
            scl[i] = o.get("size", [1, 1, 1])
        wpos, wrot = boss.fk(rot, pos)
        parts = {}
        for i, j in enumerate(boss.joints):
            c = np.asarray(j.box["center"] if j.box else [0, 0, 0], dtype=float) * scl[i]
            parts[j.part] = {"p": (wpos[i] + mx.qrot(wrot[i], c)).tolist(), "q": wrot[i].tolist(), "s": scl[i].tolist()}
        fk_cases.append({"file": "boss_slam", "time": t, "origin": [10.0, 2.0, -5.0], "parts": parts})
    exp["cframe"] = fk_cases
    (RT_TESTS / "expected.json").write_text(json.dumps(exp, separators=(",", ":")), encoding="utf-8")
    print(f"expected.json {(RT_TESTS / 'expected.json').stat().st_size / 1024:.0f}KB, fixtures {len(datas)}개")


def main():
    clips = build_all()
    write_samples(clips)
    write_expected(clips)


if __name__ == "__main__":
    main()
