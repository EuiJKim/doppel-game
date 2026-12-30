"""콘셉트 그림 2장과 상점용 그림 2장(썸네일, 아이콘). 게임에 실제로 있는 것만 그리게, 게임 자료로 그린 미리보기를 참조로 넣는다.

실행 (저장소 뿌리에서): asset-studio/.venv/bin/python games/demon-board/art/gen_store.py [이름 ...]
먼저 있어야 하는 것: docs/preview/board_declare_draft.png, docs/preview/throne_room.jpg, art/sheets_src/portraits.png
출력: docs/concept/demon.jpg, docs/concept/throne.jpg, art/store/thumbnail.jpg(1920×1080), art/store/icon.png(512×512). 원본은 art/out/store/.
호출 4회(sunburst, medium). 같은 요청은 캐시에서 나온다.
"""
import io
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "asset-studio", "image"))
import imagegen as ig  # noqa: E402
from PIL import Image  # noqa: E402

kit = json.load(open(os.path.join(HERE, "kits", "demon-kit.json"), encoding="utf-8"))
STYLE = kit["style_text"] + "\n" + kit["palette_text"] + "\n"
NOTEXT = " Crisp hard pixel edges, no anti-aliasing, no blur. No text, no letters, no numbers, no logo, no user interface, no watermark."
BOARD = os.path.join(GAME, "docs", "preview", "board_declare_draft.png")
ROOM = os.path.join(GAME, "docs", "preview", "throne_room.jpg")
FACES = os.path.join(HERE, "sheets_src", "portraits.png")
KING = ("the Demon King (crimson skin, two large gold horns curving upward and inward, a spiked gold crown with a dark gem, glowing gold eyes, "
        "a high dark violet cape collar with a gold clasp)")

JOBS = {
    "demon": dict(
        refs=[FACES], size="1024x1024",
        prompt="Image 1 is a sprite sheet with four face portraits of one character. Draw a large detailed pixel art character portrait of exactly this character: "
        + KING + ". Bust view from the chest up, facing the viewer, chin slightly raised with a confident mocking smirk, one clawed hand raised beside his face. "
        "Plain dark violet background with a faint ember glow behind him.\n" + STYLE + NOTEXT,
        out=("docs/concept/demon.jpg", (640, 640))),
    "throne": dict(
        refs=[ROOM, FACES], size="1536x1024",
        prompt="Image 1 is a blocky 3D render of a throne room. Image 2 shows the face of the character who rules it. Repaint image 1 as a moody pixel art scene "
        "with the same layout and the same objects only: dark violet stone floor with a crimson carpet edged in gold, rows of dark violet pillars with gold bands, "
        "crimson banners with a gold horned-skull emblem, iron braziers with ember fire, a tall spiked throne, and in front of the throne " + KING +
        " as a huge blocky figure pointing forward with his right arm. In the foreground a large rectangular game board frame with gold trim lies between the viewer and the throne.\n"
        + STYLE + NOTEXT,
        out=("docs/concept/throne.jpg", (768, 512))),
    "thumbnail": dict(
        refs=[BOARD, FACES], size="1536x1024",
        prompt="Image 1 is a screenshot of a 2D pixel art wall defense game board seen flat from above: gray stone wall blocks forming a maze on dark violet floor tiles, "
        "small teal and cream towers, a crimson horned demon gate on the left edge, a teal and cream castle on the right edge. Image 2 shows the face of the game's villain.\n"
        "Paint a dramatic wide pixel art key illustration for this game using only these things. The board from image 1 fills the lower two thirds, tilted slightly toward the viewer, "
        "with the same gray wall maze, the same small teal towers, the gate and the castle. Above the board floats one giant glowing red slit-pupil demon eye that sweeps a wide red "
        "searchlight beam across the board. Three of the towers caught in the beam have a red crosshair target mark on top of them. In the top right corner looms the huge face of "
        + KING + ", smirking down at the board. A short column of small crimson horned demon soldiers waits at the gate. Strong contrast: red light on the scanned towers, "
        "teal glow from the castle. Keep the important things away from the outer edges.\n" + STYLE + NOTEXT,
        out=("art/store/thumbnail.jpg", (1920, 1080))),
    "icon": dict(
        refs=[FACES, BOARD], size="1024x1024",
        prompt="Image 1 shows the face of a pixel art villain. Image 2 is a screenshot of his game. Draw a square pixel art game icon: the big face of " + KING +
        " smirking, filling the upper two thirds, looking down over a small piece of the game board at the bottom: a few gray stone wall blocks and one small teal and cream arrow tower "
        "with a red crosshair target mark on it. Dark violet background with an ember glow behind the head. Very simple and bold so it reads at tiny size, "
        "thick near-black violet outlines, at most 12 colors.\n" + STYLE + NOTEXT,
        out=("art/store/icon.png", (512, 512))),
}


def cover(im, size):
    """가운데를 잘라 크기를 맞춘다."""
    w, h = im.size
    k = max(size[0] / w, size[1] / h)
    im = im.resize((round(w * k), round(h * k)), Image.NEAREST if k >= 2 else Image.LANCZOS)
    x, y = (im.width - size[0]) // 2, (im.height - size[1]) // 2
    return im.crop((x, y, x + size[0], y + size[1]))


def run(name):
    j = JOBS[name]
    c = ig.ImageClient()
    refs = [ig.shrink_reference(p, 1024, flatten=(42, 27, 61)) for p in j["refs"]]
    r = c.edit(j["prompt"], refs, "sunburst", size=j["size"], quality="medium", output_format="png")
    r.save(os.path.join(HERE, "out", "store", name))
    im = cover(Image.open(io.BytesIO(r.images[0])).convert("RGB"), j["out"][1])
    path = os.path.join(GAME, j["out"][0])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if path.endswith(".png"):
        im.quantize(64, dither=Image.Dither.NONE).save(path, optimize=True)
    else:
        im.save(path, quality=86)
    return f"{name}: {path} ({os.path.getsize(path) // 1024} KB)"


if __name__ == "__main__":
    names = sys.argv[1:] or list(JOBS)
    with ThreadPoolExecutor(4) as ex:
        for line in ex.map(run, names):
            print(line)
