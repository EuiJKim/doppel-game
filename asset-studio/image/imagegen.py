#!/usr/bin/env python3
"""게임 에셋 이미지 생성·편집 도구 (OpenAI 이미지 API).

- generate(): POST /v1/images/generations (JSON)
- edit():     POST /v1/images/edits (multipart, 참조 이미지 여러 장 + 마스크)
- 내용 해시 캐시(.cache/), 호출 장부(.cache/calls.jsonl), 결과 곁 매니페스트(<name>.json)
- 병렬 호출(run_many), 429/5xx 지수 백오프 재시도, 호출 수 상한(예산)

표준 라이브러리만 쓴다. 후처리(post.py)를 쓸 때만 pillow/numpy 가 필요하다.
키는 프록시가 넣어 주므로 기본값은 가짜 키(sk-dummy)다. api.openai.com 외의 호스트로는 보내지 않는다.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import random
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable, Iterable, Optional, Sequence

HERE = Path(__file__).resolve().parent
DEFAULT_CACHE = HERE / ".cache"
STYLES_DIR = HERE / "styles"
API_HOST = "api.openai.com"
API_BASE = f"https://{API_HOST}/v1"

MODEL_ALIASES = {
    "flare": "gpt-image-2.6-flare",
    "sunburst": "gpt-image-2.6-sunburst",
}
DEFAULT_MODEL = "gpt-image-2.6-flare"
RETRY_STATUS = {408, 409, 429, 500, 502, 503, 504}
EXT_BY_FORMAT = {"png": "png", "webp": "webp", "jpeg": "jpg", "gif": "gif", "svg": "svg"}

# transport(url, headers, body, timeout) -> (status, response_headers(dict, 소문자 키), body bytes)
Transport = Callable[[str, dict, bytes, float], tuple]


class ImageGenError(RuntimeError):
    """API 가 오류를 돌려줬을 때. status 와 서버 메시지를 담는다."""

    def __init__(self, status: int, message: str, body: Any = None):
        super().__init__(f"HTTP {status}: {message}")
        self.status = status
        self.message = message
        self.body = body


class BudgetExceeded(RuntimeError):
    """호출 수 상한을 넘으려 할 때."""


def resolve_model(model: Optional[str]) -> str:
    model = model or DEFAULT_MODEL
    return MODEL_ALIASES.get(model, model)


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def urllib_transport(url: str, headers: dict, body: bytes, timeout: float) -> tuple:
    """기본 전송. HTTPS_PROXY 와 SSL_CERT_FILE 환경 변수를 그대로 따른다."""
    req = urllib.request.Request(url, data=body, headers=headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, {k.lower(): v for k, v in resp.headers.items()}, resp.read()
    except urllib.error.HTTPError as e:  # 4xx/5xx 도 본문을 읽어 돌려준다
        return e.code, {k.lower(): v for k, v in (e.headers or {}).items()}, e.read()


def encode_multipart(fields: Sequence[tuple], files: Sequence[tuple]) -> tuple:
    """multipart/form-data 본문을 만든다.

    fields: [(이름, 값)], files: [(이름, 파일명, MIME, bytes)]
    반환: (content_type, body)
    """
    boundary = "----imagegen" + uuid.uuid4().hex
    out = bytearray()
    for name, value in fields:
        out += f"--{boundary}\r\n".encode()
        out += f'Content-Disposition: form-data; name="{name}"\r\n\r\n'.encode()
        out += str(value).encode("utf-8") + b"\r\n"
    for name, filename, mime, data in files:
        out += f"--{boundary}\r\n".encode()
        out += f'Content-Disposition: form-data; name="{name}"; filename="{filename}"\r\n'.encode()
        out += f"Content-Type: {mime}\r\n\r\n".encode()
        out += data + b"\r\n"
    out += f"--{boundary}--\r\n".encode()
    return f"multipart/form-data; boundary={boundary}", bytes(out)


def _mime_of(data: bytes) -> tuple:
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return "image/png", "png"
    if data[:3] == b"\xff\xd8\xff":
        return "image/jpeg", "jpg"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp", "webp"
    raise ValueError("참조 이미지는 PNG, JPEG, WebP 만 된다")


def _form_value(v: Any) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


@dataclass
class Result:
    """한 번의 요청 결과. images 는 원본 바이트 목록."""

    endpoint: str
    model: str
    prompt: str
    params: dict
    images: list
    usage: dict
    elapsed_s: float
    cache_key: str
    cached: bool
    response_meta: dict = field(default_factory=dict)
    input_images: list = field(default_factory=list)  # [{"sha256":..., "bytes":...}]
    request_id: Optional[str] = None
    created: Optional[int] = None
    extra: dict = field(default_factory=dict)
    edit_states: list = field(default_factory=list)  # 이미지별 encrypted_edit_state (길다. 매니페스트에는 안 넣는다)

    @property
    def ext(self) -> str:
        fmt = self.response_meta.get("output_format") or self.params.get("output_format") or "png"
        return EXT_BY_FORMAT.get(fmt, fmt)

    def manifest(self, index: int = 0, extra: Optional[dict] = None) -> dict:
        m = {
            "ai_generated": True,
            "notice": "이 이미지는 AI 이미지 생성 모델이 만들었다.",
            "generator": {"api": "OpenAI Images API", "endpoint": self.endpoint, "model": self.model,
                          "served_model": self.response_meta.get("model")},
            "prompt": self.prompt,
            "params": self.params,
            "input_images": self.input_images,
            "usage": self.usage,
            "elapsed_s": round(self.elapsed_s, 2),
            "from_cache": self.cached,
            "cache_key": self.cache_key,
            "request_id": self.request_id,
            "created": self.created,
            "response": self.response_meta,
            "index": index,
            "count": len(self.images),
            "sha256": sha256_bytes(self.images[index]) if self.images else None,
        }
        m.update(self.extra)
        if extra:
            m.update(extra)
        return m

    def save(self, out: os.PathLike, extra: Optional[dict] = None) -> list:
        """이미지와 매니페스트를 쓴다. 여러 장이면 name_0, name_1 … 반환: 이미지 경로 목록."""
        out = Path(out)
        out.parent.mkdir(parents=True, exist_ok=True)
        stem = out.with_suffix("") if out.suffix else out
        paths = []
        for i, data in enumerate(self.images):
            p = Path(f"{stem}.{self.ext}") if len(self.images) == 1 else Path(f"{stem}_{i}.{self.ext}")
            p.write_bytes(data)
            write_manifest(p, self.manifest(i, extra))
            paths.append(p)
        return paths


def write_manifest(image_path: os.PathLike, manifest: dict) -> Path:
    """이미지 곁에 <name>.json 을 쓴다."""
    p = Path(image_path).with_suffix(".json")
    manifest = dict(manifest)
    manifest["file"] = Path(image_path).name
    p.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return p


def _env_int(name: str) -> Optional[int]:
    v = os.environ.get(name)
    return int(v) if v else None


class ImageClient:
    """이미지 API 클라이언트. 스레드에서 같이 써도 된다."""

    def __init__(
        self,
        cache_dir: os.PathLike = DEFAULT_CACHE,
        api_key: Optional[str] = None,
        transport: Optional[Transport] = None,
        max_concurrency: int = 4,
        max_retries: int = 4,
        timeout: float = 600.0,
        max_calls: Optional[int] = None,
        backoff_base: float = 2.0,
        sleep: Callable[[float], None] = time.sleep,
        use_cache: bool = True,
        max_total_calls: Optional[int] = None,
    ):
        """max_calls: 이 클라이언트(이번 실행)가 새로 할 수 있는 성공 호출 수. 장부의 옛 기록은 세지 않는다.
        max_total_calls: 장부 전체에 쌓인 성공 호출 수의 상한. 둘 다 주면 먼저 닿는 쪽이 막는다.
        안 주면 환경 변수 IMAGEGEN_MAX_CALLS, IMAGEGEN_MAX_TOTAL_CALLS 를 본다.
        """
        self.cache_dir = Path(cache_dir)
        self.api_key = api_key or os.environ.get("OPENAI_API_KEY") or "sk-dummy"
        self.transport = transport or urllib_transport
        self.max_retries = max_retries
        self.timeout = timeout
        self.max_calls = max_calls if max_calls is not None else _env_int("IMAGEGEN_MAX_CALLS")
        self.max_total_calls = max_total_calls if max_total_calls is not None else _env_int("IMAGEGEN_MAX_TOTAL_CALLS")
        self.calls_done = 0  # 이 클라이언트가 이번 실행에서 성공한 새 호출 수
        self.backoff_base = backoff_base
        self.sleep = sleep
        self.use_cache = use_cache
        self._sem = threading.Semaphore(max(1, max_concurrency))
        self.max_concurrency = max(1, max_concurrency)
        self._lock = threading.Lock()
        self._key_locks: dict = {}
        self._reserved = 0

    # ---------- 장부 ----------
    @property
    def ledger_path(self) -> Path:
        return self.cache_dir / "calls.jsonl"

    def ledger(self) -> list:
        if not self.ledger_path.exists():
            return []
        return [json.loads(l) for l in self.ledger_path.read_text(encoding="utf-8").splitlines() if l.strip()]

    def _log(self, entry: dict) -> None:
        with self._lock:
            self.cache_dir.mkdir(parents=True, exist_ok=True)
            with self.ledger_path.open("a", encoding="utf-8") as f:
                f.write(json.dumps(entry, ensure_ascii=False) + "\n")

    def usage_summary(self) -> dict:
        """장부 합계. ok=과금되는 성공 호출, error=실패(4xx 는 과금 없음으로 보인다)."""
        s = {"calls_ok": 0, "calls_error": 0, "images": 0, "input_tokens": 0, "output_tokens": 0,
             "total_tokens": 0, "elapsed_s": 0.0, "by_model": {}}
        for e in self.ledger():
            if e.get("ok"):
                s["calls_ok"] += 1
                u = e.get("usage") or {}
                s["images"] += e.get("n_images", 0)
                bm = s["by_model"].setdefault(e.get("model"), {"calls": 0, "input_tokens": 0, "output_tokens": 0, "total_tokens": 0})
                bm["calls"] += 1
                for k in ("input_tokens", "output_tokens", "total_tokens"):
                    s[k] += u.get(k, 0) or 0
                    bm[k] += u.get(k, 0) or 0
                s["elapsed_s"] += e.get("elapsed_s", 0)
            else:
                s["calls_error"] += 1
        s["elapsed_s"] = round(s["elapsed_s"], 1)
        return s

    def _reserve_call(self) -> None:
        with self._lock:
            if self.max_calls is not None and self.calls_done + self._reserved >= self.max_calls:
                raise BudgetExceeded(f"이번 실행의 호출 상한(max_calls) {self.max_calls}회에 닿았다 "
                                     f"(성공 {self.calls_done}, 진행 중 {self._reserved})")
            if self.max_total_calls is not None:
                total = sum(1 for e in self.ledger_unlocked() if e.get("ok"))
                if total + self._reserved >= self.max_total_calls:
                    raise BudgetExceeded(f"장부 누적 호출 상한(max_total_calls) {self.max_total_calls}회에 닿았다 "
                                         f"(성공 {total}, 진행 중 {self._reserved})")
            self._reserved += 1

    def ledger_unlocked(self) -> list:
        return self.ledger()

    def _release_call(self, ok: bool) -> None:
        with self._lock:
            self._reserved = max(0, self._reserved - 1)
            self.calls_done += ok

    # ---------- 캐시 ----------
    @staticmethod
    def cache_key(endpoint: str, model: str, prompt: str, params: dict, input_hashes: Sequence[str] = (),
                  mask_hash: Optional[str] = None, variant: Any = None) -> str:
        blob = json.dumps(
            {"endpoint": endpoint, "model": model, "prompt": prompt, "params": params,
             "inputs": list(input_hashes), "mask": mask_hash, "variant": variant},
            sort_keys=True, ensure_ascii=False, separators=(",", ":"),
        )
        return sha256_bytes(blob.encode("utf-8"))

    def _cache_load(self, key: str) -> Optional[Result]:
        meta_p = self.cache_dir / f"{key}.json"
        if not meta_p.exists():
            return None
        meta = json.loads(meta_p.read_text(encoding="utf-8"))
        images = []
        for name in meta["files"]:
            p = self.cache_dir / name
            if not p.exists():
                return None
            images.append(p.read_bytes())
        states = []
        for i in range(len(images)):
            sp = self.cache_dir / f"{key}.{i}.state"
            states.append(sp.read_text(encoding="utf-8") if sp.exists() else None)
        return Result(endpoint=meta["endpoint"], model=meta["model"], prompt=meta["prompt"], params=meta["params"],
                      images=images, usage=meta.get("usage") or {}, elapsed_s=meta.get("elapsed_s", 0.0),
                      cache_key=key, cached=True, response_meta=meta.get("response") or {},
                      input_images=meta.get("input_images") or [], request_id=meta.get("request_id"),
                      created=meta.get("created"), edit_states=states)

    def _cache_store(self, r: Result) -> None:
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        files = []
        for i, data in enumerate(r.images):
            name = f"{r.cache_key}.{i}.{r.ext}"
            (self.cache_dir / name).write_bytes(data)
            files.append(name)
            if i < len(r.edit_states) and r.edit_states[i]:
                (self.cache_dir / f"{r.cache_key}.{i}.state").write_text(r.edit_states[i], encoding="utf-8")
        meta = {"endpoint": r.endpoint, "model": r.model, "prompt": r.prompt, "params": r.params, "files": files,
                "usage": r.usage, "elapsed_s": r.elapsed_s, "response": r.response_meta,
                "input_images": r.input_images, "request_id": r.request_id, "created": r.created}
        tmp = self.cache_dir / f"{r.cache_key}.json.tmp"
        tmp.write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8")
        tmp.replace(self.cache_dir / f"{r.cache_key}.json")

    # ---------- 요청 ----------
    def _send(self, endpoint: str, content_type: str, body: bytes, log_base: dict) -> tuple:
        url = f"{API_BASE}{endpoint}"
        if self.transport is urllib_transport and not url.startswith(f"https://{API_HOST}/"):
            raise RuntimeError("api.openai.com 외의 호스트로는 보내지 않는다")
        headers = {"Authorization": f"Bearer {self.api_key}", "Content-Type": content_type,
                   "Accept": "application/json", "User-Agent": "asset-studio-imagegen/1.0"}
        attempt = 0
        timeouts = 0
        while True:
            t0 = time.time()
            status, rh, raw, err = 0, {}, b"", None
            try:
                with self._sem:
                    status, rh, raw = self.transport(url, headers, body, self.timeout)
            except Exception as e:  # 연결 오류, 시간 초과
                err = f"{type(e).__name__}: {e}"
            elapsed = time.time() - t0
            if err is None and 200 <= status < 300:
                return json.loads(raw.decode("utf-8")), rh, elapsed, attempt
            # 실패 기록
            msg = err
            parsed = None
            if err is None:
                try:
                    parsed = json.loads(raw.decode("utf-8"))
                    msg = (parsed.get("error") or {}).get("message") or raw[:300].decode("utf-8", "replace")
                except Exception:
                    msg = raw[:300].decode("utf-8", "replace")
            self._log({**log_base, "ok": False, "status": status, "error": msg, "elapsed_s": round(elapsed, 2),
                       "attempt": attempt, "ts": int(time.time())})
            retryable = (err is not None) or (status in RETRY_STATUS)
            if err is not None and "timed out" in err.lower():
                # 시간 초과는 서버에서 이미 과금됐을 수 있다. 한 번만 다시 한다.
                timeouts += 1
                retryable = timeouts <= 1
            if not retryable or attempt >= self.max_retries:
                raise ImageGenError(status, msg or "알 수 없는 오류", parsed)
            delay = self.backoff_base * (2 ** attempt) * (0.5 + random.random())
            ra = rh.get("retry-after") if rh else None
            if ra:
                try:
                    delay = max(delay, float(ra))
                except ValueError:
                    pass
            self.sleep(min(delay, 120.0))
            attempt += 1

    def _run(self, endpoint: str, model: str, prompt: str, params: dict, build_body: Callable[[], tuple],
             input_images: list, mask_hash: Optional[str], variant: Any, force: bool) -> Result:
        key = self.cache_key(endpoint, model, prompt, params, [i["sha256"] for i in input_images], mask_hash, variant)
        with self._lock:
            klock = self._key_locks.setdefault(key, threading.Lock())
        with klock:  # 같은 요청이 동시에 오면 한 번만 보낸다
            if self.use_cache and not force:
                hit = self._cache_load(key)
                if hit is not None:
                    return hit
            self._reserve_call()
            billed = False
            try:
                content_type, body = build_body()
                log_base = {"endpoint": endpoint, "model": model, "params": params, "cache_key": key,
                            "prompt_sha256": sha256_bytes(prompt.encode("utf-8")), "prompt_head": prompt[:80],
                            "n_inputs": len(input_images)}
                data, rh, elapsed, attempt = self._send(endpoint, content_type, body, log_base)
                billed = True  # 응답이 왔으면 그림이 없어도 쓴 호출로 센다
                items = [d for d in data.get("data") or [] if d.get("b64_json")]
                images = [base64.b64decode(d["b64_json"]) for d in items]
                states = [d.get("encrypted_edit_state") for d in items]
                meta = {k: v for k, v in data.items() if k not in ("data", "usage")}
                extra_item = {k: v for k, v in (items[0] if items else {}).items()
                              if k not in ("b64_json", "encrypted_edit_state")}
                if extra_item:
                    meta["data0"] = extra_item
                r = Result(endpoint=endpoint, model=model, prompt=prompt, params=params, images=images,
                           usage=data.get("usage") or {}, elapsed_s=elapsed, cache_key=key, cached=False,
                           response_meta=meta, input_images=input_images, request_id=rh.get("x-request-id"),
                           created=data.get("created"), edit_states=states)
                self._log({**log_base, "ok": True, "status": 200, "usage": r.usage, "elapsed_s": round(elapsed, 2),
                           "attempt": attempt, "n_images": len(images), "request_id": r.request_id,
                           "served_model": meta.get("model"), "ts": int(time.time())})
                if not images:
                    raise ImageGenError(200, "응답에 이미지가 없다", data)
                self._cache_store(r)
                return r
            finally:
                self._release_call(billed)

    def generate(self, prompt: str, model: Optional[str] = None, *, size: Optional[str] = None,
                 quality: Optional[str] = None, background: Optional[str] = None,
                 output_format: Optional[str] = None, n: Optional[int] = None, variant: Any = None,
                 force: bool = False, **extra: Any) -> Result:
        """글에서 이미지를 만든다. 값이 None 인 매개변수는 보내지 않는다(서버 기본값).

        variant: 같은 요청을 일부러 다시 뽑고 싶을 때 바꾸는 값(캐시 키에만 들어간다).
        extra: complexity, moderation, output_compression 등 그대로 전달.
        """
        model = resolve_model(model)
        params = {k: v for k, v in dict(size=size, quality=quality, background=background,
                                        output_format=output_format, n=n, **extra).items() if v is not None}

        def build():
            return "application/json", json.dumps({"model": model, "prompt": prompt, **params}).encode("utf-8")

        return self._run("/images/generations", model, prompt, params, build, [], None, variant, force)

    def edit(self, prompt: str, images: Iterable[Any], model: Optional[str] = None, *,
             mask: Any = None, size: Optional[str] = None, quality: Optional[str] = None,
             background: Optional[str] = None, output_format: Optional[str] = None, n: Optional[int] = None,
             input_fidelity: Optional[str] = None, edit_state: Optional[str] = None,
             variant: Any = None, force: bool = False, **extra: Any) -> Result:
        """참조 이미지(1~16장)와 글로 이미지를 만들거나 고친다.

        images: 경로 또는 bytes 목록. 첫 장이 '고칠 대상', 나머지는 참조다.
        mask: 첫 이미지와 같은 크기의 PNG. 알파가 0 인 곳만 고친다.
        edit_state: 앞선 결과의 Result.edit_states[i]. 그 결과 이미지를 첫 장으로 넣고 함께 보내면
                    이어서 고칠 때 세부가 덜 흐트러진다고 문서에 적혀 있다.
        """
        model = resolve_model(model)
        blobs = [_read_image(i) for i in images]
        if not blobs:
            raise ValueError("edit 에는 이미지가 한 장 이상 필요하다")
        if len(blobs) > 16:
            raise ValueError("참조 이미지는 16장까지다")
        mask_blob = _read_image(mask) if mask is not None else None
        params = {k: v for k, v in dict(size=size, quality=quality, background=background,
                                        output_format=output_format, n=n, input_fidelity=input_fidelity,
                                        **extra).items() if v is not None}
        inputs = [{"sha256": sha256_bytes(b), "bytes": len(b)} for b in blobs]

        def build():
            fields = [("model", model), ("prompt", prompt)] + [(k, _form_value(v)) for k, v in params.items()]
            if edit_state:
                fields.append(("encrypted_edit_state", edit_state))
            files = []
            for i, b in enumerate(blobs):
                mime, ext = _mime_of(b)
                files.append(("image[]", f"image{i}.{ext}", mime, b))
            if mask_blob is not None:
                files.append(("mask", "mask.png", "image/png", mask_blob))
            return encode_multipart(fields, files)

        if edit_state:
            variant = [variant, "state:" + sha256_bytes(edit_state.encode("utf-8"))]
        return self._run("/images/edits", model, prompt, params, build, inputs,
                         sha256_bytes(mask_blob) if mask_blob else None, variant, force)

    def run_many(self, jobs: Sequence[Callable[[], Any]], workers: Optional[int] = None) -> list:
        """함수 목록을 스레드 풀로 돌린다. 결과 또는 예외 객체를 순서대로 돌려준다."""
        def safe(fn):
            try:
                return fn()
            except Exception as e:  # 한 작업이 실패해도 나머지는 계속한다
                return e
        with ThreadPoolExecutor(max_workers=workers or self.max_concurrency) as ex:
            return list(ex.map(safe, jobs))


def _read_image(src: Any) -> bytes:
    if isinstance(src, (bytes, bytearray)):
        return bytes(src)
    return Path(src).read_bytes()


def shrink_reference(src: Any, max_side: int = 1024, flatten: Optional[Sequence[int]] = (128, 128, 128)) -> bytes:
    """참조 이미지를 줄이고 PNG bytes 로 만든다.

    flatten: 투명한 참조를 이 색 위에 깔아 불투명하게 만든다. 투명한 그림을 참조로 넣고
    background=transparent 를 청하면 결과가 불투명한 어두운 배경으로 나왔다(실측 2회).
    회색 위에 깔아 보내면 투명 배경이 제대로 나왔다. None 이면 그대로 둔다.
    """
    from io import BytesIO
    from PIL import Image
    im = Image.open(BytesIO(_read_image(src)))
    im.load()
    if flatten is not None and im.mode in ("RGBA", "LA", "PA", "P"):
        im = im.convert("RGBA")
        bg = Image.new("RGBA", im.size, tuple(flatten) + (255,))
        bg.alpha_composite(im)
        im = bg.convert("RGB")
    if max(im.size) > max_side:
        im.thumbnail((max_side, max_side), Image.LANCZOS)
    buf = BytesIO()
    im.save(buf, "PNG")
    return buf.getvalue()


# ---------- 스타일 ----------
def load_style(name_or_path: Optional[str]) -> dict:
    """styles/<이름>.json 또는 경로를 읽는다. None 이면 빈 스타일."""
    if not name_or_path:
        return {}
    p = Path(name_or_path)
    if not p.exists():
        p = STYLES_DIR / f"{name_or_path}.json"
    if not p.exists():
        raise FileNotFoundError(f"스타일이 없다: {name_or_path} (있는 것: {', '.join(list_styles())})")
    style = json.loads(p.read_text(encoding="utf-8"))
    style["_dir"] = str(p.parent)
    return style


def list_styles() -> list:
    return sorted(p.stem for p in STYLES_DIR.glob("*.json"))


def apply_style(prompt: str, style: Optional[dict], kit: Optional[dict] = None) -> str:
    """스타일 앞뒤 문구와 게임별 키트 문구를 붙인다. 순서: 앞문구, 키트, 본문, 뒷문구."""
    parts = []
    if style and style.get("prefix"):
        parts.append(style["prefix"].strip())
    if kit and kit.get("style_text"):
        parts.append(kit["style_text"].strip())
    if kit and kit.get("palette_text"):
        parts.append(kit["palette_text"].strip())
    parts.append(prompt.strip())
    if style and style.get("suffix"):
        parts.append(style["suffix"].strip())
    return "\n".join(parts)


def load_kit(path: Optional[str]) -> dict:
    """게임별 스타일 키트(JSON). style_text, palette_text, references(경로 목록), reference_note."""
    if not path:
        return {}
    p = Path(path)
    kit = json.loads(p.read_text(encoding="utf-8"))
    kit["_dir"] = str(p.parent)
    kit["references"] = [str((p.parent / r).resolve()) if not os.path.isabs(r) else r
                         for r in kit.get("references", [])]
    return kit


def styled(client: ImageClient, prompt: str, style: Optional[dict] = None, kit: Optional[dict] = None,
           refs: Sequence[Any] = (), ref_max_side: int = 1024, **overrides: Any) -> Result:
    """스타일·키트를 적용해 만든다. 참조 이미지가 있으면 edits, 없으면 generations 를 쓴다.

    매개변수 우선순위: overrides > 키트 defaults > 스타일 defaults.
    """
    style = style or {}
    kit = kit or {}
    params = dict(style.get("defaults") or {})
    params.update(kit.get("defaults") or {})
    params.update({k: v for k, v in overrides.items() if v is not None})
    full = apply_style(prompt, style, kit)
    all_refs = list(refs) + list(kit.get("references") or [])
    model = params.pop("model", None)
    if all_refs:
        note = kit.get("reference_note") or (
            "Use the attached image(s) only as an art style reference: match their rendering style, "
            "line weight, shading and color palette. Draw the new subject described below, not the reference subject.")
        blobs = [shrink_reference(r, ref_max_side) for r in all_refs]
        r = client.edit(note + "\n" + full, blobs, model, **params)
    else:
        r = client.generate(full, model, **params)
    r.extra.update({"style": style.get("name"), "kit": kit.get("name"), "subject_prompt": prompt})
    return r


# ---------- CLI ----------
def _add_common(p: argparse.ArgumentParser) -> None:
    p.add_argument("--prompt", required=True, help="그릴 내용. '@파일' 이면 파일에서 읽는다")
    p.add_argument("--model", default=None, help="flare | sunburst | 전체 모델 이름")
    p.add_argument("--size", default=None, help="예: 1024x1024, 1536x1024, auto")
    p.add_argument("--quality", default=None, help="low | medium | high | xhigh | max | auto")
    p.add_argument("--background", default=None, help="transparent | opaque | auto")
    p.add_argument("--format", dest="output_format", default=None, help="png | webp | jpeg")
    p.add_argument("--n", type=int, default=None)
    p.add_argument("--style", default=None, help="styles/ 의 프리셋 이름 또는 JSON 경로")
    p.add_argument("--kit", default=None, help="게임별 스타일 키트 JSON 경로")
    p.add_argument("--param", action="append", default=[], metavar="K=V", help="그 밖의 API 매개변수")
    p.add_argument("--out", required=True, help="결과 경로(확장자는 형식에 맞춰 바뀐다)")
    p.add_argument("--post", default=None, help="후처리 단계. 예: 'clean_alpha,trim:pad=8,fit:size=512'")
    p.add_argument("--force", action="store_true", help="캐시를 무시하고 다시 호출")
    p.add_argument("--variant", default=None, help="같은 요청의 다른 뽑기(캐시 키만 달라진다)")
    p.add_argument("--max-calls", type=int, default=None, help="이번 실행에서 새로 할 성공 호출의 상한(장부의 옛 기록은 안 센다)")
    p.add_argument("--max-total-calls", type=int, default=None, help="장부 전체에 쌓인 성공 호출의 상한")
    p.add_argument("--cache-dir", default=str(DEFAULT_CACHE))


def _parse_kv(items: Sequence[str]) -> dict:
    out = {}
    for it in items:
        k, _, v = it.partition("=")
        try:
            out[k] = json.loads(v)
        except json.JSONDecodeError:
            out[k] = v
    return out


def _read_prompt(s: str) -> str:
    return Path(s[1:]).read_text(encoding="utf-8") if s.startswith("@") else s


def main(argv: Optional[Sequence[str]] = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("generate", help="글 → 이미지")
    _add_common(g)
    g.add_argument("--ref", action="append", default=[], help="그림체 참조 이미지(있으면 edits 로 보낸다)")
    e = sub.add_parser("edit", help="이미지(+마스크) + 글 → 이미지")
    _add_common(e)
    e.add_argument("--image", action="append", required=True, help="입력 이미지. 여러 번 쓸 수 있다")
    e.add_argument("--mask", default=None)
    e.add_argument("--input-fidelity", default=None)
    u = sub.add_parser("usage", help="장부 합계 보기")
    u.add_argument("--cache-dir", default=str(DEFAULT_CACHE))
    sub.add_parser("styles", help="스타일 프리셋 목록")
    a = ap.parse_args(argv)

    if a.cmd == "styles":
        for s in list_styles():
            st = load_style(s)
            print(f"{s:24s} {st.get('description', '')}")
        return 0
    client = ImageClient(cache_dir=a.cache_dir, max_calls=getattr(a, "max_calls", None),
                         max_total_calls=getattr(a, "max_total_calls", None))
    if a.cmd == "usage":
        print(json.dumps(client.usage_summary(), ensure_ascii=False, indent=2))
        return 0

    style, kit = load_style(a.style), load_kit(a.kit)
    prompt = _read_prompt(a.prompt)
    common = dict(model=a.model, size=a.size, quality=a.quality, background=a.background,
                  output_format=a.output_format, n=a.n, variant=a.variant, force=a.force, **_parse_kv(a.param))
    try:
        if a.cmd == "generate":
            r = styled(client, prompt, style, kit, refs=a.ref, **common)
        else:
            params = dict(style.get("defaults") or {})
            params.update(kit.get("defaults") or {})
            params.update({k: v for k, v in common.items() if v is not None})
            r = client.edit(apply_style(prompt, style, kit), a.image, mask=a.mask,
                            input_fidelity=a.input_fidelity, **params)
            r.extra.update({"style": style.get("name"), "kit": kit.get("name"), "subject_prompt": prompt})
    except (ImageGenError, BudgetExceeded) as ex:
        print(f"실패: {ex}", file=sys.stderr)
        return 1
    paths = r.save(a.out)
    if a.post:
        import post
        for p in paths:
            post.process_file(p, post.parse_steps(a.post))
    for p in paths:
        print(p)
    print(f"model={r.model} cached={r.cached} elapsed={r.elapsed_s:.1f}s usage={json.dumps(r.usage)}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
