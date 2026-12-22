"""Make the honey color versions of a hive tree by recoloring it (a palette swap), keeping its shading.

    python tools/art/honey_tint.py bomb [more types...]     # art/style/hives/theme/<t>.png -> art/style/hives/color/<t>_<color>.png
    python tools/art/honey_tint.py --all

Leaves (greens, and the tree's own theme color where it has one) move most of the way to the honey
color, the hive's honey (golds, oranges and reds) moves all the way, and the trunk (dark browns), outlines and
shadow stay as they are. Each color has a hue, how far leaves move, and a saturation floor so pale
trees still take the color.
"""
import colorsys
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
HIVES = ROOT / "art/style/hives"
TYPES = ["sting", "bomb", "scout", "mortar", "swarm", "burst", "lance", "static", "focus", "nurse", "fan",
         "martyr", "lookout", "waxworks"]
# hue (0-1), leaf mix, saturation floor, value scale
COLORS = {
    "red": (0.01, 0.85, 0.65, 1.12),
    "purple": (0.78, 0.8, 0.45, 0.95),
    "green": (0.30, 0.8, 0.55, 1.0),
    "blue": (0.57, 0.8, 0.45, 1.05),
    "amber": (0.10, 0.8, 0.6, 1.05),
}


def tint(src, color):
    hue, mix, sat_floor, value = COLORS[color]
    im = src.copy()
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if not a:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if s < 0.18 or v < 0.16:
                continue  # trunk shadows, outlines, greys and whites stay
            warm = h < 0.14 or h > 0.92  # honey: golds, oranges, reds
            if warm and v < 0.5 and s < 0.7:
                continue  # trunk and branches: dark browns stay
            k = 1.0 if warm and s > 0.45 else mix
            nr, ng, nb = colorsys.hsv_to_rgb(hue, max(s, sat_floor), min(1.0, v * value))
            px[x, y] = (round(r + (nr * 255 - r) * k), round(g + (ng * 255 - g) * k), round(b + (nb * 255 - b) * k), a)
    return im


def main():
    names = TYPES if "--all" in sys.argv else [a for a in sys.argv[1:] if not a.startswith("--")]
    (HIVES / "color").mkdir(parents=True, exist_ok=True)
    for name in names:
        src = Image.open(HIVES / "theme" / f"{name}.png").convert("RGBA")
        for color in COLORS:
            tint(src, color).save(HIVES / "color" / f"{name}_{color}.png")


if __name__ == "__main__":
    main()
