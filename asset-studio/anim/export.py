"""업로드용 내보내기: BVH, FBX, 공용 중간 형식(JSON)."""
from __future__ import annotations

import json
from pathlib import Path

from rig import bvh

from . import bake
from .clip import Clip


def to_bvh(clip: Clip, path, scale: float = 1.0):
    bvh.write(path, clip.skel, clip.rot, clip.pos, clip.fps, scale)
    return str(path)


def to_fbx(clip: Clip, path):
    """bpy 가 필요하다. 크기 트랙(스쿼시·스트레치)은 FBX 에 담지 않는다."""
    from rig import fbx_export

    return fbx_export.export_fbx(clip.skel, path, clip.rot, clip.pos, clip.fps, clip.name or "anim")


def to_json(clip: Clip, path):
    Path(path).write_text(json.dumps(bake.to_interchange(clip), ensure_ascii=False), encoding="utf-8")
    return str(path)
