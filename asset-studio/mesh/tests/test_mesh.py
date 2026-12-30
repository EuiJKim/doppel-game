"""자동 시험.  asset-studio 폴더에서:  .venv/bin/python -m unittest discover -s mesh/tests -t . -v

블렌더(bpy)를 실제로 돌린다. 전체 약 5초.
"""

import json
import os
import struct
import tempfile
import unittest

import numpy as np

from mesh import approx, build, export, ops, parts, preview, validate
from mesh.core import MeshData, bl_to_rbx, from_bpy, rbx_to_bl, reset_scene, to_bpy
from mesh.parts import Kit, euler, orient, unit_shape


def cube(size=2.0) -> MeshData:
    v, f = unit_shape("Block")
    return MeshData("cube", v * size, f, np.tile(np.array([200, 50, 50], np.uint8), (len(f), 1)))


class CoreTests(unittest.TestCase):
    def test_axis_roundtrip_keeps_handedness(self):
        p = np.array([[1.0, 2.0, 3.0]])
        np.testing.assert_allclose(bl_to_rbx(rbx_to_bl(p)), p)
        np.testing.assert_allclose(rbx_to_bl(np.array([0.0, 1.0, 0.0])), [0, 0, 1])  # 로블록스의 위 = 블렌더의 Z
        m = np.stack([rbx_to_bl(np.eye(3)[i]) for i in range(3)])
        self.assertAlmostEqual(np.linalg.det(m), 1.0)

    def test_bpy_roundtrip(self):
        reset_scene()
        m = cube()
        back = from_bpy(to_bpy(m))
        self.assertEqual(back.tri_count, 12)
        np.testing.assert_allclose(sorted(map(tuple, np.round(back.v, 5))), sorted(map(tuple, m.v)))
        np.testing.assert_array_equal(back.cc[0, 0], [200, 50, 50])
        self.assertGreater(validate.signed_volume(back), 0)

    def test_corner_normals_smooth_angle(self):
        m = cube()
        flat = m.corner_normals()
        np.testing.assert_allclose(flat[:, 0], m.face_normals())
        m.smooth_angle = 100.0
        smooth = m.corner_normals()
        self.assertFalse(np.allclose(smooth[:, 0], m.face_normals()))
        np.testing.assert_allclose(np.linalg.norm(smooth, axis=2), 1.0, atol=1e-9)


class PartsTests(unittest.TestCase):
    def test_unit_shapes_closed_and_outward(self):
        volumes = {"Block": 1.0, "Wedge": 0.5, "CornerWedge": 1 / 3}
        for shape in parts.SHAPES:
            v, f = unit_shape(shape)
            m = MeshData(shape, v, f)
            es = validate.edge_stats(m)
            self.assertEqual((es["boundary"], es["nonmanifold"], es["flipped"]), (0, 0, 0), shape)
            if shape in volumes:
                self.assertAlmostEqual(validate.signed_volume(m), volumes[shape], places=9)
            else:
                self.assertGreater(validate.signed_volume(m), 0.4)
            np.testing.assert_allclose(np.abs(v).max(axis=0), 0.5, atol=1e-9)

    def test_shape_orientation_contract(self):
        v, _ = unit_shape("Wedge")
        top = v[v[:, 1] > 0]
        self.assertTrue((top[:, 2] > 0).all())  # 높은 모서리는 +Z
        v, _ = unit_shape("CornerWedge")
        np.testing.assert_allclose(v[v[:, 1] > 0], [[0.5, 0.5, -0.5]])  # 꼭대기는 (+X, -Z)

    def test_euler_matches_cframe_angles(self):
        # CFrame.Angles(0, pi/2, 0) 은 -Z(앞)를 -X 로 돌린다
        np.testing.assert_allclose(euler(0, 90, 0) @ [0, 0, -1], [-1, 0, 0], atol=1e-12)
        np.testing.assert_allclose(euler(90, 0, 0) @ [0, 1, 0], [0, 0, 1], atol=1e-12)
        np.testing.assert_allclose(euler(10, 20, 30), euler(10, 0, 0) @ euler(0, 20, 0) @ euler(0, 0, 30))
        r = orient(up="+z", back="-x")
        self.assertAlmostEqual(np.linalg.det(r), 1.0)
        np.testing.assert_allclose(r @ [0, 1, 0], [0, 0, 1])

    def test_pyramid_apex_at_centre(self):
        k = Kit("p").pyramid((4, 2), 3, (1, 0, 0), yaw=30)
        for p in k.parts:
            pts = k._world_points(p)
            np.testing.assert_allclose(pts[pts[:, 1] > 1], [[1, 3, 0]], atol=1e-9)
        lo, hi = k.bounds()
        self.assertAlmostEqual(lo[1], 0)

    def test_dict_roundtrip_and_ground(self):
        k = Kit("k").block((2, 2, 2), (5, 3, 1)).cylinder(4, 1, (5, 6, 1), axis="y").wedge((1, 1, 2), (5, 3, 3), (0, 45, 10), "#ff8800", "Wood", transparency=0.5, collide=False)
        k.attach("Hand", (5, 3, 1), (0, 90, 0))
        k.ground()
        lo, hi = k.bounds()
        self.assertAlmostEqual(lo[1], 0)
        self.assertAlmostEqual(lo[0] + hi[0], 0)
        d = json.loads(json.dumps(k.to_dict()))
        self.assertEqual(d["format"], "partkit")
        self.assertEqual(len(d["parts"][0]["cframe"]), 12)
        self.assertNotIn("material", d["parts"][0])  # 기본값은 쓰지 않는다
        self.assertEqual(d["parts"][2]["canCollide"], False)
        k2 = Kit.from_dict(d)
        np.testing.assert_allclose(k2.bounds()[1], k.bounds()[1], atol=1e-3)
        self.assertEqual(k2.to_dict()["parts"], d["parts"])
        self.assertEqual(k2.to_dict()["attachments"], d["attachments"])
        self.assertTrue(validate.check_kit(k2).ok)

    def test_cylinder_axis(self):
        k = Kit("c").cylinder(6, 1, axis="y")
        np.testing.assert_allclose(k.bounds()[1], [0.5, 3, 0.5], atol=1e-9)
        k = Kit("c").cylinder(6, 1, axis="z")
        np.testing.assert_allclose(k.bounds()[1], [0.5, 0.5, 3], atol=1e-9)

    def test_kit_validation_catches_errors(self):
        k = Kit("bad").block((1, 1, 1))
        k.parts[0]["size"] = [3000, 1, 1]
        self.assertFalse(validate.check_kit(k).ok)
        k = Kit("bad").block((1, 1, 1))
        k.parts[0]["rot"] = np.diag([1, 1, -1.0])  # 거울상은 CFrame 으로 나타낼 수 없다
        self.assertFalse(validate.check_kit(k).ok)
        with self.assertRaises(ValueError):
            Kit("bad").block((1, 1, 1), material="Butter")


class GeneratorTests(unittest.TestCase):
    def test_all_generators_valid_and_within_budget(self):
        for kind in build.GENERATORS:
            a = build.make(kind, seed=11)
            rm, rk = validate.check_mesh(a.mesh), validate.check_kit(a.kit)
            self.assertTrue(rm.ok, rm.text())
            self.assertTrue(rk.ok, rk.text())
            self.assertLessEqual(a.mesh.tri_count, build.DEFAULT_TRIS[kind], kind)
            self.assertEqual(rm.stats["boundary"], 0, f"{kind}: {rm.text()}")
            lo, _ = a.mesh.bounds()
            self.assertAlmostEqual(lo[1], 0, places=3, msg=kind)
            self.assertAlmostEqual(a.kit.bounds()[0][1], 0, places=3, msg=kind)

    def test_seed_is_deterministic_and_varies(self):
        a, b, c = build.make("rock", seed=5), build.make("rock", seed=5), build.make("rock", seed=6)
        np.testing.assert_allclose(a.mesh.v, b.mesh.v)
        self.assertEqual(a.kit.to_dict(), b.kit.to_dict())
        self.assertFalse(a.mesh.v.shape == c.mesh.v.shape and np.allclose(a.mesh.v, c.mesh.v))

    def test_budget_is_respected(self):
        for kind, budget in (("rock", 40), ("tree", 120), ("terrain", 200), ("creature", 300), ("tower", 250)):
            a = build.make(kind, seed=2, tris=budget)
            self.assertLessEqual(a.mesh.tri_count, budget, kind)
            self.assertGreater(a.mesh.tri_count, budget * 0.4, kind)

    def test_params(self):
        a = build.make("pine", seed=1, height=30.0, tiers=4)
        self.assertAlmostEqual(a.mesh.size()[1], 30.0, places=3)
        self.assertEqual(len(a.kit.parts), 1 + 4 * 4)


class OpsTests(unittest.TestCase):
    def test_decimate_to_budget(self):
        a = build.make("terrain", seed=1, tris=900)
        d = ops.decimate_to(a.mesh, 300)
        self.assertLessEqual(d.tri_count, 300)
        self.assertGreater(d.tri_count, 150)
        np.testing.assert_allclose(d.size(), a.mesh.size(), rtol=0.1)

    def test_normalize(self):
        m = ops.transform(cube(), offset=(5, 7, -3))
        n = ops.normalize(m, height=10)
        np.testing.assert_allclose(n.bounds()[0], [-5, 0, -5], atol=1e-9)
        np.testing.assert_allclose(n.size(), [10, 10, 10])

    def test_weld(self):
        a = build.make("crate", seed=1).mesh
        doubled = MeshData("d", a.v[a.f].reshape(-1, 3), np.arange(len(a.f) * 3).reshape(-1, 3), a.cc)
        self.assertEqual(ops.weld(doubled).tri_count, a.tri_count)
        self.assertLess(ops.weld(doubled).vert_count, doubled.vert_count)

    def test_palette_atlas_and_texture_bake(self):
        a = build.make("hut", seed=1).mesh
        m, img = ops.palette_atlas(a)
        self.assertLessEqual(max(img.size), 64)
        px = np.asarray(img)
        want = a.cc.astype(float).mean(axis=1).round().astype(np.uint8)
        uv = m.uv[:, 0]
        got = px[(uv[:, 1] * img.size[1]).astype(int), (uv[:, 0] * img.size[0]).astype(int), :3]
        np.testing.assert_array_equal(got, want)
        u = ops.auto_uv(cube())
        self.assertEqual(u.uv.shape, (12, 3, 2))
        self.assertTrue((u.uv >= 0).all() and (u.uv <= 1).all())
        baked, tex = ops.bake_texture(u, 64)
        centre = np.asarray(tex)[32, 32, :3].astype(int)
        self.assertLess(np.abs(centre - [200, 50, 50]).max(), 3)

    def test_ao_darkens_cavity_only(self):
        k = Kit("u").block((6, 1, 6), (0, 0.5, 0)).block((1, 4, 6), (-2.5, 3, 0)).block((1, 4, 6), (2.5, 3, 0))
        m = k.to_mesh()
        m.set_face_colors((200, 200, 200))
        ao = ops.bake_ao(m, 0.8, rays=32)
        fn, cen = m.face_normals(), m.v[m.f].mean(axis=1)
        floor = (fn[:, 1] > 0.9) & (np.abs(cen[:, 1] - 1) < 1e-6)
        tops = (fn[:, 1] > 0.9) & (cen[:, 1] > 4.9)
        self.assertLess(ao.cc[floor].mean(), ao.cc[tops].mean() - 20)
        self.assertGreater(ao.cc[tops].mean(), 195)

    def test_quantize_colors(self):
        a = build.make("terrain", seed=3).mesh
        q = ops.quantize_colors(a, 8)
        self.assertLessEqual(len(np.unique(q.cc.reshape(-1, 3), axis=0)), 8)


class ValidateTests(unittest.TestCase):
    def test_limits(self):
        self.assertTrue(validate.check_mesh(cube()).ok)
        big = ops.transform(cube(), scale=2000)
        self.assertIn("size_max", [i.code for i in validate.check_mesh(big).issues])
        flat = cube()
        flat.v[:, 1] = 0
        self.assertFalse(validate.check_mesh(flat).ok)
        inside_out = cube()
        inside_out.f = inside_out.f[:, ::-1]
        self.assertIn("inside_out", [i.code for i in validate.check_mesh(inside_out).issues])
        holed = cube()
        holed.f, holed.cc = holed.f[:-1], holed.cc[:-1]
        self.assertIn("watertight", [i.code for i in validate.check_mesh(holed).issues])
        many = MeshData("many", np.random.default_rng(0).random((9, 3)), np.tile([[0, 1, 2]], (validate.MAX_TRIS + 1, 1)))
        self.assertIn("tris", [i.code for i in validate.check_mesh(many).issues])

    def test_texture_limits(self):
        from PIL import Image

        self.assertTrue(validate.check_texture(Image.new("RGBA", (1024, 1024))).ok)
        self.assertFalse(validate.check_texture(Image.new("RGBA", (2048, 16))).ok)  # EditableImage 한도
        self.assertTrue(validate.check_texture(Image.new("RGBA", (2048, 16)), target="upload").ok)  # 업로드는 경고만
        self.assertFalse(validate.check_texture(Image.new("RGBA", (4097, 1)), target="upload").ok)


class ExportTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def test_mesh_blob_roundtrip(self):
        for kind in ("rock", "creature"):
            m = build.make(kind, seed=3).mesh
            if kind == "rock":
                m, _ = ops.palette_atlas(m)
            blob = export.encode_mesh(m)
            d = export.decode_mesh(blob)
            self.assertEqual(blob[:4], b"MKB1")
            self.assertEqual(struct.unpack_from("<I", blob, 24)[0], m.tri_count)
            tol = float(m.size().max()) / 65535 + 1e-6
            np.testing.assert_allclose(d["positions"][d["tri_positions"]], m.v[m.f], atol=tol)
            np.testing.assert_array_equal(d["colors"][d["tri_colors"]][:, :, :3], m.cc)
            cos = np.einsum("ijk,ijk->ij", d["normals"][d["tri_normals"]], m.corner_normals())
            self.assertGreater(cos.min(), 0.999)
            if m.uv is not None:
                np.testing.assert_allclose(d["uvs"][d["tri_uvs"]], m.uv, atol=1e-4)

    def test_image_blob_roundtrip_both_modes(self):
        from PIL import Image

        rng = np.random.default_rng(1)
        noisy = rng.integers(0, 256, (9, 13, 4), dtype=np.uint8)
        flatimg = np.zeros((40, 600, 4), np.uint8)
        flatimg[..., 3] = 255
        flatimg[10:20, :, 0] = 200
        for arr, mode in ((noisy, 0), (flatimg, 1)):
            blob = export.encode_image(Image.fromarray(arr, "RGBA"))
            self.assertEqual(blob[8], mode)
            np.testing.assert_array_equal(export.decode_image(blob), arr)
        self.assertLess(len(export.encode_image(Image.fromarray(flatimg, "RGBA"))), 400)

    def test_files_reload_with_same_bounds(self):
        import trimesh

        a = build.make("tree", seed=4)
        done = export.export_all(a, self.tmp.name)
        self.assertEqual(set(done), {"fbx", "glb", "obj", "mesh_luau", "parts_luau", "parts_json"})
        lo, hi = a.mesh.bounds()
        for fmt in ("glb", "obj"):
            loaded = trimesh.load(done[fmt][0], force="mesh", process=False)
            self.assertEqual(len(loaded.faces), a.mesh.tri_count, fmt)
            # 파일 좌표가 그대로 로블록스 좌표(Y-up, 스터드)여야 한다
            np.testing.assert_allclose(loaded.bounds, [lo, hi], atol=2e-3, err_msg=fmt)
        with open(done["fbx"][0], "rb") as fh:
            self.assertTrue(fh.read(20).startswith(b"Kaydara FBX Binary"))
        with open(done["parts_json"][0], encoding="utf-8") as fh:
            self.assertEqual(Kit.from_dict(json.load(fh)).to_dict()["parts"], a.kit.to_dict()["parts"])

    def test_fbx_reimport_matches(self):
        import bpy

        a = build.make("rock", seed=3)
        path = export.export_fbx(a.mesh, os.path.join(self.tmp.name, "r.fbx"))
        reset_scene()
        bpy.ops.import_scene.fbx(filepath=path)
        obj = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
        back = from_bpy(obj)
        self.assertEqual(back.tri_count, a.mesh.tri_count)
        np.testing.assert_allclose(back.bounds(), a.mesh.bounds(), atol=2e-3)

    def test_luau_writer(self):
        self.assertEqual(export.to_luau({"a": [1, 2.5, True], "s": 'q"x'}, 1), '{ a = { 1, 2.5, true }, s = "q\\"x" }')
        k = build.make("sword", seed=1).kit
        path = export.write_kit_module(k, os.path.join(self.tmp.name, "S.luau"))
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
        self.assertIn('format = "partkit"', text)
        self.assertIn("attachments", text)
        self.assertEqual(text.count("shape ="), len(k.parts))


class PreviewAndApproxTests(unittest.TestCase):
    def test_preview_renders_something(self):
        a = build.make("crate", seed=1)
        with tempfile.TemporaryDirectory() as tmp:
            img = preview.compare(a.mesh, a.kit, os.path.join(tmp, "p.png"), res=64, samples=4)
            self.assertEqual(img.size, (4 * 64 + 5 * 4, 2 * 64 + 3 * 4))
            px = np.asarray(img).reshape(-1, 3).astype(int)
            self.assertGreater(len(np.unique(px // 16, axis=0)), 12)  # 한 가지 색으로만 찬 그림이 아니다
            brown = (px[:, 0] > px[:, 2] + 25).mean()
            self.assertGreater(brown, 0.05)  # 나무색 상자가 보인다
            self.assertLess(os.path.getsize(os.path.join(tmp, "p.png")), 200_000)

    def test_voxel_approx(self):
        a = build.make("rock", seed=3)
        k = approx.voxel_kit(a.mesh, target_cells=8)
        self.assertTrue(validate.check_kit(k).ok)
        self.assertGreater(len(k.parts), 3)
        self.assertLess(len(k.parts), 300)
        vol_mesh = validate.signed_volume(a.mesh)
        vol_kit = sum(np.prod(p["size"]) for p in k.parts)
        self.assertLess(abs(vol_kit - vol_mesh) / vol_mesh, 0.25)


if __name__ == "__main__":
    unittest.main()
