"""기준 그림(앵커) 한 장. 키트의 참조가 된다. 실행: asset-studio/.venv/bin/python games/demon-board/art/gen_anchor.py"""
import json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "asset-studio", "image"))
import imagegen as ig
from PIL import Image
import io

kit = json.load(open(os.path.join(HERE, "kits", "demon-kit.json"), encoding="utf-8"))
PROMPT = (
    "Pixel art mockup of a 2D tower defense game board, seen flat from directly above like a board game.\n"
    + kit["style_text"] + "\n" + kit["palette_text"] + "\n"
    "The board is a grid of dark violet stone floor tiles, 24 columns by 14 rows. On the far left edge stands a crimson and gold demon gate with horns. "
    "On the far right edge stands a teal and cream castle with a mint banner. Between them the players have built a maze of gray stone wall blocks "
    "and four kinds of small towers in teal and cream: an arrow tower, a cannon tower, a magic crystal tower and a tall sniper tower. "
    "A column of small crimson and gold demon soldiers walks through the maze from the gate toward the castle. "
    "Every tile and sprite is a chunky 16x16 pixel sprite with a thick near-black violet outline. Crisp hard pixel edges, no anti-aliasing, no gradients, no blur. "
    "No text, no letters, no numbers, no user interface.")
c = ig.ImageClient()
r = c.generate(PROMPT, "sunburst", size="1536x1024", quality="medium", output_format="png")
os.makedirs(os.path.join(HERE, "out", "concept"), exist_ok=True)
r.save(os.path.join(HERE, "out", "concept", "board"))
im = Image.open(io.BytesIO(r.images[0])).convert("RGB")
im.resize((1024, 683), Image.LANCZOS).save(os.path.join(HERE, "kits", "anchor.jpg"), quality=88)
im.resize((768, 512), Image.LANCZOS).save(os.path.join(HERE, "..", "docs", "concept", "board.jpg"), quality=85)
print("ok", r.usage if hasattr(r, "usage") else "")
