"""게임용 규칙: 공격 구간 표시, 히트스톱, 반복 이음매, 발 접지·미끄러짐."""
from __future__ import annotations

import numpy as np

from rig import mathx as mx

from .clip import Clip, Marker, Phase


def mark_phases(clip, windup_end: float, active_end: float, cancel_ratio: float = 0.4):
    """공격의 준비(windup)·활성(active)·회복(recovery) 구간과 마커를 단다. Clip·KeyClip 둘 다 받는다.

    마커: ActiveStart, ActiveEnd, Cancel(회복의 cancel_ratio 지점. 이후로는 다른 동작으로 넘어가도 된다).
    """
    length = clip.length
    clip.phases = [Phase("windup", 0.0, windup_end), Phase("active", windup_end, active_end), Phase("recovery", active_end, length)]
    clip.markers = [m for m in clip.markers if m.name not in ("ActiveStart", "ActiveEnd", "Cancel")]
    clip.markers += [
        Marker(windup_end, "ActiveStart"),
        Marker(active_end, "ActiveEnd"),
        Marker(active_end + (length - active_end) * cancel_ratio, "Cancel"),
    ]
    clip.markers.sort(key=lambda m: m.t)
    return clip


def hitstop(clip: Clip, t: float, frames: int = 3) -> Clip:
    """히트스톱을 굽는다: 시각 t 의 프레임을 frames 번 더 되풀이한다. 뒤의 마커·구간은 밀린다.

    맞았을 때만 멈추고 싶으면 굽지 말고 런타임의 AnimPlayer:hitstop() 을 쓴다.
    """
    f = clip.frame_of(t)
    out = clip.copy()
    rep = lambda a: np.concatenate([a[: f + 1], np.repeat(a[f : f + 1], frames, axis=0), a[f + 1 :]])  # noqa: E731
    out.rot, out.pos, out.scale = rep(clip.rot), rep(clip.pos), rep(clip.scale)
    dt = frames / clip.fps
    t_at = f / clip.fps
    for m in out.markers:
        if m.t > t_at + 1e-9:
            m.t += dt
    for p in out.phases:
        if p.t0 > t_at + 1e-9:
            p.t0 += dt
        if p.t1 > t_at - 1e-9:
            p.t1 += dt
    out.mark(t_at, "HitStop", str(frames))
    return out


def make_loop(clip: Clip, blend: float | None = None) -> Clip:
    """반복 이음매 맞추기: 끝 자세와 첫 자세의 차이를 뒤쪽 blend 초에 걸쳐 조금씩 없앤다. 마지막 프레임 = 첫 프레임."""
    out = clip.copy()
    n = clip.n
    k = n - 1 if blend is None else max(2, min(n - 1, int(round(blend * clip.fps))))
    w = np.zeros(n)
    u = np.linspace(0, 1, k + 1)
    w[n - 1 - k :] = u * u * (3 - 2 * u)
    d = mx.qmul(clip.rot[0], mx.qconj(clip.rot[-1]))  # 끝 → 첫
    for f in range(n):
        out.rot[f] = mx.qmul(mx.q_pow(d, np.full(d.shape[0], w[f])), clip.rot[f])
    out.pos = clip.pos + w[:, None, None] * (clip.pos[0] - clip.pos[-1])
    out.scale = clip.scale + w[:, None, None] * (clip.scale[0] - clip.scale[-1])
    out.rot[-1], out.pos[-1], out.scale[-1] = out.rot[0], out.pos[0], out.scale[0]
    out.rot = mx.q_continuous(out.rot)
    out.loop = True
    return out


def loop_seam(clip: Clip) -> dict:
    """반복 이음매의 불연속: 자세 차(도, 스터드)와 각속도 차(최고 각속도 대비 비율)."""
    pose_deg = float(np.degrees(mx.q_angle(clip.rot[0], clip.rot[-1])).max())
    pos_d = float(np.abs(clip.pos[0] - clip.pos[-1]).max())
    if clip.n < 4:
        return {"pose_deg": pose_deg, "pos": pos_d, "vel_ratio": 0.0}
    step = np.degrees(mx.q_angle(clip.rot[1:], clip.rot[:-1])) * clip.fps  # (n-1, J) 도/초
    # 이음매를 넘는 각속도 변화: 마지막 구간의 회전 변화량과 첫 구간의 것을 비교
    d_end = mx.qmul(clip.rot[-1], mx.qconj(clip.rot[-2]))
    d_start = mx.qmul(clip.rot[1], mx.qconj(clip.rot[0]))
    jump = np.degrees(mx.q_angle(d_end, d_start)) * clip.fps
    # 클립 안쪽에서 보통 생기는 변화량과 비교해, 이음매가 유난히 튀는지 본다
    inner = np.degrees(mx.q_angle(mx.qmul(clip.rot[2:], mx.qconj(clip.rot[1:-1])), mx.qmul(clip.rot[1:-1], mx.qconj(clip.rot[:-2])))) * clip.fps
    peak = max(float(step.max()), 1e-6)
    return {"pose_deg": pose_deg, "pos": pos_d, "vel_ratio": float(jump.max() / peak), "inner_ratio": float(inner.max() / peak)}


FOOT_ROLES = ("foot", "front_foot")


def foot_contacts(clip: Clip, height_tol: float | None = None):
    """발이 땅에 닿아 있는 프레임을 찾는다. {관절 번호: bool 배열}.

    기준: 발 관절 높이가 중립 자세 높이 + height_tol 이하. (height_tol 기본값은 다리 길이의 4%)
    """
    sk = clip.skel
    if "contacts" in clip.meta:  # 생성기가 적어 둔 접지 구간 [시작, 끝](초, 주기를 넘으면 감는다)
        out = {}
        t = clip.times[:-1] if clip.loop else clip.times
        for name, (t0, t1) in clip.meta["contacts"].items():
            ph = (t - t0) % clip.length if clip.loop else t - t0
            on = (ph >= -1e-9) & (ph <= (t1 - t0) + 1e-9)
            out[sk.idx(name)] = np.append(on, on[0]) if clip.loop else on
        return out
    wpos, _ = clip.fk()
    out = {}
    for role in FOOT_ROLES:
        for j in sk.roles(role):
            leg = np.linalg.norm(sk.neutral_pos[j] - sk.neutral_pos[sk.parents[sk.parents[j]]])
            tol = height_tol if height_tol is not None else 0.04 * leg
            out[j] = wpos[:, j, 1] <= sk.neutral_pos[j][1] + tol
    return out


def foot_slide(clip: Clip, speed: float | None = None, height_tol: float | None = None) -> dict:
    """접지 중 발 미끄러짐(스터드). 제자리 동작이면 speed(앞으로 가는 속도, 스터드/초)만큼 땅이 뒤로 흐른다고 본다.

    돌려주는 값: {"max": 한 번의 접지에서 가장 많이 미끄러진 거리, "per_foot": {관절 이름: 거리}, "contact_ratio": 접지 비율}
    """
    sk = clip.skel
    speed = clip.meta.get("speed", 0.0) if speed is None else speed
    wpos, _ = clip.fk()
    contacts = foot_contacts(clip, height_tol)
    per, ratio = {}, {}
    for j, on in contacts.items():
        p = wpos[:, j, [0, 2]].copy()
        p[:, 1] -= speed * np.arange(clip.n) / clip.fps  # 몸이 -Z 로 speed 만큼 간다 → 땅 기준 발 위치
        worst, run_start = 0.0, None
        if clip.loop and on[0] and on[-1] and not on.all():  # 이음매에 걸친 접지는 이어서 본다
            k = int(np.argmin(on))
            on = np.roll(on[:-1], -k)
            p = np.roll(p[:-1], -k, axis=0)
            p[len(p) - k :, 1] -= speed * clip.length
            on, p = np.append(on, False), np.append(p, p[-1:], axis=0)
        for f in range(len(on) + 1):
            if f < len(on) and on[f]:
                if run_start is None:
                    run_start = f
            elif run_start is not None:
                seg = p[run_start:f]
                if len(seg) > 1:
                    worst = max(worst, float(np.linalg.norm(seg - seg.mean(0), axis=1).max() * 2))
                run_start = None
        per[sk.names[j]] = worst
        ratio[sk.names[j]] = float(on.mean())
    return {"max": max(per.values()) if per else 0.0, "per_foot": per, "contact_ratio": ratio}


def keep_above_ground(clip: Clip, margin: float = 0.0, smooth: float = 0.06) -> Clip:
    """몸의 상자가 땅(y=0) 밑으로 들어가는 프레임에서 뿌리를 그만큼 들어 올린다(쓰러지는 동작, 발끝으로 서는 동작).

    들어 올리는 양은 앞뒤 smooth 초 안의 최댓값을 쓰고 한 번 부드럽게 해서 튀지 않게 한다.
    """
    out = clip.copy()
    sk = clip.skel
    low = sk.box_corners(out.rot, out.pos, out.scale if out.has_scale() else None)[..., 1].min(axis=(1, 2))
    lift = np.maximum(0.0, margin - low)
    if lift.max() <= 1e-6:
        return out
    k = max(1, int(round(smooth * clip.fps)))
    pad = np.pad(lift, k, mode="edge")
    lift = np.array([pad[i : i + 2 * k + 1].max() for i in range(len(lift))])
    pad = np.pad(lift, k, mode="edge")
    kernel = np.hanning(2 * k + 3)[1:-1]
    lift = np.array([(pad[i : i + 2 * k + 1] * kernel).sum() / kernel.sum() for i in range(len(lift))])
    root = next(i for i, p in enumerate(sk.parents) if p < 0)
    # 뿌리 Transform 위치는 뿌리 관절의 휴지 축 기준이다. 세계 +Y 를 그 축으로 옮긴다.
    up = mx.qrot(mx.qconj(sk.rest_rots[root]), np.array([0.0, 1.0, 0.0]))
    out.pos[:, root] += lift[:, None] * up
    for i in range(3):  # 부드럽게 하면서 모자란 만큼을 한 번 더 채운다
        low = sk.box_corners(out.rot, out.pos, out.scale if out.has_scale() else None)[..., 1].min(axis=(1, 2))
        extra = np.maximum(0.0, margin - low)
        if extra.max() <= 1e-4:
            break
        out.pos[:, root] += extra[:, None] * up
    return out
