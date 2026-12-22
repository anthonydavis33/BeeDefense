"""Finishes the map sprites PixelLab made from art/map.json: python tools/art/map_sprites.py

art/style/map/<name>.png -> art/style/map/done/<name>.png. Leans the lever left and right, takes the bright
grass off the queen's hive and the gate, makes the open gate (only its posts) and the plugged burrow (filled with
earth and a stone), and picks the tries that were kept.
"""
import colorsys
from pathlib import Path

from PIL import Image

MAP = Path(__file__).resolve().parents[2] / "art/style/map"
PICKS = {"captain": "captain", "guard_bee": "guard_bee", "bramble": "bramble", "log": "log", "burrow": "burrow",
         "caltrops": "caltrops_3", "captain_fly_1": "captain_flap_1", "captain_fly_2": "captain_flap_2",
         "captain_fly_3": "captain_flap_3", "captain_fly_4": "captain_flap_4"}


def without_grass(im, rows):
    im, px = im.copy(), im.load()
    out = im.load()
    bottom = im.getbbox()[3]
    for y in range(bottom - rows, bottom):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if a and 0.17 < h < 0.5 and s > 0.2:
                out[x, y] = (0, 0, 0, 0)
    return im


def leaning(im, way, foot=22):
    """Rows above the base slide sideways, more the higher they are."""
    out = Image.new("RGBA", im.size)
    for y in range(im.height):
        dx = round((foot - y) * 0.6) * way if y < foot else 0
        out.alpha_composite(im.crop((8, y, 24, y + 1)) if y < foot else im.crop((0, y, 32, y + 1)),
                            (max(0, 8 + dx), y) if y < foot else (0, y))
    return out


def main():
    done = MAP / "done"
    done.mkdir(exist_ok=True)
    load = lambda n: Image.open(MAP / f"{n}.png").convert("RGBA")
    for name, src in PICKS.items():
        load(src).save(done / f"{name}.png")
    without_grass(load("queen_hive"), 14).save(done / "queen_hive.png")
    gate = without_grass(load("gate"), 6)
    gate.save(done / "gate.png")
    box = gate.getbbox()
    posts = Image.new("RGBA", gate.size)
    for x in (box[0] + 1, box[2] - 7):
        posts.paste(gate.crop((x, 0, x + 6, 32)), (x, 0))
    posts.save(done / "gate_open.png")
    hole = load("burrow")
    px = hole.load()
    for y in range(32):
        for x in range(32):
            if ((x - 15.5) / 11) ** 2 + ((y - 16) / 10) ** 2 < 1:
                px[x, y] = ((122, 84, 56, 255), (138, 98, 64, 255), (104, 70, 50, 255))[(x * 5 + y * 3 + x * y // 7) % 7 % 3]
    stone = Image.open(MAP.parent / "test/rock.png").convert("RGBA")
    stone = stone.crop(stone.getbbox()).resize((19, 17), Image.NEAREST)
    hole.alpha_composite(stone, (7, 7))
    hole.save(done / "burrow_plugged.png")
    lever = load("switch_3")
    leaning(lever, -1).save(done / "switch_left.png")
    leaning(lever, 1).save(done / "switch_right.png")


if __name__ == "__main__":
    main()
