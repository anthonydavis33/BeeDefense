"""Packs the insect sprites the game uses into one sheet: game/art/insects.png and insects.json.

    python tools/art/pack_insects.py

Takes each enemy named in game/art/insects_motion.json from art/style/insects: its still and the animations
it moves with. The json gives each strip's place ([x, y, width, height] of the first frame), how many frames
run to the right of it, and for stills the box the drawing fills. Run it again after changing a sprite.
"""
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
D = ROOT / "art/style/insects"
OUT = ROOT / "game/art"


def main():
    insects = json.loads((OUT / "insects_motion.json").read_text())["insects"]
    strips = {}
    for name, m in insects.items():
        strips[name] = [Image.open(D / f"{name}.png").convert("RGBA")]
        for anim in m.get("anims", [] if m["kind"] == "inch" else [f"{name}_move"]):
            files = sorted(D.glob(f"{anim}_*.png"), key=lambda p: int(p.stem.rsplit("_", 1)[1]))
            assert files, f"no frames for {anim}"
            strips[anim] = [Image.open(f).convert("RGBA") for f in files]
    width, x, y, row, places = 768, 0, 0, 0, {}
    for name, ims in sorted(strips.items(), key=lambda s: -s[1][0].height):
        w, h = ims[0].size
        if x + w * len(ims) > width:
            x, y, row = 0, y + row, 0
        places[name] = {"at": [x, y, w, h], "frames": len(ims)}
        if name in insects:
            places[name]["box"] = list(ims[0].getbbox())
        x, row = x + w * len(ims), max(row, h)
    sheet = Image.new("RGBA", (width, y + row))
    for name, ims in strips.items():
        px, py, w, _ = places[name]["at"]
        for k, im in enumerate(ims):
            sheet.paste(im, (px + k * w, py))
    sheet.save(OUT / "insects.png", optimize=True)
    lines = ",\n".join(f'  "{n}": {json.dumps(p)}' for n, p in sorted(places.items()))
    (OUT / "insects.json").write_text("{\n" + lines + "\n}\n", newline="\n")
    print(f"{len(strips)} strips, {sheet.size[0]}x{sheet.size[1]}")


if __name__ == "__main__":
    main()
