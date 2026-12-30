"""견본 만들기. `python -m mesh samples` 가 부른다.

samples/
  preview/<이름>.png      윗줄 메시, 아랫줄 파트 조합 (원근·앞·옆·위)
  files/<이름>.fbx|glb|obj   (A) 업로드용
  luau/<이름>Mesh.luau    (B) meshkit 자료 (+ 대체물 partkit 포함)
  luau/<이름>Parts.luau   (C) partkit 자료
  partkit/<이름>.partkit.json   (C) 같은 내용의 JSON
  README.md               표
"""

from __future__ import annotations

import os
import shutil

from . import build, export, ops, preview, validate

# (종류, 씨앗, 매개변수, 팔레트 텍스처 사용 여부)
SAMPLES = [
    ("rock", 3, {}, False),
    ("crate", 1, {}, False),
    ("barrel", 0, {}, False),
    ("pine", 2, {}, False),
    ("tree", 4, {}, False),
    ("sword", 1, {}, False),
    ("axe", 0, {}, False),
    ("hut", 1, {}, True),
    ("tower", 2, {}, False),
    ("terrain", 5, {}, False),
    ("creature", 1, {}, False),
]


def build_all(out: str) -> list[dict]:
    rows = []
    for sub in ("preview", "files", "luau", "partkit"):
        shutil.rmtree(os.path.join(out, sub), ignore_errors=True)
        os.makedirs(os.path.join(out, sub))
    for kind, seed, params, atlas in SAMPLES:
        asset = build.make(kind, seed=seed, **params)
        mesh = asset.mesh
        if atlas:
            mesh, _ = ops.palette_atlas(mesh)
        cap = kind[:1].upper() + kind[1:]
        rm, rk = validate.check_mesh(mesh), validate.check_kit(asset.kit)
        paths = {
            "fbx": export.export_fbx(mesh, os.path.join(out, "files", f"{kind}.fbx")),
            "glb": export.export_glb(mesh, os.path.join(out, "files", f"{kind}.glb")),
            "obj": export.export_obj(mesh, os.path.join(out, "files", f"{kind}.obj")),
            "mesh_luau": export.write_mesh_module(mesh, os.path.join(out, "luau", f"{cap}Mesh.luau"), asset.kit),
            "parts_luau": export.write_kit_module(asset.kit, os.path.join(out, "luau", f"{cap}Parts.luau")),
            "parts_json": export.write_kit_json(asset.kit, os.path.join(out, "partkit", f"{kind}.partkit.json")),
        }
        with open(paths["mesh_luau"], encoding="utf-8") as fh:
            rs = validate.check_module_size(fh.read(), cap + "Mesh")
        preview.compare(mesh, asset.kit, os.path.join(out, "preview", f"{kind}.png"))
        size = mesh.size()
        row = {
            "kind": kind,
            "seed": seed,
            "tris": mesh.tri_count,
            "budget": asset.info["tris_budget"],
            "parts": len(asset.kit.parts),
            "size": "×".join(f"{s:.1f}" for s in size),
            "texture": "x".join(str(s) for s in mesh.texture.size) if mesh.texture is not None else "-",
            "ok": rm.ok and rk.ok and rs.ok,
            "notes": [f"{i.level}:{i.code}" for i in rm.issues + rk.issues + rs.issues],
            **{k: os.path.getsize(p) for k, p in paths.items()},
        }
        rows.append(row)
        print(f"{kind:9s} 삼각형 {row['tris']:4d}/{row['budget']:4d}  파트 {row['parts']:3d}  meshkit {row['mesh_luau']:6d}B  partkit {row['parts_luau']:6d}B  {'통과' if row['ok'] else '실패'} {row['notes']}", flush=True)
    for name in os.listdir(os.path.join(out, "files")):
        if name.endswith(".mtl"):  # OBJ 의 재질 파일은 쓰지 않는다 (색은 꼭짓점 색에 있다)
            os.remove(os.path.join(out, "files", name))
    _write_table(out, rows)
    return rows


def _kb(n: int) -> str:
    return f"{n / 1024:.1f}"


def _write_table(out: str, rows: list[dict]):
    lines = [
        "# 견본",
        "",
        "`python -m mesh samples` 로 다시 만든다 (asset-studio 폴더에서, 약 1분). 이 파일도 그때 새로 쓰인다.",
        "",
        "- `preview/` 미리보기. 윗줄이 메시, 아랫줄이 파트 조합. 왼쪽부터 원근, 앞(-Z 에서), 옆(+X 에서), 위.",
        "- `files/` (A) 업로드용 FBX · GLB · OBJ. 꼭짓점 색이 들어 있다. `hut` 은 팔레트 텍스처도 들어 있다.",
        "- `luau/*Mesh.luau` (B) 런타임 EditableMesh 용 자료. 실패할 때 쓸 파트 대체물이 같은 파일에 들어 있다.",
        "- `luau/*Parts.luau`, `partkit/*.json` (C) 파트 조합 자료.",
        "",
        "크기 단위는 KB. 「확인」아래 숫자는 모두 이 표를 만들 때 실제 파일에서 잰 값이다.",
        "",
        "| 견본 | 씨앗 | 크기(스터드 x×y×z) | 삼각형 / 예산 | 파트 수 | FBX | GLB | OBJ | (B) meshkit | (C) partkit Luau | 텍스처 | 검사 |",
        "|---|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    for r in rows:
        note = "통과" if r["ok"] else "실패"
        if r["notes"]:
            note += " (" + ", ".join(r["notes"]) + ")"
        lines.append(
            f"| [{r['kind']}](preview/{r['kind']}.png) | {r['seed']} | {r['size']} | {r['tris']} / {r['budget']} | {r['parts']} | {_kb(r['fbx'])} | {_kb(r['glb'])} | {_kb(r['obj'])} | {_kb(r['mesh_luau'])} | {_kb(r['parts_luau'])} | {r['texture']} | {note} |"
        )
    lines += ["", "## 미리보기", ""]
    for r in rows:
        lines += [f"### {r['kind']}", "", f"![{r['kind']}](preview/{r['kind']}.png)", ""]
    with open(os.path.join(out, "README.md"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))
