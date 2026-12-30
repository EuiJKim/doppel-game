"""anim 꾸러미 시험.  실행: asset-studio 에서  .venv/bin/python -m pytest anim/tests -q"""
import json
import math
import shutil
import subprocess
import warnings

import numpy as np
import pytest

import rig
from rig import mathx as mx

from anim import bake, curves, export, game, generators as g, lint, preview, principles, runtime_ref
from anim.clip import Clip, KeyClip, Pose, blend_pose

R15 = rig.load("r15")
BOSS = rig.load("biped-creature")


# ---------- 곡선 ----------
def test_easings_endpoints_and_shape():
    assert len(curves.EASINGS) == 27 and curves.EASINGS[0][0] == "linear"
    for name, fn in curves.EASINGS:
        if name == "hold":
            assert fn(0.0) == 0 and fn(0.99) == 0 and fn(1.0) == 1
            continue
        assert abs(fn(0.0)) < 1e-9 and abs(fn(1.0) - 1) < 1e-9, name
    assert curves.ease("inQuad", 0.5) == 0.25 and curves.ease("outQuad", 0.5) == 0.75
    assert curves.ease("inBack", 0.3) < 0 and curves.ease("outBack", 0.7) > 1  # 넘쳤다 돌아온다
    for name in ("inOutCubic", "smoothstep", "inOutSine"):
        assert abs(curves.ease(name, 0.5) - 0.5) < 1e-9


def test_bezier_hermite_squad():
    assert abs(curves.cubic_bezier(0.0, 0.0, 1.0, 1.0)(0.37) - 0.37) < 1e-6  # 직선
    y = curves.cubic_bezier(0.42, 0.0, 0.58, 1.0)(0.25)  # CSS ease-in-out
    assert 0.12 < y < 0.14
    assert np.allclose(curves.bezier_point([0, 0], [0, 1], [1, 1], [1, 0], 0.5), [0.5, 0.75])
    assert curves.hermite(1.0, 0.0, 3.0, 0.0, 0.5) == 2.0
    assert np.allclose(curves.catmull_rom(0.0, 1.0, 2.0, 3.0, 0.5), 1.5)
    q = [mx.q_euler(y=a) for a in (0.0, 30.0, 60.0, 90.0)]
    mid = curves.squad(q[0], q[1], q[2], q[3], 0.5)
    assert np.degrees(mx.q_angle(mid, mx.q_euler(y=45.0))) < 1e-4  # 고른 회전은 그대로 고르다


def test_spring_exact_and_stable():
    # 임계 감쇠: 넘치지 않고 목표에 닿는다. 큰 dt 에서도 터지지 않는다(정확한 풀이라서).
    x, v, peak = 0.0, 0.0, 0.0
    for _ in range(200):
        x, v = curves.spring_step(x, v, 1.0, 3.0, 1.0, 1 / 60)
        peak = max(peak, x)
    assert peak <= 1 + 1e-9 and abs(x - 1) < 1e-6
    x, v, peak = 0.0, 0.0, 0.0
    for _ in range(200):
        x, v = curves.spring_step(x, v, 1.0, 3.0, 0.3, 1 / 60)
        peak = max(peak, x)
    assert 1.3 < peak < 1.4  # 감쇠비 0.3 의 넘침은 이론값 exp(-πζ/√(1-ζ²)) ≈ 0.372
    x, v = curves.spring_step(0.0, 0.0, 1.0, 5.0, 0.5, 10.0)
    assert abs(x - 1) < 1e-6
    # 한 걸음 0.1 = 두 걸음 0.05
    a = curves.spring_step(0.2, 1.0, 1.0, 2.0, 0.6, 0.1)
    b = curves.spring_step(*curves.spring_step(0.2, 1.0, 1.0, 2.0, 0.6, 0.05), 1.0, 2.0, 0.6, 0.05)
    assert np.allclose(a, b)


# ---------- 자세·키 ----------
def test_pose_mirror_and_blend():
    p = Pose(R15).set("upper_arm", "L", x=40, z=20).torso(y=15).hips(dx=0.3, dy=-0.2)
    m = p.mirrored()
    wl, _ = R15.fk(p.local()[0], p.local()[1])
    wr, _ = R15.fk(m.local()[0], m.local()[1])
    for a, b in (("LeftWrist", "RightWrist"), ("Neck", "Neck"), ("RightAnkle", "LeftAnkle")):
        assert np.allclose(wl[R15.idx(a)] * [-1, 1, 1], wr[R15.idx(b)], atol=1e-6)
    h = blend_pose(Pose(R15), p, 0.5)
    assert np.degrees(mx.q_angle(h.q[R15.idx("LeftShoulder")], mx.q_slerp(mx.qid(), p.q[R15.idx("LeftShoulder")], 0.5))) < 1e-6


def test_keyclip_sampling():
    kc = KeyClip(R15, "t")
    kc.key(0.0, Pose(R15))
    kc.key(0.5, Pose(R15).set("upper_arm", "R", x=90), "linear")
    kc.key(1.0, Pose(R15).set("upper_arm", "R", x=90).hips(dy=-0.5), "hold")
    c = kc.sample(30)
    assert c.n == 31 and abs(c.length - 1.0) < 1e-9
    j = R15.idx("RightShoulder")
    sem = R15.local_to_sem(c.rot)
    assert abs(np.degrees(mx.q_angle(sem[6, j], mx.qid())) - 36) < 1e-4  # 0.2초 = 40%
    assert c.pos[29, 0, 1] == 0 and abs(c.pos[30, 0, 1] + 0.5) < 1e-9  # hold 는 끝에서 뛴다
    r = c.resample(60)
    assert r.n == 61 and mx.q_angle(r.rot[12], c.rot[6]).max() < 1e-7


# ---------- 원칙 연산자 ----------
def _swing():
    kc = KeyClip(R15, "swing")
    kc.key(0.0, Pose(R15))
    kc.key(0.25, Pose(R15).set("upper_arm", "R", x=100).torso(y=25), "linear", name="hit")
    kc.key(0.7, Pose(R15), "linear")
    return kc


def test_anticipation_goes_opposite_first():
    kc = principles.anticipation(_swing(), 0, amount=0.25, duration=0.2)
    c = kc.sample(60)
    j = R15.idx("RightShoulder")
    ang = mx.q_to_rotvec(R15.local_to_sem(c.rot)[:, j])[:, 0]
    assert np.degrees(ang.min()) < -15  # 먼저 뒤로 간다
    assert int(ang.argmin()) < int(ang.argmax())
    assert abs(kc.length - 0.9) < 1e-9  # 준비 시간만큼 길어진다
    m = lint.anticipation_metrics(c, j)
    assert 0.1 <= m["antiRatio"] <= 0.4


def test_exaggerate_timing_slow_in_out():
    kc = _swing()
    big = principles.exaggerate(kc, 1.5)
    j = R15.idx("RightShoulder")
    assert abs(np.degrees(mx.q_angle(big.keys[1].pose.q[j], mx.qid())) - 150) < 1e-4
    heavy = principles.timing(kc, size_ratio=4.0)
    assert abs(heavy.length - kc.length * 2) < 1e-9  # 길이 4배 → 시간 √4 배
    soft = principles.slow_in_out(kc).sample(60)
    lin = kc.sample(60)
    sp_soft = lint._speeds(soft)[: 15, j].max()
    sp_lin = lint._speeds(lin)[: 15, j].max()
    assert principles.peak_ratio(lint._speeds(soft)[:15, j]) > 1.4 and principles.peak_ratio(lint._speeds(lin)[:15, j]) < 1.1
    assert sp_soft > sp_lin


def test_follow_through_lags_then_settles():
    kc = KeyClip(BOSS, "turn")
    kc.key(0.0, Pose(BOSS))
    kc.key(0.3, Pose(BOSS).hips(y=60), "inOutCubic")
    kc.key(2.5, Pose(BOSS).hips(y=60), "linear")
    c = kc.sample(30)
    f = principles.drag(c, "tail", freq=2.0, damping=0.4)
    tip = BOSS.roles("tail")[-1]
    _, w0 = c.fk()
    _, w1 = f.fk()
    lag = np.degrees(mx.q_angle(w0[:, tip], w1[:, tip]))
    assert lag[9] > 15  # 몸이 다 돌았을 때 꼬리는 아직 뒤에 있다
    assert lag[-1] < 1.0  # 끝에는 따라붙는다
    # 꼬리가 몸보다 늦게 멈춘다
    moving = np.nonzero(lint._speeds(f)[:, tip] > math.radians(5))[0]
    assert moving.max() > 12


def test_overlap_delays_children():
    c = principles.slow_in_out(_swing()).sample(60)
    o = principles.overlap(c, ["RightElbow", "RightWrist"], delay=0.05)
    sem = R15.local_to_sem(c.rot)
    c.rot = R15.sem_to_local(sem)
    kc = KeyClip(R15, "b")
    kc.key(0.0, Pose(R15))
    kc.key(0.3, Pose(R15).set("lower_arm", "R", x=80).set("hand", "R", x=40))
    kc.key(0.8, Pose(R15).set("lower_arm", "R", x=80).set("hand", "R", x=40), "linear")
    c = kc.sample(60)
    o = principles.overlap(c, ["RightElbow", "RightWrist"], delay=0.05)
    e, w = R15.idx("RightElbow"), R15.idx("RightWrist")
    half = lambda cl, j: int(np.argmax(np.degrees(mx.q_angle(cl.rot[:, j], cl.rot[0, j])) > 0.5 * np.degrees(mx.q_angle(cl.rot[-1, j], cl.rot[0, j]))))
    assert half(o, e) - half(c, e) == 3 and half(o, w) - half(c, w) == 6  # 0.05초, 0.10초 늦다


def test_squash_stretch_keeps_volume():
    c = Clip(R15, R15.identity(40), fps=30)
    amt = 1 + 0.2 * np.sin(np.linspace(0, 2 * math.pi, c.n))
    c = principles.squash_stretch(c, ["Waist"], amt)
    s = c.scale[:, R15.idx("Waist")]
    assert np.allclose(s.prod(axis=1), 1.0, atol=1e-9)
    assert abs(s[:, 1].max() - 1.2) < 1e-3 and np.allclose(s[:, 0], s[:, 2])
    assert c.has_scale()


def test_arc_helpers():
    line = np.linspace([0, 0, 0], [1, 0, 0], 20)
    assert abs(principles.arc_ratio(line) - 1) < 1e-9
    bow = principles.arc_path([0, 0, 0], [1, 0, 0], 0.3)
    pts = np.array([bow(t) for t in np.linspace(0, 1, 20)])
    assert principles.arc_ratio(pts) > 1.1 and abs(pts[:, 1].max() - 0.3) < 0.01


# ---------- 게임 규칙 ----------
def test_phases_hitstop_loop():
    c = g.melee(R15)
    ph = {p.name: p for p in c.phases}
    assert list(ph) == ["windup", "active", "recovery"]
    assert ph["windup"].t1 == ph["active"].t0 and ph["active"].t1 == ph["recovery"].t0
    names = [m.name for m in c.markers]
    assert names.index("ActiveStart") < names.index("ActiveEnd") < names.index("Cancel")
    before = c.n
    t_end = next(m.t for m in c.markers if m.name == "ActiveEnd")
    h = game.hitstop(c, ph["active"].t0 + 0.02, frames=4)
    assert h.n == before + 4
    assert abs(next(m.t for m in h.markers if m.name == "ActiveEnd") - (t_end + 4 / c.fps)) < 1e-9
    k = h.frame_of(ph["active"].t0 + 0.02)
    assert np.allclose(h.rot[k], h.rot[k + 3])
    # 이음매가 어긋난 반복을 고친다
    w = g.walk(R15)
    broken = Clip(R15, w.rot[:-4], w.pos[:-4], fps=w.fps, loop=True)
    assert game.loop_seam(broken)["pose_deg"] > 1
    fixed = game.make_loop(broken)
    assert game.loop_seam(fixed)["pose_deg"] < 0.1


@pytest.mark.parametrize("rig_name", ["r15", "smplx", "biped-creature", "quadruped"])
def test_locomotion_no_foot_slide(rig_name):
    sk = rig.load(rig_name)
    clips = [g.quadruped_gait(sk, kind="walk"), g.quadruped_gait(sk, kind="trot")] if rig_name == "quadruped" else [g.walk(sk), g.run(sk)]
    for c in clips:
        assert c.loop and c.meta["speed"] > 0
        assert game.foot_slide(c)["max"] <= 0.05, c.name
        seam = game.loop_seam(c)
        assert seam["pose_deg"] <= 0.1 and seam["pos"] <= 0.001
        steps = [m for m in c.markers if m.name == "Footstep"]
        assert len(steps) >= 2
        # 엉덩이가 땅 밑으로 꺼지지 않고, 발이 땅을 뚫지 않는다
        wpos, _ = c.fk()
        feet = sk.roles("foot") + (sk.roles("front_foot") if rig_name == "quadruped" else [])
        assert wpos[:, feet, 1].min() > -0.05


def test_walk_speed_matches_stride():
    c = g.walk(R15, speed=4.0)
    assert abs(c.meta["stride"] / c.length - 4.0) < 0.15  # 한 주기에 간 거리 / 주기 = 속도
    slow, fast = g.run(R15, speed=12.0), g.run(R15, speed=20.0)
    assert fast.meta["stride"] > slow.meta["stride"]


# ---------- 생성기·검사 ----------
@pytest.mark.parametrize("gen", ["idle", "walk", "run", "jump", "hit", "death", "melee", "bow_shot", "slam", "roar"])
@pytest.mark.parametrize("rig_name", ["r15", "biped-creature", "smplx"])
def test_generators_run_clean(gen, rig_name):
    sk = rig.load(rig_name)
    c = g.GENERATORS[gen](sk)
    assert c.n > 4 and np.isfinite(c.rot).all() and np.isfinite(c.pos).all()
    assert np.allclose(np.linalg.norm(c.rot, axis=-1), 1.0, atol=1e-6)
    res = lint.lint(c)
    assert not [i for i in res["issues"] if i["severity"] == "error"], res["issues"]
    assert res["score"] >= 80, (res["score"], res["issues"])


def test_bigger_rig_is_slower():
    assert g.slam(BOSS).length > g.slam(R15).length * 1.3
    assert abs(g.time_scale(BOSS) - math.sqrt(g.leg_len(BOSS) / 1.7)) < 1e-9


def test_boss_slam_readable():
    c = g.slam(BOSS)
    ph = {p.name: p for p in c.phases}
    assert 0.5 <= ph["windup"].t1 - ph["windup"].t0 <= 1.6  # 피할 틈을 준다
    assert any(m.name == "Impact" for m in c.markers)
    assert c.has_scale()


def test_lint_flags_bad_clip():
    kc = KeyClip(R15, "bad")
    kc.key(0.0, Pose(R15))
    kc.key(0.15, Pose(R15).set("upper_arm", "L", x=120).set("upper_arm", "R", x=120), "linear")
    kc.key(0.5, Pose(R15), "linear")
    c = kc.sample(30)
    game.mark_phases(c, 0.1, 0.2)
    c.meta.update(action=True, kind="melee", enemy=True)
    res = lint.lint(c)
    rules = {i["rule"] for i in res["issues"]}
    assert {"constant_speed", "no_anticipation", "twinning", "telegraph"} <= rules
    assert res["score"] < 80
    good = lint.lint(g.melee(R15))
    assert good["score"] > res["score"] + 15
    assert "점" in lint.report(res)
    # 반복 이음매가 어긋나면 오류
    w = g.walk(R15)
    res = lint.lint(Clip(R15, w.rot[:-5], w.pos[:-5], fps=w.fps, loop=True))
    assert any(i["rule"] == "loop_seam" and i["severity"] == "error" for i in res["issues"])
    # 관절 한계를 넘으면 지적
    p = Pose(R15).set("lower_leg", "L", x=90)  # 무릎이 앞으로 꺾인다
    kc = KeyClip(R15, "knee")
    kc.key(0.0, Pose(R15))
    kc.key(0.4, p)
    assert any(i["rule"] == "joint_limit" for i in lint.lint(kc.sample(30))["issues"])


def test_silhouette_score():
    open_pose = Pose(R15).set("upper_arm", "L", z=80).set("upper_arm", "R", z=80)
    kc = KeyClip(R15, "s")
    kc.key(0.0, Pose(R15))
    kc.key(0.2, open_pose)
    c = kc.sample(30)
    assert lint.silhouette_score(c, c.n - 1)["score"] > lint.silhouette_score(c, 0)["score"]


# ---------- 굽기 ----------
@pytest.mark.parametrize("gen,rig_name", [("walk", "r15"), ("jump", "r15"), ("melee", "r15"), ("slam", "biped-creature"), ("idle", "biped-creature")])
def test_bake_roundtrip(gen, rig_name, tmp_path):
    c = g.GENERATORS[gen](rig.load(rig_name))
    for reduce, tol_r, tol_p in ((False, 0.01, 0.0011), (True, 0.26, 0.0045)):
        d = bake.bake(c, reduce=reduce)
        size = bake.write(d, tmp_path / "a.luau")
        back = bake.read(tmp_path / "a.luau")
        assert back == d  # 글로 썼다 읽어도 같은 자료
        r = bake.to_clip(back, c.skel)
        assert r.n == c.n and r.loop == c.loop
        assert np.degrees(mx.q_angle(r.rot, c.rot)).max() < tol_r
        assert np.abs(r.pos - c.pos).max() < tol_p
        if c.has_scale():
            assert np.abs(r.scale - c.scale).max() < 0.0035
        assert [m.name for m in r.markers] == [m.name for m in c.markers]
        assert size < (20_000 if reduce else 90_000)
    assert d["length"] == pytest.approx(c.length) and d["frames"] == c.n and d["hipHeight"] > 0


def test_bake_reduce_is_smaller_and_drops_constant_tracks():
    c = g.idle(R15)
    dense, small = bake.to_luau(bake.bake(c, reduce=False)), bake.to_luau(bake.bake(c))
    assert len(small) < len(dense) / 3
    still = Clip(R15, R15.identity(10), fps=30)
    still.rot[:, R15.idx("Neck")] = mx.q_euler(y=20)
    d = bake.bake(still)
    assert [t["joint"] for t in d["tracks"]] == ["Neck"]  # 안 움직이는 관절은 뺀다
    assert d["tracks"][0]["rot"]["t"] == [0] and len(d["tracks"][0]["rot"]["v"]) == 4  # 값 하나 = 상수


def test_bake_keys_matches_sampled_keyclip():
    kc = KeyClip(R15, "k")
    kc.key(0.0, Pose(R15))
    kc.key(0.3, Pose(R15).set("upper_arm", "R", x=70).hips(dy=-0.3), "outBack")
    kc.key(0.5, Pose(R15).set("upper_arm", "R", x=20, z=30), "inQuad")
    kc.key(0.9, Pose(R15), "outBounce")
    d = bake.bake_keys(kc, fps=60)
    tr = next(t for t in d["tracks"] if t["joint"] == "RightShoulder")
    assert tr["rot"]["t"] == [0, 18, 30, 54] and tr["rot"]["e"] == [curves.EASE_ID["outBack"], curves.EASE_ID["inQuad"], curves.EASE_ID["outBounce"]]
    c = kc.sample(60)
    j = R15.idx("RightShoulder")
    for f in range(c.n):
        ev = bake.evaluate(d, f / 60)
        assert np.degrees(mx.q_angle(np.array(ev["RightShoulder"]["rot"]), c.rot[f, j])) < 0.02
        assert abs(ev["Root"]["pos"][1] - c.pos[f, 0, 1]) < 0.0011


def test_evaluate_loop_and_clamp():
    d = bake.bake(g.walk(R15))
    L = d["length"]
    a, b = bake.evaluate(d, 0.1), bake.evaluate(d, 0.1 + 3 * L)
    assert np.allclose(a["LeftHip"]["rot"], b["LeftHip"]["rot"], atol=1e-9)
    d2 = bake.bake(g.melee(R15))
    assert bake.evaluate(d2, 99.0) == bake.evaluate(d2, d2["length"])
    assert bake.evaluate(d2, -1.0) == bake.evaluate(d2, 0.0)


def test_runtime_ref_mix_basics():
    w, m = bake.bake(g.walk(R15)), bake.bake(g.melee(R15))
    solo = runtime_ref.mix([{"data": w, "time": 0.2, "weight": 1.0}])
    ev = bake.evaluate(w, 0.2)
    assert np.allclose(solo["LeftHip"][3:7], ev["LeftHip"]["rot"], atol=1e-9)
    # 우선순위 높은 트랙이 가중치 1 이면 낮은 트랙은 그 관절에서 안 보인다
    both = runtime_ref.mix([{"data": w, "time": 0.2, "weight": 1.0}, {"data": m, "time": 0.3, "weight": 1.0}])
    em = bake.evaluate(m, 0.3)
    assert abs(abs(np.dot(both["RightShoulder"][3:7], em["RightShoulder"]["rot"])) - 1) < 1e-9
    # 가중치 0.5 로 혼자면 절반만 돈다(나머지는 회전 없음)
    half = runtime_ref.mix([{"data": m, "time": 0.3, "weight": 0.5}])
    full = mx.q_angle(np.array(em["RightShoulder"]["rot"]), mx.qid())
    assert 0 < mx.q_angle(np.array(half["RightShoulder"][3:7]), mx.qid()) < full


# ---------- 내보내기·미리보기 ----------
def test_exports(tmp_path):
    c = g.melee(R15)
    export.to_bvh(c, tmp_path / "a.bvh")
    from rig import bvh

    sk2, rot2, _, fps = bvh.read(tmp_path / "a.bvh")
    order = [sk2.idx(n) for n in R15.names]
    assert rot2.shape[0] == c.n and np.degrees(mx.q_angle(rot2[:, order], c.rot)).max() < 0.01
    export.to_json(c, tmp_path / "a.json")
    j = json.loads((tmp_path / "a.json").read_text())
    assert j["fps"] == c.fps and "RightUpperArm" in j["joints"] and len(j["joints"]["RightUpperArm"]["q"]) == c.n
    preview.sheet(c, tmp_path / "a.png", count=6)
    preview.gif(c, tmp_path / "a.gif")
    from PIL import Image

    assert Image.open(tmp_path / "a.png").size[0] > 300
    im = Image.open(tmp_path / "a.gif")
    assert im.n_frames > 5 and (tmp_path / "a.gif").stat().st_size < 300_000


def test_fbx_animation(tmp_path):
    pytest.importorskip("bpy")
    from rig import fbx_export

    c = g.melee(R15)
    path = export.to_fbx(c, tmp_path / "m.fbx")
    info = fbx_export.read_back(path)
    assert len(info["bones"]) == 15 and info["actions"]


def test_secondary_breath_without_chest_role():
    door = rig.load("prop-door")
    n = 31
    clip = Clip(door, door.identity(n), np.zeros((n, len(door), 3)), np.ones((n, len(door), 3)), 30.0, True, "still")
    with pytest.warns(UserWarning, match="chest"):
        out = principles.secondary_breath(clip)
    assert np.allclose(out.scale, 1.0)
    name = door.names[-1]
    with warnings.catch_warnings():
        warnings.simplefilter("error")
        out = principles.secondary_breath(clip, chest=name)
        same = principles.secondary_breath(clip, chest=[name])
    i = door.idx(name)
    assert out.scale[:, i].max() > 1.01 and np.degrees(mx.q_angle(out.rot[:, i], clip.rot[:, i])).max() > 1.0
    assert np.allclose(out.rot, same.rot)
    with pytest.raises(ValueError, match="NoSuch"):
        principles.secondary_breath(clip, chest="NoSuch")
    # 역할이 있는 골격은 경고 없이 예전과 같다
    walk = g.GENERATORS["idle"](R15)
    with warnings.catch_warnings():
        warnings.simplefilter("error")
        a = principles.secondary_breath(walk)
    b = principles.secondary_breath(walk, chest=[R15.names[k] for k in R15.roles("chest")])
    assert np.allclose(a.rot, b.rot) and np.allclose(a.scale, b.scale)


def test_luau_stylua_mark_once(tmp_path):
    d = bake.bake(g.GENERATORS["hit"](R15))
    text = bake.to_luau(d)
    assert text.count("stylua: ignore") == 1
    # 예전 출력에 표시를 스스로 끼워 넣던 코드(games/popup-book/art/dragon.py)를 거쳐도 하나다
    assert text.replace("\nreturn ", "\n-- stylua: ignore\nreturn ", 1).count("stylua: ignore") == 1
    assert bake.parse_luau(text)["name"] == d["name"]
    path = tmp_path / "a.luau"
    bake.write(d, path)
    bake.write(d, path)
    assert path.read_text(encoding="utf-8") == text
    if shutil.which("stylua"):
        r = subprocess.run(["stylua", "--check", str(path)], capture_output=True, text=True, cwd=tmp_path)
        assert r.returncode == 0, r.stdout + r.stderr
