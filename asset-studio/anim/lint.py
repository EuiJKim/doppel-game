"""애니메이션 품질 검사. 원칙 위반을 찾아 점수(0~100)와 지적 목록을 낸다.

지적은 실패가 아니라 경고다. 일부러 원칙을 어긴 동작도 있다(예: 피격은 예비 동작이 없다).
기준값의 출처는 knowledge/character/animation-principles.md 의 자동 점검표와 이 도구의 경험칙이다.

검사 규칙
  loop_seam        반복 이음매의 자세·각속도 불연속
  joint_limit      관절 한계 초과
  foot_slide       접지 중 발 미끄러짐
  pop              이웃 프레임 사이에 너무 큰 회전(튐)
  constant_speed   등속 보간(슬로 인·아웃 없음)
  no_anticipation  공격·점프에 예비 동작 없음
  telegraph        적의 공격 예고 시간이 짧음 / 구간 표시 없음
  twinning         좌우가 똑같이 움직임(입체감)
  no_follow        끝 관절이 몸통과 동시에 움직임(따라가기 없음)
  straight_path    손끝이 직선으로 움직임(호 없음)
  staging          실루엣이 읽히지 않음(연출)
"""
from __future__ import annotations

import numpy as np
from PIL import Image, ImageDraw

from rig import mathx as mx
from rig import preview

from . import game, principles
from .clip import Clip

PENALTY = {"error": 25, "warn": 12, "info": 3}


def _issue(out, rule, severity, message, value=None):
    out.append({"rule": rule, "severity": severity, "message": message, "value": None if value is None else round(float(value), 4)})


def _speeds(clip: Clip):
    """관절별 각속도(도/초). (n-1, J)"""
    return np.degrees(mx.q_angle(clip.rot[1:], clip.rot[:-1])) * clip.fps


def _main_joint(clip: Clip) -> int:
    for name in clip.meta.get("main", []):
        if clip.skel.has(name):
            return clip.skel.idx(name)
        r = clip.skel.roles(name)
        if r:
            return r[0]
    travel = _speeds(clip).sum(0)
    return int(np.argmax(travel))


def anticipation_metrics(clip: Clip, j: int | None = None) -> dict:
    """주 관절의 회전을 본 동작 방향에 비춰 본 곡선에서 예비 동작의 크기 비·시간 비를 잰다."""
    j = _main_joint(clip) if j is None else j
    q = clip.rot[:, j]
    rel = mx.q_to_rotvec(mx.qmul(q, mx.qconj(q[0])))  # 첫 자세 대비 회전벡터
    ph = clip.phase("active")
    f_end = clip.frame_of(ph.t1) if ph else int(np.argmax(np.linalg.norm(rel, axis=1)))
    d = rel[f_end]
    amp = np.linalg.norm(d)
    if amp < np.radians(5):
        return {"antiRatio": 0.0, "antiTime": 0.0, "amp_deg": float(np.degrees(amp)), "joint": clip.skel.names[j]}
    x = rel[: f_end + 1] @ (d / amp)
    k = int(np.argmin(x))
    return {"antiRatio": float(max(0.0, -x[k]) / amp), "antiTime": float(k / clip.fps / max(clip.length, 1e-9)), "amp_deg": float(np.degrees(amp)), "joint": clip.skel.names[j]}


def _hull_area(pts):
    pts = sorted(map(tuple, pts))
    if len(pts) < 3:
        return 0.0, pts

    def half(ps):
        h = []
        for p in ps:
            while len(h) >= 2 and (h[-1][0] - h[-2][0]) * (p[1] - h[-2][1]) - (h[-1][1] - h[-2][1]) * (p[0] - h[-2][0]) <= 0:
                h.pop()
            h.append(p)
        return h

    hull = half(pts)[:-1] + half(pts[::-1])[:-1]
    a = 0.0
    for i in range(len(hull)):
        x0, y0 = hull[i]
        x1, y1 = hull[(i + 1) % len(hull)]
        a += x0 * y1 - x1 * y0
    return abs(a) / 2, hull


def silhouette_score(clip: Clip, frame: int, res: int = 96) -> dict:
    """실루엣 가독성: (모든 파트를 합친 그림자 넓이) ÷ (파트별 그림자 넓이의 합). 옆·앞 중 좋은 쪽.

    1 에 가까우면 팔다리가 몸에 겹치지 않고 펼쳐져 있다. 0.5 아래면 뭉쳐 보인다.
    """
    corners = clip.skel.box_corners(clip.rot[frame], clip.pos[frame], clip.scale[frame])
    if corners.shape[0] == 0:
        return {"score": 1.0, "view": "none"}
    best = (0.0, "side")
    for view in ("side", "front"):
        right, up, _ = preview.camera(*preview.VIEWS[view])
        p2 = np.stack([corners @ right, corners @ up], axis=-1)  # (B,8,2)
        lo, hi = p2.reshape(-1, 2).min(0), p2.reshape(-1, 2).max(0)
        k = (res - 2) / max((hi - lo).max(), 1e-6)
        img = Image.new("1", (res, res), 0)
        dr = ImageDraw.Draw(img)
        total = 0.0
        for b in range(p2.shape[0]):
            a, hull = _hull_area((p2[b] - lo) * k + 1)
            total += a
            dr.polygon(hull, fill=1)
        union = float(np.asarray(img).sum())
        s = union / max(total, 1e-6)
        if s > best[0]:
            best = (min(1.0, s), view)
    return {"score": float(best[0]), "view": best[1]}


def lint(clip: Clip) -> dict:
    """클립을 검사한다. {"score", "issues": [...], "metrics": {...}}"""
    sk = clip.skel
    out: list[dict] = []
    m: dict = {"frames": clip.n, "length": round(clip.length, 4), "fps": clip.fps}
    scale30 = 30.0 / clip.fps
    L = sk.leg_length("R") or 1.7
    action = bool(clip.meta.get("action"))
    reaction = bool(clip.meta.get("reaction"))
    speeds = _speeds(clip) if clip.n > 1 else np.zeros((1, len(sk)))

    # 1) 반복 이음매
    if clip.loop:
        seam = game.loop_seam(clip)
        m["loop_pose_deg"], m["loop_vel_ratio"] = round(seam["pose_deg"], 4), round(seam["vel_ratio"], 4)
        if seam["pose_deg"] > 0.1 or seam["pos"] > 0.001:
            _issue(out, "loop_seam", "error", f"반복의 끝 자세가 첫 자세와 다르다({seam['pose_deg']:.2f}°, {seam['pos']:.3f} 스터드). game.make_loop 로 맞춘다.", seam["pose_deg"])
        elif seam["vel_ratio"] > 0.10 and seam["vel_ratio"] > 1.5 * seam.get("inner_ratio", 0):
            _issue(out, "loop_seam", "warn", f"이음매에서 각속도가 튄다(최고 각속도의 {seam['vel_ratio'] * 100:.0f}%).", seam["vel_ratio"])

    # 2) 관절 한계
    sem = mx.q_to_rotvec(sk.local_to_sem(clip.rot))  # (n,J,3) 라디안
    worst = []
    for i, j in enumerate(sk.joints):
        for ax, (lo, hi) in j.limits.items():
            v = np.degrees(sem[:, i, "xyz".index(ax)])
            over = max(float(lo - v.min()), float(v.max() - hi))
            if over > 2.0:
                worst.append((over, j.name, ax))
    m["limit_violations"] = len(worst)
    if worst:
        worst.sort(reverse=True)
        txt = ", ".join(f"{n}.{a} +{o:.0f}°" for o, n, a in worst[:4])
        _issue(out, "joint_limit", "warn" if worst[0][0] > 15 else "info", f"관절 한계를 넘는다: {txt}" + (f" 외 {len(worst) - 4}건" if len(worst) > 4 else ""), worst[0][0])

    # 3) 발 미끄러짐
    if "contacts" in clip.meta or clip.meta.get("kind") in ("idle", "walk", "run", "trot"):
        fs = game.foot_slide(clip)
        m["foot_slide"] = round(fs["max"], 4)
        tol = 0.05 * L / 1.7
        if fs["max"] > tol:
            _issue(out, "foot_slide", "warn", f"접지 중 발이 {fs['max']:.2f} 스터드 미끄러진다(허용 {tol:.2f}). 이동 속도 {clip.meta.get('speed', 0)} 와 보폭이 맞는지 본다.", fs["max"])

    # 4) 튐
    lim = 90.0 if action or reaction else 60.0 if clip.meta.get("kind") in ("run", "trot") else 40.0
    step = speeds / clip.fps * scale30  # 30fps 한 프레임당 도
    m["max_step_deg"] = round(float(step.max()), 2)
    if step.max() > lim:
        f, j = np.unravel_index(int(np.argmax(step)), step.shape)
        _issue(out, "pop", "warn", f"{sk.names[j]} 가 프레임 {f}→{f + 1} 에서 {step.max():.0f}° 튄다(30fps 기준 허용 {lim:.0f}°).", step.max())

    # 5) 등속 보간
    travel = speeds.sum(0) / clip.fps
    flat = []
    for j in range(len(sk)):
        if travel[j] < 20 or clip.loop:
            continue
        s = speeds[:, j]
        moving = s > 5.0  # 도/초
        # 움직이는 구간별로 최고/평균 비를 본다
        f = 0
        while f < len(s):
            if moving[f]:
                g = f
                while g < len(s) and moving[g]:
                    g += 1
                seg = s[f:g]
                # 등속 = 구간 대부분이 같은 빠르기(중앙값의 ±8%)이고, 그 부분이 이동량의 70% 이상
                near = np.abs(seg - np.median(seg)) < 0.08 * np.median(seg)
                if len(seg) >= 4:
                    # 빠르기가 다른 직선 구간이 이어진 경우도 잡는다: 앞뒤 프레임과 빠르기가 같은(가속이 없는) 프레임
                    d = np.abs(np.diff(seg)) < 0.04 * seg[1:]
                    flat_acc = np.zeros(len(seg), dtype=bool)
                    flat_acc[1:] |= d
                    flat_acc[:-1] |= d
                    if flat_acc.sum() > near.sum():
                        near = flat_acc
                if len(seg) >= 4 and seg.sum() / clip.fps > 15 and near.sum() >= 4 and seg[near].sum() > 0.7 * seg.sum():
                    flat.append((sk.names[j], principles.peak_ratio(seg)))
                    break
                f = g
            else:
                f += 1
    mj = _main_joint(clip)
    s_main = speeds[:, mj]
    mv = s_main[s_main > 0.05 * max(s_main.max(), 1e-9)]
    m["peakRatio"] = round(principles.peak_ratio(mv), 3) if len(mv) else 0.0
    if flat:
        _issue(out, "constant_speed", "warn", f"등속으로 움직이는 관절이 있다({', '.join(n for n, _ in flat[:4])}). 이징을 넣어 슬로 인·아웃을 만든다.", flat[0][1])

    # 6) 예비 동작
    if action:
        am = anticipation_metrics(clip)
        m["antiRatio"], m["antiTime"] = round(am["antiRatio"], 3), round(am["antiTime"], 3)
        if not clip.meta.get("anticipation_by_design") and am["amp_deg"] > 15 and am["antiRatio"] < 0.08:
            _issue(out, "no_anticipation", "warn", f"예비 동작이 없다({am['joint']} 의 반대 방향 움직임이 본 동작의 {am['antiRatio'] * 100:.0f}%). principles.anticipation 을 쓴다.", am["antiRatio"])

    # 7) 공격 구간·예고 시간
    if action and clip.meta.get("kind") in ("melee", "ranged", "slam", "roar"):
        w, a = clip.phase("windup"), clip.phase("active")
        if not (w and a):
            _issue(out, "telegraph", "info", "공격인데 준비·활성·회복 구간 표시가 없다. game.mark_phases 를 쓴다.")
        else:
            m["windup"], m["active"] = round(w.t1 - w.t0, 3), round(a.t1 - a.t0, 3)
            if clip.meta.get("enemy") and w.t1 - w.t0 < 0.5:
                _issue(out, "telegraph", "warn", f"적의 공격인데 예고가 {w.t1 - w.t0:.2f}초로 짧다(0.5초 이상 권장).", w.t1 - w.t0)
            if a.t1 - a.t0 < 1.5 / clip.fps:
                _issue(out, "telegraph", "info", "활성 구간이 2프레임보다 짧다. 판정이 빠질 수 있다.", a.t1 - a.t0)

    # 8) 쌍둥이 자세
    if action:
        semq = sk.local_to_sem(clip.rot)
        flip = np.array([1.0, -1.0, -1.0, 1.0])
        same = np.ones(clip.n, dtype=bool)
        moving_any = np.zeros(clip.n, dtype=bool)
        pairs = 0
        for i, j in enumerate(sk.joints):
            if j.side == "L" and j.mirror and j.role in ("upper_arm", "lower_arm"):
                r = sk.idx(j.mirror)
                same &= np.degrees(mx.q_angle(semq[:, i], semq[:, r] * flip)) < 3.0
                moving_any[1:] |= (speeds[:, i] > 20) | (speeds[:, r] > 20)
                pairs += 1
        if pairs:
            run = best = 0
            for f in range(clip.n):
                run = run + 1 if (same[f] and moving_any[f]) else 0
                best = max(best, run)
            m["twin_time"] = round(best / clip.fps, 3)
            if best / clip.fps > 0.3:
                _issue(out, "twinning", "info", f"두 팔이 {best / clip.fps:.2f}초 동안 똑같이 움직인다. 한쪽을 몇 도 틀거나 몇 프레임 늦춘다.", best / clip.fps)

    # 9) 따라가기·호 (끝 관절이 있을 때)
    eff = clip.meta.get("effector")
    if action and eff and sk.has(eff):
        wpos, _ = clip.fk()
        e = sk.idx(eff)
        es = np.linalg.norm(np.diff(wpos[:, e], axis=0), axis=1) * clip.fps
        root = next(i for i, p in enumerate(sk.parents) if p < 0)
        chest = (sk.roles("chest") or [root])[0]
        body = speeds[:, chest] + speeds[:, root]
        lag = (int(np.argmax(es)) - int(np.argmax(body))) / clip.fps
        m["effector_lag"] = round(lag, 3)
        if body.max() > 30 and lag < 0:
            _issue(out, "no_follow", "info", f"끝 관절({eff})의 최고 속도가 몸통보다 {-lag:.2f}초 먼저 온다. 몸통이 먼저 움직이고 끝이 따라와야 한다.", lag)
        a = clip.phase("active")
        w = clip.phase("windup")
        if a and w:
            f0, f1 = clip.frame_of((w.t0 + w.t1) / 2), min(clip.n - 1, clip.frame_of(a.t1) + 1)
            if f1 - f0 >= 2:
                ar = principles.arc_ratio(wpos[f0 : f1 + 1, e])
                m["arc_ratio"] = round(min(ar, 99.0), 4)
                if ar < 1.005:
                    _issue(out, "straight_path", "info", f"끝 관절이 직선으로 움직인다(호/현 = {ar:.3f}). 찌르기가 아니면 호를 준다.", ar)

    # 10) 연출(실루엣): 첫 자세에서 가장 먼 프레임에서 잰다
    if clip.n > 1 and sk.box_joints():
        dev = np.degrees(mx.q_angle(clip.rot, clip.rot[0])).sum(1)
        fx = int(np.argmax(dev))
        sil = silhouette_score(clip, fx)
        m["silhouette"], m["silhouette_frame"], m["silhouette_view"] = round(sil["score"], 3), fx, sil["view"]
        if action and sil["score"] < 0.5:
            _issue(out, "staging", "info", f"가장 큰 자세(프레임 {fx})의 실루엣이 뭉쳐 보인다({sil['score']:.2f}). 팔다리를 몸 밖으로 뺀다.", sil["score"])

    score = max(0, 100 - sum(PENALTY[i["severity"]] for i in out))
    return {"name": clip.name, "score": int(score), "issues": out, "metrics": m}


def report(result: dict) -> str:
    lines = [f"{result['name']}: {result['score']}점"]
    for i in result["issues"]:
        tag = {"error": "오류", "warn": "경고", "info": "참고"}[i["severity"]]
        lines.append(f"  [{tag}] {i['rule']}: {i['message']}")
    lines.append("  측정값: " + ", ".join(f"{k}={v}" for k, v in result["metrics"].items()))
    return "\n".join(lines)
