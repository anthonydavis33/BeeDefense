"""Every enemy moving the way it would in life (tools/art/motion.py), on the game's grass.

    python tools/art/mock_insects.py            # all of the files below
    python tools/art/mock_insects.py lanes      # lanes.gif: each one crossing its own lane at 2x
    python tools/art/mock_insects.py path       # mock.gif: all of them walking a winding path at game size
    python tools/art/mock_insects.py sheet      # moves_sheet.png: every animation frame

They're written to art/style/insects/. Speeds are the real ones from enemies.json.
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/art"))
import mock_animated as M  # noqa: E402
import motion  # noqa: E402

D = ROOT / "art/style/insects"
BOSSES = ["bullfrog", "hedgehog", "badger", "hornet_queen"]
INSECTS = [n for n in motion.MOTION if n not in BOSSES]
ENEMIES = json.loads((ROOT / "game/data/enemies.json").read_text(encoding="utf8"))
FPS = 20


def save(path, frames):
    first = frames[len(frames) // 2].convert("RGB").quantize(255)
    out = [f.convert("RGB").quantize(palette=first, dither=Image.NONE) for f in frames]
    out[0].save(path, save_all=True, append_images=out[1:], duration=1000 // FPS, loop=0)


def grass(w, h):
    M.W, M.HGT = w, h
    real, M.PATH = M.PATH, [(-9999, -9999), (-9998, -9999)]
    im = M.ground()
    M.PATH = real
    return im


def lanes(seconds=8):
    wide, cols = 300, 3
    spots, y = [], 0
    for k, n in enumerate(INSECTS):
        spots.append((n, k % cols * wide, k // cols * 54 + 34, wide))
    y = (len(INSECTS) + cols - 1) // cols * 54
    for k, n in enumerate(BOSSES):
        spots.append((n, k % 2 * wide * 3 // 2, y + k // 2 * 110 + 66, wide * 3 // 2))
    base = grass(wide * cols, y + 220)
    draw = ImageDraw.Draw(base)
    for n, x, cy, w in spots:
        draw.text((x + 4, cy - (54 if n in BOSSES else 32)), ENEMIES[n]["name"], fill="white", stroke_width=1, stroke_fill="black")
    out = []
    for f in range(seconds * FPS):
        frame, t = base.copy(), f / FPS
        for n, x, cy, w in spots:
            lane = Image.new("RGBA", (w, 130))
            d = (t * ENEMIES[n]["speed"] * M.U) % (w + 40)
            motion.draw(lane, n, d, t, lambda q: (q - 20, 90, 90.0))
            frame.alpha_composite(lane, (x, max(0, cy - 90)), (0, max(0, 90 - cy)))
        out.append(frame.resize((frame.width * 2, frame.height * 2), Image.NEAREST))
    save(D / "lanes.gif", out)
    out[len(out) // 3].convert("RGB").save(D / "lanes.png")


def path(seconds=8):
    M.W, M.HGT = 928, 451
    base = M.ground()
    length = M.path_length()
    names = INSECTS + BOSSES
    out = []
    for f in range(seconds * FPS):
        frame, t = base.copy(), f / FPS
        for air in (False, True):  # flyers go on top
            for k, n in enumerate(names):
                if (motion.MOTION[n]["kind"] == "fly") == air:
                    motion.draw(frame, n, (k / len(names) * length + t * ENEMIES[n]["speed"] * M.U) % length, t, M.point_at)
        out.append(frame)
    save(D / "mock.gif", out)
    out[0].convert("RGB").save(D / "mock.png")


def sheet():
    rows = []
    for n in INSECTS + BOSSES:
        anims = motion.MOTION[n].get("anims", []) + ([f"{n}_move"] if motion.frames(f"{n}_move") else [])
        rows += [(a, motion.frames(a)) for a in anims]
    width = max(sum(im.width * 3 + 4 for im in a) for _, a in rows) + 100
    im = Image.new("RGBA", (width, sum(max(f.height for f in a) * 3 + 6 for _, a in rows)), (60, 60, 60, 255))
    draw, y = ImageDraw.Draw(im), 0
    for n, a in rows:
        draw.text((4, y + 4), n, fill="white")
        x = 100
        for f in a:
            im.alpha_composite(f.resize((f.width * 3, f.height * 3), Image.NEAREST), (x, y))
            x += f.width * 3 + 4
        y += max(f.height for f in a) * 3 + 6
    im.save(D / "moves_sheet.png")


if __name__ == "__main__":
    for part in sys.argv[1:] or ["lanes", "path", "sheet"]:
        {"lanes": lanes, "path": path, "sheet": sheet}[part]()
