"""클립 미리보기: 한 장짜리 프레임 띠(PNG)와 GIF."""
from __future__ import annotations

import numpy as np

from rig import preview as rp

from .clip import Clip


def sheet(clip: Clip, path, count: int = 8, views=("side", "three"), cell=(190, 210), front="-z"):
    """고르게 뽑은 count 개 프레임을 늘어놓은 그림. 구간이 있으면 경계 프레임을 꼭 넣는다."""
    frames = set(np.linspace(0, clip.n - 1, count).round().astype(int).tolist())
    for p in clip.phases:
        frames.add(clip.frame_of(p.t1))
    frames = sorted(frames)
    labels = []
    for f in frames:
        t = f / clip.fps
        ph = next((p.name for p in clip.phases if p.t0 - 1e-6 <= t < p.t1 - 1e-6), "")
        labels.append(f"f{f} {ph}")
    return rp.render_sheet(clip.skel, clip.rot, clip.pos, clip.scale, frames, views, cell, labels, path, front)


def gif(clip: Clip, path, views=("side", "three"), cell=(150, 150), max_frames: int = 36, colors: int = 20, front="-z"):
    """작은 GIF. 프레임이 많으면 건너뛰어 max_frames 이하로 줄인다."""
    step = max(1, int(np.ceil(clip.n / max_frames)))
    return rp.render_gif(clip.skel, clip.rot, clip.pos, clip.scale, clip.fps, path, views, cell, step, clip.loop, colors, front)
