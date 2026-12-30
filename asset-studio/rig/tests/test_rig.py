"""rig 꾸러미 시험.  실행: asset-studio 에서  .venv/bin/python -m pytest rig/tests -q"""
import math

import numpy as np
import pytest

import rig
from rig import bvh, ik, retarget
from rig import mathx as mx

RNG = np.random.default_rng(3)


def rand_q(*shape):
    return mx.qnorm(RNG.normal(size=shape + (4,)))


# ---------- 수학 ----------
def test_quat_matches_matrix():
    a, b = rand_q(), rand_q()
    v = RNG.normal(size=3)
    assert np.allclose(mx.q_to_matrix(mx.qmul(a, b)), mx.q_to_matrix(a) @ mx.q_to_matrix(b))
    assert np.allclose(mx.qrot(a, v), mx.q_to_matrix(a) @ v)
    assert np.allclose(mx.qmul(a, mx.qconj(a)), [0, 0, 0, 1])
    back = mx.q_from_matrix(mx.q_to_matrix(a))
    assert mx.q_angle(a, back) < 1e-7


def test_slerp_rotvec_between_euler():
    a, b = rand_q(), rand_q()
    assert mx.q_angle(mx.q_slerp(a, b, 0.0), a) < 1e-7 and mx.q_angle(mx.q_slerp(a, b, 1.0), b) < 1e-7
    half = mx.q_slerp(a, b, 0.5)
    assert abs(mx.q_angle(a, half) - mx.q_angle(half, b)) < 1e-7
    r = RNG.normal(size=(5, 3))
    assert np.allclose(mx.q_to_rotvec(mx.q_from_rotvec(r)), r)
    u, v = RNG.normal(size=3), RNG.normal(size=3)
    assert np.allclose(mx.qrot(mx.q_between(u, v), u / np.linalg.norm(u)), v / np.linalg.norm(v))
    assert np.allclose(mx.qrot(mx.q_between(u, -u), u), -u)
    q = mx.q_euler(20, -35, 50)
    assert mx.q_angle(mx.euler_matrix("ZXY", mx.q_to_euler_zxy(q)), q) < 1e-7
    assert mx.q_angle(mx.q_pow(q, 0.5), mx.q_slerp(mx.qid(), q, 0.5)) < 1e-7


def test_axis_convention():
    # +X 회전은 아래로 내린 팔을 앞(-Z)으로 든다. +Y 회전은 왼쪽으로 돈다.
    assert np.allclose(mx.qrot(mx.q_euler(x=90), [0, -1, 0]), [0, 0, -1])
    assert np.allclose(mx.qrot(mx.q_euler(y=90), [0, 0, -1]), [-1, 0, 0])


# ---------- 골격 ----------
R15_JOINTS = {
    "Root": "LowerTorso", "Waist": "UpperTorso", "Neck": "Head",
    "LeftShoulder": "LeftUpperArm", "LeftElbow": "LeftLowerArm", "LeftWrist": "LeftHand",
    "RightShoulder": "RightUpperArm", "RightElbow": "RightLowerArm", "RightWrist": "RightHand",
    "LeftHip": "LeftUpperLeg", "LeftKnee": "LeftLowerLeg", "LeftAnkle": "LeftFoot",
    "RightHip": "RightUpperLeg", "RightKnee": "RightLowerLeg", "RightAnkle": "RightFoot",
}


@pytest.mark.parametrize("name", rig.builtin_names())
def test_builtin_valid(name):
    sk = rig.load(name)
    assert sk.validate() == []
    again = rig.Skeleton.from_dict(sk.to_dict())
    assert again.names == sk.names and np.allclose(again.rest_pos, sk.rest_pos)


def test_r15_names():
    sk = rig.load("r15")
    assert {j.name: j.part for j in sk.joints} == R15_JOINTS
    parent = {j.name: j.parent for j in sk.joints}
    assert parent["Waist"] == "Root" and parent["LeftShoulder"] == "Waist" and parent["RightAnkle"] == "RightKnee" and parent["LeftHip"] == "Root"


def test_smplx_names():
    sk = rig.load("smplx")
    assert len(sk) == 55 and sk.names[0] == "pelvis"
    for n in ("spine3", "left_collar", "jaw", "left_eye_smplhf", "right_thumb3"):
        assert sk.has(n)
    # 중립 자세에서 팔이 아래를 향한다(휴지 자세는 T)
    for side, sx in (("left", -1), ("right", 1)):
        rest = sk.rest_pos[sk.idx(f"{side}_wrist")] - sk.rest_pos[sk.idx(f"{side}_shoulder")]
        neu = sk.neutral_pos[sk.idx(f"{side}_wrist")] - sk.neutral_pos[sk.idx(f"{side}_shoulder")]
        assert rest[0] * sx > 1.0 and abs(rest[1]) < 1e-6
        assert neu[1] < -1.0 and abs(neu[0]) < 1e-6


def test_sem_roundtrip_and_meaning():
    for name in ("r15", "smplx", "biped-creature"):
        sk = rig.load(name)
        sem = rand_q(len(sk))
        assert mx.q_angle(sk.local_to_sem(sk.sem_to_local(sem)), sem).max() < 1e-7
        # 의미 회전 x=90 은 어느 골격에서나 오른팔을 앞으로 든다
        q = sk.identity()
        ua, la = sk.role("upper_arm", "R"), sk.role("lower_arm", "R")
        q[ua] = mx.q_euler(x=90)
        wpos, _ = sk.fk(sk.sem_to_local(q))
        d = wpos[la] - wpos[ua]
        assert np.allclose(d / np.linalg.norm(d), [0, 0, -1], atol=1e-5)


def test_fk_matches_motor6d_formula():
    # 세계(자식) = 세계(부모) * T(offset) * R(rest) * T(pos) * R(rot)
    sk = rig.load("r15")
    rot, pos = rand_q(len(sk)), RNG.normal(0, 0.1, (len(sk), 3))
    wpos, wrot = sk.fk(rot, pos)
    i = sk.idx("LeftElbow")
    p = sk.parents[i]
    want = wpos[p] + mx.qrot(wrot[p], sk.offsets[i] + pos[i])
    assert np.allclose(wpos[i], want) and mx.q_angle(wrot[i], mx.qmul(wrot[p], rot[i])) < 1e-7


# ---------- IK ----------
def test_two_bone_reaches_and_keeps_pole():
    sk = rig.load("r15")
    ch = ik.limb(sk, "leg", "R")
    hip = sk.rest_pos[ch[0]]
    for _ in range(30):
        d = RNG.normal(size=3)
        d[1] = -abs(d[1]) - 0.3
        target = hip + d / np.linalg.norm(d) * RNG.uniform(0.6, 1.6)
        q = sk.identity()
        assert ik.two_bone(sk, q, None, *ch, target, pole=[0, 0, -1])
        wpos, _ = sk.fk(q)
        assert np.linalg.norm(wpos[ch[2]] - target) < 1e-6
        mid = (wpos[ch[0]] + wpos[ch[2]]) / 2
        assert (wpos[ch[1]] - mid)[2] < 1e-6  # 무릎이 앞(-Z)쪽에 있다
        # 허벅지가 제 축으로 뒤틀리지 않았다(무릎을 뒤로 꺾고 180° 비트는 풀이가 아니다)
        knee = mx.q_to_rotvec(sk.local_to_sem(q)[ch[1]])
        assert knee[0] <= 1e-6, "무릎은 -X 쪽으로만 굽는다"


def test_two_bone_unreachable_and_pin_and_look():
    sk = rig.load("r15")
    ch = ik.limb(sk, "arm", "L")
    q = sk.identity()
    assert not ik.two_bone(sk, q, None, *ch, sk.rest_pos[ch[0]] + np.array([-9.0, 0, 0]), pole=[0, 0, 1])
    wpos, _ = sk.fk(q)
    assert abs(np.linalg.norm(wpos[ch[2]] - wpos[ch[0]]) - 1.4) < 2e-3  # 다 뻗는다
    leg = ik.limb(sk, "leg", "L")
    q = sk.identity()
    pos = np.zeros((len(sk), 3))
    pos[0] = [0.2, -0.4, 0.1]
    q[0] = mx.q_euler(y=20)
    ik.pin(sk, q, pos, leg, sk.rest_pos[leg[2]], [0, 0, -1], sk.frame[leg[2]])
    wpos, wrot = sk.fk(q, pos)
    assert np.linalg.norm(wpos[leg[2]] - sk.rest_pos[leg[2]]) < 1e-6
    assert mx.q_angle(wrot[leg[2]], sk.frame[leg[2]]) < 1e-6  # 발바닥은 그대로 수평
    q = sk.identity()
    head = sk.role("head")
    ik.look_at(sk, q, None, head, sk.rest_pos[head] + np.array([-5.0, 0.0, -5.0]), max_deg=80)
    _, wrot = sk.fk(q)
    assert np.allclose(mx.qrot(wrot[head], [0, 0, -1]), np.array([-1, 0, -1]) / math.sqrt(2), atol=1e-6)
    q = sk.identity()
    ik.look_at(sk, q, None, head, sk.rest_pos[head] + np.array([0.0, 0.0, 5.0]), max_deg=60)
    assert abs(np.degrees(mx.q_angle(q[head], mx.qid())) - 60) < 1e-4  # 한계에서 멈춘다


# ---------- BVH ----------
def test_bvh_roundtrip(tmp_path):
    sk = rig.load("r15")
    rot = mx.q_continuous(mx.q_from_rotvec(RNG.normal(0, 0.5, (6, len(sk), 3))))
    pos = np.zeros((6, len(sk), 3))
    pos[:, 0] = RNG.normal(0, 0.3, (6, 3))
    p = tmp_path / "t.bvh"
    bvh.write(p, sk, rot, pos, fps=24)
    sk2, rot2, pos2, fps = bvh.read(p)
    assert sorted(sk2.names) == sorted(sk.names) and abs(fps - 24) < 1e-3
    order = [sk2.idx(n) for n in sk.names]  # 파일 안의 관절 순서는 깊이 우선이라 다를 수 있다
    assert np.degrees(mx.q_angle(rot2[:, order], rot)).max() < 0.01
    assert np.abs(pos2[:, order] - pos).max() < 1e-4
    assert np.allclose(sk2.rest_pos[order], sk.rest_pos, atol=1e-5)
    # +Z 를 보는 파일로 읽으면 뼈대가 Y 축으로 180° 돈다
    sk3, _, _, _ = bvh.read(p, basis="zforward", scale=2.0)
    assert np.allclose(sk3.rest_pos[[sk3.idx(n) for n in sk.names]], sk.rest_pos * [-2, 2, -2], atol=1e-4)


# ---------- 리타게팅 ----------
def _rodrigues(v):
    a = np.linalg.norm(v)
    if a < 1e-12:
        return np.eye(3)
    x, y, z = v / a
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * k @ k


def test_retarget_matches_knowledge_formula(tmp_path):
    """knowledge/character/smplx.md 4절의 식 W = M·G·Mᵀ·A, Transform = W부모ᵀ·W자식 과 같은 결과인지."""
    src, dst = rig.load("smplx"), rig.load("r15")
    pose = RNG.normal(0, 0.5, (55, 3))  # SMPL-X 축의 축-각
    M = np.diag([-1.0, 1.0, -1.0])
    g = [None] * 55
    for i in range(55):
        loc = _rodrigues(pose[i])
        p = src.parents[i]
        g[i] = loc if p < 0 else g[p] @ loc
    m = retarget.BUILTIN_MAPS[("smplx", "r15")]["map"]

    def fix(part):
        if "Arm" in part or "Hand" in part:
            return _rodrigues(np.array([0, 0, math.radians(-90 if part.startswith("Left") else 90)]))
        return np.eye(3)

    world = {j.name: M @ g[src.idx(m[j.name])] @ M.T @ fix(j.part) for j in dst.joints}
    want = {j.name: world[j.name] if j.parent is None else world[j.parent].T @ world[j.name] for j in dst.joints}
    # 우리 도구: .npz 로 저장했다 읽어서 옮긴다
    np.savez(tmp_path / "p.npz", poses=pose.reshape(1, 165), trans=np.zeros((1, 3)), mocap_frame_rate=np.array(30.0))
    rot, pos, fps = retarget.load_smplx_npz(tmp_path / "p.npz")
    out, _ = retarget.retarget(src, dst, rot, pos)
    for j in dst.joints:
        assert np.allclose(mx.q_to_matrix(out[0, dst.idx(j.name)]), want[j.name], atol=1e-7), j.name
    # 척추 셋의 곱이 Waist 하나가 된다
    s = [_rodrigues(M @ pose[src.idx(k)]) for k in ("spine1", "spine2", "spine3")]
    assert np.allclose(mx.q_to_matrix(out[0, dst.idx("Waist")]), s[0] @ s[1] @ s[2], atol=1e-7)


def test_retarget_roundtrip_and_root():
    r15, smplx = rig.load("r15"), rig.load("smplx")
    rot = mx.q_from_rotvec(RNG.normal(0, 0.4, (4, 15, 3)))
    pos = np.zeros((4, 15, 3))
    pos[:, 0] = RNG.normal(0, 0.3, (4, 3))
    a, ap = retarget.retarget(r15, smplx, rot, pos)
    b, bp = retarget.retarget(smplx, r15, a, ap)
    assert np.degrees(mx.q_angle(b, rot)).max() < 1e-4 and np.abs(bp - pos).max() < 1e-9
    # 척추 나누기: spine1~3 이 같은 회전을 나눠 갖는다
    sem = smplx.local_to_sem(a)
    assert mx.q_angle(sem[:, smplx.idx("spine1")], sem[:, smplx.idx("spine2")]).max() < 1e-7
    # 뿌리 이동은 엉덩이 높이 비율로 바뀐다
    ratio = smplx.neutral_pos[0][1] / r15.neutral_pos[0][1]
    assert np.allclose(ap[:, 0], pos[:, 0] * ratio)
    # 역할 태그만으로도(내장 대응표 없이) 큰 괴물로 옮길 수 있다
    boss = rig.load("biped-creature")
    c, _ = retarget.retarget(r15, boss, rot, pos)
    wr, _ = r15.fk(rot, pos)
    wb, _ = boss.fk(c)
    d1 = wr[:, r15.idx("RightWrist")] - wr[:, r15.idx("RightElbow")]
    d2 = wb[:, boss.idx("RightWrist")] - wb[:, boss.idx("RightElbow")]
    cos = np.sum(d1 * d2, axis=1) / np.linalg.norm(d1, axis=1) / np.linalg.norm(d2, axis=1)
    assert cos.min() > 1 - 1e-9


def test_estimate_neutral_for_tpose_bvh(tmp_path):
    """T 자세로 저장된 BVH(중립 정보 없음)를 읽어 r15 로 옮긴다."""
    smplx, r15 = rig.load("smplx"), rig.load("r15")
    walk_sem = smplx.identity(3)
    walk_sem[1, smplx.idx("left_shoulder")] = mx.q_euler(x=60)  # 왼팔을 앞으로 60°
    walk_sem[2, smplx.idx("right_hip")] = mx.q_euler(x=45)
    rot = smplx.sem_to_local(walk_sem)
    p = tmp_path / "t.bvh"
    bvh.write(p, smplx, rot, None)
    raw, rot2, pos2, _ = bvh.read(p)
    assert not any(np.abs(j.neutral[:3]).max() > 0 for j in raw.joints)
    mapping = retarget.BUILTIN_MAPS[("smplx", "r15")]
    src = retarget.estimate_neutral(raw, r15, mapping)
    out, _ = retarget.retarget(src, r15, rot2, pos2, mapping)
    sem = r15.local_to_sem(out)
    assert np.degrees(mx.q_angle(sem[0], r15.identity())).max() < 0.01  # 차렷은 차렷으로
    assert np.degrees(mx.q_angle(sem[1, r15.idx("LeftShoulder")], mx.q_euler(x=60))) < 0.01
    assert np.degrees(mx.q_angle(sem[2, r15.idx("RightHip")], mx.q_euler(x=45))) < 0.01


def test_smplx_npz_roundtrip(tmp_path):
    rot = mx.q_continuous(mx.q_from_rotvec(RNG.normal(0, 0.3, (3, 55, 3))))
    retarget.save_smplx_npz(tmp_path / "a.npz", rot, None, 60.0)
    rot2, _, fps = retarget.load_smplx_npz(tmp_path / "a.npz")
    assert fps == 60.0 and np.degrees(mx.q_angle(rot2, rot)).max() < 1e-5
    # 따로 나뉜 키 형식
    np.savez(tmp_path / "b.npz", global_orient=np.zeros((2, 3)), body_pose=np.zeros((2, 63)), transl=np.array([[0, 1, 0], [0, 1.2, 0.5]]))
    r3, p3, _ = retarget.load_smplx_npz(tmp_path / "b.npz")
    assert r3.shape == (2, 55, 4) and np.allclose(p3[1, 0], [0, 0.6, -1.5])  # 미터→스터드(×3), 앞(+Z) → -Z


def test_fbx_export(tmp_path):
    pytest.importorskip("bpy")
    from rig import fbx_export

    sk = rig.load("r15")
    rot = sk.identity(4)
    rot[:, sk.idx("RightShoulder")] = mx.q_euler(x=np.array([0.0, 30, 60, 90]), y=np.zeros(4), z=np.zeros(4))
    path = fbx_export.export_fbx(sk, tmp_path / "r.fbx", rot, None, 30, "t")
    info = fbx_export.read_back(path)
    assert set(info["bones"]) == set(sk.names)
    assert info["bones"]["LeftElbow"]["parent"] == "LeftShoulder"
    assert info["actions"], "애니메이션이 들어 있어야 한다"


def test_rig_luau_extra_fields():
    from rig.luau_export import rig_to_luau

    sk = rig.load("r15")
    plain = rig_to_luau(sk)
    assert plain.count("-- stylua: ignore\nreturn {") == 1
    extra = {
        "rig": {"forward": "+Z", "fold": {"order": ["Neck", "Waist"], "collapsed": 0.15, "end": True}},
        "joints": {"Neck": {"piece": "Dragon\"Neck", "pieceCFrame": np.array([0, 1.5, 0]), "pieceScale": 2}},
    }
    text = rig_to_luau(sk, extra)
    assert '\tforward = "+Z",\n' in text
    assert '\tfold = { order = {"Neck","Waist"}, collapsed = 0.15, ["end"] = true },\n' in text  # end 는 Luau 예약어
    neck = next(line for line in text.splitlines() if 'name = "Neck"' in line)
    assert neck.endswith('piece = "Dragon\\"Neck", pieceCFrame = {0,1.5,0}, pieceScale = 2 },')
    # 추가 필드를 빼면 기본 출력과 같다
    rest = [line for line in text.splitlines() if not line.startswith(("\tforward", "\tfold")) and line != neck]
    assert rest == [line for line in plain.splitlines() if 'name = "Neck"' not in line]
    for bad in ({"joints": {"NoSuch": {"a": 1}}}, {"joints": {"Neck": {"offset": [0, 0, 0]}}}, {"rig": {"joints": []}}, {"forward": "+Z"}):
        with pytest.raises(ValueError):
            rig_to_luau(sk, bad)


def test_preview_front_choice():
    from rig import preview

    sk = rig.load("biped-creature")
    a = np.asarray(preview.render_frame(sk, sk.neutral, view="front"))
    b = np.asarray(preview.render_frame(sk, sk.neutral, view="front", front="+z"))
    back = np.asarray(preview.render_frame(sk, sk.neutral, view=(360, 0)))
    assert not np.array_equal(a, b)
    assert np.array_equal(b, back)
    with pytest.raises(ValueError):
        preview.render_frame(sk, sk.neutral, front="z")
