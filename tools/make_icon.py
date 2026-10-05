"""앱 아이콘 생성: 3×3 모자이크 격자(크림 바탕 + 차콜 칸 4개 + 테라코타 가운데 칸).

사용법: python tools/make_icon.py
결과(docs/asset-specs.md 2절 규격):
  icon.svg                                 Godot 프로젝트 아이콘(config/icon, 에디터·데스크톱)
  assets/icon/store_512.png                Play 스토어 아이콘 (스토어 콘솔에 직접 올린다)
  assets/icon/launcher_192.png             런처 기본(안드로이드 7 이하)
  assets/icon/adaptive_foreground_432.png  적응형 전경(투명, 가운데 288 안)
  assets/icon/adaptive_background_432.png  적응형 배경(불투명 단색)
  assets/icon/adaptive_monochrome_432.png  안드로이드 13 테마 아이콘(흰 실루엣)
색은 앱 팔레트(scripts/ui/palette.gd)와 같다. 칸 배치를 바꾸려면 PATTERN만 고친다.
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "icon"

BG = "#F7F3EC"      # bg_base
EMPTY = "#E4DECE"   # grid_line — 빈 칸은 바탕과 살짝만 구분
FILLED = "#2B2A28"  # cell_filled
ACCENT = "#CC6B49"  # accent
# F=채움, A=강조, .=빈 칸
PATTERN = ["F.F", ".A.", "F.F"]
SS = 4  # 슈퍼샘플링 배율(가장자리 계단 방지)


def cells(size, grid_frac):
    """(x0, y0, x1, y1, kind) 목록. grid_frac = 격자 한 변 / 캔버스 한 변."""
    grid = size * grid_frac
    gap = grid * 0.06
    cell = (grid - 2 * gap) / 3
    origin = (size - grid) / 2
    out = []
    for r, row in enumerate(PATTERN):
        for c, kind in enumerate(row):
            x = origin + c * (cell + gap)
            y = origin + r * (cell + gap)
            out.append((x, y, x + cell, y + cell, kind, cell * 0.2))
    return out


def render(size, grid_frac, bg=BG, colors=None, skip_empty=False):
    colors = colors or {"F": FILLED, "A": ACCENT, ".": EMPTY}
    big = size * SS
    img = Image.new("RGBA", (big, big), bg if bg else (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for x0, y0, x1, y1, kind, radius in cells(big, grid_frac):
        if skip_empty and kind == ".":
            continue
        d.rounded_rectangle((x0, y0, x1, y1), radius=radius, fill=colors[kind])
    return img.resize((size, size), Image.LANCZOS)


def write_svg(path, size=128, grid_frac=0.72):
    rects = "\n".join(
        f'  <rect x="{x0:.2f}" y="{y0:.2f}" width="{x1 - x0:.2f}" height="{y1 - y0:.2f}" rx="{r:.2f}" '
        f'fill="{ {"F": FILLED, "A": ACCENT, ".": EMPTY}[k] }"/>'
        for x0, y0, x1, y1, k, r in cells(size, grid_frac)
    )
    path.write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">\n'
        f'  <rect width="{size}" height="{size}" fill="{BG}"/>\n{rects}\n</svg>\n',
        encoding="utf-8",
    )


def main():
    OUT.mkdir(exist_ok=True)
    # 스토어·런처 기본: 바탕까지 꽉 찬 정사각. 구글/런처가 모서리 마스크를 씌운다.
    render(512, 0.72).convert("RGB").save(OUT / "store_512.png")
    render(192, 0.72).save(OUT / "launcher_192.png")
    # 적응형: 바깥 72dp 중 가운데 48dp(= 432 중 288, 0.667)만 항상 보인다. 격자는 그 안 0.56.
    render(432, 0.56, bg=None).save(OUT / "adaptive_foreground_432.png")
    Image.new("RGB", (432, 432), BG).save(OUT / "adaptive_background_432.png")
    white = {"F": "#FFFFFF", "A": "#FFFFFF", ".": "#FFFFFF"}
    render(432, 0.56, bg=None, colors=white, skip_empty=True).save(OUT / "adaptive_monochrome_432.png")
    write_svg(ROOT / "icon.svg")
    print("ok:", ", ".join(sorted(p.name for p in OUT.glob("*.png"))), "+ icon.svg")


if __name__ == "__main__":
    main()
