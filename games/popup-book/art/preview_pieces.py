"""조각 모아 보기 그림. 조각마다 한 칸씩 그려 주제별로 한 장에 모은다.

실행 (저장소 뿌리에서):
    PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/popup-book/art/preview_pieces.py [조각 이름 ...]
결과: games/popup-book/docs/preview/pieces_<주제>.jpg  (이름을 주면 art/out/pieces_pick.jpg 한 장만)
"""

from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pieces as P  # noqa: E402
from mesh import preview  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402
from render_scene import save_jpg  # noqa: E402

GROUPS = {
    "common_forest": ["PullTab", "TurnTab", "FlapLid", "StringHandle", "StickerStar", "PaperPlane", "Signpost", "PineS", "PineL", "RoundTree", "Bush", "Rock", "Flower", "LogBridge", "Gate", "GateDoor", "Key"],
    "windmill": ["Hill", "WindmillBody", "WindmillBlades", "Cloud", "CloudBridge", "Sheep", "Fence", "DayNightWheel", "Sun", "Moon"],
    "sea_castle": ["WaveStrip", "Lighthouse", "Boat", "Seagull", "RockIsland", "Pier", "CastleWall", "CastleTower", "CastleGate", "Drawbridge", "Lantern", "HangingStar", "WindowFlap", "Banner", "CrenelStep"],
    "dragon_env": ["DragonHead", "DragonNeck", "DragonBody", "DragonWing", "DragonTail", "DragonTab", "SlamShadow", "PageSheet", "BookCover", "Desk", "DeskLamp"],
}
VIEW = (203.0, 16.0, False)  # +Z 쪽(앞)에서 살짝 옆·위로


def tile(name, res=250):
    kit = P.build(name)
    flat = kit.bounds()[1][1] - kit.bounds()[0][1] < 2.5
    view = (203.0, 38.0, False) if flat else VIEW
    img = preview.render_tiles(kit, views=[view], res=res, samples=14)[0]
    lo, hi = kit.bounds()
    d = ImageDraw.Draw(img)
    s = hi - lo
    d.rectangle((0, 0, res, 13), fill=(255, 255, 255))
    d.text((3, 1), f"{name}  {s[0]:.0f}x{s[1]:.0f}x{s[2]:.0f}  {len(kit.parts)}p", fill=(20, 20, 20))
    return img


def sheet(names, cols=6):
    tiles = [tile(n) for n in names]
    rows = [tiles[i : i + cols] for i in range(0, len(tiles), cols)]
    return preview.sheet(rows)


def main(argv):
    if argv:
        out = os.path.join(P.HERE, "out", "pieces_pick.jpg")
        save_jpg(sheet(argv, cols=min(len(argv), 5)), out, long_side=1600)
        print(out)
        return
    for g, names in GROUPS.items():
        out = os.path.join(P.GAME, "docs", "preview", f"pieces_{g}.jpg")
        n = save_jpg(sheet(names), out, long_side=1536)
        print(out, n // 1024, "KB")


if __name__ == "__main__":
    main(sys.argv[1:])
