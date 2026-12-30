"""knowledge/character 문서에 적은 식을 숫자로 확인하는 스크립트.

실행: asset-studio/.venv/bin/python knowledge/character/verify_math.py
외부 자료를 읽지 않는다. 뼈 길이는 모두 임의 값이다.
"""
import math
import numpy as np

rng = np.random.default_rng(7)


def rodrigues(v):
    """축-각 벡터(라디안) -> 3x3 회전 행렬."""
    a = np.linalg.norm(v)
    if a < 1e-12:
        return np.eye(3)
    x, y, z = v / a
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * k @ k


# ---------------------------------------------------------------- 리타게팅
PARENT = [-1, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 9, 9, 12, 13, 14, 16, 17, 18, 19]
NAME = ("pelvis left_hip right_hip spine1 left_knee right_knee spine2 left_ankle right_ankle "
        "spine3 left_foot right_foot neck left_collar right_collar head left_shoulder "
        "right_shoulder left_elbow right_elbow left_wrist right_wrist").split()
J = {n: i for i, n in enumerate(NAME)}
# R15 파트 -> (부모 파트, 회전을 가져올 SMPL-X 관절)
R15 = {
    "LowerTorso": (None, "pelvis"), "UpperTorso": ("LowerTorso", "spine3"),
    "Head": ("UpperTorso", "head"),
    "LeftUpperArm": ("UpperTorso", "left_shoulder"), "LeftLowerArm": ("LeftUpperArm", "left_elbow"),
    "LeftHand": ("LeftLowerArm", "left_wrist"),
    "RightUpperArm": ("UpperTorso", "right_shoulder"), "RightLowerArm": ("RightUpperArm", "right_elbow"),
    "RightHand": ("RightLowerArm", "right_wrist"),
    "LeftUpperLeg": ("LowerTorso", "left_hip"), "LeftLowerLeg": ("LeftUpperLeg", "left_knee"),
    "LeftFoot": ("LeftLowerLeg", "left_ankle"),
    "RightUpperLeg": ("LowerTorso", "right_hip"), "RightLowerLeg": ("RightUpperLeg", "right_knee"),
    "RightFoot": ("RightLowerLeg", "right_ankle"),
}
M = np.diag([-1.0, 1.0, -1.0])  # SMPL-X(+X 왼쪽, +Z 앞) -> 로블록스(-X 왼쪽, -Z 앞). Y축 180도 회전


def rest_fix(part):
    """R15 기본 자세(팔을 내린 I 자세)를 T 자세로 바꾸는 회전."""
    if "Arm" in part or "Hand" in part:
        return rodrigues(np.array([0, 0, math.radians(-90 if part.startswith("Left") else 90)]))
    return np.eye(3)


def retarget(pose):
    """pose: (22,3) 축-각 -> {파트: Motor6D.Transform 의 회전}. C0/C1 회전이 항등이라고 본다."""
    g = [None] * 22
    for i in range(22):
        loc = rodrigues(pose[i])
        g[i] = loc if PARENT[i] < 0 else g[PARENT[i]] @ loc
    world = {p: M @ g[J[j]] @ M.T @ rest_fix(p) for p, (_, j) in R15.items()}
    local = {p: world[p] if par is None else world[par].T @ world[p] for p, (par, _) in R15.items()}
    return g, world, local


def test_retarget():
    pose = rng.normal(0, 0.5, (22, 3))
    g, world, local = retarget(pose)
    acc = {}
    for p, (par, _) in R15.items():  # local 만으로 순운동학을 다시 돌린다
        acc[p] = local[p] if par is None else acc[par] @ local[p]
        assert np.allclose(acc[p], world[p])
    down = np.array([0, -1.0, 0])
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        s = side.lower()
        for part, joint, rest in ((side + "UpperArm", s + "_shoulder", [sx, 0, 0]),
                                  (side + "LowerArm", s + "_elbow", [sx, 0, 0]),
                                  (side + "UpperLeg", s + "_hip", [0, -1, 0]),
                                  (side + "LowerLeg", s + "_knee", [0, -1, 0])):
            want = M @ (g[J[joint]] @ np.array(rest, float))
            assert np.allclose(acc[part] @ down, want), part
    # 0 자세는 T 자세여야 한다: 왼팔은 로블록스 -X, 오른팔은 +X
    _, w0, _ = retarget(np.zeros((22, 3)))
    assert np.allclose(w0["LeftUpperArm"] @ down, [-1, 0, 0])
    assert np.allclose(w0["RightUpperArm"] @ down, [1, 0, 0])
    # 축-각의 좌표 변환: M R(v) M^T = R(M v)
    v = rng.normal(size=3)
    assert np.allclose(M @ rodrigues(v) @ M.T, rodrigues(M @ v))
    # 척추 합치기: 세 회전의 곱 = spine3 의 상대 회전
    s = [rodrigues(pose[J[k]]) for k in ("spine1", "spine2", "spine3")]
    assert np.allclose(s[0] @ s[1] @ s[2], g[0].T @ g[J["spine3"]])
    # 둘로 나누기: 회전 벡터를 반으로 나눈 회전을 두 번 곱하면 원래 회전
    assert np.allclose(rodrigues(v * 0.5) @ rodrigues(v * 0.5), rodrigues(v))


# ---------------------------------------------------------------- 스프링·관성 보간·이징
def crit_step(x, v, goal, halflife, dt):
    y = 2 * math.log(2) / halflife
    j0 = x - goal
    j1 = v + j0 * y
    e = math.exp(-y * dt)
    return e * (j0 + j1 * dt) + goal, e * (v - j1 * y * dt)


def test_spring():
    x, v = 0.0, 3.0
    y = 2 * math.log(2) / 0.2
    n = 200000
    h = 0.5 / n
    for _ in range(n):  # x'' = -y^2 (x-g) - 2 y x' 를 잘게 적분
        a = -y * y * (x - 1) - 2 * y * v
        v += a * h
        x += v * h
    ex, ev = crit_step(0.0, 3.0, 1.0, 0.2, 0.5)
    assert abs(ex - x) < 1e-3 and abs(ev - v) < 1e-2
    # 프레임 수와 상관없이 같은 결과
    a = (0.0, 3.0)
    for _ in range(30):
        a = crit_step(*a, 1.0, 0.2, 1 / 60)
    assert np.allclose(a, (ex, ev))


def test_spring_facts():
    # 멈춘 상태에서 출발했을 때 남은 거리 비율: 반감기 h 의 1배, 3.42배, 4.79배 시각
    for k, left in ((1.0, 0.597), (3.42, 0.05), (4.79, 0.01)):
        assert abs(crit_step(1.0, 0.0, 0.0, 0.2, 0.2 * k)[0] - left) < 1e-3
    # 일정한 빠르기로 움직이는 목표를 따라갈 때의 시간 지연 = h / ln2
    x, v, dt, h = 0.0, 0.0, 1e-4, 0.1
    for i in range(20000):
        x, v = crit_step(x, v, i * dt, h, dt)
    assert abs((20000 * dt - x) - h / math.log(2)) < 1e-3
    # 덜 감쇠된 스프링의 넘침 비율
    for z, over in ((0.3, 0.372), (0.5, 0.163), (0.7, 0.046)):
        assert abs(math.exp(-math.pi * z / math.sqrt(1 - z * z)) - over) < 1e-3


def quintic(x0, v0, t1):
    """x0>=0, v0<=0 로 부호를 맞춘 뒤 부른다. 위치 차이가 t1 에서 0 이 된다."""
    if v0 < 0:
        t1 = min(t1, -5 * x0 / v0)
    a0 = max(0.0, (-8 * v0 * t1 - 20 * x0) / t1**2)
    A = -(a0 * t1**2 + 6 * v0 * t1 + 12 * x0) / (2 * t1**5)
    B = (3 * a0 * t1**2 + 16 * v0 * t1 + 30 * x0) / (2 * t1**4)
    C = -(3 * a0 * t1**2 + 12 * v0 * t1 + 20 * x0) / (2 * t1**3)
    return np.poly1d([A, B, C, a0 / 2, v0, x0]), t1


def test_quintic():
    for x0, v0, t1 in ((1.0, 0.0, 0.3), (1.0, -4.0, 0.3), (0.2, -9.0, 0.3)):
        p, te = quintic(x0, v0, t1)
        assert np.allclose([p(0), p.deriv()(0)], [x0, v0])
        assert np.allclose([p(te), p.deriv()(te), p.deriv(2)(te)], 0, atol=1e-6)
        assert p(np.linspace(0, te, 500)).min() > -1e-6  # 지나치지 않는다


def test_easing():
    t = np.linspace(0, 1, 100001)
    for f, peak in ((10 * t**3 - 15 * t**4 + 6 * t**5, 1.875), (3 * t**2 - 2 * t**3, 1.5),
                    ((1 - np.cos(np.pi * t)) / 2, math.pi / 2)):
        assert abs(np.gradient(f, t).max() - peak) < 1e-3
    for s in (0.7, 1.0, 1.3):  # 부피 보존
        assert abs(s * (1 / math.sqrt(s)) ** 2 - 1) < 1e-12
    for sag, ratio in ((0.10, 1.0265), (0.15, 1.0590), (0.25, 1.1591)):  # 활꼴 높이/현 -> 호/현
        q = 2 * math.atan(2 * sag)
        assert abs(q / math.sin(q) - ratio) < 1e-3


for name, fn in list(globals().items()):
    if name.startswith("test_"):
        fn()
        print("통과", name)
