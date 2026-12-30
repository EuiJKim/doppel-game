#!/usr/bin/env python3
"""타일 텍스처 이음매를 편집 API 로 고친다.

방법: 그림을 가로·세로 반 칸씩 민다(이음매가 한가운데 십자로 온다) → 십자 띠만 뚫은 마스크와 함께
edit 로 보낸다 → 돌아온 그림을 다시 반 칸 밀어 되돌린다.

모델은 마스크 밖도 조금 다시 그린다(실측: 화소 평균 차이 5~18). 그래서 두 가지 방식이 있다.
- 기본(full): 돌아온 그림 전체를 쓴다. 그림 전체가 조금 바뀌지만 띠 경계가 어긋나지 않는다.
- --composite: 띠 부분만 원본에 합성한다. 원본이 그대로 남지만, 널빤지처럼 선이 뚜렷한 무늬는
  띠 경계에서 선이 어긋나 보인다(실측). 풀·모래처럼 잔무늬일 때만 쓴다.

실행: python seam_repair.py ../out/tiles/planks.png --prompt "worn wooden floor planks" [--model flare]
결과: <name>.seamless.png + 매니페스트. 호출 1회.
"""
import argparse
import io
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import imagegen as ig  # noqa: E402
import post  # noqa: E402


def _png(im: Image.Image) -> bytes:
    b = io.BytesIO()
    im.save(b, "PNG")
    return b.getvalue()


def cross_mask(w: int, h: int, band: float) -> np.ndarray:
    """가운데 십자 띠가 True 인 배열."""
    m = np.zeros((h, w), bool)
    bw, bh = max(8, int(w * band)), max(8, int(h * band))
    m[h // 2 - bh:h // 2 + bh, :] = True
    m[:, w // 2 - bw:w // 2 + bw] = True
    return m


def repair(client: ig.ImageClient, src: Image.Image, subject: str, model: str = "flare", band: float = 0.07,
           quality: str = "low", feather: int = 12, composite: bool = False) -> tuple:
    src = src.convert("RGB")
    w, h = src.size
    rolled = np.roll(np.asarray(src), (h // 2, w // 2), (0, 1))
    hole = cross_mask(w, h, band)
    mask = np.full((h, w, 4), 255, np.uint8)
    mask[hole, 3] = 0
    prompt = (f"Seamless tileable game texture of {subject}. Repaint only the masked cross-shaped band so the "
              "pattern continues naturally across it with no visible seam, matching the surrounding painting "
              "style, colors and lighting exactly. Keep everything outside the band unchanged.")
    r = client.edit(prompt, [_png(Image.fromarray(rolled))], model, mask=_png(Image.fromarray(mask, "RGBA")),
                    size=f"{w}x{h}", quality=quality)
    new = np.asarray(Image.open(io.BytesIO(r.images[0])).convert("RGB").resize((w, h))).astype(np.float32)
    outside_change = float(np.abs(new - rolled)[~hole].mean())
    if not composite:
        out = np.roll(np.clip(new + 0.5, 0, 255).astype(np.uint8), (-(h // 2), -(w // 2)), (0, 1))
        return Image.fromarray(out), r, outside_change
    # 띠 안쪽만 가져온다. 경계는 흐리게 섞는다(띠 바깥으로는 번지지 않게 먼저 띠를 줄인다).
    inner = Image.fromarray((hole * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(2 * (feather // 2) + 1))
    wgt = np.asarray(inner.filter(ImageFilter.GaussianBlur(feather / 2))).astype(np.float32)[..., None] / 255.0
    comp = rolled.astype(np.float32) * (1 - wgt) + new * wgt
    out = np.roll(np.clip(comp + 0.5, 0, 255).astype(np.uint8), (-(h // 2), -(w // 2)), (0, 1))
    return Image.fromarray(out), r, outside_change


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("input")
    ap.add_argument("--prompt", required=True, help="텍스처가 무엇인지(영어)")
    ap.add_argument("--model", default="flare")
    ap.add_argument("--band", type=float, default=0.07)
    ap.add_argument("--quality", default="low")
    ap.add_argument("--composite", action="store_true", help="띠 부분만 원본에 합성(잔무늬용)")
    a = ap.parse_args()
    src = Image.open(a.input)
    before = post.seam_score(src)
    out, r, outside = repair(ig.ImageClient(), src, a.prompt, a.model, a.band, a.quality, composite=a.composite)
    after = post.seam_score(out)
    dst = Path(a.input).with_name(Path(a.input).stem + ".seamless.png")
    out.save(dst)
    ig.write_manifest(dst, r.manifest(extra={"post": [{"op": "seam_repair", "band": a.band, "composite": a.composite}],
                                             "seam_before": before, "seam_after": after,
                                             "model_changed_outside_mask_mean_abs": round(outside, 2)}))
    print(json.dumps({"file": str(dst), "ratio_before": before["ratio"], "ratio_after": after["ratio"],
                      "outside_mask_change": round(outside, 2), "usage": r.usage, "elapsed_s": round(r.elapsed_s, 1)}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
