"""Animated style mock, round 2: Wang-tiled ground (grass, clover patches, a dirt path with soft edges),
trees with hives, and insects walking the path, turned the way they travel.

    python tools/art/mock_animated.py        # writes art/style/test2/mock.gif and mock.png

The ground is two 16 px Wang tilesets that share their grass tile, laid on a grid of corners half a
hex apart. A corner is path if it is near the path's center line, and clover where a smooth noise is
high. Insects face up in their sprites and are turned to their heading here (the game would do the same).
"""
import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
T = ROOT / "art/style/test2"
SCALE = 2  # screen pixels per art pixel
TILE = 16 * SCALE
U = 64  # screen pixels per hex
H = math.sqrt(3) / 2
W, HGT = 928, 451
FRAMES = 48


def load_tileset(name, flipped=False):
    info = json.loads((T / f"{name}.json").read_text())
    tiles = {}
    for t in info["tiles"]:
        c = t["corners"]
        # The path tileset's corners say "lower" where its image shows the dirt (checked by eye), so
        # it's loaded flipped; the key is True where the upper terrain is drawn
        key = tuple(c[k] == ("lower" if flipped else "upper") for k in ("NW", "NE", "SW", "SE"))
        im = Image.open(T / f"{name}_{t['file']}.png").convert("RGBA")
        tiles[key] = im.resize((TILE, TILE), Image.NEAREST)
    return tiles


def hex_center(c, r):
    return ((c + 0.5 * (r & 1)) * U + U / 2, r * H * U + U / 2)


PATH_HEXES = [(c, 3) for c in range(6)] + [(5, 4), (6, 5)] + [(c, 6) for c in range(6, 15)]
PATH = [hex_center(*h) for h in PATH_HEXES]
PATH = [(-40, PATH[0][1])] + PATH


def dist_to_path(x, y):
    best = 1e9
    for (ax, ay), (bx, by) in zip(PATH, PATH[1:]):
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(x - ax - dx * t, y - ay - dy * t))
    return best


def noise(x, y):
    return (math.sin(x * 0.021 + 1.3) + math.sin(y * 0.027 + 0.4) + math.sin((x + y) * 0.013 + 2.0)) / 3


def ground():
    grass, path = load_tileset("ground_grass"), load_tileset("ground_path", flipped=True)
    cols, rows = W // TILE + 2, HGT // TILE + 2
    on_path = [[dist_to_path(i * TILE, j * TILE) < U * 0.42 for i in range(cols + 1)] for j in range(rows + 1)]
    clover = [[noise(i * TILE, j * TILE) > 0.25 for i in range(cols + 1)] for j in range(rows + 1)]
    im = Image.new("RGBA", (W, HGT))
    for j in range(rows):
        for i in range(cols):
            p = (on_path[j][i], on_path[j][i + 1], on_path[j + 1][i], on_path[j + 1][i + 1])
            g = (clover[j][i], clover[j][i + 1], clover[j + 1][i], clover[j + 1][i + 1])
            tile = path[p] if any(p) else grass[g]
            im.alpha_composite(tile, (i * TILE - TILE // 2, j * TILE - TILE // 2))
    return im


def point_at(d):
    """Position and heading (degrees, 0 = up, clockwise) at distance d along the path."""
    for (ax, ay), (bx, by) in zip(PATH, PATH[1:]):
        seg = math.hypot(bx - ax, by - ay)
        if d <= seg:
            t = d / seg
            return ax + (bx - ax) * t, ay + (by - ay) * t, math.degrees(math.atan2(bx - ax, -(by - ay)))
        d -= seg
    (ax, ay), (bx, by) = PATH[-2], PATH[-1]
    return bx, by, math.degrees(math.atan2(bx - ax, -(by - ay)))


def path_length():
    return sum(math.hypot(bx - ax, by - ay) for (ax, ay), (bx, by) in zip(PATH, PATH[1:]))


def frames_of(name, count):
    return [Image.open(T / f"{name}_{k}.png").convert("RGBA") for k in range(1, count + 1)]


def main():
    base = ground()
    trees = [(Image.open(T / "tree_hive_b.png").convert("RGBA"), (3, 5)), (Image.open(T / "tree_hive_b.png").convert("RGBA"), (8, 4)),
             (Image.open(T / "tree_hive_a.png").convert("RGBA"), (11, 8))]
    flowers = Image.open(ROOT / "art/style/test/flower_red.png").convert("RGBA")
    rock = Image.open(ROOT / "art/style/test/rock.png").convert("RGBA")
    still = base.copy()

    def put(im, x, y, scale=SCALE):
        im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        still.alpha_composite(im, (int(x - im.width / 2), int(y - im.height / 2)))

    for c, r in [(2, 5), (9, 4), (13, 3)]:
        put(flowers, *hex_center(c, r))
    put(rock, *hex_center(12, 2))
    put(rock, *hex_center(3, 1))
    for im, (c, r) in trees:
        x, y = hex_center(c, r)
        put(im, x, y - 30)

    wasp, beetle = frames_of("wasp_fly", 4), frames_of("beetle_walk", 8)
    length = path_length()
    bugs = [(wasp, 6.0, 0.0), (wasp, 6.0, 0.33), (beetle, 3.0, 0.15), (beetle, 3.0, 0.6), (wasp, 6.0, 0.7)]
    out = []
    for f in range(FRAMES):
        frame = still.copy()
        for anim, speed, start in bugs:
            d = (start * length + f * speed * (length / (FRAMES * 6.0))) % length
            x, y, heading = point_at(d)
            sprite = anim[f % len(anim)].rotate(-heading, resample=Image.NEAREST, expand=True)
            frame.alpha_composite(sprite, (int(x - sprite.width / 2), int(y - sprite.height / 2)))
        out.append(frame.convert("RGB").convert("P", palette=Image.ADAPTIVE, colors=255))
    out[0].save(T / "mock.gif", save_all=True, append_images=out[1:], duration=90, loop=0)
    out[FRAMES // 3].convert("RGB").save(T / "mock.png")


if __name__ == "__main__":
    main()
