"""움찔하는 초상 한 장. 이미 만든 초상 시트를 넣어 같은 인물로 그리게 한다(편집 API)."""
import io, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "asset-studio", "image"))
import imagegen as ig
from PIL import Image

PROMPT = ("The attached image is a pixel art sprite sheet with four face portraits of one Demon King. "
          "Draw ONE new portrait of exactly this same Demon King in exactly the same pixel art style, pixel size, colors and framing "
          "(crimson skin, two large gold horns curving upward and inward, spiked gold crown, gold eyes, high dark violet cape collar with a gold clasp). "
          "New expression: flinch - startled and stung, head jerked back and tilted, one eye squeezed shut, the other eye wide open, teeth gritted, "
          "and a small white impact spark star next to his cheek. "
          "A single bust portrait centered with empty transparent margin all around. Large chunky square pixels, thick near-black violet outline, "
          "flat colors, hard edges, no anti-aliasing, no text, no frame, no background.")
c = ig.ImageClient()
src = ig.shrink_reference(os.path.join(HERE, "out", "sheets", "portraits.png"), 1024)
r = c.edit(PROMPT, [src], "sunburst", size="1024x1024", quality="low", background="transparent", output_format="png")
r.save(os.path.join(HERE, "out", "sheets", "flinch"))
im = Image.open(io.BytesIO(r.images[0])).convert("RGBA")
bg = Image.new("RGBA", im.size, (90, 90, 100, 255)); bg.alpha_composite(im)
bg.convert("RGB").resize((512, 512)).save(os.path.join(HERE, "out", "sheets", "flinch_view.jpg"), quality=85)
print("ok")
