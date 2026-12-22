"""Lays the map sprites on the game's grass and dirt for review: python tools/art/map_sheet.py OUT [names...]
Top: 4x. Bottom: 1x, the size the game draws them, on grass and on dirt."""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
MAP = ROOT / "art/style/map/done"


def main():
    names = sys.argv[2:] or [p.stem for p in sorted(MAP.glob("*.png"))]
    cols = 5
    cell, high = 200, 290
    ground = Image.open(ROOT / "game/art/ground.png").convert("RGBA")
    grass, dirt = ground.crop((0, 0, 16, 16)), ground.crop((64, 0, 80, 16))
    out = Image.new("RGBA", (cols * cell, -(-len(names) // cols) * high))
    for y in range(0, out.height, 16):
        for x in range(0, out.width, 16):
            out.paste(dirt if y % high > 208 and x % cell >= 100 and y % high < 272 else grass, (x, y))
    draw = ImageDraw.Draw(out)
    for k, name in enumerate(names):
        im = Image.open(MAP / f"{name}.png").convert("RGBA")
        x, y = k % cols * cell, k // cols * high
        out.alpha_composite(im.resize((im.width * 4, im.height * 4), Image.NEAREST), (x + 100 - im.width * 2, y + 100 - im.height * 2 + 4))
        for cx in (50, 150):
            out.alpha_composite(im, (x + cx - im.width // 2, y + 240 - im.height // 2))
        draw.text((x + 6, y + high - 14), name, fill="white")
    out.save(sys.argv[1])


if __name__ == "__main__":
    main()
