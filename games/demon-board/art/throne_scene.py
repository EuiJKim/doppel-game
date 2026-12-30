"""왕좌의 방 장면 한 장: 조각을 배치해 그린다. 게임 쪽이 방을 짤 때의 배치 예이기도 하다.

실행 (저장소 뿌리에서): PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/demon-board/art/throne_scene.py
출력: docs/preview/throne_room.jpg, art/scenes_draft/throne_room.json (조각 이름과 자리)
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import demon as D  # noqa: E402
import pieces as P  # noqa: E402
from mesh.parts import Kit  # noqa: E402
from render3d import render_kit, save_jpg  # noqa: E402

# (조각, 자리 x y z, y 축 회전 도)
LAYOUT = [("ThroneRoomFloor", (0, 0, 0), 0), ("Throne", (0, 1, 21), 0)]
for z in (-18, 2, 22):
    for s in (-1, 1):
        LAYOUT.append(("ThronePillar", (s * 30, 1, z), 0))
        LAYOUT.append(("Banner", (s * 30, 9, z - 3.4), 0))
for s in (-1, 1):
    LAYOUT.append(("Brazier", (s * 12, 1, 12), 0))
    LAYOUT.append(("Brazier", (s * 18, 1, -8), 0))
LAYOUT.append(("BoardFrame", (0, 3, -24), 0))
LAYOUT.append(("Balcony", (0, -4, -44), 0))
DEMON_AT = (0, 1, 9)
CAMERA = {"pos": [0, 15, -66], "look": [0, 13, 6], "fov": 44}


def main():
    k = Kit("throne_room")
    for name, pos, yaw in LAYOUT:
        k.add(P.build(name), pos, (0, yaw, 0))
    sk = D.skeleton()
    clip = D.declare(sk)
    f = clip.frame_of(0.95)
    k.parts += D.posed_kit(sk, clip.rot[f], clip.pos[f], DEMON_AT).parts
    img = render_kit(k, CAMERA, size=(1280, 720), samples=32, sun=(60, 200), energy=2.6, ambient=0.5)
    out = os.path.join(P.GAME, "docs", "preview", "throne_room.jpg")
    print(out, save_jpg(img, out) // 1024, "KB", "파트", len(k.parts))
    scene = {"name": "throne_room", "note": "조각 배치 예. demon 은 DemonRig 의 원점 자리(Declare 0.95초 자세로 그렸다)",
             "items": [{"piece": n, "pos": list(p), "yaw": y} for n, p, y in LAYOUT], "demon": list(DEMON_AT), "camera": CAMERA}
    with open(os.path.join(P.HERE, "scenes_draft", "throne_room.json"), "w", encoding="utf-8") as fh:
        json.dump(scene, fh, ensure_ascii=False, indent=1)
        fh.write("\n")


if __name__ == "__main__":
    main()
