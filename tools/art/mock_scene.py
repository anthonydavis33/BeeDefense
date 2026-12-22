"""Draw the style test sprites into a small hex map at game scale, for approving the art style.

    python tools/art/mock_scene.py            # writes art/style/test/mock_scene.png and sprites_4x.png

A hex is 32 art pixels drawn at 2x. Trees, hives, flowers and rocks are drawn at 2x, insects at 1x.
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
T = ROOT / "art/style/test"
NAMES = ["tree", "hive", "wasp", "beetle", "flower_red", "rock", "grass", "dirt"]
U = 64  # screen pixels per hex
H = math.sqrt(3) / 2
COLS, ROWS = 14, 8


def center(c, r):
    return ((c + 0.5 * (r & 1)) * U + U / 2, r * H * U + U / 2)


def hexagon(x, y, radius, n=6):
    return [(x + radius * math.cos(math.radians(60 * k - 30)), y + radius * math.sin(math.radians(60 * k - 30)))
            for k in range(n)]


def main():
    art = {k: Image.open(T / f"{k}.png").convert("RGBA") for k in NAMES}
    w, h = int(COLS * U + U / 2), int((ROWS - 1) * H * U + U)

    def tiled(tile):
        tile = tile.resize((tile.width * 2, tile.height * 2), Image.NEAREST)
        im = Image.new("RGBA", (w, h))
        for y in range(0, h, tile.height):
            for x in range(0, w, tile.width):
                im.paste(tile, (x, y))
        return im

    scene = tiled(art["grass"])
    path = {(c, 3) for c in range(6)} | {(5, 4), (6, 5), (6, 6)} | {(c, 6) for c in range(6, COLS)}
    mask = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(mask)
    for c, r in path:
        draw.polygon(hexagon(*center(c, r), U / math.sqrt(3) + 1), fill=255)
    scene.paste(tiled(art["dirt"]), (0, 0), mask)
    lines = Image.new("RGBA", (w, h))
    draw = ImageDraw.Draw(lines)
    for r in range(ROWS):
        for c in range(COLS):
            draw.line(hexagon(*center(c, r), U / math.sqrt(3), 7), fill=(0, 0, 0, 22), width=1)
    scene.alpha_composite(lines)

    def put(name, c, r, scale=2, dy=0):
        im = art[name].resize((art[name].width * scale, art[name].height * scale), Image.NEAREST)
        x, y = center(c, r)
        scene.alpha_composite(im, (int(x - im.width / 2), int(y - im.height / 2 + dy)))

    for c, r in [(2, 5), (9, 4), (13, 3)]:
        put("flower_red", c, r)
    put("rock", 12, 2)
    put("rock", 3, 1)
    for c, r in [(3, 5), (8, 4)]:
        put("tree", c, r, dy=-30)
        put("hive", c, r, dy=-6)
    put("tree", 11, 8, dy=-30)
    for c, r in [(1, 3), (3, 3), (9, 6)]:
        put("wasp", c, r, scale=1)
    for c, r in [(6, 6), (12, 6)]:
        put("beetle", c, r, scale=1)
    scene.save(T / "mock_scene.png")

    sheet = Image.new("RGBA", (272 * 4, 272 * 2), (60, 60, 60, 255))
    for k, name in enumerate(NAMES):
        sheet.alpha_composite(art[name].resize((256, 256), Image.NEAREST), ((k % 4) * 272 + 8, (k // 4) * 272 + 8))
    sheet.save(T / "sprites_4x.png")


if __name__ == "__main__":
    main()
