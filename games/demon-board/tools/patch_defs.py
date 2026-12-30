#!/usr/bin/env python3
"""Roblox 타입 정의 파일을 검사기(rbxcheck)가 쓰기 좋게 보강한다.

luau-lsp는 Instance.new("Part")가 Part를 돌려준다는 것 같은 사실을 내부 코드로 알려 주는데,
공식 Luau 분석기에는 그 코드가 없다. 그래서 같은 내용을 타입 선언으로 풀어 써 준다.
선언이 너무 많으면 분석기가 포기하므로, 소스에서 실제로 쓰는 이름만 넣는다.
  usage: patch_defs.py <globalTypes.d.luau> <out.d.luau> <source dir>...
"""
import json
import os
import re
import sys

src_path, out_path, source_dirs = sys.argv[1], sys.argv[2], sys.argv[3:]
src = open(src_path, encoding="utf-8").read()
first, rest = src.split("\n", 1)
meta = json.loads(first[len("--#METADATA#"):])
declared = set(re.findall(r"^declare extern type (\w+)", rest, flags=re.M))

used_classes, used_services = set(), set()
for d in source_dirs:
    for dp, _, files in os.walk(d):
        for f in files:
            if f.endswith((".luau", ".lua")):
                text = open(os.path.join(dp, f), encoding="utf-8").read()
                used_classes.update(re.findall(r'Instance\.new\(\s*"(\w+)"', text))
                used_services.update(re.findall(r'GetService\(\s*"(\w+)"', text))

unknown = sorted(c for c in used_classes if c not in declared)
unknown += sorted(s for s in used_services if s not in declared)
not_creatable = sorted(c for c in used_classes if c in declared and c not in meta["CREATABLE_INSTANCES"])
not_service = sorted(s for s in used_services if s in declared and s not in meta["SERVICES"])
classes = sorted(c for c in used_classes if c in declared)
services = sorted(s for s in used_services if s in declared)

# 1) Instance.new("ClassName") -> ClassName
old_new = "\tnew: ((className: string, parent: Instance?) -> Instance),"
assert old_new in rest, "Instance.new declaration not found"
parts = [f'((className: "{c}", parent: Instance?) -> {c})' for c in classes]
parts.append("((className: string, parent: Instance?) -> Instance)")
rest = rest.replace(old_new, "\tnew: " + " & ".join(parts) + ",", 1)

# 2) game:GetService("Name") -> Name
old_get = "\tfunction GetService(self, className: string): Instance"
assert old_get in rest, "GetService declaration not found"
svc = "".join(f'\tfunction GetService(self, className: "{s}"): {s}\n' for s in services)
rest = rest.replace(old_get, svc + old_get, 1)

# 3) script.Parent 는 실행 중에는 항상 있으므로 nil이 아닌 것으로 본다
old_script = "declare script: LuaSourceContainer\n"
assert old_script in rest, "script declaration not found"
rest = rest.replace(old_script, "", 1)
rest += (
    "\n\ndeclare extern type RbxCheckScript extends LuaSourceContainer with\n"
    "\tParent: Instance\nend\n\ndeclare script: RbxCheckScript\n"
)

open(out_path, "w", encoding="utf-8").write(first + "\n" + rest)
print(f"patched: {len(classes)} class(es), {len(services)} service(s)")
if unknown:
    print("UNKNOWN NAMES (not in Roblox API):", ", ".join(unknown))
if not_creatable:
    print("NOT CREATABLE with Instance.new:", ", ".join(not_creatable))
if not_service:
    print("NOT A SERVICE:", ", ".join(not_service))
if unknown or not_creatable or not_service:
    sys.exit(1)
