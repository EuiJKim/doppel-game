"""생성한 시트(art/out/sheets, git 에 안 들어감)를 반 크기·64색 PNG 로 줄여 art/sheets_src 에 둔다.
build_sprites.py 는 sheets_src 만 읽는다. 그래서 저장소만으로 모자이크를 다시 만들 수 있다."""
import os, sys
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
src, dst = os.path.join(HERE, "out", "sheets"), os.path.join(HERE, "sheets_src")
os.makedirs(dst, exist_ok=True)
for f in sorted(os.listdir(src)):
    if not f.endswith(".png"):
        continue
    if sys.argv[1:] and f[:-4] not in sys.argv[1:]:
        continue
    im = Image.open(os.path.join(src, f)).convert("RGBA")
    im = im.resize((im.width // 2, im.height // 2), Image.BOX)
    a = np.asarray(im)
    alpha = np.where(a[..., 3] >= 128, 255, 0).astype(np.uint8)
    q = Image.fromarray(a[..., :3], "RGB").quantize(colors=63, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    idx = np.asarray(q).copy()
    idx[alpha == 0] = 63
    out = Image.fromarray(idx, "P")
    out.putpalette(q.getpalette()[: 63 * 3] + [0, 0, 0])
    out.save(os.path.join(dst, f), optimize=True, transparency=63)
    print(f, os.path.getsize(os.path.join(dst, f)) // 1024, "KB")
