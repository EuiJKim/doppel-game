"""흐름 미리보기 GIF: 눈이 훑음 → 표적 → 선언 → 습격 → 받아침 → 카드. 영상 대신 보는 근사 그림이다.

실행 (저장소 뿌리에서): asset-studio/.venv/bin/python games/demon-board/art/make_flow.py  ->  docs/preview/flow.gif
재료: docs/scenes/board_{start,declare,raid3,cards}.json (게임 규칙 코드가 적은 장면) + 이 폴더의 그림.
장면에 없는 것(눈이 움직이는 길, 붉은 빛줄기, 받아침 표식과 움찔 초상을 얹는 자리)은 이 스크립트가 어림으로 더했다. 게임 화면 그대로가 아니다.
"""
import copy
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import render_board as rb  # noqa: E402

SCENES = os.path.join(rb.GAME, "docs", "scenes")
SCALE = 2
C = 16.0


def scene(name):
    return rb.load_scene(os.path.join(SCENES, name + ".json"))


def draw(sc, extra=(), texts=(), beam=None, caption=""):
    sc = copy.deepcopy(sc)
    sc["layers"] += list(extra)
    sc["texts"] += list(texts)
    img, _ = rb.render_scene(sc, SCALE)
    cell = sc["cell"] * SCALE
    ox, oy = int(sc["margin"][0] * cell), int(sc["margin"][1] * cell)
    if beam is not None:  # 눈 아래로 내려오는 붉은 빛줄기(칸 단위 x)
        ov = Image.new("RGBA", img.size, (0, 0, 0, 0))
        x = ox + int(beam * cell)
        ImageDraw.Draw(ov).polygon([(x + cell, oy + cell), (x - cell, oy + sc["rows"] * cell), (x + 3 * cell, oy + sc["rows"] * cell)], fill=(196, 38, 58, 70))
        img = Image.alpha_composite(img.convert("RGBA"), ov).convert("RGB")
    d = ImageDraw.Draw(img)
    # 위 줄과 판 사이의 빈 띠 왼쪽에 적는다(오른쪽은 게임이 "10연속!" 같은 글을 띄운다)
    rb.draw_text(d, (8, oy - 23), "[근사 미리보기] " + caption, (253, 230, 138), 13)
    return img


def strip(sc, sprites=(), keep_texts=True):
    """그림 몇 종을 뺀다. rects 의 after(앞의 layers 수)는 빠진 만큼 당긴다."""
    sc = copy.deepcopy(sc)
    keep = [it["sprite"] not in sprites for it in sc["layers"]]
    for r in sc.get("rects", []):
        n = max(0, min(len(keep), int(r.get("after", 0) or 0)))
        r["after"] = sum(keep[:n])
    sc["layers"] = [it for it, k in zip(sc["layers"], keep) if k]
    if not keep_texts:
        sc["texts"] = [t for t in sc["texts"] if t["y"] < 0]  # 위 줄(골드·체력)만 남긴다
    return sc


def main():
    frames = []  # (그림, ms)
    start, declare, raid, cards = scene("board_start"), scene("board_declare"), scene("board_raid3"), scene("board_cards")
    frames.append((draw(start, caption="1. 들어오자마자 정찰대"), 1100))
    # 눈이 훑는다: 표적과 선언문을 뺀 판 위를 눈이 왼쪽에서 오른쪽으로
    bare = strip(declare, ("Target", "EnemyGrunt", "EnemyArmor", "EnemyRunner"), keep_texts=False)
    targets = [it for it in declare["layers"] if it["sprite"] == "Target"]
    for i in range(9):
        x = 0.5 + i * 1.6
        shown = [t for t in targets if t["x"] <= x + 1.2]
        frames.append((draw(bare, [{"sprite": "Eye", "x": x, "y": -0.6, "scale": 2}] + shown, beam=x, caption="2. 붉은 눈이 판을 훑는다"), 170))
    for k in range(4):  # 표적이 깜박인다
        frames.append((draw(bare, targets if k % 2 == 0 else [], caption="3. 읽힌 탑에 표적"), 230))
    frames.append((draw(declare, caption="4. 마왕의 선언: 다음 습격을 미리 말한다"), 2200))
    frames.append((draw(raid, caption="5. 습격"), 1000))
    # 받아침: 초상을 움찔로 바꾸고 표식·불꽃·동전을 얹는다
    hit = copy.deepcopy(raid)
    for it in hit["layers"]:
        if it["sprite"].startswith("Demon"):
            it["sprite"] = "DemonFlinch"
    hit["texts"] = [t for t in hit["texts"] if t["y"] < 0]
    for k in range(3):
        fx = [{"sprite": "Parry", "x": 7.0, "y": 3.6 - 0.2 * k, "scale": 2}, {"sprite": "Spark", "x": 6.4 - 0.3 * k, "y": 3.4, "frame": k},
              {"sprite": "Spark", "x": 9.2 + 0.3 * k, "y": 4.6, "frame": k}, {"sprite": "Coin", "x": 8.4, "y": 3.0 - 0.4 * k, "frame": k % 2},
              {"sprite": "Coin", "x": 6.6, "y": 5.4 - 0.3 * k, "frame": (k + 1) % 2}]
        tx = [{"text": "받아침!", "x": 3.6, "y": 9.9, "size": 12, "color": [253, 230, 138], "px": True}]
        frames.append((draw(hit, fx, tx, caption="6. 선언을 받아쳤다: 마왕이 움찔"), 260 if k < 2 else 1100))
    frames.append((draw(cards, caption="7. 보상: 강화 카드 석 장"), 2200))
    w, h = frames[0][0].size
    sheet = Image.new("RGB", (w * 3, h))
    for i, k in enumerate((0, 14, len(frames) - 1)):
        sheet.paste(frames[k][0], (i * w, 0))
    pal = sheet.quantize(64, dither=Image.Dither.NONE)
    ims = [f.quantize(palette=pal, dither=Image.Dither.NONE) for f, _ in frames]
    out = os.path.join(rb.GAME, "docs", "preview", "flow.gif")
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=[ms for _, ms in frames], loop=0, optimize=True)
    print(out, os.path.getsize(out) // 1024, "KB", len(frames), "프레임", f"{w}x{h}", f"{sum(ms for _, ms in frames) / 1000:.1f}초")
    strip_im = Image.new("RGB", (w * 4, h * 2))
    for i, k in enumerate((0, 4, 8, 10, 13, 14, 17, len(frames) - 1)):
        strip_im.paste(frames[k][0], ((i % 4) * w, (i // 4) * h))
    strip_im.save(os.path.join(HERE, "out", "flow_check.jpg"), quality=80)


if __name__ == "__main__":
    main()
