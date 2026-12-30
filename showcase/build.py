#!/usr/bin/env python3
"""전시장 자료 만들기.

다른 폴더(asset-studio, games, knowledge)를 읽어서 showcase/ 안에
목록(data/catalog.json)과 사본(thumbs/, media/, models/)을 만든다.
페이지는 이 사본만 본다. 다른 폴더는 읽기만 하고 고치지 않는다.

쓰는 법 (저장소 맨 위에서):
    asset-studio/.venv/bin/python showcase/build.py

표준 라이브러리와 pillow 만 쓴다.
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageSequence

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
GITHUB_BLOB = "https://github.com/EuiJKim/doppel-game/blob/main/"
GITHUB_TREE = "https://github.com/EuiJKim/doppel-game/tree/main/"

THUMB_MAX = 480          # 썸네일 긴 변
MEDIA_MAX = 1280         # 큰 그림 긴 변
THUMB_BUDGET = 5 * 1024 * 1024
GENERATED_DIRS = ("thumbs", "media", "models")   # 빌드 때마다 지우고 새로 만든다
IMAGE_EXT = {".png", ".jpg", ".jpeg", ".webp", ".gif"}

warnings: list[str] = []


def warn(msg: str) -> None:
    warnings.append(msg)
    print("  [주의]", msg, file=sys.stderr)


def rel(p: Path) -> str:
    """저장소 기준 경로 (출처 표시용)."""
    return p.resolve().relative_to(ROOT).as_posix()


def out_rel(p: Path) -> str:
    """showcase 기준 경로 (페이지가 쓰는 상대 경로)."""
    return p.resolve().relative_to(HERE).as_posix()


def kb(n: int) -> str:
    return f"{n / 1024:.1f} KB"


# ---------------------------------------------------------------- 그림 사본

def _flatten(im: Image.Image) -> Image.Image:
    if im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info):
        return im.convert("RGBA")
    return im.convert("RGB")


def has_alpha(im: Image.Image) -> bool:
    if im.mode != "RGBA":
        return False
    return im.getchannel("A").getextrema()[0] < 250


def save_webp(im: Image.Image, dst: Path, max_side: int, quality: int = 80) -> tuple[int, int]:
    """긴 변을 max_side 이하로 줄여 webp 로 저장한다. 키우지는 않는다."""
    im = _flatten(im)
    if max(im.size) > max_side:
        im.thumbnail((max_side, max_side), Image.LANCZOS)
    dst.parent.mkdir(parents=True, exist_ok=True)
    if max(im.size) <= 128:      # 픽셀 그림은 색이 뭉개지지 않게
        im.save(dst, "WEBP", lossless=True)
    else:
        im.save(dst, "WEBP", quality=quality, method=6)
    return im.size


def gif_frame(path: Path, index: int | None = None) -> Image.Image:
    im = Image.open(path)
    n = getattr(im, "n_frames", 1)
    i = n // 2 if index is None else max(0, min(n - 1, index))
    frames = ImageSequence.Iterator(im)
    frame = None
    for k, f in enumerate(frames):
        frame = f.copy()
        if k >= i:
            break
    return frame


def media_entry(src: Path, dst_dir: Path, stem: str, caption: str = "") -> dict:
    """큰 그림 사본을 만든다. GIF 는 움직임을 지키려고 그대로 복사한다."""
    dst_dir.mkdir(parents=True, exist_ok=True)
    if src.suffix.lower() == ".gif":
        dst = dst_dir / f"{stem}.gif"
        shutil.copyfile(src, dst)
        with Image.open(src) as im:
            w, h = im.size
            frames = getattr(im, "n_frames", 1)
        return {"src": out_rel(dst), "w": w, "h": h, "caption": caption,
                "animated": frames > 1, "frames": frames}
    with Image.open(src) as im:
        dst = dst_dir / f"{stem}.webp"
        w, h = save_webp(im, dst, MEDIA_MAX, quality=84)
    return {"src": out_rel(dst), "w": w, "h": h, "caption": caption}


# ---------------------------------------------------------------- 마크다운 읽기

LINK_RE = re.compile(r"\[([^\]]*)\]\(([^)\s]+)\)")


def strip_md(s: str) -> str:
    s = re.sub(r"!\[([^\]]*)\]\([^)]*\)", r"\1", s)
    s = LINK_RE.sub(r"\1", s)
    s = re.sub(r"[`*]", "", s)
    return re.sub(r"\s+", " ", s).strip()


def md_title(text: str, fallback: str) -> str:
    for line in text.splitlines():
        if line.startswith("# "):
            return strip_md(line[2:])
    return fallback


def md_first_paragraph(text: str) -> str:
    """제목 다음에 나오는 첫 문단. 표, 목록, 인용, 코드, 그림은 건너뛴다."""
    buf: list[str] = []
    in_code = False
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("```"):
            in_code = not in_code
            continue
        if in_code:
            continue
        skip = (not s or s.startswith(("#", "|", ">", "- ", "* ", "![", "---"))
                or re.match(r"\d+\. ", s))
        if skip:
            if buf:
                break
            if s.startswith(("## ", "|")):
                return ""             # 제목 바로 뒤가 표나 다음 절이면 첫 문단이 없는 문서다
            continue
        buf.append(s)
    return strip_md(" ".join(buf))


def md_first_quote(text: str) -> str:
    buf: list[str] = []
    for line in text.splitlines():
        s = line.strip()
        if s.startswith(">"):
            buf.append(s.lstrip("> ").strip())
        elif buf:
            break
    return strip_md(" ".join(buf))


def md_tables(text: str) -> list[list[dict]]:
    """마크다운 표를 [ {머리글: 칸} ... ] 로 읽는다. 칸은 원문 그대로."""
    tables, cur, header = [], None, None
    lines = text.splitlines()
    for i, line in enumerate(lines):
        s = line.strip()
        if s.startswith("|") and s.endswith("|"):
            cells = [c.strip() for c in s.strip("|").split("|")]
            if cur is None:
                nxt = lines[i + 1].strip() if i + 1 < len(lines) else ""
                if re.fullmatch(r"\|?[\s:|-]+\|?", nxt) and "-" in nxt:
                    header, cur = cells, []
                continue
            if all(re.fullmatch(r":?-+:?", c) for c in cells):
                continue
            cur.append(dict(zip(header, cells)))
        else:
            if cur:
                tables.append(cur)
            cur, header = None, None
    if cur:
        tables.append(cur)
    return tables


def read(p: Path) -> str:
    return p.read_text(encoding="utf-8", errors="replace")


# ---------------------------------------------------------------- 이미지

IMAGE_GROUPS = [   # 파일 이름 앞머리 → 묶음 이름 (전시장에서만 쓰는 분류)
    (("iconset", "icon", "styleref"), "아이콘"),
    (("tileset", "tile", "planks", "lava"), "타일"),
    (("char", "turnaround", "multiref"), "캐릭터"),
    (("sheet", "gif"), "움직임"),
    (("chest",), "품질 비교"),
    (("text", "thumb"), "글자·썸네일"),
    (("pixel",), "픽셀"),
]


def image_group(name: str) -> str:
    for prefixes, label in IMAGE_GROUPS:
        if name.startswith(prefixes):
            return label
    return "기타"


def build_images() -> list[dict]:
    src_dir = ROOT / "knowledge/imagegen/samples"
    manifest = src_dir / "manifest.json"
    if not manifest.exists():
        warn(f"{rel(src_dir)}/manifest.json 이 없다. 이미지 구역을 비워 둔다.")
        return []
    data = json.loads(read(manifest))
    files = data.get("files", {})
    listed = set(files)
    for p in sorted(src_dir.iterdir()):
        if p.suffix.lower() in IMAGE_EXT and p.name not in listed:
            warn(f"목록에 없는 그림: {rel(p)} (manifest.json 에 적어야 전시된다)")
    items = []
    for name, meta in files.items():
        src = src_dir / name
        if not src.exists():
            warn(f"목록에는 있는데 파일이 없다: {rel(src)}")
            continue
        stem = Path(name).stem
        is_gif = src.suffix.lower() == ".gif"
        first = gif_frame(src, 0) if is_gif else Image.open(src)
        ow, oh = first.size
        alpha = has_alpha(_flatten(first))
        tw, th = save_webp(first, HERE / "thumbs/image" / f"{stem}.webp", THUMB_MAX)
        media = []
        if is_gif or max(ow, oh) > THUMB_MAX * 1.25:
            media.append(media_entry(src, HERE / "media/image", stem))
        model = meta.get("model") or ""
        short = model.replace("gpt-image-2.6-", "") if model else "후처리"
        params = meta.get("params") or {}
        usage = meta.get("usage") or {}
        prompt = (meta.get("prompt") or "").strip()
        note = (meta.get("note") or "").strip()
        ai = bool(meta.get("ai_generated", True))

        made = []
        if model:
            made.append(["모델", model])
        else:
            made.append(["만든 방법", "생성한 그림을 도구로 후처리(모델 호출 없음)"])
        if meta.get("endpoint"):
            made.append(["호출", meta["endpoint"]])
        for k, v in params.items():
            made.append([k, str(v)])
        nums = [["사본 크기", f"{ow}×{oh}"]]
        if "elapsed_s" in meta:
            nums.append(["걸린 시간", f"{meta['elapsed_s']}초"])
        if usage:
            if "input_tokens" in usage:
                nums.append(["입력 토큰", f"{usage['input_tokens']:,}"])
            if "output_tokens" in usage:
                nums.append(["출력 토큰", f"{usage['output_tokens']:,}"])
        if meta.get("source"):
            nums.append(["원본(저장소에 없음)", f"asset-studio/image/out/{meta['source']}"])
        tags = [image_group(stem), short]
        if params.get("quality"):
            tags.append(str(params["quality"]))
        if is_gif:
            tags.append("GIF")
        items.append({
            "id": f"image-{stem}", "kind": "image",
            "title": note or stem, "label": name,
            "summary": (prompt[:150] + "…") if len(prompt) > 150 else prompt,
            "group": image_group(stem), "tags": tags,
            "thumb": out_rel(HERE / "thumbs/image" / f"{stem}.webp"), "tw": tw, "th": th,
            "media": media,
            "flags": {"ai": ai, "alpha": alpha, "pixel": max(ow, oh) <= 128, "animated": is_gif},
            "badge": short,
            "detail": [{"heading": "어떻게 만들었나", "rows": made},
                       {"heading": "숫자", "rows": nums}],
            "texts": ([{"heading": "프롬프트", "body": prompt}] if prompt else []),
            "links": [{"label": "사례 연구 문서", "href": GITHUB_BLOB + "knowledge/imagegen/README.md"},
                      {"label": "원본 견본 파일", "href": GITHUB_BLOB + rel(src)}],
            "search": " ".join([name, note, model, prompt]),
        })
    return items


# ---------------------------------------------------------------- 3D 모델

def build_models() -> list[dict]:
    base = ROOT / "asset-studio/mesh/samples"
    readme = base / "README.md"
    if not readme.exists():
        warn(f"{rel(base)}/README.md 가 없다. 3D 모델 구역을 비워 둔다.")
        return []
    rows = None
    for t in md_tables(read(readme)):
        if t and any("삼각형" in k for k in t[0]):
            rows = t
            break
    if not rows:
        warn(f"{rel(readme)} 에서 '삼각형' 칸이 있는 표를 찾지 못했다.")
        return []
    items = []
    for row in rows:
        keys = list(row)
        m = LINK_RE.search(row[keys[0]])
        name = m.group(1) if m else strip_md(row[keys[0]])
        preview = base / (m.group(2) if m else f"preview/{name}.png")
        if not preview.exists():
            warn(f"미리보기가 없다: {rel(preview)}")
            continue
        with Image.open(preview) as im:
            im = _flatten(im)
            w, h = im.size
            # 미리보기는 가로 4칸 × 세로 2줄. 왼쪽 위(메시, 원근)를 카드 그림으로 쓴다.
            cell = im.crop((0, 0, w // 4, h // 2))
            tw, th = save_webp(cell, HERE / "thumbs/model" / f"{name}.webp", THUMB_MAX, quality=86)
        media = [media_entry(preview, HERE / "media/model", name,
                             "윗줄 메시, 아랫줄 파트 조합. 왼쪽부터 원근, 앞, 옆, 위.")]
        glb_src = base / "files" / f"{name}.glb"
        glb = None
        if glb_src.exists():
            dst = HERE / "models" / f"{name}.glb"
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(glb_src, dst)
            glb = out_rel(dst)

        def col(word: str) -> str:
            for k in keys:
                if word in k:
                    return strip_md(row[k])
            return ""

        tri = col("삼각형")
        tri_n = tri.split("/")[0].strip()
        parts = col("파트")
        formats = []
        for ext in ("fbx", "glb", "obj"):
            f = base / "files" / f"{name}.{ext}"
            if f.exists():
                formats.append([ext.upper(), kb(f.stat().st_size)])
        for label, f in (("EditableMesh 자료 (Luau)", base / "luau" / f"{name.capitalize()}Mesh.luau"),
                         ("파트 조합 (Luau)", base / "luau" / f"{name.capitalize()}Parts.luau"),
                         ("파트 조합 (JSON)", base / "partkit" / f"{name}.partkit.json")):
            if f.exists():
                formats.append([label, kb(f.stat().st_size)])
        nums = [[strip_md(k), strip_md(row[k])] for k in keys[1:]
                if not any(x in k for x in ("FBX", "GLB", "OBJ", "meshkit", "partkit"))]
        items.append({
            "id": f"model-{name}", "kind": "model",
            "title": name, "label": f"삼각형 {tri_n} · 파트 {parts}",
            "summary": "", "tags": ["GLB" if glb else "그림만"],
            "thumb": out_rel(HERE / "thumbs/model" / f"{name}.webp"), "tw": tw, "th": th,
            "media": media, "glb": glb,
            "flags": {"viewer": bool(glb)},
            "badge": "3D" if glb else "",
            "detail": [
                {"heading": "어떻게 만들었나", "rows": [
                    ["도구", "asset-studio/mesh"],
                    ["명령", "python -m mesh samples"],
                    ["입력", f"생성기 {name}, 씨앗 {col('씨앗')}"],
                ]},
                {"heading": "숫자", "rows": nums},
                {"heading": "내보낸 형식과 크기", "rows": formats},
            ],
            "texts": [],
            "links": [{"label": "견본 표 (README)", "href": GITHUB_BLOB + rel(readme)},
                      {"label": "내보낸 파일 폴더", "href": GITHUB_TREE + rel(base / "files")}],
            "search": " ".join([name, tri, parts]),
        })
    return items


# ---------------------------------------------------------------- 애니메이션

METRIC_LABELS = {"frames": "프레임 수", "length": "길이(초)", "fps": "초당 프레임",
                 "limit_violations": "관절 한계 위반", "max_step_deg": "한 프레임 최대 회전(도)"}


def build_anims(anim_dir: Path) -> list[dict]:
    if not anim_dir.is_dir():
        return []
    names: dict[str, dict] = {}
    for p in sorted(anim_dir.rglob("*")):
        if "__pycache__" in p.parts or not p.is_file():
            continue
        if p.name.endswith(".lint.json"):
            names.setdefault(p.name[: -len(".lint.json")], {})["lint"] = p
        elif p.suffix.lower() == ".gif":
            names.setdefault(p.stem, {})["gif"] = p
        elif p.suffix.lower() == ".png":
            names.setdefault(p.stem, {})["sheet"] = p
        elif p.suffix.lower() in (".luau", ".bvh", ".fbx", ".json"):
            names.setdefault(p.stem, {}).setdefault("files", []).append(p)
    # README 에 표가 있으면 그 순서와 골격 이름을 따른다 (없어도 된다)
    table: dict[str, dict] = {}
    readme = anim_dir / "README.md"
    if readme.exists():
        for t in md_tables(read(readme)):
            for row in t:
                first = row[next(iter(row))]
                m = LINK_RE.search(first)
                table[m.group(1) if m else strip_md(first)] = {strip_md(k): strip_md(v) for k, v in row.items()}
    order = [n for n in table if n in names] + [n for n in names if n not in table]
    items = []
    for name in order:
        f = names[name]
        info = table.get(name, {})
        if "gif" not in f and "sheet" not in f:
            continue                      # 볼 그림이 없으면 전시하지 않는다
        lint = {}
        if "lint" in f:
            try:
                lint = json.loads(read(f["lint"]))
            except json.JSONDecodeError:
                warn(f"읽을 수 없는 검사 파일: {rel(f['lint'])}")
        metrics = lint.get("metrics") or {}
        media = []
        if "gif" in f:
            frame = gif_frame(f["gif"], metrics.get("silhouette_frame"))
            media.append(media_entry(f["gif"], HERE / "media/anim", name, "GIF 미리보기"))
        else:
            frame = Image.open(f["sheet"])
        tw, th = save_webp(frame, HERE / "thumbs/anim" / f"{name}.webp", THUMB_MAX, quality=86)
        if "sheet" in f and "gif" in f:
            media.append(media_entry(f["sheet"], HERE / "media/anim", f"{name}_sheet", "주요 프레임 모아 보기"))
        score = lint.get("score")
        issues = lint.get("issues") or []
        nums = []
        if score is not None:
            nums.append(["검사 점수", f"{score} / 100"])
            nums.append(["지적 사항", f"{len(issues)}건"])
        for k, v in metrics.items():
            nums.append([METRIC_LABELS.get(k, k), str(v)])
        exported = [[p.suffix.lstrip(".").upper(), kb(p.stat().st_size)] for p in f.get("files", [])]
        issue_lines = []
        for it in issues:
            if isinstance(it, dict) and "message" in it:
                head = " ".join(str(it[k]) for k in ("severity", "rule") if k in it)
                issue_lines.append(f"[{head}] {it['message']}" if head else str(it["message"]))
            else:
                issue_lines.append(it if isinstance(it, str) else json.dumps(it, ensure_ascii=False))
        label_bits = []
        if metrics.get("frames"):
            label_bits.append(f"{metrics['frames']}프레임")
        if metrics.get("length"):
            label_bits.append(f"{float(metrics['length']):.2f}초")
        rig = info.get("골격", "")
        if rig:
            label_bits.insert(0, rig)
        detail = [{"heading": "어떻게 만들었나", "rows": [
            ["도구", "asset-studio/anim"], ["명령", "python -m anim samples"], ["입력", f"생성기 {name}" + (f", 골격 {rig}" if rig else "")]]}]
        if nums:
            detail.append({"heading": "검사(lint) 결과", "rows": nums})
        if exported:
            detail.append({"heading": "내보낸 형식과 크기", "rows": exported})
        items.append({
            "id": f"anim-{name}", "kind": "anim", "title": name,
            "label": " · ".join(label_bits), "summary": "",
            "tags": ["GIF"] if "gif" in f else ["그림"],
            "thumb": out_rel(HERE / "thumbs/anim" / f"{name}.webp"), "tw": tw, "th": th,
            "media": media, "flags": {"animated": "gif" in f},
            "badge": (f"점수 {score}" if score is not None else ""),
            "detail": detail,
            "texts": ([{"heading": "지적 사항", "body": "\n".join(issue_lines)}] if issue_lines else []),
            "links": [{"label": "견본 폴더", "href": GITHUB_TREE + rel(anim_dir)}],
            "search": " ".join([name, rig]),
        })
    return items


# ---------------------------------------------------------------- 게임

def game_index() -> dict[str, dict]:
    """games/README.md 의 표에서 상태와 한 줄 소개를 읽는다."""
    idx: dict[str, dict] = {}
    p = ROOT / "games/README.md"
    if not p.exists():
        return idx
    for table in md_tables(read(p)):
        for row in table:
            keys = list(row)
            m = LINK_RE.search(row[keys[0]])
            if not m:
                continue
            folder = m.group(2).split("/")[0]
            entry = {"name": strip_md(row[keys[0]].replace(m.group(0), "")).strip()}
            for k in keys[1:]:
                if "상태" in k:
                    entry["status"] = strip_md(row[k])
                elif "한 줄" in k or "소개" in k:
                    entry["tagline"] = strip_md(row[k])
            idx[folder] = entry
    return idx


def build_games() -> list[dict]:
    idx = game_index()
    items = []
    games_dir = ROOT / "games"
    if not games_dir.is_dir():
        return items
    for gdir in sorted(p for p in games_dir.iterdir() if p.is_dir()):
        readme = gdir / "README.md"
        if not readme.exists():
            continue
        slug = gdir.name
        text = read(readme)
        info = idx.get(slug, {})
        if slug not in idx:
            warn(f"games/README.md 표에 {slug} 줄이 없다. 상태와 한 줄 소개가 비어 보인다.")
        docs = [readme] + sorted((gdir / "docs").glob("*.md"))
        all_text = {p: read(p) for p in docs}
        # 미리보기 그림의 설명: 문서에서 ![..](preview/파일) 뒤에 붙은 글
        captions: dict[str, str] = {}
        approx_note = ""
        for p, t in all_text.items():
            for m in re.finditer(r"!\[([^\]]*)\]\([^)]*preview/([^)]+)\)([^|\n]*)", t):
                captions.setdefault(m.group(2), strip_md(m.group(3)) or m.group(1))
            if not approx_note:
                for line in t.splitlines():
                    if re.search(r"근사\s*(그림|미리보기)", line):
                        approx_note = strip_md(line.lstrip("> "))
                        break
        media = []
        pdir = gdir / "docs/preview"
        previews = sorted(p for p in pdir.iterdir() if p.suffix.lower() in IMAGE_EXT) if pdir.is_dir() else []
        for p in previews:
            media.append(media_entry(p, HERE / "media/game" / slug, p.stem, captions.get(p.name, "")))
            with Image.open(p) as im:
                save_webp(im, HERE / "thumbs/game" / slug / f"{p.stem}.webp", THUMB_MAX)
            media[-1]["thumb"] = out_rel(HERE / "thumbs/game" / slug / f"{p.stem}.webp")
        src_files = list((gdir / "src").rglob("*.luau")) + list((gdir / "src").rglob("*.lua"))
        src_lines = sum(len(read(p).splitlines()) for p in src_files)
        test_files = [p for p in (gdir / "tests").rglob("*.luau")] if (gdir / "tests").is_dir() else []
        builds = sorted((gdir / "build").glob("*.rbxl*")) if (gdir / "build").is_dir() else []
        nums = []
        if src_files:
            nums.append(["게임 코드", f"Luau {len(src_files)}개 파일, {src_lines:,}줄"])
        if test_files:
            nums.append(["시험 코드", f"Luau {len(test_files)}개 파일 (tests/)"])
        if previews:
            nums.append(["미리보기", f"{len(previews)}장"])
        for b in builds:
            nums.append(["빌드 파일", f"{b.name} · {kb(b.stat().st_size)}"])
        title = info.get("name") or md_title(text, slug)
        links = [{"label": "README (여는 방법, 확인 범위)", "href": GITHUB_BLOB + rel(readme)}]
        for p in docs[1:]:
            links.append({"label": md_title(all_text[p], p.name), "href": GITHUB_BLOB + rel(p)})
        links.append({"label": "게임 폴더", "href": GITHUB_TREE + rel(gdir)})
        items.append({
            "id": f"game-{slug}", "kind": "game",
            "title": title, "label": slug,
            "summary": info.get("tagline") or md_first_paragraph(text),
            "intro": md_first_paragraph(text),
            "status": info.get("status", ""),
            "notice": md_first_quote(text),
            "tags": ["로블록스"],
            "thumb": media[0]["thumb"] if media else "", "tw": 480, "th": 270,
            "media": media,
            "flags": {"approx": bool(approx_note)},
            "approx_note": approx_note,
            "badge": "",
            "detail": [
                {"heading": "어떻게 만들었나", "rows": [
                    ["도구", "Rojo 빌드, Lune 시험 (게임 폴더의 tools/)"],
                    ["미리보기", ("스튜디오 없이 그린 근사 그림" if approx_note else "문서에 적힌 그림")],
                ]},
                {"heading": "숫자", "rows": nums},
            ],
            "texts": [],
            "links": links,
            "search": " ".join([slug, title, info.get("tagline", ""), info.get("status", "")]),
        })
    return items


# ---------------------------------------------------------------- 지식

def build_docs() -> list[dict]:
    kdir = ROOT / "knowledge"
    if not kdir.is_dir():
        return []
    items = []
    readmes = sorted(kdir.rglob("README.md"), key=lambda p: (len(p.parts), p.as_posix()))
    for readme in readmes:
        text = read(readme)
        folder = readme.parent
        children, seen = [], set()
        for m in LINK_RE.finditer(text):
            href = m.group(2).split("#")[0]
            if not href.endswith(".md") or href.startswith(("http", "/", "..")):
                continue
            target = (folder / href).resolve()
            if not target.exists() or target in seen or target == readme.resolve():
                continue
            if target.name == "README.md":
                continue                  # 하위 폴더의 README 는 따로 한 줄이 된다
            seen.add(target)
            # 같은 줄(표의 칸 또는 목록)에서 링크를 뺀 나머지를 설명으로 쓴다
            line = next((l for l in text.splitlines() if m.group(0) in l), "")
            desc = strip_md(line.replace(m.group(0), "").replace("|", " ").lstrip("-* ").lstrip(": "))
            children.append({"title": md_title(read(target), target.name), "file": target.name,
                             "desc": desc, "href": GITHUB_BLOB + rel(target)})
        slug = rel(folder).replace("/", "-")
        top = folder == kdir
        items.append({
            "id": f"doc-{slug}", "kind": "doc",
            "title": md_title(text, folder.name), "label": rel(readme),
            "summary": md_first_paragraph(text),
            "top": top, "tags": [], "children": children,
            "href": GITHUB_BLOB + rel(readme),
            "thumb": "", "media": [], "flags": {}, "badge": "",
            "detail": [], "texts": [], "links": [],
            "search": " ".join([rel(readme), md_title(text, "")] +
                               [c["title"] + " " + c["desc"] + " " + c["file"] for c in children]),
        })
    return items


# ---------------------------------------------------------------- 실행

def dir_size(p: Path) -> int:
    return sum(f.stat().st_size for f in p.rglob("*") if f.is_file()) if p.exists() else 0


def main() -> int:
    ap = argparse.ArgumentParser(description="전시장 목록과 사본을 다시 만든다.")
    ap.add_argument("--anim-dir", default=str(ROOT / "asset-studio/anim/samples"),
                    help="애니메이션 견본 폴더 (기본: asset-studio/anim/samples)")
    args = ap.parse_args()

    for d in GENERATED_DIRS:
        shutil.rmtree(HERE / d, ignore_errors=True)
    (HERE / "data").mkdir(exist_ok=True)

    sections = {
        "game": build_games(),
        "model": build_models(),
        "anim": build_anims(Path(args.anim_dir)),
        "image": build_images(),
        "doc": build_docs(),
    }
    imagegen_notice = ""
    mf = ROOT / "knowledge/imagegen/samples/manifest.json"
    if mf.exists():
        imagegen_notice = json.loads(read(mf)).get("notice", "")

    catalog = {
        "schema": 1,
        "repo": GITHUB_TREE,
        "notices": {"image": imagegen_notice},
        "counts": {k: len(v) for k, v in sections.items()},
        "items": [it for v in sections.values() for it in v],
    }
    out = HERE / "data/catalog.json"
    out.write_text(json.dumps(catalog, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")

    print("전시 목록:", ", ".join(f"{k} {n}" for k, n in catalog["counts"].items()))
    for d in GENERATED_DIRS:
        print(f"  {d}/  {dir_size(HERE / d) / 1024:.0f} KB")
    print(f"  data/catalog.json  {out.stat().st_size / 1024:.0f} KB")
    thumbs = dir_size(HERE / "thumbs")
    if thumbs > THUMB_BUDGET:
        print(f"실패: thumbs/ 가 {thumbs / 1e6:.1f}MB 로 5MB 를 넘는다.", file=sys.stderr)
        return 1
    if warnings:
        print(f"주의 {len(warnings)}건 (위 참고)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
