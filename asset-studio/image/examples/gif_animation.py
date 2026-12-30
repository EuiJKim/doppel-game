#!/usr/bin/env python3
"""API 가 직접 GIF 를 만들게 한다(output_format=gif). 호출 1회.

글만으로:        python gif_animation.py --prompt "A spinning gold coin, looping" --out ../out/gif/coin
기존 그림을 움직임: python gif_animation.py --image hero.png --prompt "Animate this character waving, looping" --out ../out/gif/wave
그 뒤 프레임을 꺼내 아틀라스로 묶는다(--atlas).
"""
import argparse
import io
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import imagegen as ig  # noqa: E402
import post  # noqa: E402


def gif_frames(data: bytes) -> list:
    g = Image.open(io.BytesIO(data))
    frames = []
    for i in range(g.n_frames):
        g.seek(i)
        frames.append(g.convert("RGBA").copy())
    return frames


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--prompt", required=True)
    ap.add_argument("--image", default=None, help="있으면 이 그림을 움직이게 한다(edits)")
    ap.add_argument("--model", default="flare")
    ap.add_argument("--size", default="816x816")
    ap.add_argument("--frames", type=int, default=6, help="2~16")
    ap.add_argument("--duration", type=int, default=100, help="프레임당 ms")
    ap.add_argument("--transparent", action="store_true")
    ap.add_argument("--atlas", action="store_true", help="프레임을 잘라 아틀라스 PNG + JSON 도 만든다")
    ap.add_argument("--cell", type=int, default=128)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    c = ig.ImageClient()
    kw = dict(size=a.size, quality="low", output_format="gif", frame_count=a.frames, frame_duration_ms=a.duration,
              background="transparent" if a.transparent else None)
    r = c.edit(a.prompt, [a.image], a.model, **kw) if a.image else c.generate(a.prompt, a.model, **kw)
    path = r.save(a.out)[0]
    print(path, json.dumps(r.usage))
    if a.atlas:
        frames = gif_frames(r.images[0])
        if not a.transparent:
            frames = [post.chroma_key(f) for f in frames]  # 단색 배경이면 투명으로
        frames = post.align_frames(frames, a.cell, "center")
        atlas, coords = post.pack_atlas(frames)
        out = Path(a.out)
        atlas.save(out.with_name(out.name + "_atlas.png"))
        out.with_name(out.name + "_atlas.json").write_text(json.dumps(coords, indent=2), encoding="utf-8")
        print(out.with_name(out.name + "_atlas.png"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
