"""Lune 시험에 쓸 견본 자료를 만든다. asset-studio 폴더에서:
   .venv/bin/python roblox-runtime/tests/make_fixtures.py
파이썬 쪽 인코더(mesh/export.py)가 만든 자료와, 파이썬 쪽 디코더가 읽은 정답을 함께 적어 둔다.
Lune 시험은 Luau 디코더(Codec.luau)가 같은 정답을 내는지 본다.
"""

import base64
import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from mesh import build, export, ops  # noqa: E402

out = os.path.join(HERE, "fixtures")
os.makedirs(out, exist_ok=True)

rock = build.make("rock", seed=7, tris=60)
mesh, image = ops.palette_atlas(rock.mesh)
export.write_mesh_module(mesh, os.path.join(out, "RockMesh.luau"), rock.kit)
crate = build.make("crate", seed=1)
export.write_kit_module(crate.kit, os.path.join(out, "CrateParts.luau"))
pine = build.make("pine", seed=2)
export.write_kit_module(pine.kit, os.path.join(out, "PineParts.luau"))

dec = export.decode_mesh(export.encode_mesh(mesh))
rng = np.random.default_rng(5)
noisy = rng.integers(0, 256, size=(5, 7, 4), dtype=np.uint8)
from PIL import Image  # noqa: E402

noisy_img = Image.fromarray(noisy, "RGBA")
export.write_image_module(noisy_img, os.path.join(out, "NoiseImage.luau"), "noise")


def flat(a, nd=6):
    return [round(float(x), nd) for x in np.asarray(a).ravel()]


b64_cases = []
for n in (0, 1, 2, 3, 4, 5, 31, 64):
    raw = bytes(rng.integers(0, 256, size=n, dtype=np.uint8))
    enc = base64.b64encode(raw).decode()
    b64_cases.append({"text": enc, "bytes": list(raw)})
    b64_cases.append({"text": enc.rstrip("="), "bytes": list(raw)})

expected = {
    "base64": b64_cases,
    "mesh": {
        "triangles": int(mesh.tri_count),
        "positions": flat(dec["positions"]),
        "normals": flat(dec["normals"]),
        "colors": [int(x) for x in dec["colors"].ravel()],
        "uvs": flat(dec["uvs"]),
        "triPositions": [int(x) + 1 for x in dec["tri_positions"].ravel()],
        "triNormals": [int(x) + 1 for x in dec["tri_normals"].ravel()],
        "triColors": [int(x) + 1 for x in dec["tri_colors"].ravel()],
        "triUVs": [int(x) + 1 for x in dec["tri_uvs"].ravel()],
    },
    "atlas": {"width": image.size[0], "height": image.size[1], "pixels": [int(x) for x in np.asarray(image.convert("RGBA")).ravel()]},
    "noise": {"width": 7, "height": 5, "pixels": [int(x) for x in noisy.ravel()]},
    "crate": {"parts": len(crate.kit.parts)},
    "pine": {"parts": len(pine.kit.parts), "boundsMin": flat(pine.kit.bounds()[0], 4), "boundsMax": flat(pine.kit.bounds()[1], 4)},
}
with open(os.path.join(out, "expected.json"), "w", encoding="utf-8") as fh:
    json.dump(expected, fh, separators=(",", ":"))
print("fixtures ->", out, {k: os.path.getsize(os.path.join(out, k)) for k in sorted(os.listdir(out))})
