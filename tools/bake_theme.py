"""테마 배경 사진 굽기: _source/<name>-source.jpg -> <name>.jpg(1080x1920) + thumb/<name>.jpg(160x160).

사용법: python tools/bake_theme.py <name> <글자색 #RRGGBB> <light|dark>
  light = 사진을 밝은 대역으로(글자가 어두운 테마), dark = 어두운 대역으로.
저장한 JPEG를 다시 읽어 글자색과의 최저 대비를 잰다 — 4.5 미만이면 실패한다.
(JPEG 링잉이 대역 밖 픽셀을 만든다. CHANGELOG 2026-09-06 "assets/themes/" 절.)
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

THEMES = Path(__file__).resolve().parent.parent / "assets" / "themes"
W, H = 1080, 1920
MIN_CONTRAST = 4.5
TARGET_CONTRAST = 5.0  # 저장 후 흔들림 여유


def to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def lum(lin):
    return lin @ np.array([0.2126, 0.7152, 0.0722])


def hex_lum(h):
    rgb = np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255.0
    return float(lum(to_lin(rgb)))


def contrast(a, b):
    hi, lo = max(a, b), min(a, b)
    return (hi + 0.05) / (lo + 0.05)


def band(lin, lo, hi):
    """휘도를 [lo, hi]로 선형 압축. 색조는 유지하고, 밝힐 때 넘치는 채널은 흰색과 섞어 메운다."""
    L = lum(lin)
    a, b = np.percentile(L, 0.5), np.percentile(L, 99.5)
    target = lo + (np.clip(L, a, b) - a) / max(b - a, 1e-6) * (hi - lo)
    out = np.clip(lin * (target / np.maximum(L, 1e-6))[..., None], 0, 1)
    Lc = lum(out)
    t = np.clip((target - Lc) / np.maximum(1 - Lc, 1e-6), 0, 1)[..., None]
    return out + (1 - out) * t


def main(name, text_hex, mode):
    src = Image.open(THEMES / "_source" / f"{name}-source.jpg").convert("RGB")
    sw, sh = src.size
    cw, ch = (sw, sw * H // W) if sw * H <= sh * W else (sh * W // H, sh)
    left, top = (sw - cw) // 2, (sh - ch) // 2
    img = src.crop((left, top, left + cw, top + ch)).resize((W, H), Image.LANCZOS)
    lin = to_lin(np.asarray(img, dtype=np.float64) / 255.0)

    Lt = hex_lum(text_hex)
    # 대비 TARGET_CONTRAST를 맞추는 경계 휘도에서 시작해, 저장본이 4.5 밑이면 대역을 좁혀 다시 굽는다.
    edge = TARGET_CONTRAST * (Lt + 0.05) - 0.05 if mode == "light" else (Lt + 0.05) / TARGET_CONTRAST - 0.05
    out_path = THEMES / f"{name}.jpg"
    for step in range(25):  # 가는 결(대리석 무늬)은 링잉이 심해 더 좁혀야 한다
        lo, hi = (edge + 0.01 * step, 0.95) if mode == "light" else (0.003, edge - 0.005 * step)
        rgb = (to_srgb(band(lin, lo, hi)) * 255 + 0.5).astype(np.uint8)
        # subsampling=0(4:4:4): 색 있는 가는 선(대리석 결)이 크로마 서브샘플링으로 번지면 대역 밖으로 샌다.
        Image.fromarray(rgb).save(out_path, quality=82, optimize=True, subsampling=0)
        L = lum(to_lin(np.asarray(Image.open(out_path), dtype=np.float64) / 255.0))
        worst = contrast(Lt, L.min() if mode == "light" else L.max())
        if worst >= TARGET_CONTRAST - 0.1:
            break
    if worst < MIN_CONTRAST:
        sys.exit(f"{name}: 저장본 최저 대비 {worst:.2f} < {MIN_CONTRAST}")

    s = min(W, H)
    Image.fromarray(rgb).crop((0, (H - s) // 2, s, (H + s) // 2)).resize((160, 160), Image.LANCZOS) \
        .save(THEMES / "thumb" / f"{name}.jpg", quality=82, optimize=True)
    print(f"{name}: L=[{L.min():.3f}, {L.max():.3f}] 최저 대비 {worst:.2f}, "
          f"{out_path.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main(*sys.argv[1:4])
