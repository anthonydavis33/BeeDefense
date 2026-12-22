"""Packs the map's sprites into game/art/world.png and world.json, and its ground textures into game/art/ground.png.

    python tools/art/pack_world.py

World: each hive type's tree and its honey colors (art/style/hives/tree), the bare tree, a sapling, flowers
in every honey color, a rock, and everything in art/style/map/done (the Captain, queen's hive, obstacles...)
and art/style/effects (from make_effects.py). The json gives each sprite's [x, y, width, height].
Ground: 16 px squares side by side: grass, clover, clover with yellow flowers, clover with a white flower,
dirt. game/scripts/game/world.gd lays them out. Run it again after changing a sprite.
"""
import colorsys
import json
from pathlib import Path

from PIL import Image

import hive_trees

ROOT = Path(__file__).resolve().parents[2]
STYLE = ROOT / "art/style"
OUT = ROOT / "game/art"
# hue, saturation times, value times
PETALS = {"red": None, "purple": (0.75, 0.85, 1.0), "green": (0.24, 0.95, 1.1), "blue": (0.56, 0.9, 1.15), "amber": (0.105, 1.05, 1.2)}


def load(path):
    return Image.open(STYLE / path).convert("RGBA")


def flower(color):
    im = load("test/flower_red.png")
    if PETALS[color] is None:
        return im
    hue, more_s, more_v = PETALS[color]
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if a and (h < 0.06 or h > 0.9) and s > 0.3:
                c = colorsys.hsv_to_rgb(hue, min(1, s * more_s), min(1, v * more_v))
                px[x, y] = tuple(round(k * 255) for k in c) + (a,)
    return im


def sapling(tree):
    """A few of the tree's own leaves on a thin stem."""
    out = Image.new("RGBA", (24, 28))
    leaves = tree.crop((22, 2, 42, 20))
    px = leaves.load()
    for y in range(18):
        for x in range(20):
            if ((x - 9.5) / 9.5) ** 2 + ((y - 8.5) / 8.5) ** 2 > 1:
                px[x, y] = (0, 0, 0, 0)
    for y in range(14, 26):
        for x, c in ((11, (92, 58, 40, 255)), (12, (58, 36, 34, 255))):
            out.putpixel((x, y), c)
    for x in range(7, 17):
        if x % 2:
            out.putpixel((x, 26), (18, 34, 24, 110))
    out.alpha_composite(leaves, (2, 1))
    return out


def ground():
    sheet = Image.new("RGB", (80, 16))
    grass, clover = load("test2/ground_grass_7.png"), load("test2/ground_grass_13.png")
    bare, white = clover.copy(), clover.copy()
    px, wp = bare.load(), white.load()
    bright = [(x, y) for y in range(16) for x in range(16) if px[x, y][0] > 90]  # the tile's own yellow flowers
    for x, y in bright:
        px[x, y] = wp[x, y] = px[(x + 5) % 16, (y + 3) % 16]
    for x, y, c in ((7, 6, (244, 239, 226)), (6, 7, (244, 239, 226)), (8, 7, (244, 239, 226)), (7, 8, (222, 214, 196)), (7, 7, (245, 208, 97))):
        wp[x, y] = c + (255,)
    for k, im in enumerate([grass, bare, clover, white, load("test2/ground_path_7.png")]):
        sheet.paste(im.convert("RGB"), (k * 16, 0))
    sheet.save(OUT / "ground.png")


def main():
    tree = hive_trees.with_shadow(hive_trees.without_ground(load("test/tree.png"), 14))
    sprites = {"tree": tree, "sapling": sapling(tree), "rock": load("test/rock.png")}
    for color in PETALS:
        sprites[f"flower_{color}"] = flower(color)
    for f in sorted((STYLE / "hives/tree").glob("*.png")):
        sprites[f.stem] = Image.open(f).convert("RGBA")
    for f in sorted((STYLE / "map/done").glob("*.png")) + sorted((STYLE / "effects").glob("*.png")):
        sprites[f.stem] = Image.open(f).convert("RGBA")
    width, x, y, row, places = 1024, 0, 0, 0, {}
    for name, im in sorted(sprites.items(), key=lambda s: (-s[1].height, s[0])):
        if x + im.width > width:
            x, y, row = 0, y + row, 0
        places[name] = [x, y, im.width, im.height]
        x, row = x + im.width, max(row, im.height)
    sheet = Image.new("RGBA", (width, y + row))
    for name, im in sprites.items():
        sheet.paste(im, places[name][:2])
    sheet.save(OUT / "world.png", optimize=True)
    (OUT / "world.json").write_text("{\n" + ",\n".join(f'  "{n}": {p}' for n, p in sorted(places.items())) + "\n}\n", newline="\n")
    ground()
    for name in ("world", "ground"):
        (OUT / f"{name}.png.import").write_text('[remap]\n\nimporter="keep"\n', newline="\n")
    print(f"{len(sprites)} sprites, {sheet.size[0]}x{sheet.size[1]}")


if __name__ == "__main__":
    main()
