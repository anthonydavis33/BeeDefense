"""Finish the hive tree sprites: take out the patch of ground each one was drawn on (the game draws
its own grass under them), add a soft shadow in its place, and make the honey color versions.

    python tools/art/hive_trees.py      # art/style/hives/theme/<t>.png -> art/style/hives/tree/<t>.png
                                        # and art/style/hives/tree/<t>_<color>.png, plus on_grass.png

The ground patch is found in the bottom rows of a sprite: there, only the trunk and roots (browns) and
their outlines stay, along with anything that isn't grass, stone or shadow (Waxworks' candles). GROUND_ROWS says how many rows that is for trees whose lowest leaves come down
low.

Honey colors touch only leaves: LEAVES says which colors are leaves for trees whose leaves aren't green,
and HIVE_BOXES keeps out a hive drawn in the same colors as its leaves. Leaves take a light wash of the
honey color, stronger in their highlights, and the top edge of each leaf clump catches a rim of the
honey's light color, as if lit by the honey. A few bright leaf pixels become sparks of it (embers for red,
frost for blue, bubbles for green, glints for amber).
"""
import colorsys
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/art"))
HIVES_DIR = ROOT / "art/style/hives"
TYPES = ["sting", "bomb", "scout", "mortar", "swarm", "burst", "lance", "static", "focus", "nurse", "fan",
         "martyr", "lookout", "waxworks"]
GROUND_ROWS = {}  # type -> rows from the bottom that count as ground (default DEFAULT_ROWS)
DEFAULT_ROWS = 11


def hsv(c):
    return colorsys.rgb_to_hsv(c[0] / 255, c[1] / 255, c[2] / 255)


def is_wood(c):
    h, s, v = hsv(c)
    return (h < 0.13 or h > 0.85) and 0.12 < s < 0.8 and v < 0.62


def without_ground(src, rows):
    im = src.copy()
    px = im.load()
    box = im.getbbox()
    top = box[3] - rows
    wood = {(x, y) for y in range(top, box[3]) for x in range(im.width) if px[x, y][3] and is_wood(px[x, y])}
    for y in range(top, box[3]):
        for x in range(im.width):
            if not px[x, y][3] or (x, y) in wood:
                continue
            h, s, v = hsv(px[x, y])
            near_wood = any((x + dx, y + dy) in wood for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            grassy = 0.13 <= h <= 0.5 and s > 0.15
            stony = s < 0.2 and 0.22 <= v < 0.8
            dark = v < 0.22 and not near_wood  # keep the outlines of roots
            if grassy or stony or dark or (px[x, y][3] < 255):
                px[x, y] = (0, 0, 0, 0)
    return im


def with_shadow(im):
    """A soft oval shadow under the trunk, drawn behind the tree in two dithered steps."""
    px = im.load()
    box = im.getbbox()
    bottom = box[3]
    trunk = [x for x in range(im.width) for y in range(bottom - 6, bottom) if px[x, y][3]]
    cx = (min(trunk) + max(trunk)) / 2 if trunk else im.width / 2
    rx, ry = max(10, (box[2] - box[0]) * 0.36), 4.5
    shadow = Image.new("RGBA", im.size)
    sp = shadow.load()
    cy = bottom - 3
    for y in range(im.height):
        for x in range(im.width):
            d = ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2
            if d < 0.55:
                sp[x, y] = (18, 34, 24, 110)
            elif d < 1.0 and (x + y) % 2 == 0:
                sp[x, y] = (18, 34, 24, 80)
    shadow.alpha_composite(im)
    return shadow


def green(h, s, v, y):
    return 0.17 <= h <= 0.5 and s > 0.15


LEAVES = {
    "static": lambda h, s, v, y: green(h, s, v, y) or (0.5 < h < 0.72 and s > 0.15),
    "nurse": lambda h, s, v, y: y < 44 and ((h > 0.85 or h < 0.03) and s > 0.1 and v > 0.55 or s < 0.16 and v > 0.78),
    "martyr": lambda h, s, v, y: (h < 0.09 or h > 0.92) and s > 0.35 and v > 0.3,
    "waxworks": lambda h, s, v, y: y < 42 and 0.07 < h < 0.18 and v > 0.7,
}
HIVE_BOXES = {"martyr": [(29, 13, 45, 32)]}
# per honey color: (dark tone, light tone, wash strength, rim strength)
HONEY = {
    "red": ((140, 38, 44), (250, 128, 88), 0.40, 0.7, (255, 150, 60)),
    "purple": ((80, 48, 128), (196, 146, 236), 0.38, 0.65, (236, 200, 255)),
    "green": ((36, 92, 52), (204, 236, 80), 0.36, 0.7, (226, 255, 96)),
    "blue": ((48, 84, 160), (196, 226, 252), 0.38, 0.75, (246, 252, 255)),
    "amber": ((184, 112, 30), (255, 222, 118), 0.36, 0.7, (255, 236, 140)),
}
SPARK_EVERY = 31  # about one leaf pixel in this many, among the bright ones, is a spark of the honey's color


def honey_tinted(src, name, color):
    dark, light, wash, rim, spark = HONEY[color]
    is_leaf = LEAVES.get(name, green)
    boxes = HIVE_BOXES.get(name, [])
    im = src.copy()
    px = im.load()
    leaf = set()
    for y in range(im.height):
        for x in range(im.width):
            c = px[x, y]
            if c[3] < 255 or any(x0 <= x < x1 and y0 <= y < y1 for x0, y0, x1, y1 in boxes):
                continue
            if is_leaf(*hsv(c), y):
                leaf.add((x, y))
    for x, y in leaf:
        r, g, b, a = px[x, y]
        lum = (0.3 * r + 0.59 * g + 0.11 * b) / 255
        tone = [d + (l - d) * lum for d, l in zip(dark, light)]
        k = wash * (0.55 + 0.45 * lum)
        if (x, y - 1) not in leaf and lum > 0.3:
            tone, k = light, rim
        elif lum > 0.4 and (x * 7 + y * 13 + x * y) % SPARK_EVERY == 0:
            tone, k = spark, 1.0  # embers, frost, bubbles, glints
        c = [o + (t - o) * k for o, t in zip((r, g, b), tone)]
        px[x, y] = (round(c[0]), round(c[1]), round(c[2]), a)
    return im


def main():
    out = HIVES_DIR / "tree"
    out.mkdir(parents=True, exist_ok=True)
    for name in TYPES:
        src = Image.open(HIVES_DIR / "theme" / f"{name}.png").convert("RGBA")
        clean = without_ground(src, GROUND_ROWS.get(name, DEFAULT_ROWS))
        tree = with_shadow(clean)
        tree.save(out / f"{name}.png")
        for color in HONEY:
            honey_tinted(tree, name, color).save(out / f"{name}_{color}.png")
    on_grass([out / f"{n}.png" for n in TYPES], HIVES_DIR / "on_grass.png")
    on_grass([out / f"{n}{c}.png" for c in ["", "_red", "_purple", "_green", "_blue", "_amber"] for n in TYPES],
             HIVES_DIR / "on_grass_colors.png", cols=len(TYPES))


def on_grass(files, path, cols=7):
    """The sprites standing on the game's grass at game size (2x), with labels."""
    import mock_animated as M
    cell = 64 * 2 + 8
    rows = math.ceil(len(files) / cols)
    W, H = cols * cell, rows * (cell + 14)
    M.W, M.HGT = W, H
    M.PATH = [(-500, -500), (-499, -500)]  # no path on this sheet
    sheet = M.ground()
    draw = ImageDraw.Draw(sheet)
    for k, f in enumerate(files):
        im = Image.open(f).convert("RGBA")
        x, y = (k % cols) * cell + 4, (k // cols) * (cell + 14)
        sheet.alpha_composite(im.resize((128, 128), Image.NEAREST), (x, y))
        draw.text((x + 2, y + 128), f.stem, fill=(255, 255, 255, 255))
    sheet.save(path)


if __name__ == "__main__":
    main()
