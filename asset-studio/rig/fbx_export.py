"""bpy(블렌더 파이썬 모듈)로 아마추어를 만들고 FBX 로 내보낸다. 애니메이션도 함께 구울 수 있다.

좌표: 우리 골격은 로블록스 축(+Y 위, -Z 앞). 블렌더는 +Z 위이므로 (x, y, z) → (x, -z, y) 로 바꿔 넣고,
FBX 는 다시 +Y 위·-Z 앞으로 내보낸다. 단위는 1 스터드 = 1 블렌더 단위로 둔다.
스튜디오에서 이 FBX 를 불러 본 적은 없다(스튜디오 없음). 블렌더에서 다시 읽어 뼈 이름과 길이만 확인했다.
"""
from __future__ import annotations

import numpy as np

from . import mathx as mx
from .skeleton import Skeleton

_C = np.array([[1.0, 0, 0], [0, 0, -1.0], [0, 1.0, 0]])  # 로블록스 축 → 블렌더 축


def _mat4(rot3, pos):
    from mathutils import Matrix

    m = np.eye(4)
    m[:3, :3] = _C @ rot3 @ _C.T
    m[:3, 3] = _C @ pos
    return Matrix(m.tolist())


def build_armature(skel: Skeleton, name: str | None = None):
    """새 장면에 아마추어를 만든다. (객체, {관절 이름: 휴지 행렬}) 을 돌려준다."""
    import bpy

    bpy.ops.wm.read_factory_settings(use_empty=True)
    arm = bpy.data.armatures.new((name or skel.name) + "_armature")
    obj = bpy.data.objects.new(name or skel.name, arm)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    for i, j in enumerate(skel.joints):
        b = arm.edit_bones.new(j.name)
        head = skel.rest_pos[i]
        kids = skel.children(i)
        if kids:
            length = max(np.linalg.norm(skel.rest_pos[k] - head) for k in kids)
        elif j.tip is not None:
            length = float(np.linalg.norm(j.tip))
        else:
            length = 0.3
        tail = head + skel.bone_dir(i) * max(length, 0.05)
        b.head = (_C @ head).tolist()
        b.tail = (_C @ tail).tolist()
        if j.parent:
            b.parent = arm.edit_bones[j.parent]
            b.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    rest = {b.name: b.matrix_local.copy() for b in arm.bones}
    return obj, rest


def add_animation(obj, rest, skel: Skeleton, rot, pos=None, fps: float = 30.0, name: str = "anim"):
    """Transform 회전 rot(n,J,4)·위치 pos(n,J,3) 를 포즈 뼈 키프레임으로 넣는다."""
    import bpy

    rot = np.asarray(rot, dtype=float)
    n = rot.shape[0]
    wpos, wrot = skel.fk(rot, pos)
    rest_inv = {}
    for i, nm in enumerate(skel.names):
        jr = _mat4(mx.q_to_matrix(skel.rest_wrot[i]), skel.rest_pos[i])
        rest_inv[nm] = jr.inverted() @ rest[nm]  # 관절 틀 → 뼈 틀
    scene = bpy.context.scene
    scene.render.fps = int(round(fps))
    scene.frame_start, scene.frame_end = 0, n - 1
    obj.animation_data_create()
    obj.animation_data.action = bpy.data.actions.new(name)
    for pb in obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
    wm = mx.q_to_matrix(wrot)
    for f in range(n):
        pose = {nm: _mat4(wm[f, i], wpos[f, i]) @ rest_inv[nm] for i, nm in enumerate(skel.names)}
        for i, nm in enumerate(skel.names):
            p = skel.parents[i]
            if p < 0:
                basis = rest[nm].inverted() @ pose[nm]
            else:
                pn = skel.names[p]
                basis = (rest[pn].inverted() @ rest[nm]).inverted() @ (pose[pn].inverted() @ pose[nm])
            pb = obj.pose.bones[nm]
            pb.matrix_basis = basis
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if p < 0 or (pos is not None and np.abs(pos[:, i]).max() > 1e-6):
                pb.keyframe_insert("location", frame=f)
    return obj


def export_fbx(skel: Skeleton, path, rot=None, pos=None, fps: float = 30.0, name: str | None = None):
    """골격(과 애니메이션)을 FBX 로 쓴다."""
    import bpy

    obj, rest = build_armature(skel, name)
    if rot is not None:
        add_animation(obj, rest, skel, rot, pos, fps, name or "anim")
    obj.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=str(path),
        use_selection=True,
        object_types={"ARMATURE"},
        add_leaf_bones=False,
        bake_anim=rot is not None,
        bake_anim_use_all_bones=True,
        bake_anim_use_nla_strips=False,
        bake_anim_use_all_actions=False,
        bake_anim_simplify_factor=0.0,
        axis_forward="-Z",
        axis_up="Y",
    )
    return str(path)


def read_back(path) -> dict:
    """내보낸 FBX 를 다시 읽어 뼈 이름·부모·길이와 프레임 범위를 돌려준다(확인용)."""
    import bpy

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(path))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    bones = {b.name: {"parent": b.parent.name if b.parent else None, "length": round(b.length, 4)} for b in arm.data.bones}
    acts = [(a.name, tuple(round(x, 2) for x in a.frame_range)) for a in bpy.data.actions]
    return {"bones": bones, "actions": acts}
