"""2D 판 장면 JSON 을 모자이크 자료(src/shared/Sprites/*.luau)로 PNG 로 그린다. 게임 화면의 어림 그림이다.

실행 (저장소 뿌리에서):
    asset-studio/.venv/bin/python games/demon-board/art/render_board.py <장면.json 또는 폴더> ... [-o 출력폴더] [--scale 3]
출력 폴더의 기본값은 games/demon-board/docs/preview. 파일 이름은 <name>.png.

장면 형식은 tools/BOARD_SCENE_FORMAT.md 다: "unit": "px" 이고 x, y, margin 이 픽셀, 글자 size 는 글자 높이(픽셀), frame 은 0부터.
load_scene() 이 픽셀을 칸으로 나눠 아래의 칸 단위 모양으로 바꾼다. "unit" 이 없는 파일(art/scenes_draft/)은 처음부터 칸 단위다:
    { "name": "board_draft", "cols": 16, "rows": 9, "cell": 16,
      "bg": [r,g,b] 또는 "TileGround1"(그 그림으로 판을 깐다. 선택),
      "margin": [왼, 위, 오른, 아래] (칸 단위. 판 바깥에 글자·초상을 둘 자리. 선택),
      "rects":  [ { "x": 0, "y": 0, "w": 16, "h": 9, "color": [r,g,b], "alpha": 1, "after": 0 }, ... ]  (after = layers 를 몇 개 그린 뒤에 그리는가),
      "layers": [ { "sprite": "TowerArrow1", "x": 3, "y": 4, "frame": 0, "flip": false, "scale": 1 }, ... ],
      "texts":  [ { "text": "골드 120", "x": 0, "y": -1, "color": [r,g,b], "size": 12, "align": "center" }, ... ] }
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


def _num(v, default=0.0):
    try:
        return float(v)
    except (TypeError, ValueError):
        return default


def load_scene(path: str) -> dict:
    """장면을 읽어 칸 단위로 맞춘다. 모르는 키는 그냥 둔다. 빠진 값은 기본값을 쓴다. 모양이 틀린 줄은 버리고 sc["warnings"] 에 적는다."""
    sc = json.load(open(path, encoding="utf-8"))
    sc.setdefault("name", os.path.splitext(os.path.basename(path))[0])
    sc["cell"] = int(_num(sc.get("cell"), 16)) or 16
    warn = sc.setdefault("warnings", [])
    px = sc.get("unit") == "px"
    c = float(sc["cell"]) if px else 1.0
    m = list(sc.get("margin") or [0, 0, 0, 0])
    sc["margin"] = [_num(v) / c for v in (m + [0, 0, 0, 0])[:4]]
    for key, need in (("layers", ("sprite",)), ("texts", ("text",)), ("rects", ("w", "h"))):
        good = []
        for i, it in enumerate(sc.get(key) or []):
            if not isinstance(it, dict) or any(k not in it for k in need):
                warn.append(f"{key}[{i}] 를 버렸다(모양이 틀리다)")
                continue
            it["x"], it["y"] = _num(it.get("x")) / c, _num(it.get("y")) / c
            if key == "rects":
                it["w"], it["h"] = _num(it["w"]) / c, _num(it["h"]) / c
            if key == "texts":
                it["px"] = px
            good.append(it)
        sc[key] = good
    return sc


def _text_width(text, size):
    path = korean_font()
    if path:
        return ImageFont.truetype(path, size).getlength(text)
    return sum(7 if ord(ch) < 128 else 11 for ch in text)


def render_scene(sc: dict, scale: int = 3):
    """장면 한 장을 그린다. 차례: rects 와 layers 를 after 에 맞춰 섞어 그리고, texts 는 맨 위."""
    cell = sc["cell"] * scale
    ml, mt, mr, mb = sc.get("margin", [0, 0, 0, 0])
    W, H = int(round((sc["cols"] + ml + mr) * cell)), int(round((sc["rows"] + mt + mb) * cell))
    img = Image.new("RGBA", (W, H), BG + (255,))
    ox, oy = int(round(ml * cell)), int(round(mt * cell))
    bg = sc.get("bg")
    if isinstance(bg, str) and sprite(bg):
        tile = mz.render(sprite(bg), scale)
        for cy in range(sc["rows"]):
            for cx in range(sc["cols"]):
                img.alpha_composite(tile, (ox + cx * cell, oy + cy * cell))
    elif isinstance(bg, (list, tuple)):
        ImageDraw.Draw(img).rectangle((ox, oy, ox + sc["cols"] * cell - 1, oy + sc["rows"] * cell - 1), fill=tuple(bg) + (255,))

    def draw_rect(r):
        x0, y0 = ox + int(round(r["x"] * cell)), oy + int(round(r["y"] * cell))
        w, h = int(round(r["w"] * cell)), int(round(r["h"] * cell))
        x1, y1 = min(W, x0 + w), min(H, y0 + h)
        x0, y0 = max(0, x0), max(0, y0)
        if x1 <= x0 or y1 <= y0:
            return
        col = tuple(int(_num(v)) for v in (list(r.get("color") or [0, 0, 0]) + [0, 0, 0])[:3])
        alpha = int(round(255 * min(1.0, max(0.0, _num(r.get("alpha"), 1.0)))))
        img.alpha_composite(Image.new("RGBA", (x1 - x0, y1 - y0), col + (alpha,)), (x0, y0))

    def draw_layer(it):
        sp = sprite(str(it["sprite"]))
        if sp is None:
            missing.append(str(it["sprite"]))
            return
        k = max(1, int(round(scale * _num(it.get("scale"), 1))))
        im = mz.render(sp, k, int(_num(it.get("frame"), 0)))  # 프레임 번호가 넘치면 돌아간다
        if it.get("flip"):
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        if _num(it.get("alpha"), 1) < 1:
            im.putalpha(im.getchannel("A").point(lambda v: int(v * _num(it.get("alpha"), 1))))
        x, y = ox + int(round(it["x"] * cell)), oy + int(round(it["y"] * cell))
        if x < W and y < H and x + im.width > 0 and y + im.height > 0:  # 그림 밖으로 나간 부분은 잘린다
            layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            layer.paste(im, (x, y))
            img.alpha_composite(layer)

    missing = []
    layers = sc.get("layers", [])
    rects = sorted(enumerate(sc.get("rects", [])), key=lambda p: (min(len(layers), max(0, int(_num(p[1].get("after"), 0)))), p[0]))
    ri = 0
    for i in range(len(layers) + 1):
        while ri < len(rects) and min(len(layers), max(0, int(_num(rects[ri][1].get("after"), 0)))) <= i:
            draw_rect(rects[ri][1])
            ri += 1
        if i < len(layers):
            draw_layer(layers[i])
    d = ImageDraw.Draw(img)
    for t in sc.get("texts", []):
        size = max(6, int(_num(t.get("size"), 10) * scale) if t.get("px") else int(_num(t.get("size"), 12) * scale / 1.5))
        text = str(t["text"])
        x = ox + int(round(t["x"] * cell))
        if t.get("align") == "center":
            x -= int(_text_width(text, size) / 2)
        elif t.get("align") == "right":
            x -= int(_text_width(text, size))
        col = tuple(int(_num(v, 255)) for v in (list(t.get("color") or [243, 233, 207]) + [255, 255, 255])[:3])
        draw_text(d, (x, oy + int(round(t["y"] * cell))), text, col, size)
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
        if "cols" not in sc or "rows" not in sc:
            print(f"  {os.path.basename(f)}: 판 장면이 아니다(cols 가 없다). 건너뛴다")
            continue
        img, missing = render_scene(sc, a.scale)
        out = os.path.join(a.out, sc["name"] + ".png")
        img.quantize(64, dither=Image.Dither.NONE).save(out, optimize=True)
        print(f"  {sc['name']}: 그림 {len(sc['layers'])}개, 글자 {len(sc['texts'])}개 -> {out} ({os.path.getsize(out) // 1024} KB)" + (f"  [경고] 없는 그림 {missing}" if missing else "") + (f"  [경고] {sc['warnings']}" if sc.get("warnings") else ""))
    print("글꼴:", korean_font() or "한글 글꼴 없음(상자로 그림)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
