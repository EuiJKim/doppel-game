"""시트(art/sheets_src)를 잘라 모자이크 Luau 모듈로 만든다. API 호출은 없다.

실행 (저장소 뿌리에서): asset-studio/.venv/bin/python games/demon-board/art/build_sprites.py
출력: src/shared/Sprites/<이름>.luau, art/sprites.json, docs/preview/sprites.png (8배), art/out/x16/<이름>.png (16배 확인용)

그림마다 한 줄의 주문(SPECS)과, 필요하면 칸 단위 손질(patches.py 의 PATCH)이 있다.
"""
from __future__ import annotations

import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
ROOT = os.path.dirname(os.path.dirname(GAME))
sys.path.insert(0, os.path.join(ROOT, "asset-studio", "image"))
sys.path.insert(0, HERE)
import mosaic as mz  # noqa: E402

KIT = json.load(open(os.path.join(HERE, "kits", "demon-kit.json"), encoding="utf-8"))
NAMES = [p[0] for p in KIT["palette"]]
PAL = [tuple(p[1:4]) for p in KIT["palette"]]
C = {n: i for i, n in enumerate(NAMES)}
LIMIT = {(16, 16): 60, (8, 8): 60, (24, 24): 120, (16, 32): 120, (48, 48): 300, (32, 16): 120, (32, 44): 200}
SHEETS = {"towers2": (3, 4, True), "enemies2": (5, 2, True), "structs": (3, 2, True), "structs2": (4, 1, True), "tiles": (2, 2, False),
          "effects": (3, 3, True), "rewards": (4, 2, True), "rewards2": (5, 1, True), "cards": (4, 1, True), "cardicons": (5, 3, True), "treeicons": (4, 3, True), "flinch": (1, 1, True), "icons": (3, 2, True), "portraits": (2, 2, True)}

FOE = [C[k] for k in ("ink", "crimson", "ember", "gold", "stone_dark", "stone", "crimson_dark")]  # 작은 적: 명암 단계를 뺀다
ENEMY = [C[k] for k in ("ink", "violet_deep", "crimson_dark", "crimson", "ember", "gold", "gold_pale", "stone_dark", "stone", "wood_dark", "white", "violet")]
OURS = [C[k] for k in ("ink", "violet_deep", "teal_dark", "teal", "mint", "cream", "parchment", "stone_dark", "stone", "wood_dark", "wood", "gold", "gold_pale", "magic", "white", "violet", "lavender")]
ALL = list(range(len(PAL)))

# name, sheet, cells(프레임마다 시트 칸 번호), w, h, 옵션
#   group: 같은 이름끼리 같은 배율로 줄인다.  pal: 쓸 수 있는 색.  anchor, margin, fps, tags, bias(잉크 표 배수)
SPECS = []


def add(name, sheet, cells, w=16, h=16, **kw):
    SPECS.append(dict(name=name, sheet=sheet, cells=cells, w=w, h=h, **kw))


for r, kind in enumerate(("Arrow", "Cannon", "Magic", "Sniper")):
    for c, lv in enumerate((1, 3, 5)):
        add(f"Tower{kind}{lv}", "towers2", [r * 3 + c], group=f"tower{kind}", anchor="bottom", strip=7, margin=1, pal=OURS, tags=["tower", kind.lower(), f"level{lv}"])
add("Wall", "structs", [2], pal=[C["ink"], C["stone_dark"], C["stone"], C["violet_deep"]], tags=["wall"])
add("WallBroken", "structs", [5], pal=[C["ink"], C["stone_dark"], C["stone"], C["violet_deep"]], anchor="bottom", tags=["wall"])
for c, kind in enumerate(("Grunt", "Armor", "Runner", "Shield", "Breaker")):
    add(f"Enemy{kind}", "enemies2", [c, 5 + c], group=f"enemy{kind}", anchor="bottom", strip=7, margin=1, pal=FOE[:6] if kind != "Armor" else FOE, fps=4, tags=["enemy", kind.lower()])
add("EnemyDemonKing", "structs2", [0, 1], 24, 24, group="king", anchor="bottom", strip=7, margin=1, pal=[C[k] for k in ("ink", "violet_deep", "crimson", "ember", "gold", "violet")], fps=4, tags=["enemy", "boss"])
for i, n in enumerate(("TileGround1", "TileGround2", "TileGround3")):
    add(n, "tiles", [i], pal=[C["violet_deep"], C["violet"], C["ink"], C["lavender"]], tile=True, tags=["tile"])
add("TilePath", "tiles", [3], pal=[C["navy"], C["slate"], C["ink"], C["crimson_dark"], C["crimson"]], tile=True, tags=["tile"])
add("Gate", "structs2", [2], 16, 32, anchor="bottom", strip=7, margin=1, pal=ENEMY, tags=["gate"])
add("Castle", "structs2", [3], 16, 32, anchor="bottom", strip=7, margin=1, pal=[C[k] for k in ("ink", "teal_dark", "teal", "mint", "cream", "wood_dark", "stone_dark", "stone")], tags=["castle"])
add("ShotArrow", "effects", [0], 8, 8, pal=[C["ink"], C["cream"], C["wood_dark"], C["wood"]], tags=["shot"])
add("ShotBall", "effects", [1], 8, 8, pal=[C["ink"], C["violet_deep"], C["stone_dark"], C["white"]], tags=["shot"])
add("ShotMagic", "effects", [2], 8, 8, pal=[C["ink"], C["violet"], C["magic"], C["white"], C["lavender"]], tags=["shot"])
add("ShotSnipe", "effects", [3], 8, 8, pal=[C["ink"], C["mint"], C["cream"], C["white"], C["teal"]], tags=["shot"])
add("Boom", "effects", [4, 5, 6], group="boom", pal=[C["ink"], C["gold"], C["gold_pale"], C["ember"], C["crimson"], C["stone_dark"]], fps=10, tags=["effect"])
add("Target", "effects", [7], pal=[C["ink"], C["crimson"], C["crimson_dark"]], tags=["effect"])
add("Eye", "effects", [8], pal=[C["ink"], C["crimson"], C["crimson_dark"], C["ember"], C["gold"]], tags=["effect"])
for i, n in enumerate(("IconGold", "IconHeart", "IconWave", "IconSell", "IconUpgrade", "IconReady")):
    add(n, "icons", [i], pal=ALL, tags=["icon"])
for i, n in enumerate(("DemonCalm", "DemonSmirk", "DemonAngry", "DemonDefeated")):
    add(n, "portraits", [i], 48, 48, group="portrait", anchor="bottom", pal=ENEMY + [C["cream"], C["lavender"]], tags=["portrait"])

# ---- 2판에서 더한 것: 보상 연출, 카드, 강화 나무, 부관, 움찔 초상
SHINE = [C[k] for k in ("ink", "gold", "gold_pale", "white", "wood")]
add("Coin", "rewards", [0, 1], 8, 8, group="coin", strip=7, margin=1, pal=SHINE, fps=6, tags=["reward"])
add("Spark", "rewards", [2, 3, 4], 8, 8, group="spark", strip=7, outline=False, pal=SHINE[1:4], fps=12, tags=["reward"])
add("Parry", "rewards", [5], strip=7, margin=1, pal=SHINE[:4], tags=["reward"])
add("Shard", "rewards", [6], strip=7, margin=1, pal=[C[k] for k in ("ink", "teal_dark", "teal", "mint", "white")], tags=["reward", "icon"])
add("Lightning", "rewards2", [0, 1], 16, 32, group="lightning", anchor="bottom", strip=7, margin=1, pal=[C[k] for k in ("ink", "gold", "gold_pale", "white", "ember")], fps=8, tags=["effect"])
add("PerfectStamp", "rewards2", [2], 32, 16, strip=7, margin=1, pal=[C[k] for k in ("ink", "teal_dark", "teal", "cream", "gold", "gold_pale")], tags=["reward"])
add("EnemyLieutenant", "rewards2", [3, 4], 24, 24, group="lieutenant", anchor="bottom", strip=7, margin=1, pal=[C[k] for k in ("ink", "crimson", "gold", "violet", "wood_dark", "crimson_dark", "violet_deep")], fps=4, tags=["enemy", "miniboss"])
CARD_PAL = {"Common": ("stone_dark", "stone"), "Rare": ("blue", "mint", "slate"), "Epic": ("magic", "lavender"), "Legend": ("gold", "gold_pale", "crimson")}
for i, (rar, cols) in enumerate(CARD_PAL.items()):
    add(f"Card{rar}", "cards", [i], 32, 44, anchor="bottom", strip=7, margin=1, pal=[C[k] for k in ("ink", "violet_deep", "navy") + cols], tags=["card", rar.lower()])
CARD_ICONS = ["split", "rapid", "pierce", "shrapnel", "bigshell", "fire", "ice", "chain", "curse", "crit", "range", "apbullet", "spikewall", "sturdywall", "blindfold"]
for i, t in enumerate(CARD_ICONS):
    add(f"CardIcon{i + 1:02d}", "cardicons", [i], strip=7, margin=1, pal=ALL, tags=["cardicon", t])
TREE_ICONS = ["startgold", "castlehp", "discount", "arrowdmg", "cannondmg", "magicdmg", "sniperdmg", "reroll", "shardbonus", "wallcost", "preptime", "parrybonus"]
for i, t in enumerate(TREE_ICONS):
    tp = {"sniperdmg": ("ink", "mint", "gold"), "parrybonus": ("ink", "gold", "gold_pale", "white"), "magicdmg": ("ink", "magic", "lavender", "gold")}.get(t)
    add(f"TreeIcon{i + 1:02d}", "treeicons", [i], strip=7, margin=1, pal=[C[k] for k in tp] if tp else ALL, tags=["treeicon", t])
add("DemonFlinch", "flinch", [0], 48, 48, anchor="bottom", margin=1, pal=ENEMY + [C["cream"]], tags=["portrait"])


def build(only=None):
    global SPECS
    from patches import PATCH  # 칸 단위 손질

    cells = {}
    for sheet, (cols, rows, auto) in SHEETS.items():
        if not os.path.exists(os.path.join(HERE, "sheets_src", sheet + ".png")):
            continue
        im = Image.open(os.path.join(HERE, "sheets_src", sheet + ".png")).convert("RGBA")
        cells[sheet] = mz.slice_sheet(im, cols, rows, auto=auto, min_gap=3, inset=0 if auto else 8)
    # 외곽선 벗기기(strip=깊이 화소): 줄인 뒤 1칸짜리 선을 다시 두른다
    stripped = {}
    for s in SPECS:
        if s.get("strip"):
            for i in s["cells"]:
                stripped[(s["sheet"], i)] = mz.strip_outline(cells[s["sheet"]][i], s["strip"])
    def cell_of(s, i):
        return stripped.get((s["sheet"], i), cells[s["sheet"]][i])
    groups = {}
    SPECS[:] = [s for s in SPECS if s["sheet"] in cells]
    for s in SPECS:
        if s.get("group"):
            groups.setdefault(s["group"], []).extend((s, cell_of(s, i)) for i in s["cells"])
    scale = {g: max(mz.cell_size([im], s["w"], s["h"], s.get("margin", 0)) for s, im in lst) for g, lst in groups.items()}
    sprites = []
    for s in SPECS:
        if only and s["name"] not in only:
            continue
        pal_idx = s.get("pal", ALL)
        sub = [PAL[i] for i in pal_idx]
        frames = []
        for i in s["cells"]:
            im = cell_of(s, i)
            if s.get("tile"):
                placed = im
            else:
                placed = mz.place(im, s["w"], s["h"], anchor=s.get("anchor", "center"), margin=s.get("margin", 0), cell=scale.get(s.get("group")))
            lab, _ = mz.to_grid(placed, s["w"], s["h"], palette=sub, bias={0: s.get("bias", 0.55 if s.get("strip") else 1.4)} if pal_idx[0] == 0 else None)
            lab = mz.despeckle(lab, keep=[k for k, gi in enumerate(pal_idx) if NAMES[gi] in ("gold", "gold_pale", "white", "mint", "crimson")])
            if s.get("strip") and s.get("outline", True):
                lab = mz.add_outline(lab, 0)
            glob = np.full_like(lab, -1)
            for k, gi in enumerate(pal_idx):
                glob[lab == k] = gi
            frames.append(glob)
        if s["name"] in PATCH:
            frames = PATCH[s["name"]](frames, C)
        tags = list(s.get("tags", []))
        if s["w"] == 32 and s["h"] == 44:  # 카드 틀: 그림 창과 글자 칸의 자리를 꼬리표에 적는다(가장 큰 사각형)
            for key, col in (("picture", C["violet_deep"]), ("text", C["navy"])):
                x, y, w, h = max(mz._greedy_mask(frames[0] == col), key=lambda r: r[2] * r[3])
                tags.append(f"{key}={x},{y},{w},{h}")
        sprites.append((s, mz.Sprite(s["name"], PAL, frames, s.get("fps"), tags)))
    return sprites


def contact(sprites, scale=8):
    """모아 보기: 원본 칸의 8배. 프레임은 옆으로 나란히. 아래에 이름과 사각형 수."""
    tiles = []
    for s, sp in sprites:
        n = len(sp.frames)
        im = Image.new("RGBA", (sp.w * scale * n + 4 * (n - 1), sp.h * scale), (0, 0, 0, 0))
        for f in range(n):
            im.alpha_composite(mz.render(sp, scale, f), (f * (sp.w * scale + 4), 0))
        tiles.append((s["name"], sp.rect_count(), im))
    pad, label, width = 10, 24, 1480
    x = y = pad
    rowh = 0
    pos = []
    for name, rc, im in tiles:
        wcell = max(im.width, 112)
        if x + wcell + pad > width:
            x, y, rowh = pad, y + rowh + label + pad, 0
        pos.append((x, y, name, rc, im))
        x += wcell + pad
        rowh = max(rowh, im.height)
    sheet = Image.new("RGBA", (width, y + rowh + label + pad), (58, 54, 74, 255))
    d = ImageDraw.Draw(sheet)
    for x, y, name, rc, im in pos:
        d.rectangle((x - 1, y - 1, x + im.width, y + im.height), outline=(84, 80, 104, 255))
        sheet.alpha_composite(im, (x, y))
        d.text((x, y + im.height + 2), name, fill=(243, 233, 207, 255))
        d.text((x, y + im.height + 12), f"{rc} rects", fill=(151, 148, 166, 255))
    return sheet.convert("RGB")


def main():
    only = set(sys.argv[1:])
    sprites = build(only)
    out = os.path.join(GAME, "src", "shared", "Sprites")
    x16 = os.path.join(HERE, "out", "x16")
    os.makedirs(x16, exist_ok=True)
    stats = []
    for s, sp in sprites:
        st = sp.write(os.path.join(out, s["name"] + ".luau"), source="games/demon-board/art/build_sprites.py")
        st["limit"] = LIMIT[(sp.w, sp.h)]
        st["colors"] = len(sp.compact().palette)
        stats.append(st)
        for f in range(len(sp.frames)):
            mz.render(sp, 16, f, bg=(58, 54, 74), grid=True).save(os.path.join(x16, f"{s['name']}{'_' + str(f) if len(sp.frames) > 1 else ''}.png"))
        flag = "  <-- 한도 넘음" if st["rects"] > st["limit"] else ""
        print(f"{st['name']:16s} {sp.w}x{sp.h} 프레임 {st['frames']} 사각형 {st['rects']:3d}/{st['limit']} 색 {st['colors']:2d} {st['bytes']} 바이트{flag}")
    if only:
        contact(sprites, 16).save(os.path.join(HERE, "out", "view.png"))
    if not only:
        with open(os.path.join(HERE, "sprites.json"), "w", encoding="utf-8") as fh:
            json.dump(stats, fh, ensure_ascii=False, indent=1)
            fh.write("\n")
        p = os.path.join(GAME, "docs", "preview", "sprites.png")
        contact(sprites).save(p, optimize=True)
        print(f"그림 {len(stats)}종, 사각형 합계(프레임 최대 기준) {sum(s['rects'] for s in stats)}, {sum(s['bytes'] for s in stats)} 바이트 -> {p} ({os.path.getsize(p) // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
