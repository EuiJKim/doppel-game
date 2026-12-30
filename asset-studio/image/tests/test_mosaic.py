"""mosaic.py 의 시험. 네트워크도 그림 파일도 쓰지 않는다(시험 그림은 여기서 만든다).

실행 (asset-studio/image 에서): ../.venv/bin/python -W ignore -m unittest tests.test_mosaic -v
숫자만 보기:                    ../.venv/bin/python tests/test_mosaic.py --numbers
"""
import os
import sys
import tempfile
import unittest

import numpy as np
from PIL import Image, ImageChops, ImageFilter

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import mosaic as mz  # noqa: E402

PAL = [(18, 12, 28), (196, 38, 58), (242, 179, 61), (37, 176, 165), (243, 233, 207), (93, 90, 110)]


def blob_sprite(seed: int, n: int = 16, colors: int = 6) -> np.ndarray:
    """시험용 도트 그림: 둥근 덩어리 + 색 띠·점 + 1칸 외곽선(색 0). 투명은 -1."""
    r = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:n, 0:n]
    body = np.zeros((n, n), bool)
    for _ in range(3):
        cx, cy, rad = r.uniform(5, n - 5), r.uniform(5, n - 5), r.uniform(2.5, 4.5)
        body |= (xx - cx) ** 2 + (yy - cy) ** 2 <= rad**2
    body[0, :] = body[-1, :] = body[:, 0] = body[:, -1] = False
    lab = np.full((n, n), -1, int)
    lab[body] = 1 + (yy[body] // 3 + seed) % (colors - 1)
    for _ in range(4):
        x, y = r.integers(2, n - 3, 2)
        if body[y, x]:
            lab[y, x : x + 2] = np.where(body[y, x : x + 2], 1 + r.integers(0, colors - 1), lab[y, x : x + 2])
    return mz.add_outline(lab, 0)


def fake_generated(lab: np.ndarray, scale: float = 23.3, blur: float = 2.2, noise: float = 6.0, seed: int = 0, shift: float = 0.0) -> Image.Image:
    """도트 그림을 '이미지 모델이 그린 것처럼' 망가뜨린다: 정수가 아닌 배율, 번진 경계, 잡음, 격자에서 어긋남(shift, 칸 단위)."""
    h, w = lab.shape
    rgba = np.zeros((h, w, 4), np.uint8)
    for i, c in enumerate(PAL):
        rgba[lab == i] = c + (255,)
    big = Image.fromarray(rgba, "RGBA").resize((int(w * scale), int(h * scale)), Image.NEAREST).filter(ImageFilter.GaussianBlur(blur))
    a = np.asarray(big, float)
    a[..., :3] += np.random.default_rng(seed).normal(0, noise, a[..., :3].shape)
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    return ImageChops.offset(out, int(round(shift * scale)), int(round(shift * scale))) if shift else out


def downsample_accuracy(n_images: int = 12) -> dict:
    """줄이는 방법마다, 원래 도트 그림과 같은 칸의 비율(%). 일부러 심하게 망가뜨린 그림으로 잰다(번짐 7화소, 0.2칸 어긋남, 잡음 25)."""
    out = {}
    for m in ("vote", "median", "nearest", "average"):
        same = total = 0
        for s in range(n_images):
            truth = blob_sprite(s)
            got, _ = mz.to_grid(fake_generated(truth, blur=7.0, noise=25.0, seed=s, shift=0.2), 16, 16, method=m, palette=PAL)
            same += int((got == truth).sum())
            total += truth.size
        out[m] = round(100.0 * same / total, 2)
    return out


def merge_counts(n_images: int = 20) -> dict:
    return mz.bench([blob_sprite(s, 24) for s in range(n_images)])


class Downsample(unittest.TestCase):
    def test_vote_is_best_or_equal(self):
        acc = downsample_accuracy()
        self.assertGreaterEqual(acc["vote"], 97.0, acc)
        for other in ("median", "nearest", "average"):
            self.assertGreaterEqual(acc["vote"], acc[other], acc)
        self.assertGreater(acc["vote"], acc["average"] + 1.0, acc)

    def test_clean_input_is_exact(self):
        for m in ("vote", "median", "nearest"):
            truth = blob_sprite(11)
            got, _ = mz.to_grid(fake_generated(truth), 16, 16, method=m, palette=PAL)
            self.assertTrue(np.array_equal(got, truth), m)

    def test_fixed_palette_only(self):
        lab, pal = mz.to_grid(fake_generated(blob_sprite(3)), 16, 16, palette=PAL)
        self.assertEqual([tuple(p) for p in pal], PAL)
        self.assertTrue(((lab >= -1) & (lab < len(PAL))).all())

    def test_transparency_kept(self):
        truth = blob_sprite(5)
        lab, _ = mz.to_grid(fake_generated(truth), 16, 16, palette=PAL)
        self.assertGreater(((lab < 0) & (truth < 0)).sum() / max(1, (truth < 0).sum()), 0.97)

    def test_kmeans_palette_size(self):
        lab, pal = mz.to_grid(fake_generated(blob_sprite(2)), 16, 16, max_colors=4)
        self.assertLessEqual(len(pal), 4)
        self.assertLess(lab.max(), 4)

    def test_bias_keeps_thin_ink(self):
        truth = blob_sprite(7)
        im = fake_generated(truth, blur=4.0)
        plain, _ = mz.to_grid(im, 16, 16, palette=PAL)
        inked, _ = mz.to_grid(im, 16, 16, palette=PAL, bias={0: 3.0})
        self.assertGreaterEqual((inked == 0).sum(), (plain == 0).sum())


class Merge(unittest.TestCase):
    def test_every_method_repaints_exactly(self):
        for s in range(12):
            lab = blob_sprite(s, 24)
            for m in ("greedy", "strips", "chord", "best", "layered"):
                rects = mz.merge_rects(lab, m)
                self.assertTrue(np.array_equal(mz.paint(rects, 24, 24), lab), (s, m))

    def test_non_layered_methods_do_not_overlap(self):
        for s in range(12):
            lab = blob_sprite(s, 24)
            for m in ("greedy", "strips", "chord", "best"):
                seen = np.zeros(lab.shape, int)
                for x, y, w, h, _ in mz.merge_rects(lab, m):
                    seen[y : y + h, x : x + w] += 1
                self.assertEqual(seen.max(), 1, (s, m))
                self.assertTrue(((seen == 1) == (lab >= 0)).all(), (s, m))

    def test_best_never_worse_and_saves(self):
        c = merge_counts()
        self.assertLessEqual(c["best"], min(c["greedy"], c["strips"], c["chord"]), c)
        self.assertLess(c["best"], c["greedy"], c)
        self.assertLess(c["layered"], c["best"], c)

    def test_chord_is_minimum_on_known_shapes(self):
        plus = np.full((9, 9), -1, int)  # 십자: 최소 3
        plus[3:6, :] = 0
        plus[:, 3:6] = 0
        self.assertEqual(len(mz.merge_rects(plus, "chord")), 3)
        ring = np.zeros((6, 6), int)  # 고리: 최소 4
        ring[2:4, 2:4] = -1
        self.assertEqual(len(mz.merge_rects(ring, "chord")), 4)
        ell = np.zeros((5, 5), int)  # ㄴ자: 최소 2
        ell[:3, 2:] = -1
        self.assertEqual(len(mz.merge_rects(ell, "best")), 2)
        self.assertEqual(len(mz.merge_rects(np.zeros((7, 4), int), "best")), 1)

    def test_empty(self):
        self.assertEqual(mz.merge_rects(np.full((4, 4), -1, int)), [])


class Format(unittest.TestCase):
    def sprite(self):
        a = blob_sprite(1)
        return mz.Sprite("Blob", PAL, [a, mz.flip_h(a)], fps=4, tags=["enemy", "x=1,2"])

    def test_round_trip(self):
        sp = self.sprite()
        text = sp.to_luau("test")
        self.assertIn("-- stylua: ignore", text.split("return")[0])
        d = mz.parse_luau(text)
        self.assertEqual((d["name"], d["w"], d["h"], d["fps"], d["tags"]), ("Blob", 16, 16, 4, ["enemy", "x=1,2"]))
        self.assertEqual(len(d["frames"]), 2)
        c = sp.compact()
        self.assertEqual([tuple(p) for p in d["palette"]], [tuple(p) for p in c.palette])
        for fr, lab in zip(d["frames"], c.frames):
            back = mz.paint([(x, y, w, h, i - 1) for x, y, w, h, i in fr], 16, 16)  # Luau 색번호는 1부터
            self.assertTrue(np.array_equal(back, lab))

    def test_compact_drops_unused_colors(self):
        lab = np.full((4, 4), -1, int)
        lab[1:3, 1:3] = 4
        d = mz.parse_luau(mz.Sprite("One", PAL, [lab]).to_luau())
        self.assertEqual(d["palette"], [list(PAL[4])])
        self.assertEqual(d["frames"], [[(1, 1, 2, 2, 1)]])
        self.assertIsNone(d["fps"])  # 한 프레임이면 fps 를 쓰지 않는다

    def test_rect_count_is_max_over_frames(self):
        a = np.zeros((4, 4), int)
        b = a.copy()
        b[0, 0] = 1
        self.assertEqual(mz.Sprite("S", PAL, [a, b]).rect_count(), max(len(mz.merge_rects(a)), len(mz.merge_rects(b))))

    def test_write_and_render(self):
        sp = self.sprite()
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "Blob.luau")
            st = sp.write(path)
            self.assertEqual((st["w"], st["h"], st["frames"]), (16, 16, 2))
            self.assertEqual(st["bytes"], os.path.getsize(path))
            im = mz.render(path, scale=4, frame=1)
            self.assertEqual(im.size, (64, 64))
            px = np.asarray(im)
            lab = sp.compact().frames[1]
            for y, x in ((0, 0), (8, 8), (5, 9), (12, 3)):
                if lab[y, x] < 0:
                    self.assertEqual(px[y * 4 + 1, x * 4 + 1, 3], 0)
                else:
                    self.assertEqual(tuple(px[y * 4 + 1, x * 4 + 1, :3]), tuple(sp.compact().palette[lab[y, x]]))

    def test_parse_rejects_bad_data(self):
        good = self.sprite().to_luau()
        with self.assertRaises(ValueError):
            mz.parse_luau(good.replace('"mosaic"', '"other"'))
        with self.assertRaises(ValueError):
            mz.parse_luau('return { format = "mosaic", version = 1, name = "B", w = 2, h = 2, palette = { { 1, 2, 3 } }, frames = { { 0,0,3,1,1 } } }')
        with self.assertRaises(ValueError):
            mz.parse_luau('return { format = "mosaic", version = 1, name = "B", w = 2, h = 2, palette = { { 1, 2, 3 } }, frames = { { 0,0,1,1,2 } } }')


class Tools(unittest.TestCase):
    def test_slice_sheet(self):
        sheet = Image.new("RGBA", (300, 200), (0, 0, 0, 0))
        boxes = []
        for r in range(2):
            for c in range(3):
                x, y = 12 + c * 100 + 7 * r, 20 + r * 95
                sheet.paste(Image.new("RGBA", (60, 50), PAL[1 + r * 3 + c - (3 if r else 0)] + (255,)), (x, y))
                boxes.append((x, y))
        cells = mz.slice_sheet(sheet, 3, 2)
        self.assertEqual(len(cells), 6)
        for cell in cells:
            box = mz.content_bbox(cell)
            self.assertEqual((box[2] - box[0], box[3] - box[1]), (60, 50))
        even = mz.slice_sheet(sheet, 3, 2, auto=False)
        self.assertEqual([c.size for c in even], [(100, 100)] * 6)

    def test_outline_is_one_cell(self):
        lab = np.full((7, 7), -1, int)
        lab[3, 3] = 2
        out = mz.add_outline(lab, 0)
        self.assertEqual((out == 0).sum(), 4)
        self.assertEqual(out[3, 3], 2)
        self.assertEqual((mz.add_outline(lab, 0, diagonal=True) == 0).sum(), 8)

    def test_strip_then_outline_gives_thin_line(self):
        truth = blob_sprite(4)
        thick = fake_generated(truth, scale=40, blur=0.5, noise=0)  # 외곽선이 40화소로 두껍다
        peeled = mz.strip_outline(thick, 30)
        self.assertLess(np.asarray(peeled)[..., 3].astype(bool).sum(), np.asarray(thick)[..., 3].astype(bool).sum())

    def test_flip_and_remap(self):
        lab = blob_sprite(6)
        self.assertTrue(np.array_equal(mz.flip_h(mz.flip_h(lab)), lab))
        self.assertTrue(np.array_equal(mz.flip_h(lab)[:, 0], lab[:, -1]))
        self.assertFalse((mz.remap(lab, {1: 3}) == 1).any())

    def test_despeckle_removes_lonely_cell(self):
        lab = np.zeros((6, 6), int)
        lab[2, 2] = 3
        self.assertFalse((mz.despeckle(lab) == 3).any())
        self.assertTrue((mz.despeckle(lab, keep=[3]) == 3).any())

    def test_convert_with_frames(self):
        ims = [fake_generated(blob_sprite(s)) for s in (1, 2)]
        sp = mz.convert(ims, "Walk", 16, 16, palette=PAL, fps=4, speckle=False)
        self.assertEqual((len(sp.frames), sp.w, sp.h), (2, 16, 16))
        self.assertFalse(np.array_equal(sp.frames[0], sp.frames[1]))

    def test_load_palette_from_kit(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = os.path.join(tmp, "kit.json")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write('{"palette": [["ink", 18, 12, 28], ["gold", 242, 179, 61]]}')
            self.assertEqual(mz.load_palette(p), [(18, 12, 28), (242, 179, 61)])

    def test_cli(self):
        with tempfile.TemporaryDirectory() as tmp:
            src, out, png = (os.path.join(tmp, n) for n in ("in.png", "Out.luau", "out.png"))
            fake_generated(blob_sprite(9)).save(src)
            self.assertEqual(mz.main(["convert", src, "--name", "Out", "--out", out, "--colors", "5"]), 0)
            self.assertEqual(mz.main(["render", out, "--scale", "8", "--out", png]), 0)
            self.assertEqual(Image.open(png).size, (128, 128))


if __name__ == "__main__":
    if "--numbers" in sys.argv:
        print("줄이기 정확도(%):", downsample_accuracy())
        print("사각형 수(24x24 시험 그림 20장):", merge_counts())
    else:
        unittest.main()
