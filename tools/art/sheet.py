"""Lay sprites out in a labeled grid, enlarged with nearest-neighbor, for reviewing art.

    python tools/art/sheet.py OUT.png DIR [--cols=7] [--scale=3] [--names=a,b,c]

Without --names it takes every PNG in DIR, sorted. With rows given as --rows=red,blue and
--names=sting,bomb, it shows DIR/<name>_<row>.png, one row per row name (missing files are left blank).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    out, folder = Path(args[0]), Path(args[1])
    scale = int(opts.get("scale", 3))
    rows = opts["rows"].split(",") if "rows" in opts else None
    if rows:
        names = opts["names"].split(",")
        grid = [[folder / f"{n}_{r}.png" for n in names] for r in rows]
        labels = [[f"{n} {r}" for n in names] for r in rows]
    else:
        files = [folder / f"{n}.png" for n in opts["names"].split(",")] if "names" in opts else sorted(folder.glob("*.png"))
        cols = int(opts.get("cols", 7))
        grid = [files[k:k + cols] for k in range(0, len(files), cols)]
        labels = [[f.stem for f in row] for row in grid]
    size = max(Image.open(f).width for row in grid for f in row if f.exists()) * scale
    cell_w, cell_h = size + 12, size + 22
    sheet = Image.new("RGBA", (max(len(r) for r in grid) * cell_w, len(grid) * cell_h), (60, 60, 60, 255))
    draw = ImageDraw.Draw(sheet)
    for j, row in enumerate(grid):
        for i, f in enumerate(row):
            x, y = i * cell_w, j * cell_h
            if f.exists():
                im = Image.open(f).convert("RGBA")
                sheet.alpha_composite(im.resize((im.width * scale, im.height * scale), Image.NEAREST), (x + 6, y + 4))
            draw.text((x + 6, y + size + 6), labels[j][i], fill="white")
    sheet.save(out)


if __name__ == "__main__":
    main()
