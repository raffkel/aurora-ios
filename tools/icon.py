"""Рисует значок программы: python tools/icon.py (нужен Pillow)."""
from pathlib import Path

from PIL import Image, ImageDraw

SIZE, SCALE = 1024, 2
TARGET = Path(__file__).parent.parent / "Aurora/Resources/Assets.xcassets/AppIcon.appiconset/icon.png"
LINK_FOLDER = Path(__file__).parent.parent / "Link/Web"
LINK_SIZES = (48, 96, 128, 256)
# Узлы верхнего и нижнего края каждой ленты в сетке 256×256.
RIBBONS = [
    ("#9B78F8", "#7C6BFF", 255, [(-10, 235), (30, 175), (70, 106), (150, 104), (205, 55), (266, -25)], [(-10, 262), (30, 232), (70, 150), (150, 152), (205, 135), (266, 70)]),
    ("#4FA8FF", "#3FB6EE", 225, [(-10, 195), (30, 140), (75, 103), (150, 112), (205, 100), (266, 52)], [(-10, 235), (30, 180), (75, 148), (150, 158), (205, 150), (266, 112)]),
    ("#3FCF9E", "#55EDB4", 235, [(-10, 205), (30, 178), (75, 160), (150, 172), (205, 163), (266, 128)], [(-10, 250), (30, 218), (75, 202), (150, 214), (205, 209), (266, 182)]),
]


def rgb(value):
    return tuple(int(value[i:i + 2], 16) for i in (1, 3, 5))


def blend(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def smooth(nodes, steps=60):
    """Кривая Катмулла — Рома через все узлы."""
    ends = [nodes[0], *nodes, nodes[-1]]
    for p0, p1, p2, p3 in zip(ends, ends[1:], ends[2:], ends[3:]):
        for step in range(steps):
            t = step / steps
            yield tuple(
                0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                for a, b, c, d in zip(p0, p1, p2, p3)
            )


def gradient(side, first, last, vertical):
    strip = Image.new("RGB", (1, side) if vertical else (side, 1))
    strip.putdata([blend(first, last, i / (side - 1)) for i in range(side)])
    return strip.resize((side, side))


def main():
    side = SIZE * SCALE
    icon = gradient(side, rgb("#0B1030"), rgb("#163A54"), vertical=True)
    for left, right, alpha, top, bottom in RIBBONS:
        mask = Image.new("L", (side, side), 0)
        outline = [*smooth(top), *reversed(list(smooth(bottom)))]
        ImageDraw.Draw(mask).polygon([(x * side / 256, y * side / 256) for x, y in outline], fill=alpha)
        icon.paste(gradient(side, rgb(left), rgb(right), vertical=False), mask=mask)
    icon.resize((SIZE, SIZE), Image.LANCZOS).save(TARGET, optimize=True)
    for size in LINK_SIZES:
        icon.resize((size, size), Image.LANCZOS).save(LINK_FOLDER / f"icon-{size}.png", optimize=True)


if __name__ == "__main__":
    main()
