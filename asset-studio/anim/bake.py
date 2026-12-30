"""굽기: Clip/KeyClip → 런타임이 읽는 Luau 자료 모듈.

자료 형식 "doppel-anim" v1 (필드 설명은 README.md 의 "구운 자료 형식")
- 회전·위치·크기 값은 정수로 양자화해 적는다(rotScale, posScale, sizeScale 로 나누면 원래 값).
- 채널마다 키 프레임 번호 t(없으면 모든 프레임), 구간 이징 번호 e(없으면 선형), 값 v 를 가진다.
- 변화가 없고 기본값(회전 없음, 위치 0, 크기 1)인 채널은 뺀다.

evaluate() 는 런타임(ClipEval.luau)과 같은 식으로 값을 구한다. 교차 시험의 기준값을 만든다.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np

from rig import mathx as mx
from rig.skeleton import Skeleton

from .clip import Clip, KeyClip, Marker, Phase
from .curves import EASE_ID, ease

FORMAT = "doppel-anim"
VERSION = 1
ROT_SCALE = 32767
POS_SCALE = 1000
SIZE_SCALE = 1000
PRIORITIES = ["Core", "Idle", "Movement", "Action", "Override"]


# ---------- 키 줄이기 ----------
def _reduce(values: np.ndarray, err_fn, tol: float) -> list[int]:
    """앞에서부터 욕심내어 키를 고른다. 고른 키 사이를 보간했을 때 오차가 tol 이하가 되게."""
    n = len(values)
    keys = [0]
    a = 0
    while a < n - 1:
        b = a + 1
        best = b
        while b < n:
            if b - a > 1:
                u = (np.arange(a + 1, b) - a) / (b - a)
                if err_fn(values[a], values[b], u, values[a + 1 : b]).max() > tol:
                    break
            best = b
            b += 1
        keys.append(best)
        a = best
    return keys


def _rot_err(a, b, u, mid):
    return np.degrees(mx.q_angle(mx.q_slerp(a, b, u), mid))


def _lin_err(a, b, u, mid):
    return np.abs(a + (b - a) * u[:, None] - mid).max(axis=1)


def _channel(values: np.ndarray, kind: str, reduce: bool, tol: float, loop: bool):
    scale = {"rot": ROT_SCALE, "pos": POS_SCALE, "size": SIZE_SCALE}[kind]
    default = {"rot": [0, 0, 0, 1], "pos": [0, 0, 0], "size": [1, 1, 1]}[kind]
    q = np.rint(values * scale).astype(int)
    if loop:
        q[-1] = q[0]
    if np.all(q == q[0]):
        if np.all(q[0] == np.rint(np.array(default) * scale).astype(int)):
            return None  # 기본값 그대로면 채널을 뺀다
        return {"t": [0], "v": q[0].tolist()}
    if not reduce:
        return {"v": q.reshape(-1).tolist()}
    keys = _reduce(values, _rot_err if kind == "rot" else _lin_err, tol)
    if len(keys) >= len(values) * 0.8:  # 줄어든 게 거의 없으면 촘촘하게 두는 편이 작다(t 배열이 없으므로)
        return {"v": q.reshape(-1).tolist()}
    return {"t": keys, "v": q[keys].reshape(-1).tolist()}


def _header(skel: Skeleton, name, fps, frames, loop, meta, markers, phases):
    root = next(i for i, p in enumerate(skel.parents) if p < 0)
    d = {
        "format": FORMAT,
        "version": VERSION,
        "name": name,
        "rig": skel.name,
        "fps": float(fps),
        "frames": int(frames),
        "length": round((frames - 1) / fps, 6),
        "loop": bool(loop),
        "additive": bool(meta.get("additive", False)),
        "priority": meta.get("priority", "Action"),
        "hipHeight": round(float(skel.neutral_pos[root][1]), 4),
        "rotScale": ROT_SCALE,
        "posScale": POS_SCALE,
        "sizeScale": SIZE_SCALE,
    }
    if "speed" in meta:
        d["speed"] = round(float(meta["speed"]), 4)
    if meta.get("hold_last"):
        d["holdLast"] = True
    d["tracks"] = []
    d["markers"] = [{"t": round(m.t, 4), "name": m.name, "value": m.value} for m in sorted(markers, key=lambda m: m.t)]
    d["phases"] = [{"name": p.name, "t0": round(p.t0, 4), "t1": round(p.t1, 4)} for p in phases]
    return d


def bake(clip: Clip, reduce: bool = True, tol_deg: float = 0.25, tol_pos: float = 0.004, tol_size: float = 0.003) -> dict:
    """표본 클립을 굽는다. reduce=True 면 보간 오차가 허용치 안인 키를 지운다."""
    sk = clip.skel
    d = _header(sk, clip.name, clip.fps, clip.n, clip.loop, clip.meta, clip.markers, clip.phases)
    rot = mx.q_continuous(mx.qnorm(clip.rot))
    for i, j in enumerate(sk.joints):
        tr = {"joint": j.name, "part": j.part or j.name}
        for kind, vals, tol in (("rot", rot[:, i], tol_deg), ("pos", clip.pos[:, i], tol_pos), ("size", clip.scale[:, i], tol_size)):
            ch = _channel(vals, kind, reduce, tol, clip.loop)
            if ch:
                tr[kind] = ch
        if len(tr) > 2:
            d["tracks"].append(tr)
    return d


def bake_keys(kc: KeyClip, fps: float = 60.0) -> dict:
    """키프레임과 이징을 그대로 굽는다(표본으로 만들지 않는다). 파일이 가장 작다.

    키 시각은 fps 의 프레임으로 반올림한다. 'spline' 이징과 IK·스프링 같은 표본 단계 연산은 담지 못한다.
    """
    sk = kc.skel
    if any(k.ease == "spline" for k in kc.keys):
        raise ValueError("spline 이징은 키 그대로 굽지 못한다. sample() 뒤 bake() 를 쓴다.")
    ts = [int(round(k.t * fps)) for k in kc.keys]
    if len(set(ts)) != len(ts):
        raise ValueError("키 시각이 같은 프레임에 겹친다. fps 를 올린다.")
    d = _header(sk, kc.name, fps, ts[-1] + 1, kc.loop, kc.meta, kc.markers, kc.phases)
    loc = [k.pose.local() for k in kc.keys]
    rot = mx.q_continuous(np.array([r for r, _ in loc]))
    pos = np.array([p for _, p in loc])
    eases = [EASE_ID[k.ease] for k in kc.keys[1:]]
    for i, j in enumerate(sk.joints):
        tr = {"joint": j.name, "part": j.part or j.name}
        for kind, vals, scale, default in (("rot", rot[:, i], ROT_SCALE, [0, 0, 0, 1]), ("pos", pos[:, i], POS_SCALE, [0, 0, 0])):
            q = np.rint(vals * scale).astype(int)
            if np.all(q == np.rint(np.array(default) * scale).astype(int)):
                continue
            ch = {"t": ts, "v": q.reshape(-1).tolist()}
            if any(e != 0 for e in eases):
                ch["e"] = eases
            tr[kind] = ch
        if len(tr) > 2:
            d["tracks"].append(tr)
    return d


# ---------- Luau 쓰기·읽기 ----------
def _lua(v, ind=0) -> str:
    pad = "\t" * ind
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, np.integer)):
        return str(int(v))
    if isinstance(v, float):
        return repr(round(v, 6)).rstrip("0").rstrip(".") if "e" not in repr(v) else repr(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, (list, tuple)):
        if all(isinstance(x, (int, float, np.integer)) and not isinstance(x, bool) for x in v):
            return "{" + ",".join(_lua(x) for x in v) + "}"
        return "{\n" + "".join(f"{pad}\t{_lua(x, ind + 1)},\n" for x in v) + pad + "}"
    if isinstance(v, dict):
        flat = all(not isinstance(x, (dict,)) and not (isinstance(x, list) and x and isinstance(x[0], (dict, list))) for x in v.values())
        if flat and ind > 1:
            return "{ " + ", ".join(f"{k} = {_lua(x, ind + 1)}" for k, x in v.items()) + " }"
        return "{\n" + "".join(f"{pad}\t{k} = {_lua(x, ind + 1)},\n" for k, x in v.items()) + pad + "}"
    raise TypeError(type(v))


def to_luau(data: dict) -> str:
    """구운 자료의 Luau 모듈 글자. stylua 가 건드리지 않게 표시를 한 번 넣는다.

    "return{" 를 붙여 쓴 데에는 까닭이 있다. 예전 출력에는 표시가 없어서, 쓰는 쪽이 줄 첫머리의 "return " 을 찾아
    표시를 스스로 끼워 넣었다(games/popup-book/art/dragon.py). 붙여 쓰면 그 코드가 표시를 또 넣지 않는다.
    """
    head = "-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (asset-studio/anim 의 bake)\n-- stylua: ignore\n"
    return head + "return" + _lua(data) + "\n"


def write(data: dict, path) -> int:
    text = to_luau(data)
    Path(path).write_text(text, encoding="utf-8")
    return len(text.encode("utf-8"))


def parse_luau(text: str):
    """to_luau 가 쓴 표(Luau 표 글자의 부분집합)를 파이썬 값으로 읽는다."""
    i, n = 0, len(text)

    def skip():
        nonlocal i
        while i < n:
            if text[i].isspace():
                i += 1
            elif text.startswith("--", i):
                while i < n and text[i] != "\n":
                    i += 1
            else:
                break

    def value():
        nonlocal i
        skip()
        c = text[i]
        if c == "{":
            i += 1
            arr, obj = [], {}
            while True:
                skip()
                if text[i] == "}":
                    i += 1
                    break
                j = i
                while j < n and (text[j].isalnum() or text[j] == "_"):
                    j += 1
                k = j
                while k < n and text[k] in " \t":
                    k += 1
                if j > i and not text[i].isdigit() and k < n and text[k] == "=" and text[k + 1] != "=":
                    key = text[i:j]
                    i = k + 1
                    obj[key] = value()
                else:
                    arr.append(value())
                skip()
                if text[i] in ",;":
                    i += 1
            return obj if obj else arr
        if c == '"':
            j = i + 1
            while text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            s = json.loads(text[i : j + 1])
            i = j + 1
            return s
        j = i
        while j < n and text[j] not in ",}; \t\r\n":
            j += 1
        tok = text[i:j]
        i = j
        if tok in ("true", "false"):
            return tok == "true"
        if tok == "nil":
            return None
        return int(tok) if tok.lstrip("-").isdigit() else float(tok)

    skip()
    if text.startswith("return", i):
        i += 6
    out = value()
    return out


def read(path) -> dict:
    return parse_luau(Path(path).read_text(encoding="utf-8"))


# ---------- 평가(런타임과 같은 식) ----------
def _slerp(a, b, t):
    d = a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
    if d < 0:
        b = [-x for x in b]
        d = -d
    if d > 0.9995:
        wa, wb = 1 - t, t
    else:
        th = math.acos(d)
        s = math.sin(th)
        wa, wb = math.sin((1 - t) * th) / s, math.sin(t * th) / s
    q = [wa * a[k] + wb * b[k] for k in range(4)]
    m = math.sqrt(sum(x * x for x in q))
    return [x / m for x in q]


def _decode(ch, width, scale, is_rot):
    v = ch["v"]
    keys = [[x / scale for x in v[k : k + width]] for k in range(0, len(v), width)]
    if is_rot:
        out = []
        for q in keys:
            m = math.sqrt(sum(x * x for x in q))
            out.append([x / m for x in q])
        keys = out
    return keys


def eval_channel(ch: dict, f: float, width: int, scale: float, is_rot: bool):
    """채널을 프레임 위치 f(실수)에서 읽는다."""
    keys = _decode(ch, width, scale, is_rot)
    t = ch.get("t")
    cnt = len(keys)
    if cnt == 1:
        return keys[0]
    if t is None:
        f = min(max(f, 0.0), cnt - 1)
        i = min(int(math.floor(f)), cnt - 2)
        u = f - i
    else:
        if f <= t[0]:
            return keys[0]
        if f >= t[-1]:
            return keys[-1]
        lo, hi = 0, cnt - 1
        while hi - lo > 1:
            mid = (lo + hi) // 2
            if t[mid] <= f:
                lo = mid
            else:
                hi = mid
        i = lo
        u = (f - t[i]) / (t[i + 1] - t[i])
    e = ch.get("e")
    if e:
        u = ease(e[i], u) if 0 <= u <= 1 else u
    if is_rot:
        return _slerp(keys[i], keys[i + 1], u)
    return [keys[i][k] + (keys[i + 1][k] - keys[i][k]) * u for k in range(width)]


def frame_at(data: dict, t: float) -> float:
    length = data["length"]
    if data.get("loop") and length > 0:
        t = t % length
    return min(max(t, 0.0), length) * data["fps"]


def evaluate(data: dict, t: float) -> dict:
    """시각 t(초)의 관절별 값. {관절: {"rot":[x,y,z,w], "pos":[..], "size":[..]}} (있는 채널만)"""
    f = frame_at(data, t)
    out = {}
    for tr in data["tracks"]:
        o = {}
        if "rot" in tr:
            o["rot"] = eval_channel(tr["rot"], f, 4, data["rotScale"], True)
        if "pos" in tr:
            o["pos"] = eval_channel(tr["pos"], f, 3, data["posScale"], False)
        if "size" in tr:
            o["size"] = eval_channel(tr["size"], f, 3, data["sizeScale"], False)
        out[tr["joint"]] = o
    return out


def to_clip(data: dict, skel: Skeleton, fps: float | None = None) -> Clip:
    """구운 자료를 다시 표본 클립으로(왕복 확인·미리보기용)."""
    fps = fps or data["fps"]
    n = int(round(data["length"] * fps)) + 1
    rot = skel.identity(n)
    pos = np.zeros((n, len(skel), 3))
    sc = np.ones((n, len(skel), 3))
    for f in range(n):
        t = min(f / fps, data["length"])
        was = data.get("loop")
        data["loop"] = False
        ev = evaluate(data, t)
        data["loop"] = was
        for name, o in ev.items():
            i = skel.idx(name)
            if "rot" in o:
                rot[f, i] = o["rot"]
            if "pos" in o:
                pos[f, i] = o["pos"]
            if "size" in o:
                sc[f, i] = o["size"]
    c = Clip(skel, mx.q_continuous(rot), pos, sc, fps, bool(data.get("loop")), data.get("name", ""))
    c.markers = [Marker(m["t"], m["name"], m.get("value", "")) for m in data.get("markers", [])]
    c.phases = [Phase(p["name"], p["t0"], p["t1"]) for p in data.get("phases", [])]
    c.meta = {"priority": data.get("priority"), "additive": data.get("additive", False)}
    if "speed" in data:
        c.meta["speed"] = data["speed"]
    if any(p.name == "active" for p in c.phases):  # 공격 구간이 있으면 검사기가 공격으로 본다
        c.meta["action"] = True
    return c


def to_interchange(clip: Clip) -> dict:
    """knowledge/character/animation-data.md 7절의 공용 중간 형식으로 바꾼다(관절 열쇠 = 자식 파트 이름, 값은 실수)."""
    sk = clip.skel
    root = next(i for i, p in enumerate(sk.parents) if p < 0)
    joints = {}
    rot = mx.q_continuous(clip.rot)
    for i, j in enumerate(sk.joints):
        e = {}
        if np.degrees(mx.q_angle(rot[:, i], mx.qid())).max() > 0.01:
            e["q"] = np.round(rot[:, i], 5).tolist()
        if np.abs(clip.pos[:, i]).max() > 1e-4:
            e["p"] = np.round(clip.pos[:, i], 4).tolist()
        if e:
            joints[j.part or j.name] = e
    return {
        "version": 1,
        "name": clip.name,
        "fps": clip.fps,
        "length": round(clip.length, 6),
        "loop": clip.loop,
        "priority": clip.meta.get("priority", "Action"),
        "rig": {"r15": "R15"}.get(sk.name, "Custom"),
        "hipHeight": round(float(sk.neutral_pos[root][1]), 4),
        "joints": joints,
        "markers": [{"t": round(m.t, 4), "name": m.name, "value": m.value} for m in clip.markers],
    }
