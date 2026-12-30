#!/usr/bin/env python3
"""작업 목록(JSON 또는 YAML)을 병렬로 만들고 매니페스트를 모은다.

작업 파일 모양:

    {
      "out": "out/icons",              # 결과 폴더(작업 파일 기준 상대 경로)
      "kit": "kits/my-game.json",      # 선택: 게임별 스타일 키트
      "concurrency": 6,                # 동시 호출 수
      "max_calls": 20,                 # 선택: 이번 실행에서 새로 할 성공 호출의 상한(캐시는 안 센다)
      "max_total_calls": 200,          # 선택: 장부 전체에 쌓인 성공 호출의 상한
      "defaults": {"style": "ui-icon", "model": "flare", "quality": "low"},
      "jobs": [
        {"name": "potion", "prompt": "a round glass health potion"},
        {"name": "sword",  "prompt": "a short steel sword", "refs": ["@potion"]},
        {"name": "fix",    "prompt": "make the scarf red", "images": ["in.png"], "mask": "m.png"}
      ]
    }

- refs: 그림체 참조 이미지. "@이름" 은 같은 목록의 다른 작업 결과다(그 작업이 먼저 끝난 뒤 돈다).
- images: 있으면 편집(edit) 작업이다. 첫 장이 고칠 대상.
- post: 후처리 단계. 없으면 스타일의 post 를 쓴다. 빈 목록 [] 이면 후처리를 안 한다.
- 그 밖의 키(size, quality, background, output_format, n, variant, 그리고 API 매개변수)는 그대로 넘긴다.

결과: <out>/<name>.png + <name>.json(매니페스트), <out>/manifest.json(모음), <out>/contact.jpg(한눈에 보기)
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path
from typing import Any, Optional, Sequence

import imagegen as ig

JOB_KEYS = {"name", "prompt", "style", "refs", "images", "mask", "post", "ref_max_side"}


def load_jobs(path: Any) -> dict:
    p = Path(path)
    text = p.read_text(encoding="utf-8")
    if p.suffix.lower() in (".yaml", ".yml"):
        try:
            import yaml
        except ImportError as e:
            raise RuntimeError("YAML 작업 파일을 읽으려면 pyyaml 이 필요하다 (pip install pyyaml). JSON 은 그냥 된다.") from e
        spec = yaml.safe_load(text)
    else:
        spec = json.loads(text)
    if isinstance(spec, list):
        spec = {"jobs": spec}
    spec["_dir"] = str(p.parent.resolve())
    names = [j.get("name") for j in spec.get("jobs", [])]
    if None in names or len(set(names)) != len(names):
        raise ValueError("모든 작업에 서로 다른 name 이 있어야 한다")
    return spec


def _resolve(base: Path, v: str) -> str:
    return v if Path(v).is_absolute() else str((base / v).resolve())


def plan_waves(jobs: Sequence[dict]) -> list:
    """'@이름' 의존을 따라 실행 순서를 묶는다. 같은 묶음 안의 작업은 병렬로 돈다."""
    done, waves, left = set(), [], list(jobs)
    names = {j["name"] for j in jobs}
    for j in jobs:
        for r in _deps(j):
            if r not in names:
                raise ValueError(f"{j['name']}: 참조 '@{r}' 가 목록에 없다")
    while left:
        wave = [j for j in left if all(d in done for d in _deps(j))]
        if not wave:
            raise ValueError("참조가 서로 물려 있다: " + ", ".join(j["name"] for j in left))
        waves.append(wave)
        done |= {j["name"] for j in wave}
        left = [j for j in left if j["name"] not in done]
    return waves


def _deps(job: dict) -> list:
    return [r[1:] for r in list(job.get("refs") or []) + list(job.get("images") or []) if isinstance(r, str) and r.startswith("@")]


def build_request(job: dict, spec: dict, outputs: dict) -> dict:
    """작업 하나를 실제 요청 내용으로 푼다(네트워크 없음). 미리 보기와 실행이 같이 쓴다."""
    base = Path(spec["_dir"])
    merged = dict(spec.get("defaults") or {})
    merged.update(job)
    style = ig.load_style(merged.get("style"))
    kit = spec.get("_kit") or {}
    params = dict(style.get("defaults") or {})
    params.update(kit.get("defaults") or {})
    params.update({k: v for k, v in merged.items() if k not in JOB_KEYS and v is not None})
    model = ig.resolve_model(params.pop("model", None))

    def path_of(r: str) -> str:
        return str(outputs[r[1:]]) if r.startswith("@") else _resolve(base, r)

    images = [path_of(r) for r in merged.get("images") or []]
    refs = [path_of(r) for r in merged.get("refs") or []] + ([] if images else list(kit.get("references") or []))
    prompt = ig.apply_style(merged["prompt"], style, kit)
    if refs and not images:
        note = kit.get("reference_note") or (
            "Use the attached image(s) only as an art style reference: match their rendering style, "
            "line weight, shading and color palette. Draw the new subject described below, not the reference subject.")
        prompt = note + "\n" + prompt
    post_steps = merged["post"] if "post" in merged else style.get("post") or []
    return {"name": job["name"], "model": model, "prompt": prompt, "subject_prompt": merged["prompt"],
            "params": params, "images": images, "refs": refs,
            "mask": _resolve(base, merged["mask"]) if merged.get("mask") else None,
            "post": post_steps, "style": style.get("name"), "kit": kit.get("name"),
            "ref_max_side": merged.get("ref_max_side", 1024)}


def run_request(client: ig.ImageClient, req: dict, out_dir: Path) -> dict:
    t0 = time.time()
    params = dict(req["params"])
    if req["images"]:
        r = client.edit(req["prompt"], req["images"] + req["refs"], req["model"], mask=req["mask"], **params)
    elif req["refs"]:
        blobs = [ig.shrink_reference(p, req["ref_max_side"]) for p in req["refs"]]
        r = client.edit(req["prompt"], blobs, req["model"], **params)
    else:
        r = client.generate(req["prompt"], req["model"], **params)
    r.extra.update({"style": req["style"], "kit": req["kit"], "subject_prompt": req["subject_prompt"],
                    "job": req["name"]})
    paths = r.save(out_dir / req["name"])
    if req["post"]:
        import post
        steps = post.parse_steps(req["post"])
        paths = [post.process_file(p, steps) for p in paths]
    return {"name": req["name"], "ok": True, "files": [p.name for p in paths], "model": r.model,
            "cached": r.cached, "usage": r.usage, "elapsed_s": round(r.elapsed_s, 2),
            "wall_s": round(time.time() - t0, 2), "cache_key": r.cache_key, "prompt": r.prompt,
            "params": r.params, "post": req["post"], "ai_generated": True, "_paths": paths}


def run_batch(spec: dict, client: Optional[ig.ImageClient] = None, dry_run: bool = False,
              only: Optional[Sequence[str]] = None) -> dict:
    """목록을 실행한다. client 를 직접 주면 동시 호출 수와 호출 상한은 작업 파일이 아니라 그 client 의 것을 따른다."""
    base = Path(spec["_dir"])
    out_dir = Path(_resolve(base, spec.get("out", "out/batch")))
    spec["_kit"] = ig.load_kit(_resolve(base, spec["kit"])) if spec.get("kit") else {}
    client = client or ig.ImageClient(max_concurrency=int(spec.get("concurrency", 4)),
                                      max_calls=spec.get("max_calls"),
                                      max_total_calls=spec.get("max_total_calls"))
    jobs = [j for j in spec["jobs"] if not only or j["name"] in only]
    outputs: dict = {}
    results: list = []
    t0 = time.time()
    for wave in plan_waves(jobs):
        if dry_run:
            for j in wave:
                outputs[j["name"]] = out_dir / f"{j['name']}.png"
                req = build_request(j, spec, outputs)
                is_edit = bool(req["images"] or req["refs"])
                cached = None  # 편집은 입력 파일이 있어야 알 수 있다
                if not is_edit:
                    p = {k: v for k, v in req["params"].items() if k not in ("variant", "force")}
                    key = client.cache_key("/images/generations", req["model"], req["prompt"], p, [], None,
                                           req["params"].get("variant"))
                    cached = (client.cache_dir / f"{key}.json").exists()
                results.append({"name": j["name"], "dry_run": True, "model": req["model"], "params": req["params"],
                                "endpoint": "edits" if is_edit else "generations", "in_cache": cached,
                                "prompt": req["prompt"], "post": req["post"]})
            continue
        runnable = []
        for j in wave:
            missing = [d for d in _deps(j) if d not in outputs]
            if missing:  # 참조한 작업이 실패했다
                results.append({"name": j["name"], "ok": False, "error": f"참조한 작업이 실패해서 건너뜀: {missing}"})
            else:
                runnable.append(build_request(j, spec, outputs))

        def make(req: dict):
            def fn():
                try:
                    return run_request(client, req, out_dir)
                except Exception as e:
                    return {"name": req["name"], "ok": False, "error": f"{type(e).__name__}: {e}"}
            return fn

        for res in client.run_many([make(r) for r in runnable], workers=int(spec.get("concurrency", 4))):
            if res.get("ok"):
                outputs[res["name"]] = res["_paths"][0]
            results.append(res)

    summary = {"ai_generated": True, "out": str(out_dir), "count": len(results),
               "ok": sum(1 for r in results if r.get("ok")), "failed": sum(1 for r in results if r.get("ok") is False),
               "new_calls": sum(1 for r in results if r.get("ok") and not r.get("cached")),
               "cache_hits": sum(1 for r in results if r.get("cached")),
               "tokens": {k: sum((r.get("usage") or {}).get(k, 0) for r in results if r.get("ok") and not r.get("cached"))
                          for k in ("input_tokens", "output_tokens", "total_tokens")},
               "wall_s": round(time.time() - t0, 2), "results": results}
    if not dry_run:
        out_dir.mkdir(parents=True, exist_ok=True)
        paths = [p for r in results if r.get("ok") for p in r.pop("_paths")]
        (out_dir / "manifest.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        if paths and spec.get("contact_sheet", True):
            try:
                import post
                from PIL import Image
                ims = [Image.open(p) for p in paths]
                post.contact_sheet(ims, cols=min(4, len(ims)), labels=[p.stem for p in paths]).save(
                    out_dir / "contact.jpg", quality=88)
            except Exception as e:  # 모아 보기는 덤이다. 실패해도 결과는 남는다
                summary["contact_sheet_error"] = str(e)
    return summary


def main(argv: Optional[Sequence[str]] = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("jobs", help="작업 파일(.json / .yaml)")
    ap.add_argument("--dry-run", action="store_true", help="호출 없이 실제로 보낼 프롬프트와 매개변수만 본다")
    ap.add_argument("--only", nargs="*", help="이 이름의 작업만")
    ap.add_argument("--max-calls", type=int, default=None, help="이번 실행에서 새로 할 성공 호출의 상한(장부의 옛 기록은 안 센다)")
    ap.add_argument("--max-total-calls", type=int, default=None, help="장부 전체에 쌓인 성공 호출의 상한")
    a = ap.parse_args(argv)
    spec = load_jobs(a.jobs)
    if a.max_calls is not None:
        spec["max_calls"] = a.max_calls
    if a.max_total_calls is not None:
        spec["max_total_calls"] = a.max_total_calls
    s = run_batch(spec, dry_run=a.dry_run, only=a.only)
    if a.dry_run:
        print(json.dumps(s["results"], ensure_ascii=False, indent=2))
        return 0
    for r in s["results"]:
        if r.get("ok"):
            u = r.get("usage") or {}
            print(f"ok   {r['name']:20s} {'캐시' if r['cached'] else '호출'} {r['elapsed_s']:6.1f}s "
                  f"in={u.get('input_tokens', 0)} out={u.get('output_tokens', 0)} → {', '.join(r['files'])}")
        else:
            print(f"실패 {r['name']:20s} {r['error']}")
    print(f"합계: 성공 {s['ok']}, 실패 {s['failed']}, 새 호출 {s['new_calls']}, 캐시 {s['cache_hits']}, "
          f"토큰 {s['tokens']['total_tokens']}, {s['wall_s']}s → {s['out']}/manifest.json")
    return 1 if s["failed"] else 0


if __name__ == "__main__":
    sys.exit(main())
