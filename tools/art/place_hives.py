"""Put each standalone hive (art/style/hives/alone/<type>.png) into the shared canopy tree, so every
hive type has the same tree and only the hive differs.

    python tools/art/place_hives.py          # writes art/style/hives/placed/<type>.png and placed_sheet.png

The tree is art/style/test/tree.png (no hive). Each hive is trimmed to what it draws and set in the
middle of the canopy, its bottom on the canopy's lower third, at the art's own scale.
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
HIVES = ROOT / "art/style/hives"
TYPES = ["sting", "bomb", "scout", "mortar", "swarm", "burst", "lance", "static", "focus", "nurse", "fan",
         "martyr", "lookout", "waxworks"]
HIVE_BOTTOM = 40  # art pixel row where a hive's lowest pixel sits
MAX_SIZE = 30  # hives bigger than this are shrunk to fit, by whole pixels


def without_ground(hive):
    """Drop the patch of grass and soil the model draws under a hive even when asked not to: green
    pixels anywhere, and dark, dull pixels in the bottom quarter of what's left."""
    import colorsys
    hive = hive.copy()
    px = hive.load()
    for y in range(hive.height):
        for x in range(hive.width):
            r, g, b, a = px[x, y]
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if a and 0.17 < h < 0.47 and s > 0.25:
                px[x, y] = (0, 0, 0, 0)
    box = hive.getbbox()
    if box:
        top = box[1] + (box[3] - box[1]) * 3 // 4
        for y in range(top, box[3]):
            for x in range(hive.width):
                r, g, b, a = px[x, y]
                h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
                if a and v < 0.35 and s < 0.6:
                    px[x, y] = (0, 0, 0, 0)
    return hive


def plain_hive():
    """The plain golden hive the model drew for Swarm, without its ground."""
    hive = without_ground(Image.open(HIVES / "alone" / "swarm.png").convert("RGBA"))
    return hive.crop(hive.getbbox())


def built(name):
    """Fanning, Lance and Swarm, which the model couldn't draw, put together from parts it could."""
    hive = plain_hive()
    pad = 8
    out = Image.new("RGBA", (hive.width + 2 * pad, hive.height + 2 * pad))
    hx, hy = pad, pad
    if name == "fan":
        # The wings of the bee the model drew when asked for a hive with wings, behind a plain hive
        bee = Image.open(HIVES / "alone" / "fan.png").convert("RGBA")
        bee = bee.crop(bee.getbbox())
        wings = bee.copy()
        px = wings.load()
        for y in range(wings.height):
            for x in range(wings.width):
                if abs(x - wings.width / 2) < wings.width * 0.22:
                    px[x, y] = (0, 0, 0, 0)
        out = Image.new("RGBA", (max(wings.width, hive.width) + 4, hive.height + 2 * pad))
        out.alpha_composite(wings, ((out.width - wings.width) // 2, pad - 2))
        hx = (out.width - hive.width) // 2
        out.alpha_composite(hive, (hx, hy))
        return out
    out.alpha_composite(hive, (hx, hy))
    px = out.load()
    if name == "lance":
        # A silver spear through the hive, low on the left to high on the right, with a point
        dark, mid, light = (93, 90, 94, 255), (185, 182, 187, 255), (222, 219, 224, 255)
        x0, y0, x1, y1 = 0, out.height - 6, out.width - 3, 5
        n = max(abs(x1 - x0), abs(y1 - y0))
        for k in range(n + 1):
            x = round(x0 + (x1 - x0) * k / n)
            y = round(y0 + (y1 - y0) * k / n)
            px[x, y] = light
            if y + 1 < out.height:
                px[x, y + 1] = mid
            if y + 2 < out.height:
                px[x, y + 2] = dark
        for dx, dy, c in [(1, -1, light), (2, -2, light), (2, -1, mid), (1, 0, mid), (2, 0, dark), (1, 1, dark)]:
            x, y = x1 + dx, y1 + dy
            if 0 <= x < out.width and 0 <= y < out.height:
                px[x, y] = c
    if name == "swarm":
        # Little bees in a ring around the hive: a yellow body, a black stripe and a pale wing
        import math
        cx, cy = out.width / 2, out.height / 2
        for k in range(7):
            a = k * math.tau / 7 + 0.4
            x = round(cx + math.cos(a) * (out.width / 2 - 2))
            y = round(cy + math.sin(a) * (out.height / 2 - 2))
            for dx, dy, c in [(0, 0, (245, 208, 97, 255)), (1, 0, (28, 26, 36, 255)), (2, 0, (245, 208, 97, 255)),
                              (1, -1, (244, 239, 226, 255))]:
                if 0 <= x + dx < out.width and 0 <= y + dy < out.height:
                    px[x + dx, y + dy] = c
    return out


BUILT = ["fan", "lance", "swarm"]


def placed(tree, hive):
    hive = without_ground(hive)
    hive = hive.crop(hive.getbbox())
    if max(hive.size) > MAX_SIZE:
        k = MAX_SIZE / max(hive.size)
        hive = hive.resize((max(1, round(hive.width * k)), max(1, round(hive.height * k))), Image.NEAREST)
    out = tree.copy()
    out.alpha_composite(hive, ((tree.width - hive.width) // 2, HIVE_BOTTOM - hive.height))
    return out


def main():
    tree = Image.open(ROOT / "art/style/test/tree.png").convert("RGBA")
    (HIVES / "placed").mkdir(parents=True, exist_ok=True)
    cell = 64 * 3 + 16
    sheet = Image.new("RGBA", (7 * cell, 4 * (cell + 16)), (60, 60, 60, 255))
    draw = ImageDraw.Draw(sheet)
    for k, name in enumerate(TYPES):
        hive = built(name) if name in BUILT else Image.open(HIVES / "alone" / f"{name}.png").convert("RGBA")
        result = placed(tree, hive)
        result.save(HIVES / "placed" / f"{name}.png")
        x, y = (k % 7) * cell, (k // 7) * 2 * (cell + 16)
        sheet.alpha_composite(hive.resize((hive.width * 4, hive.height * 4), Image.NEAREST), (x + 40, y + 40))
        sheet.alpha_composite(result.resize((192, 192), Image.NEAREST), (x + 8, y + cell + 16))
        draw.text((x + 8, y + 2 * cell + 18), name, fill="white")
    sheet.save(HIVES / "placed_sheet.png")


if __name__ == "__main__":
    main()
