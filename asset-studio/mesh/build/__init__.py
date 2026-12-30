"""절차적 모델 생성기 모음.

모든 생성기는 make(종류, seed=씨앗, tris=삼각형 예산, **매개변수) 로 부른다.
돌려주는 Asset 에는 두 가지 꼴이 함께 들어 있다.
  mesh — 삼각형 메시 (출력 (A) 업로드용, (B) 런타임 EditableMesh 용)
  kit  — 파트 조합 (출력 (C). (B)가 실패했을 때의 대체물이기도 하다)
"""

from __future__ import annotations

from .common import Asset
from . import buildings, creatures, plants, props, terrain, weapons

GENERATORS = {
    "rock": props.rock,
    "crate": props.crate,
    "barrel": props.barrel,
    "pine": plants.pine,
    "tree": plants.tree,
    "sword": weapons.sword,
    "axe": weapons.axe,
    "hut": buildings.hut,
    "tower": buildings.tower,
    "terrain": terrain.terrain,
    "creature": creatures.creature,
}

# 예산을 주지 않았을 때 쓰는 삼각형 수
DEFAULT_TRIS = {
    "rock": 120,
    "crate": 300,
    "barrel": 400,
    "pine": 160,
    "tree": 320,
    "sword": 500,
    "axe": 400,
    "hut": 700,
    "tower": 900,
    "terrain": 900,
    "creature": 700,
}


def make(kind: str, seed: int = 0, tris: int | None = None, **params) -> Asset:
    if kind not in GENERATORS:
        raise KeyError(f"모르는 종류: {kind}. 가능한 것: {', '.join(GENERATORS)}")
    budget = tris or DEFAULT_TRIS[kind]
    asset = GENERATORS[kind](seed=seed, tris=budget, **params)
    if asset.mesh.tri_count > budget:
        from .. import ops

        asset.mesh = ops.decimate_to(asset.mesh, budget)
    asset.info.update({"kind": kind, "seed": seed, "tris_budget": budget})
    return asset
