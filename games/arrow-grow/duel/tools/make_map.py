#!/usr/bin/env python3
"""Rojo가 만든 sourcemap.json을 검사기가 읽는 표(모듈 경로, 파일, 종류)로 바꾼다.
  usage: make_map.py <sourcemap.json> <out.tsv> <project root>
"""
import json
import os
import sys

sm_path, out_path, project_root = sys.argv[1], sys.argv[2], sys.argv[3]
root = json.load(open(sm_path, encoding="utf-8"))
rows = []


def walk(node, path):
    files = [f for f in node.get("filePaths", []) if f.endswith((".luau", ".lua"))]
    cls = node.get("className")
    if files and cls in ("ModuleScript", "Script", "LocalScript"):
        kind = "module" if cls == "ModuleScript" else "script"
        rows.append((path, os.path.join(project_root, files[0]), kind))
    for child in node.get("children", []):
        walk(child, path + "/" + child["name"])


walk(root, "game")
with open(out_path, "w", encoding="utf-8") as f:
    for r in rows:
        f.write("\t".join(r) + "\n")
print(f"{len(rows)} script(s) mapped")
