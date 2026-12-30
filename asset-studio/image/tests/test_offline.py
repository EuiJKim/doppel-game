"""네트워크 없이 도는 시험: 캐시, 재시도, 매니페스트, multipart, 묶음 실행, 후처리.

실행: ../.venv/bin/python -m unittest discover -s tests -v   (asset-studio/image 에서)
"""
import base64
import io
import json
import sys
import tempfile
import threading
import unittest
from unittest import mock
import warnings
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import batch  # noqa: E402
import imagegen as ig  # noqa: E402
import post  # noqa: E402

warnings.simplefilter("ignore", ResourceWarning)


def png_bytes(w=32, h=32, color=(200, 30, 30, 255)):
    b = io.BytesIO()
    Image.new("RGBA", (w, h), color).save(b, "PNG")
    return b.getvalue()


class FakeAPI:
    """가짜 전송. 요청을 적어 두고 정해 둔 응답을 차례로 돌려준다."""

    def __init__(self, statuses=None):
        self.calls = []
        self.statuses = list(statuses or [])
        self.lock = threading.Lock()

    def __call__(self, url, headers, body, timeout):
        with self.lock:
            self.calls.append({"url": url, "headers": headers, "body": body})
            status = self.statuses.pop(0) if self.statuses else 200
        if status != 200:
            return status, {"retry-after": "0"}, json.dumps({"error": {"message": f"fake {status}"}}).encode()
        n = 1
        if headers["Content-Type"] == "application/json":
            n = json.loads(body).get("n", 1)
        data = [{"b64_json": base64.b64encode(png_bytes(color=(i * 40, 99, 99, 255))).decode(),
                 "encrypted_edit_state": "STATE" * 10} for i in range(n)]
        resp = {"created": 1, "model": "fake-model", "output_format": "png", "quality": "low", "size": "32x32",
                "data": data, "usage": {"input_tokens": 10, "output_tokens": 100 * n, "total_tokens": 10 + 100 * n}}
        return 200, {"x-request-id": "req_fake"}, json.dumps(resp).encode()


class ClientTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.api = FakeAPI()
        self.client = ig.ImageClient(cache_dir=self.dir / "cache", transport=self.api, sleep=lambda s: None)

    def tearDown(self):
        self.tmp.cleanup()

    def test_generate_sends_only_given_params(self):
        self.client.generate("a cat", "flare", size="1024x1024", quality="low")
        req = self.api.calls[0]
        self.assertTrue(req["url"].endswith("/v1/images/generations"))
        self.assertEqual(req["headers"]["Authorization"], "Bearer sk-dummy")
        self.assertEqual(json.loads(req["body"]),
                         {"model": "gpt-image-2.6-flare", "prompt": "a cat", "size": "1024x1024", "quality": "low"})

    def test_cache_hit_makes_no_second_call(self):
        a = self.client.generate("a cat", "flare", quality="low")
        b = self.client.generate("a cat", "flare", quality="low")
        self.assertEqual(len(self.api.calls), 1)
        self.assertFalse(a.cached)
        self.assertTrue(b.cached)
        self.assertEqual(a.images, b.images)
        self.assertEqual(b.edit_states, ["STATE" * 10])

    def test_cache_key_changes_with_prompt_model_params_variant(self):
        self.client.generate("a cat", "flare", quality="low")
        self.client.generate("a dog", "flare", quality="low")
        self.client.generate("a cat", "sunburst", quality="low")
        self.client.generate("a cat", "flare", quality="medium")
        self.client.generate("a cat", "flare", quality="low", variant=2)
        self.assertEqual(len(self.api.calls), 5)

    def test_force_bypasses_cache(self):
        self.client.generate("a cat")
        self.client.generate("a cat", force=True)
        self.assertEqual(len(self.api.calls), 2)

    def test_concurrent_same_request_is_sent_once(self):
        res = self.client.run_many([lambda: self.client.generate("same")] * 8, workers=8)
        self.assertEqual(len(self.api.calls), 1)
        self.assertTrue(all(isinstance(r, ig.Result) for r in res))

    def test_retry_on_429_and_5xx_then_success(self):
        self.api.statuses = [429, 503, 200]
        r = self.client.generate("retry me")
        self.assertEqual(len(self.api.calls), 3)
        self.assertEqual(len(r.images), 1)
        led = self.client.ledger()
        self.assertEqual([e["ok"] for e in led], [False, False, True])
        self.assertEqual(led[-1]["attempt"], 2)

    def test_no_retry_on_400(self):
        self.api.statuses = [400]
        with self.assertRaises(ig.ImageGenError) as cm:
            self.client.generate("bad")
        self.assertEqual(cm.exception.status, 400)
        self.assertEqual(len(self.api.calls), 1)

    def test_gives_up_after_max_retries(self):
        c = ig.ImageClient(cache_dir=self.dir / "c2", transport=FakeAPI([500] * 10), sleep=lambda s: None, max_retries=2)
        with self.assertRaises(ig.ImageGenError):
            c.generate("x")
        self.assertEqual(len(c.transport.calls), 3)

    def test_budget_blocks_new_calls_but_not_cache_hits(self):
        c = ig.ImageClient(cache_dir=self.dir / "cache", transport=self.api, max_calls=2)
        c.generate("one")
        c.generate("two")
        with self.assertRaises(ig.BudgetExceeded):
            c.generate("three")
        self.assertTrue(c.generate("one").cached)
        self.assertEqual(len(self.api.calls), 2)

    def test_max_calls_counts_this_run_and_max_total_calls_counts_the_ledger(self):
        for p in ("one", "two", "three"):
            self.client.generate(p)  # 장부에 옛 호출 3개
        c = ig.ImageClient(cache_dir=self.dir / "cache", transport=self.api, max_calls=2)
        c.generate("four")
        c.generate("five")
        with self.assertRaisesRegex(ig.BudgetExceeded, "max_calls"):
            c.generate("six")
        c = ig.ImageClient(cache_dir=self.dir / "cache", transport=self.api, max_calls=5, max_total_calls=6)
        c.generate("six")
        with self.assertRaisesRegex(ig.BudgetExceeded, "max_total_calls"):
            c.generate("seven")
        self.assertTrue(c.generate("one").cached)

    def test_failed_calls_do_not_use_up_max_calls(self):
        c = ig.ImageClient(cache_dir=self.dir / "c3", transport=FakeAPI([400]), max_calls=1)
        with self.assertRaises(ig.ImageGenError):
            c.generate("a")
        c.generate("a")
        with self.assertRaises(ig.BudgetExceeded):
            c.generate("b")

    def test_max_calls_holds_when_parallel(self):
        c = ig.ImageClient(cache_dir=self.dir / "c4", transport=self.api, max_calls=3, max_concurrency=8)
        res = c.run_many([lambda i=i: c.generate(f"p{i}") for i in range(10)])
        self.assertEqual(sum(isinstance(r, ig.BudgetExceeded) for r in res), 7)
        self.assertEqual(len(self.api.calls), 3)

    def test_call_caps_from_environment(self):
        with mock.patch.dict("os.environ", {"IMAGEGEN_MAX_CALLS": "7", "IMAGEGEN_MAX_TOTAL_CALLS": "90"}):
            c = ig.ImageClient(cache_dir=self.dir / "c5")
            self.assertEqual((c.max_calls, c.max_total_calls), (7, 90))
            self.assertEqual(ig.ImageClient(cache_dir=self.dir / "c5", max_calls=1).max_calls, 1)

    def test_usage_summary(self):
        self.client.generate("a", "flare")
        self.client.generate("b", "sunburst", n=2)
        s = self.client.usage_summary()
        self.assertEqual((s["calls_ok"], s["images"], s["output_tokens"]), (2, 3, 300))
        self.assertEqual(s["by_model"]["gpt-image-2.6-sunburst"]["calls"], 1)

    def test_edit_multipart_has_images_mask_and_fields(self):
        img1, img2, mask = png_bytes(), png_bytes(color=(1, 2, 3, 255)), png_bytes(color=(0, 0, 0, 0))
        self.client.edit("fix it", [img1, img2], "sunburst", mask=mask, quality="low", edit_state="ABC")
        req = self.api.calls[0]
        self.assertTrue(req["url"].endswith("/v1/images/edits"))
        self.assertTrue(req["headers"]["Content-Type"].startswith("multipart/form-data; boundary="))
        body = req["body"]
        self.assertEqual(body.count(b'name="image[]"'), 2)
        self.assertEqual(body.count(b'name="mask"'), 1)
        self.assertIn(b'name="model"\r\n\r\ngpt-image-2.6-sunburst', body)
        self.assertIn(b'name="quality"\r\n\r\nlow', body)
        self.assertIn(b'name="encrypted_edit_state"\r\n\r\nABC', body)
        self.assertIn(img1, body)

    def test_edit_cache_depends_on_input_image(self):
        self.client.edit("p", [png_bytes()])
        self.client.edit("p", [png_bytes()])
        self.client.edit("p", [png_bytes(color=(9, 9, 9, 255))])
        self.assertEqual(len(self.api.calls), 2)

    def test_manifest_written_next_to_image(self):
        r = self.client.generate("a cat", "flare", quality="low", n=2)
        paths = r.save(self.dir / "out" / "cat")
        self.assertEqual([p.name for p in paths], ["cat_0.png", "cat_1.png"])
        m = json.loads((self.dir / "out" / "cat_1.json").read_text())
        self.assertTrue(m["ai_generated"])
        self.assertEqual(m["prompt"], "a cat")
        self.assertEqual(m["generator"]["model"], "gpt-image-2.6-flare")
        self.assertEqual(m["usage"]["output_tokens"], 200)
        self.assertEqual(m["sha256"], ig.sha256_bytes(paths[1].read_bytes()))
        self.assertEqual(m["request_id"], "req_fake")
        self.assertNotIn("STATE", json.dumps(m))  # 긴 편집 상태는 매니페스트에 넣지 않는다

    def test_style_and_kit_text_order(self):
        style = {"prefix": "PRE.", "suffix": "SUF."}
        kit = {"style_text": "KIT.", "palette_text": "PAL."}
        self.assertEqual(ig.apply_style("body", style, kit), "PRE.\nKIT.\nPAL.\nbody\nSUF.")

    def test_all_style_presets_load(self):
        names = ig.list_styles()
        self.assertGreaterEqual(len(names), 5)
        for n in names:
            st = ig.load_style(n)
            self.assertEqual(st["name"], n)
            self.assertTrue(st["prefix"] and st["suffix"])
            post.parse_steps(st.get("post"))

    def test_styled_uses_edits_when_refs_given_and_flattens_alpha(self):
        ref = self.dir / "ref.png"
        Image.new("RGBA", (64, 64), (0, 0, 0, 0)).save(ref)
        ig.styled(self.client, "an axe", ig.load_style("ui-icon"), refs=[ref])
        req = self.api.calls[0]
        self.assertTrue(req["url"].endswith("/images/edits"))
        self.assertIn(b"art style reference", req["body"])
        sent = ig.shrink_reference(ref)
        self.assertEqual(Image.open(io.BytesIO(sent)).mode, "RGB")
        self.assertEqual(Image.open(io.BytesIO(sent)).getpixel((0, 0)), (128, 128, 128))

    def test_refuses_non_image_reference(self):
        with self.assertRaises(ValueError):
            self.client.edit("p", [b"not an image"])


class BatchTests(unittest.TestCase):
    def test_batch_runs_waves_post_and_collects_manifest(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            spec = {"out": "o", "concurrency": 3, "defaults": {"style": "ui-icon"},
                    "jobs": [{"name": "a", "prompt": "coin"},
                             {"name": "b", "prompt": "gem", "post": []},
                             {"name": "c", "prompt": "axe", "refs": ["@a"]}]}
            (d / "jobs.json").write_text(json.dumps(spec))
            api = FakeAPI()
            client = ig.ImageClient(cache_dir=d / "cache", transport=api)
            loaded = batch.load_jobs(d / "jobs.json")
            self.assertEqual([[j["name"] for j in w] for w in batch.plan_waves(loaded["jobs"])], [["a", "b"], ["c"]])
            s = batch.run_batch(loaded, client)
            self.assertEqual((s["ok"], s["failed"], s["new_calls"]), (3, 0, 3))
            self.assertTrue(api.calls[2]["url"].endswith("/images/edits"))  # c 는 a 가 끝난 뒤 참조로 간다
            self.assertEqual(Image.open(d / "o" / "a.png").size, (256, 256))  # 스타일 후처리
            self.assertEqual(Image.open(d / "o" / "b.png").size, (32, 32))    # post: [] 로 끔
            self.assertTrue((d / "o" / "a.raw.png").exists())
            m = json.loads((d / "o" / "manifest.json").read_text())
            self.assertEqual(m["tokens"]["total_tokens"], 330)
            self.assertTrue(json.loads((d / "o" / "a.json").read_text())["post"])
            s2 = batch.run_batch(batch.load_jobs(d / "jobs.json"), client)
            self.assertEqual((s2["new_calls"], s2["cache_hits"]), (0, 3))

    def test_batch_reports_failure_and_skips_dependents(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            spec = {"out": "o", "jobs": [{"name": "a", "prompt": "x"}, {"name": "b", "prompt": "y", "refs": ["@a"]}]}
            (d / "j.json").write_text(json.dumps(spec))
            client = ig.ImageClient(cache_dir=d / "cache", transport=FakeAPI([400]))
            s = batch.run_batch(batch.load_jobs(d / "j.json"), client)
            self.assertEqual((s["ok"], s["failed"]), (0, 2))

    def test_new_batch_is_not_blocked_by_old_ledger(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            api, made = FakeAPI(), []

            def client(**kw):  # run_batch 가 만드는 클라이언트를 가짜 전송으로 바꾼다
                made.append(real(cache_dir=d / "cache", transport=api, **kw))
                return made[-1]

            real = ig.ImageClient
            real(cache_dir=d / "cache", transport=api).generate("old one")
            real(cache_dir=d / "cache", transport=api).generate("old two")
            spec = {"out": "o", "max_calls": 2, "jobs": [{"name": "a", "prompt": "x"}, {"name": "b", "prompt": "y"}]}
            (d / "j.json").write_text(json.dumps(spec))
            with mock.patch.object(ig, "ImageClient", client):
                s = batch.run_batch(batch.load_jobs(d / "j.json"))
                self.assertEqual((s["ok"], s["failed"], s["new_calls"]), (2, 0, 2))
                spec.update(max_total_calls=4, jobs=[{"name": "c", "prompt": "z"}])
                (d / "j.json").write_text(json.dumps(spec))
                s = batch.run_batch(batch.load_jobs(d / "j.json"))
            self.assertEqual((s["ok"], s["failed"]), (0, 1))
            self.assertIn("max_total_calls", s["results"][0]["error"])

    def test_dry_run_makes_no_calls(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            (d / "j.json").write_text(json.dumps({"jobs": [{"name": "a", "prompt": "x", "style": "thumbnail"}]}))
            api = FakeAPI()
            s = batch.run_batch(batch.load_jobs(d / "j.json"), ig.ImageClient(cache_dir=d / "c", transport=api), dry_run=True)
            self.assertEqual(len(api.calls), 0)
            self.assertEqual(s["results"][0]["params"]["size"], "1536x864")
            self.assertFalse((d / "out").exists())

    def test_cycle_and_duplicate_names_rejected(self):
        with self.assertRaises(ValueError):
            batch.plan_waves([{"name": "a", "prompt": "", "refs": ["@b"]}, {"name": "b", "prompt": "", "refs": ["@a"]}])
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "j.json"
            p.write_text(json.dumps([{"name": "a", "prompt": ""}, {"name": "a", "prompt": ""}]))
            with self.assertRaises(ValueError):
                batch.load_jobs(p)


def disc(size=64, r=20, color=(255, 0, 0, 255), center=None):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    cx, cy = center or (size // 2, size // 2)
    ImageDraw.Draw(im).ellipse((cx - r, cy - r, cx + r, cy + r), fill=color)
    return im


class PostTests(unittest.TestCase):
    def test_clean_alpha_snaps_and_bleeds(self):
        a = np.zeros((8, 8, 4), np.uint8)
        a[2:6, 2:6] = (200, 10, 10, 253)  # API 가 주는 '거의 불투명'
        a[0, 0] = (255, 255, 255, 3)      # 옅은 얼룩
        out = np.asarray(post.clean_alpha(Image.fromarray(a, "RGBA")))
        self.assertEqual(out[3, 3, 3], 255)
        self.assertEqual(out[0, 0, 3], 0)
        self.assertEqual(tuple(out[1, 3, :3]), (200, 10, 10))  # 투명한 이웃에 색이 번져 들어감

    def test_despeckle_removes_small_islands(self):
        im = disc()
        im.putpixel((2, 2), (0, 255, 0, 255))
        out = post.remove_small_islands(im, 16)
        self.assertEqual(out.getpixel((2, 2))[3], 0)
        self.assertEqual(out.getpixel((32, 32))[3], 255)

    def test_label_fallback_counts_components(self):
        m = np.zeros((10, 10), bool)
        m[1:3, 1:3] = True
        m[6:9, 6:9] = True
        self.assertEqual(post._label(m)[1], 2)

    def test_chroma_key_removes_border_background_only(self):
        im = Image.new("RGB", (64, 64), (0, 200, 0))
        d = ImageDraw.Draw(im)
        d.ellipse((12, 12, 52, 52), fill=(200, 30, 30))
        d.rectangle((28, 28, 36, 36), fill=(0, 200, 0))  # 물체 안의 같은 색
        out = post.chroma_key(im)
        self.assertEqual(out.getpixel((1, 1))[3], 0)
        self.assertEqual(out.getpixel((20, 32))[3], 255)
        self.assertEqual(out.getpixel((32, 32))[3], 255)

    def test_trim_and_pad(self):
        im = disc(64, 10, center=(20, 30))
        self.assertEqual(post.content_bbox(im), (10, 20, 31, 41))
        self.assertEqual(post.trim(im).size, (21, 21))
        self.assertEqual(post.trim(im, pad=4).size, (29, 29))

    def test_fit_modes_and_roblox_limit(self):
        im = Image.new("RGBA", (200, 100), (1, 2, 3, 255))
        self.assertEqual(post.fit(im, 64).size, (64, 64))
        self.assertEqual(post.fit(im, 64).getpixel((0, 0))[3], 0)       # contain: 위아래 투명 여백
        self.assertEqual(post.fit(im, 64, mode="cover").getpixel((0, 0))[3], 255)
        self.assertEqual(post.fit(im, 64, mode="max").size, (64, 32))
        self.assertEqual(post.fit(im, "50x20", mode="stretch").size, (50, 20))
        with self.assertRaises(ValueError):
            post.fit(im, 2048)
        self.assertEqual(post.fit(im, 2048, max_side=4096, mode="max").size, (200, 100))  # 키우지 않음

    def test_slice_align_pack_roundtrip(self):
        sheet = Image.new("RGBA", (128, 64), (0, 0, 0, 0))
        for i in range(8):  # 4x2 칸, 칸마다 다른 위치·크기의 원
            sheet.alpha_composite(disc(32, 6 + i % 3, color=(30 * i, 100, 200, 255), center=(14 + i % 4, 16)),
                                  ((i % 4) * 32, (i // 4) * 32))
        frames = post.slice_grid(sheet, 4, 2)
        self.assertEqual(len(frames), 8)
        self.assertEqual(frames[0].size, (32, 32))
        self.assertEqual(len(post.slice_auto(sheet, 4, 2)), 8)
        cells = post.detect_cells(sheet, min_gap=2)
        self.assertEqual((len(cells["cols"]), len(cells["rows"])), (4, 2))
        al = post.align_frames(frames, anchor="bottom", pad=2)
        self.assertEqual(len({f.size for f in al}), 1)
        bottoms = {post.content_bbox(f)[3] for f in al}
        self.assertEqual(len(bottoms), 1)  # 발 위치가 같다
        atlas, coords = post.pack_atlas(al, pad=2)
        self.assertEqual(len(coords["frames"]), 8)
        fr = coords["frames"]["frame_05"]
        cut = atlas.crop((fr["x"], fr["y"], fr["x"] + fr["w"], fr["y"] + fr["h"]))
        self.assertEqual(np.abs(np.asarray(cut).astype(int) - np.asarray(al[5]).astype(int)).max(), 0)
        with self.assertRaises(ValueError):
            post.pack_atlas([Image.new("RGBA", (600, 600))] * 4)

    def test_gif_and_frame_differences(self):
        frames = [disc(32, 5 + i) for i in range(4)]
        with tempfile.TemporaryDirectory() as d:
            p = post.frames_to_gif(frames, Path(d) / "a.gif", 50)
            g = Image.open(p)
            self.assertEqual(g.n_frames, 4)
        self.assertTrue(all(x > 0 for x in post.frame_differences(frames)))
        self.assertEqual(post.frame_differences([frames[0], frames[0]]), [0.0, 0.0])

    def test_seam_score_and_make_seamless(self):
        y, x = np.mgrid[0:128, 0:128].astype(np.float32)
        tile = 127 + 100 * np.sin(2 * np.pi * x / 128) * np.cos(2 * np.pi * 2 * y / 128)  # 주기 무늬
        good = Image.fromarray(np.dstack([tile] * 3).astype(np.uint8))
        ramp = Image.fromarray(np.dstack([x * 2] * 3).astype(np.uint8))  # 왼→오 밝아짐: 이음매가 크다
        self.assertLess(post.seam_score(good)["ratio"], 1.6)
        bad = post.seam_score(ramp)["ratio"]
        self.assertGreater(bad, 50)
        fixed = post.make_seamless(ramp, 0.25, keep_size=False)
        self.assertEqual(fixed.size, (96, 96))
        self.assertLess(post.seam_score(fixed)["ratio_x"], bad / 10)
        self.assertEqual(post.tile_preview(good, 3, 2).size, (384, 256))

    def test_reduce_palette(self):
        rng = np.random.default_rng(0)
        a = rng.integers(0, 256, (32, 32, 4), dtype=np.uint8)
        im = Image.fromarray(a, "RGBA")
        out = post.reduce_palette(im, 8)
        self.assertLessEqual(post.count_colors(out), 8)
        self.assertEqual(set(np.unique(np.asarray(out)[..., 3])) - {0, 255}, set())
        pal = [(0, 0, 0), (255, 255, 255)]
        out2 = post.reduce_palette(im, palette=pal)
        cols = {tuple(c) for c in np.asarray(out2)[np.asarray(out2)[..., 3] > 0][:, :3]}
        self.assertLessEqual(cols, set(pal))

    def test_outline_grows_canvas_and_adds_ring(self):
        im = disc(64, 20)
        out = post.outline(im, 4, (255, 255, 255, 255))
        self.assertEqual(out.size, (72, 72))
        self.assertEqual(out.getpixel((36, 36)), (255, 0, 0, 255))
        ring = out.getpixel((36 - 22, 36))  # 원 바로 바깥
        self.assertEqual(ring[:3], (255, 255, 255))
        self.assertGreater(ring[3], 200)
        self.assertEqual(out.getpixel((1, 1))[3], 0)

    def test_parse_steps_and_process_file_updates_manifest(self):
        steps = post.parse_steps("clean_alpha,trim:pad=2,fit:size=16;mode=contain")
        self.assertEqual(steps, [("clean_alpha", {}), ("trim", {"pad": 2}), ("fit", {"size": 16, "mode": "contain"})])
        self.assertEqual(post.parse_steps([{"op": "trim", "pad": 1}, "pad_square"]), [("trim", {"pad": 1}), ("pad_square", {})])
        with self.assertRaises(ValueError):
            post.parse_steps("nope")
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "x.png"
            disc().save(p)
            ig.write_manifest(p, {"ai_generated": True})
            out = post.process_file(p, steps)
            self.assertEqual(Image.open(out).size, (16, 16))
            self.assertTrue((Path(d) / "x.raw.png").exists())
            m = json.loads((Path(d) / "x.json").read_text())
            self.assertEqual(m["post"][1], {"op": "trim", "pad": 2})
            self.assertEqual(m["final_size"], [16, 16])
            self.assertTrue(m["ai_generated"])

    def test_contact_sheet(self):
        self.assertEqual(post.contact_sheet([disc()] * 5, cols=4, cell=64).size, (256, 128))


if __name__ == "__main__":
    unittest.main()
