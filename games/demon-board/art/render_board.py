"""2D 판 장면 JSON 을 모자이크 자료(src/shared/Sprites/*.luau)로 PNG 로 그린다. 게임 화면의 어림 그림이다.

실행 (저장소 뿌리에서):
    asset-studio/.venv/bin/python games/demon-board/art/render_board.py <장면.json 또는 폴더> ... [-o 출력폴더] [--scale 3]
출력 폴더의 기본값은 games/demon-board/docs/preview. 파일 이름은 <name>.png.

장면 형식은 tools/BOARD_SCENE_FORMAT.md 다: "unit": "px" 이고 x, y, margin 이 픽셀, 글자 size 는 글자 높이(픽셀), frame 은 0부터.
load_scene() 이 픽셀을 칸으로 나눠 아래의 칸 단위 모양으로 바꾼다. "unit" 이 없는 파일(art/scenes_draft/)은 처음부터 칸 단위다:
    { "name": "board_draft", "cols": 16, "rows": 9, "cell": 16,
      "bg": [r,g,b] 또는 "TileGround1"(그 그림으로 판을 깐다. 선택),
      "margin": [왼, 위, 오른, 아래] (칸 단위. 판 바깥에 글자·초상을 둘 자리. 선택),
      "layers": [ { "sprite": "TowerArrow1", "x": 3, "y": 4, "frame": 0, "flip": false, "scale": 1 }, ... ],
      "texts":  [ { "text": "골드 120", "x": 0, "y": -1, "color": [r,g,b], "size": 12 }, ... ] }
    x, y 는 칸 단위(소수 가능), 판의 왼쪽 위가 (0,0), y 는 아래로. 그림의 왼쪽 위를 그 자리에 놓는다.
    layers 는 적힌 순서대로 그린다(뒤의 것이 위).
글자: 시스템의 한글 글꼴을 fc-list 로 찾아 쓴다. 없으면 한글 자리에 상자를 그리고 영문·숫자만 쓴다. 글꼴 파일은 저장소에 없다.
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
ROOT = os.path.dirname(os.path.dirname(GAME))
sys.path.insert(0, os.path.join(ROOT, "asset-studio", "image"))
import mosaic as mz  # noqa: E402

SPRITES = os.path.join(GAME, "src", "shared", "Sprites")
BG = (18, 12, 28)
_cache: dict = {}
_font_path = None


def sprite(name: str):
    if name not in _cache:
        p = os.path.join(SPRITES, name + ".luau")
        _cache[name] = mz.load(p) if os.path.exists(p) else None
    return _cache[name]


def korean_font():
    """한글이 되는 시스템 글꼴의 경로. 없으면 None."""
    global _font_path
    if _font_path is None:
        _font_path = ""
        try:
            out = subprocess.run(["fc-list", ":lang=ko", "file"], capture_output=True, text=True, timeout=10).stdout
            files = [ln.split(":")[0].strip() for ln in out.splitlines() if ln.strip()]
            pref = [f for f in files if "unifont" not in f.lower()] or files
            _font_path = pref[0] if pref else ""
        except Exception:
            _font_path = ""
    return _font_path or None


def draw_text(d: ImageDraw.ImageDraw, xy, text, color, size):
    path = korean_font()
    if path:
        d.text(xy, text, fill=tuple(color), font=ImageFont.truetype(path, size), stroke_width=max(1, size // 10), stroke_fill=BG)  # 어두운 테: 판 위에서도 읽힌다
        return
    font = ImageFont.load_default()
    x, y = xy
    for ch in text:  # 한글 글꼴이 없다: 한글 자리에 상자
        if ord(ch) < 128:
            d.text((x, y), ch, fill=tuple(color), font=font)
            x += 7
        else:
            d.rectangle((x, y + 1, x + 8, y + 10), outline=tuple(color))
            x += 11


def load_scene(path: str) -> dict:
    sc = json.load(open(path, encoding="utf-8"))
    sc.setdefault("name", os.path.splitext(os.path.basename(path))[0])
    sc.setdefault("cell", 16)
    sc.setdefault("layers", [])
    sc.setdefault("texts", [])
    if sc.get("unit") == "px":  # 픽셀 -> 칸
        c = float(sc["cell"])
        sc["margin"] = [m / c for m in sc.get("margin", [0, 0, 0, 0])]
        for it in sc["layers"] + sc["texts"]:
            it["x"], it["y"] = it["x"] / c, it["y"] / c
        for t in sc["texts"]:
            t["px"] = True
    return sc


def render_scene(sc: dict, scale: int = 3):
    cell = sc["cell"] * scale
    ml, mt, mr, mb = sc.get("margin", [0, 0, 0, 0])
    W, H = int((sc["cols"] + ml + mr) * cell), int((sc["rows"] + mt + mb) * cell)
    img = Image.new("RGBA", (W, H), BG + (255,))
    ox, oy = int(ml * cell), int(mt * cell)
    bg = sc.get("bg")
    if isinstance(bg, str) and sprite(bg):
        tile = mz.render(sprite(bg), scale)
        for cy in range(sc["rows"]):
            for cx in range(sc["cols"]):
                img.alpha_composite(tile, (ox + cx * cell, oy + cy * cell))
    elif isinstance(bg, (list, tuple)):
        ImageDraw.Draw(img).rectangle((ox, oy, ox + sc["cols"] * cell - 1, oy + sc["rows"] * cell - 1), fill=tuple(bg) + (255,))
    missing = []
    for it in sc["layers"]:
        sp = sprite(it["sprite"])
        if sp is None:
            missing.append(it["sprite"])
            continue
        k = max(1, int(round(scale * it.get("scale", 1))))
        im = mz.render(sp, k, int(it.get("frame", 0)))
        if it.get("flip"):
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        if it.get("alpha", 1) < 1:
            im.putalpha(im.getchannel("A").point(lambda v: int(v * it["alpha"])))
        img.alpha_composite(im, (ox + int(round(it["x"] * cell)), oy + int(round(it["y"] * cell))))
    d = ImageDraw.Draw(img)
    for t in sc["texts"]:
        draw_text(d, (ox + int(t["x"] * cell), oy + int(t["y"] * cell)), str(t["text"]), t.get("color", [243, 233, 207]),
                  int(t.get("size", 12) * scale) if t.get("px") else int(t.get("size", 12) * scale / 1.5))
    return img.convert("RGB"), sorted(set(missing))


def main(argv=None):
    ap = argparse.ArgumentParser(description="판 장면 JSON 을 그린다")
    ap.add_argument("inputs", nargs="+")
    ap.add_argument("-o", "--out", default=os.path.join(GAME, "docs", "preview"))
    ap.add_argument("--scale", type=int, default=3)
    a = ap.parse_args(argv)
    files = []
    for i in a.inputs:
        files += sorted(glob.glob(os.path.join(i, "*.json"))) if os.path.isdir(i) else [i]
    os.makedirs(a.out, exist_ok=True)
    for f in files:
        sc = load_scene(f)
        if "cols" not in sc:
            print(f"  {os.path.basename(f)}: 판 장면이 아니다(cols 가 없다). 건너뛴다")
            continue
        img, missing = render_scene(sc, a.scale)
        out = os.path.join(a.out, sc["name"] + ".png")
        img.quantize(64, dither=Image.Dither.NONE).save(out, optimize=True)
        print(f"  {sc['name']}: 그림 {len(sc['layers'])}개, 글자 {len(sc['texts'])}개 -> {out} ({os.path.getsize(out) // 1024} KB)" + (f"  [경고] 없는 그림 {missing}" if missing else ""))
    print("글꼴:", korean_font() or "한글 글꼴 없음(상자로 그림)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
