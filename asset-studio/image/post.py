#!/usr/bin/env python3
"""게임 에셋 후처리 (pillow + numpy).

함수는 모두 PIL.Image 를 받아 새 PIL.Image(또는 수치)를 돌려준다.

- 투명: clean_alpha, chroma_key, bleed_alpha
- 크기: trim, fit, pad_square
- 스프라이트: slice_grid, detect_cells, align_frames, pack_atlas, frames_to_gif
- 타일: seam_score, make_seamless, tile_preview
- 색: reduce_palette, outline
- 단계 문자열: parse_steps("clean_alpha,trim:pad=8,fit:size=512") → apply_steps / process_file

로블록스 메모: 이미지 텍스처는 1024x1024 를 넘으면 올릴 때 줄어든다(「미확인」: 이 환경에 스튜디오가 없어
직접 확인하지 못했다). 그래서 fit 의 기본 상한을 1024 로 둔다.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Optional, Sequence

import numpy as np
from PIL import Image, ImageFilter

ROBLOX_MAX = 1024


# ---------- 기본 ----------
def _rgba(im: Image.Image) -> Image.Image:
    return im if im.mode == "RGBA" else im.convert("RGBA")


def _arr(im: Image.Image) -> np.ndarray:
    return np.asarray(_rgba(im)).astype(np.float32)


def _img(a: np.ndarray) -> Image.Image:
    return Image.fromarray(np.clip(a + 0.5, 0, 255).astype(np.uint8), "RGBA")


def has_alpha(im: Image.Image) -> bool:
    """투명한 화소가 실제로 있는가."""
    if im.mode not in ("RGBA", "LA", "PA"):
        return False
    return _rgba(im).getextrema()[3][0] < 255


def alpha_stats(im: Image.Image) -> dict:
    """알파 분포: 완전 투명, 반투명, 불투명 비율."""
    a = np.asarray(_rgba(im))[..., 3]
    n = a.size
    return {"transparent": float((a == 0).sum()) / n, "partial": float(((a > 0) & (a < 255)).sum()) / n,
            "opaque": float((a == 255).sum()) / n}


# ---------- 투명 배경 ----------
def bleed_alpha(im: Image.Image, iterations: int = 8) -> Image.Image:
    """투명 화소의 RGB 를 이웃 불투명 색으로 채운다(알파는 그대로).

    투명한 곳의 RGB 가 검정/흰색이면 축소·필터링 때 가장자리에 어두운/밝은 테가 생긴다. 그걸 막는다.
    """
    a = _arr(im)
    rgb, alpha = a[..., :3].copy(), a[..., 3]
    known = alpha > 0
    for _ in range(iterations):
        if known.all():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros(alpha.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            k = np.roll(known, (dy, dx), (0, 1))
            c = np.roll(rgb, (dy, dx), (0, 1))
            # 가장자리 넘어온 것은 버린다
            if dy == 1: k[0, :] = False
            if dy == -1: k[-1, :] = False
            if dx == 1: k[:, 0] = False
            if dx == -1: k[:, -1] = False
            acc += c * k[..., None]
            cnt += k
        fill = (~known) & (cnt > 0)
        rgb[fill] = acc[fill] / cnt[fill][:, None]
        known = known | fill
    if not known.all() and known.any():
        rgb[~known] = rgb[known].mean(axis=0)
    return _img(np.dstack([rgb, alpha]))


def clean_alpha(im: Image.Image, low: int = 12, high: int = 245, bleed: int = 8,
                despeckle: int = 0) -> Image.Image:
    """알파 가장자리 정돈.

    low 이하 알파는 0, high 이상은 255 로 붙인다(옅은 얼룩과 반투명 구멍 제거).
    despeckle>0 이면 그 화소 수보다 작은 떨어진 조각을 지운다. bleed>0 이면 색 번짐 채움을 한다.
    """
    a = _arr(im)
    al = a[..., 3]
    al = np.where(al <= low, 0, al)
    al = np.where(al >= high, 255, al)
    a[..., 3] = al
    out = _img(a)
    if despeckle > 0:
        out = remove_small_islands(out, despeckle)
    if bleed > 0:
        out = bleed_alpha(out, bleed)
    return out


def _label(mask: np.ndarray) -> tuple:
    """4방향 연결 성분 라벨(numpy 만으로, 반복 전파). 반환: (라벨 배열, 개수)"""
    h, w = mask.shape
    lab = np.where(mask, np.arange(1, h * w + 1, dtype=np.int64).reshape(h, w), 0)
    while True:
        prev = lab
        m = lab.copy()
        m[1:, :] = np.maximum(m[1:, :], lab[:-1, :])
        m[:-1, :] = np.maximum(m[:-1, :], lab[1:, :])
        m[:, 1:] = np.maximum(m[:, 1:], lab[:, :-1])
        m[:, :-1] = np.maximum(m[:, :-1], lab[:, 1:])
        lab = np.where(mask, m, 0)
        if (lab == prev).all():
            break
    ids, inv = np.unique(lab, return_inverse=True)
    return inv.reshape(h, w), len(ids) - (1 if ids[0] == 0 else 0)


def remove_small_islands(im: Image.Image, min_pixels: int = 64) -> Image.Image:
    """본체에서 떨어진 작은 조각(먼지)을 지운다."""
    try:
        from scipy import ndimage  # 있으면 빠르다
        a = np.asarray(_rgba(im)).copy()
        lab, n = ndimage.label(a[..., 3] > 0)
        if n:
            sizes = ndimage.sum(np.ones_like(lab), lab, index=np.arange(1, n + 1))
            small = np.isin(lab, np.nonzero(sizes < min_pixels)[0] + 1)
            a[small, 3] = 0
        return Image.fromarray(a, "RGBA")
    except ImportError:
        a = np.asarray(_rgba(im)).copy()
        lab, n = _label(a[..., 3] > 0)
        sizes = np.bincount(lab.ravel())
        small = (sizes < min_pixels)[lab] & (lab > 0)
        a[small, 3] = 0
        return Image.fromarray(a, "RGBA")


def chroma_key(im: Image.Image, color: Optional[Sequence[int]] = None, tol: float = 40.0,
               soft: float = 30.0, border_only: bool = True) -> Image.Image:
    """단색 배경을 투명으로 바꾼다. API 의 투명 배경을 못 쓸 때(예: 편집 결과가 불투명) 쓴다.

    color 가 None 이면 네 귀퉁이 색의 중앙값을 배경으로 본다.
    border_only=True 면 테두리에서 이어진 배경만 지운다(물체 안의 같은 색은 남긴다).
    tol 안쪽은 완전 투명, tol~tol+soft 는 서서히 불투명.
    """
    a = _arr(im)
    rgb = a[..., :3]
    if color is None:
        k = max(2, min(rgb.shape[0], rgb.shape[1]) // 50)
        corners = np.concatenate([rgb[:k, :k].reshape(-1, 3), rgb[:k, -k:].reshape(-1, 3),
                                  rgb[-k:, :k].reshape(-1, 3), rgb[-k:, -k:].reshape(-1, 3)])
        color = np.median(corners, axis=0)
    dist = np.sqrt(((rgb - np.asarray(color, np.float32)) ** 2).sum(-1))
    alpha = np.clip((dist - tol) / max(soft, 1e-6), 0, 1)
    if border_only:
        bg = dist < (tol + soft)
        try:
            from scipy import ndimage
            lab, _ = ndimage.label(bg)
        except ImportError:
            lab, _ = _label(bg)
        edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
        connected = np.isin(lab, edge[edge > 0])
        alpha = np.where(connected, alpha, 1.0)
    # 배경색이 섞인 가장자리 색을 되돌린다 (C = a*F + (1-a)*B  →  F)
    al = alpha[..., None]
    fg = np.where(al > 0.02, (rgb - (1 - al) * np.asarray(color, np.float32)) / np.maximum(al, 0.02), rgb)
    a[..., :3] = np.clip(fg, 0, 255)
    a[..., 3] = a[..., 3] * alpha
    return _img(a)


# ---------- 크기 ----------
def content_bbox(im: Image.Image, threshold: int = 8) -> Optional[tuple]:
    """알파가 threshold 를 넘는 영역의 상자 (left, top, right, bottom). 없으면 None."""
    al = np.asarray(_rgba(im))[..., 3] > threshold
    if not al.any():
        return None
    ys, xs = np.nonzero(al.any(1))[0], np.nonzero(al.any(0))[0]
    return int(xs[0]), int(ys[0]), int(xs[-1]) + 1, int(ys[-1]) + 1


def trim(im: Image.Image, pad: int = 0, threshold: int = 8) -> Image.Image:
    """투명 여백을 자르고 pad 만큼 다시 둘러 준다."""
    im = _rgba(im)
    box = content_bbox(im, threshold)
    if box is None:
        return im
    c = im.crop(box)
    if pad <= 0:
        return c
    out = Image.new("RGBA", (c.width + 2 * pad, c.height + 2 * pad), (0, 0, 0, 0))
    out.paste(c, (pad, pad))
    return out


def pad_square(im: Image.Image, fill: Sequence[int] = (0, 0, 0, 0)) -> Image.Image:
    """짧은 쪽에 여백을 넣어 정사각형으로 만든다."""
    im = _rgba(im)
    s = max(im.size)
    out = Image.new("RGBA", (s, s), tuple(fill))
    out.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
    return out


def fit(im: Image.Image, size: Any = ROBLOX_MAX, mode: str = "contain", upscale: bool = False,
        max_side: int = ROBLOX_MAX, resample: str = "lanczos") -> Image.Image:
    """크기 맞추기.

    size: 정수(정사각형) 또는 (w, h) 또는 "WxH".
    mode: contain(비율 유지, 여백 투명) | cover(비율 유지, 넘치는 곳 자름) | stretch | max(긴 변만 줄임)
    max_side 를 넘는 크기는 거절한다(로블록스 텍스처 한도). resample: lanczos | nearest(픽셀 아트)
    """
    if isinstance(size, str):
        w, h = (int(x) for x in size.lower().split("x")) if "x" in size.lower() else (int(size), int(size))
    elif isinstance(size, int):
        w = h = size
    else:
        w, h = size
    if max_side and max(w, h) > max_side:
        raise ValueError(f"요청 크기 {w}x{h} 가 한도 {max_side} 를 넘는다")
    rs = {"lanczos": Image.LANCZOS, "nearest": Image.NEAREST, "bilinear": Image.BILINEAR}[resample]
    im = _rgba(im)
    if im.mode == "RGBA" and rs != Image.NEAREST:
        im = bleed_alpha(im, 2) if has_alpha(im) else im
    if mode == "stretch":
        return im.resize((w, h), rs)
    if mode == "max":
        s = min(w / im.width, h / im.height)
        if s >= 1 and not upscale:
            return im
        return im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), rs)
    s = min(w / im.width, h / im.height) if mode == "contain" else max(w / im.width, h / im.height)
    if s > 1 and not upscale:
        s = 1.0
    r = im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), rs) if s != 1.0 else im
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.paste(r, ((w - r.width) // 2, (h - r.height) // 2))
    return out


# ---------- 스프라이트 시트 ----------
def slice_grid(im: Image.Image, cols: int, rows: int, inset: int = 0) -> list:
    """고른 격자로 자른다. 읽는 순서(왼→오, 위→아래). inset: 칸 테두리에서 안쪽으로 버릴 화소."""
    im = _rgba(im)
    frames = []
    for r in range(rows):
        for c in range(cols):
            x0, x1 = round(c * im.width / cols), round((c + 1) * im.width / cols)
            y0, y1 = round(r * im.height / rows), round((r + 1) * im.height / rows)
            frames.append(im.crop((x0 + inset, y0 + inset, x1 - inset, y1 - inset)))
    return frames


def detect_cells(im: Image.Image, min_gap: int = 4, threshold: int = 8) -> dict:
    """투명 틈으로 실제 행·열을 찾는다. 모델이 격자를 정확히 지키지 않을 때 확인용.

    반환: {"cols": [(x0,x1)…], "rows": [(y0,y1)…]}
    """
    al = np.asarray(_rgba(im))[..., 3] > threshold

    def runs(occupied: np.ndarray) -> list:
        out, start, gap = [], None, 0
        for i, v in enumerate(occupied):
            if v:
                if start is None:
                    start = i
                gap = 0
            elif start is not None:
                gap += 1
                if gap >= min_gap:
                    out.append((start, i - gap + 1))
                    start, gap = None, 0
        if start is not None:
            out.append((start, len(occupied) - gap))
        return out

    return {"cols": runs(al.any(0)), "rows": runs(al.any(1))}


def slice_auto(im: Image.Image, cols: int, rows: int, min_gap: int = 4) -> list:
    """투명 틈으로 행을 찾고, 행마다 열을 찾아 자른다. 개수가 맞지 않으면 고른 격자로 돌아간다."""
    im = _rgba(im)
    rws = detect_cells(im, min_gap)["rows"]
    if len(rws) != rows:
        return slice_grid(im, cols, rows)
    frames = []
    for y0, y1 in rws:
        band = im.crop((0, y0, im.width, y1))
        cs = detect_cells(band, min_gap)["cols"]
        if len(cs) != cols:
            return slice_grid(im, cols, rows)
        frames += [band.crop((x0, 0, x1, band.height)) for x0, x1 in cs]
    return frames


def align_frames(frames: Sequence[Image.Image], size: Optional[int] = None, anchor: str = "bottom",
                 pad: int = 2) -> list:
    """프레임마다 여백을 자르고 같은 크기 칸에 다시 놓는다.

    anchor: bottom(발 기준. 걷기·달리기) | center
    size: 칸 한 변. None 이면 가장 큰 프레임에 맞춘다. 모든 프레임에 같은 배율을 쓴다(크기 떨림 방지).
    """
    cut = [trim(f) for f in frames]
    mw, mh = max(c.width for c in cut), max(c.height for c in cut)
    cell = size or (max(mw, mh) + 2 * pad)
    s = min(1.0, (cell - 2 * pad) / max(mw, mh))
    out = []
    for c in cut:
        if s < 1.0:
            c = bleed_alpha(c, 2).resize((max(1, round(c.width * s)), max(1, round(c.height * s))), Image.LANCZOS)
        canvas = Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
        x = (cell - c.width) // 2
        y = cell - pad - c.height if anchor == "bottom" else (cell - c.height) // 2
        canvas.paste(c, (x, y))
        out.append(canvas)
    return out


def pack_atlas(frames: Sequence[Image.Image], names: Optional[Sequence[str]] = None, cols: Optional[int] = None,
               pad: int = 2, max_side: int = ROBLOX_MAX) -> tuple:
    """프레임을 한 장(아틀라스)으로 묶는다. 반환: (이미지, 좌표 dict)

    좌표: {"size":[W,H], "frames":{이름:{"x","y","w","h"}}} — 로블록스 ImageRectOffset/ImageRectSize 에 그대로 쓴다.
    pad: 프레임 사이 빈 화소(이웃 프레임 색이 번져 보이는 것 방지).
    """
    n = len(frames)
    names = list(names) if names else [f"frame_{i:02d}" for i in range(n)]
    cols = cols or int(np.ceil(np.sqrt(n)))
    rows = int(np.ceil(n / cols))
    cw, ch = max(f.width for f in frames), max(f.height for f in frames)
    W, H = cols * (cw + pad) + pad, rows * (ch + pad) + pad
    if max_side and max(W, H) > max_side:
        raise ValueError(f"아틀라스 {W}x{H} 가 한도 {max_side} 를 넘는다. 프레임을 줄이거나 나눠라")
    atlas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    coords = {"size": [W, H], "cell": [cw, ch], "pad": pad, "cols": cols, "rows": rows, "frames": {}}
    for i, f in enumerate(frames):
        x, y = pad + (i % cols) * (cw + pad), pad + (i // cols) * (ch + pad)
        atlas.paste(_rgba(f), (x, y))
        coords["frames"][names[i]] = {"x": x, "y": y, "w": f.width, "h": f.height}
    return atlas, coords


def frames_to_gif(frames: Sequence[Image.Image], path: Any, duration_ms: int = 100,
                  bg: Sequence[int] = (60, 60, 70)) -> Path:
    """프레임을 GIF 로 저장한다(움직임 확인용. 단색 배경에 올린다)."""
    out = []
    for f in frames:
        b = Image.new("RGBA", f.size, tuple(bg) + (255,))
        b.alpha_composite(_rgba(f))
        out.append(b.convert("P", palette=Image.ADAPTIVE, colors=255))
    path = Path(path)
    out[0].save(path, save_all=True, append_images=out[1:], duration=duration_ms, loop=0, disposal=2)
    return path


def frame_differences(frames: Sequence[Image.Image]) -> list:
    """이웃 프레임 사이의 평균 차이(0~255). 0 에 가까우면 움직임이 없는(같은) 프레임이다."""
    arrs = [_arr(f) * (_arr(f)[..., 3:4] / 255.0) for f in frames]
    return [float(np.abs(arrs[i] - arrs[(i + 1) % len(arrs)]).mean()) for i in range(len(arrs))]


# ---------- 타일 ----------
def seam_score(im: Image.Image) -> dict:
    """타일 이음매 검사.

    맞닿게 될 가장자리(왼↔오, 위↔아래) 화소 차이의 평균을, 그림 안쪽 이웃 화소 차이의 평균과 비교한다.
    ratio 가 1 에 가까우면 이음매가 안쪽과 구별되지 않는다. 대략 1.5 이하면 좋고, 2.5 이상이면 눈에 띈다.
    """
    a = np.asarray(im.convert("RGB")).astype(np.float32)
    seam_x = float(np.abs(a[:, 0] - a[:, -1]).mean())
    seam_y = float(np.abs(a[0, :] - a[-1, :]).mean())
    in_x = float(np.abs(a[:, 1:] - a[:, :-1]).mean())
    in_y = float(np.abs(a[1:, :] - a[:-1, :]).mean())
    return {"seam_x": round(seam_x, 2), "seam_y": round(seam_y, 2), "interior_x": round(in_x, 2),
            "interior_y": round(in_y, 2), "ratio_x": round(seam_x / max(in_x, 1e-6), 2),
            "ratio_y": round(seam_y / max(in_y, 1e-6), 2),
            "ratio": round(max(seam_x / max(in_x, 1e-6), seam_y / max(in_y, 1e-6)), 2)}


def make_seamless(im: Image.Image, blend: float = 0.15, keep_size: bool = True) -> Image.Image:
    """가장자리 띠를 반대쪽 띠와 서서히 섞어 이음매를 없앤다.

    blend: 섞는 띠의 너비(그림 크기 대비 비율). 결과는 띠만큼 작아지므로 keep_size 면 원래 크기로 늘린다.
    돌바닥처럼 무늬가 큰 그림은 띠 안에서 겹쳐 보일 수 있다. 그럴 때는 blend 를 줄이거나 다시 생성한다.
    """
    src = im.convert("RGB")
    a = np.asarray(src).astype(np.float32)
    h, w = a.shape[:2]
    bw, bh = max(1, int(w * blend)), max(1, int(h * blend))
    # 가로: 결과 너비 w-bw. 왼쪽 띠 = 오른쪽 끝 띠에서 왼쪽 띠로 넘어가는 섞임
    t = _smooth(np.linspace(0, 1, bw, dtype=np.float32))[None, :, None]
    a = np.concatenate([a[:, w - bw:] * (1 - t) + a[:, :bw] * t, a[:, bw:w - bw]], axis=1)
    t = _smooth(np.linspace(0, 1, bh, dtype=np.float32))[:, None, None]
    a = np.concatenate([a[h - bh:] * (1 - t) + a[:bh] * t, a[bh:h - bh]], axis=0)
    out = Image.fromarray(np.clip(a + 0.5, 0, 255).astype(np.uint8), "RGB")
    if keep_size:
        out = out.resize((w, h), Image.LANCZOS)
    return out


def _smooth(t: np.ndarray) -> np.ndarray:
    return t * t * (3 - 2 * t)


def tile_preview(im: Image.Image, nx: int = 2, ny: int = 2) -> Image.Image:
    """nx×ny 로 이어 붙인 그림(눈으로 이음매 확인)."""
    im = im.convert("RGB")
    out = Image.new("RGB", (im.width * nx, im.height * ny))
    for y in range(ny):
        for x in range(nx):
            out.paste(im, (x * im.width, y * im.height))
    return out


# ---------- 색·외곽선 ----------
def reduce_palette(im: Image.Image, colors: int = 16, dither: bool = False,
                   palette: Optional[Sequence[Sequence[int]]] = None, alpha_threshold: int = 128) -> Image.Image:
    """색 수를 줄인다. 알파는 0/255 로 가른다(픽셀 아트용).

    palette 를 주면 그 색들에만 맞춘다(게임 공통 팔레트로 통일할 때).
    """
    im = _rgba(im)
    a = np.asarray(im)
    alpha = np.where(a[..., 3] >= alpha_threshold, 255, 0).astype(np.uint8)
    rgb = Image.fromarray(a[..., :3], "RGB")
    d = Image.Dither.FLOYDSTEINBERG if dither else Image.Dither.NONE
    if palette:
        pal = Image.new("P", (1, 1))
        flat = [int(v) for c in palette for v in c[:3]]
        pal.putpalette(flat + flat[:3] * (256 - len(palette)))
        q = rgb.quantize(palette=pal, dither=d)
    else:
        # 투명한 곳의 색이 팔레트를 차지하지 않게 불투명 화소만으로 팔레트를 만든다
        opaque = a[..., :3][alpha > 0]
        if len(opaque) == 0:
            return im
        sample = Image.fromarray(opaque.reshape(1, -1, 3), "RGB")
        pal = sample.quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        q = rgb.quantize(palette=pal, dither=d)
    out = np.dstack([np.asarray(q.convert("RGB")), alpha])
    return Image.fromarray(out, "RGBA")


def count_colors(im: Image.Image) -> int:
    """불투명 화소의 서로 다른 색 수."""
    a = np.asarray(_rgba(im))
    return len(np.unique(a[a[..., 3] > 0][:, :3], axis=0))


def outline(im: Image.Image, width: int = 4, color: Sequence[int] = (255, 255, 255, 255),
            grow_canvas: bool = True) -> Image.Image:
    """물체 바깥에 단색 외곽선을 두른다(아이콘·스티커 느낌)."""
    im = _rgba(im)
    if grow_canvas:
        big = Image.new("RGBA", (im.width + 2 * width, im.height + 2 * width), (0, 0, 0, 0))
        big.paste(im, (width, width))
        im = big
    alpha = im.getchannel("A")
    grown = alpha
    for _ in range(width):  # 3x3 최대값 필터를 width 번 = 반지름 width 팽창
        grown = grown.filter(ImageFilter.MaxFilter(3))
    grown = grown.filter(ImageFilter.GaussianBlur(0.6))
    ring = Image.new("RGBA", im.size, tuple(color[:3]) + (0,))
    ca = color[3] if len(color) > 3 else 255
    ring.putalpha(grown.point(lambda v: v * ca // 255))
    ring.alpha_composite(im)
    return ring


def contact_sheet(images: Sequence[Image.Image], cols: int = 4, cell: int = 256,
                  bg: Sequence[int] = (70, 70, 84), labels: Optional[Sequence[str]] = None) -> Image.Image:
    """여러 장을 한 장에 모아 본다(검수용)."""
    from PIL import ImageDraw
    rows = (len(images) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell, rows * cell), tuple(bg))
    dr = ImageDraw.Draw(sheet)
    for i, im in enumerate(images):
        t = _rgba(im).copy()
        t.thumbnail((cell - 8, cell - 8), Image.LANCZOS)
        x, y = (i % cols) * cell + (cell - t.width) // 2, (i // cols) * cell + (cell - t.height) // 2
        sheet.paste(t, (x, y), t)
        if labels:
            dr.text(((i % cols) * cell + 4, (i // cols) * cell + 2), str(labels[i]), fill=(255, 255, 255))
    return sheet


# ---------- 단계 실행 ----------
STEPS = {
    "clean_alpha": clean_alpha, "bleed_alpha": bleed_alpha, "chroma_key": chroma_key,
    "despeckle": remove_small_islands, "trim": trim, "pad_square": pad_square, "fit": fit,
    "make_seamless": make_seamless, "reduce_palette": reduce_palette, "outline": outline,
}


def _coerce(v: str) -> Any:
    try:
        return json.loads(v)
    except json.JSONDecodeError:
        return v


def parse_steps(spec: Any) -> list:
    """'trim:pad=8,fit:size=512;mode=contain' 또는 [{"op":"trim","pad":8}] → [(이름, 인자 dict)]"""
    if not spec:
        return []
    out = []
    if isinstance(spec, str):
        for part in spec.split(","):
            part = part.strip()
            if not part:
                continue
            name, _, args = part.partition(":")
            kw = {}
            for a in filter(None, args.split(";")):
                k, _, v = a.partition("=")
                kw[k.strip()] = _coerce(v.strip())
            out.append((name.strip(), kw))
    else:
        for s in spec:
            if isinstance(s, str):
                out += parse_steps(s)
            else:
                s = dict(s)
                out.append((s.pop("op"), s))
    for name, _ in out:
        if name not in STEPS:
            raise ValueError(f"모르는 후처리 단계: {name} (있는 것: {', '.join(STEPS)})")
    return out


def apply_steps(im: Image.Image, steps: Sequence[tuple]) -> Image.Image:
    for name, kw in steps:
        im = STEPS[name](im, **kw)
    return im


def process_file(path: Any, steps: Sequence[tuple], out: Any = None, keep_raw: bool = True) -> Path:
    """파일에 후처리를 한다. 원본은 <name>.raw.<ext> 로 남기고, 매니페스트에 단계를 적는다. 결과는 PNG."""
    path = Path(path)
    im = Image.open(path)
    im.load()
    res = apply_steps(im, steps)
    out = Path(out) if out else path.with_suffix(".png")
    if keep_raw and out.with_suffix("") == path.with_suffix(""):
        path.replace(path.with_name(path.stem + ".raw" + path.suffix))
    res.save(out)
    mp = out.with_suffix(".json")
    if mp.exists():
        m = json.loads(mp.read_text(encoding="utf-8"))
        m["post"] = [{"op": n, **kw} for n, kw in steps]
        m["file"] = out.name
        m["final_size"] = list(res.size)
        import hashlib
        m["final_sha256"] = hashlib.sha256(out.read_bytes()).hexdigest()
        mp.write_text(json.dumps(m, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return out


def main(argv: Optional[Sequence[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="이미지 후처리")
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("run", help="단계 문자열을 적용")
    p.add_argument("input"); p.add_argument("--steps", required=True); p.add_argument("--out")
    p = sub.add_parser("seam", help="타일 이음매 수치")
    p.add_argument("input")
    p = sub.add_parser("sheet", help="스프라이트 시트 자르기 → 정렬 → 아틀라스 + JSON + GIF")
    p.add_argument("input"); p.add_argument("--cols", type=int, required=True); p.add_argument("--rows", type=int, required=True)
    p.add_argument("--cell", type=int, default=None); p.add_argument("--anchor", default="bottom")
    p.add_argument("--out", required=True, help="결과 이름(확장자 없이). .png .json .gif 가 생긴다")
    p.add_argument("--duration", type=int, default=100); p.add_argument("--frames", default=None, help="쓸 프레임 번호. 예: 0-7")
    p = sub.add_parser("info", help="크기·알파·색 수")
    p.add_argument("input")
    a = ap.parse_args(argv)
    if a.cmd == "run":
        print(process_file(a.input, parse_steps(a.steps), a.out))
    elif a.cmd == "seam":
        print(json.dumps(seam_score(Image.open(a.input)), indent=2))
    elif a.cmd == "info":
        im = Image.open(a.input)
        print(json.dumps({"size": im.size, "mode": im.mode, "alpha": alpha_stats(im), "bbox": content_bbox(im)}, indent=2))
    elif a.cmd == "sheet":
        frames = slice_auto(Image.open(a.input), a.cols, a.rows)
        if a.frames:
            lo, _, hi = a.frames.partition("-")
            frames = frames[int(lo):int(hi or lo) + 1]
        frames = align_frames(frames, a.cell, a.anchor)
        atlas, coords = pack_atlas(frames)
        out = Path(a.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        atlas.save(out.with_suffix(".png"))
        coords["frame_differences"] = [round(d, 2) for d in frame_differences(frames)]
        out.with_suffix(".atlas.json").write_text(json.dumps(coords, indent=2), encoding="utf-8")
        frames_to_gif(frames, out.with_suffix(".gif"), a.duration)
        print(out.with_suffix(".png"), out.with_suffix(".atlas.json"), out.with_suffix(".gif"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
