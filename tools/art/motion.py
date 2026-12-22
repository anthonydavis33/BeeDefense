"""Draws an enemy moving the way it would in life, from the numbers in game/art/insects_motion.json.

draw(frame, name, d, t, point_at) puts one enemy on a frame: d is the distance it has gone (what the
rules know), t is seconds, and point_at(d) gives (x, y, heading). Everything here is looks only: over a
whole cycle an enemy is always where the rules say, and never more than about half a stride away from it.
"""
import json
import math
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
D = ROOT / "art/style/insects"
MOTION = json.loads((ROOT / "game/art/insects_motion.json").read_text())["insects"]
WING_FPS = 20
SHADOW = (18, 34, 24)


@lru_cache(None)
def frames(anim):
    files = sorted(D.glob(f"{anim}_*.png"), key=lambda p: int(p.stem.rsplit("_", 1)[1]))
    return [Image.open(f).convert("RGBA") for f in files]


@lru_cache(None)
def still(name):
    return Image.open(D / f"{name}.png").convert("RGBA")


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def paste(frame, im, x, y):
    x, y = round(x - im.width / 2), round(y - im.height / 2)
    if x < frame.width and y < frame.height and x + im.width > 0 and y + im.height > 0:
        layer = Image.new("RGBA", frame.size) if x < 0 or y < 0 else None
        if layer:
            layer.paste(im, (x, y))
            frame.alpha_composite(layer)
        else:
            frame.alpha_composite(im, (x, y))


def turned(im, heading):
    return im.rotate(-heading, resample=Image.NEAREST, expand=True)


def shadow(im, scale, alpha):
    """The sprite's outline as a flat dark shape, smaller the higher the enemy is."""
    small = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))), Image.NEAREST)
    out = Image.new("RGBA", small.size, SHADOW + (0,))
    out.putalpha(small.getchannel("A").point(lambda a: alpha if a > 100 else 0))
    return out


def along(point_at, d, side=0.0):
    x, y, h = point_at(d)
    r = math.radians(h)
    return x + math.cos(r) * side, y + math.sin(r) * side, h


def bent(tex, line):
    """The sprite laid along a line of points, head first (in the game: a textured strip)."""
    box = tex.getbbox()
    tex = np.array(tex.crop(box))
    rows, cols = tex.shape[:2]
    line = np.array(line)
    steps = np.linspace(0, len(line) - 1, 80)
    pts = np.stack([np.interp(steps, range(len(line)), line[:, k]) for k in (0, 1)], 1)
    tang = np.gradient(pts, axis=0)
    tang /= np.maximum(np.hypot(tang[:, 0], tang[:, 1]), 1e-6)[:, None]
    lo = np.floor(pts.min(0) - cols).astype(int)
    size = np.ceil(pts.max(0) + cols).astype(int) - lo
    gx, gy = np.meshgrid(np.arange(size[0]) + lo[0] + 0.5, np.arange(size[1]) + lo[1] + 0.5)
    dx, dy = gx[..., None] - pts[:, 0], gy[..., None] - pts[:, 1]
    near = (dx * dx + dy * dy).argmin(-1)
    pick = np.take_along_axis
    ox, oy = pick(dx, near[..., None], -1)[..., 0], pick(dy, near[..., None], -1)[..., 0]
    tx, ty = tang[near, 0], tang[near, 1]
    across, over = -(ox * -ty + oy * tx), ox * tx + oy * ty
    col = np.floor(cols / 2 + across).astype(int)
    row = np.clip((near / len(pts) * rows).astype(int), 0, rows - 1)
    ok = (col >= 0) & (col < cols) & (np.abs(over) < 1.0)
    out = np.zeros((size[1], size[0], 4), np.uint8)
    out[ok] = tex[row[ok], col[ok]]
    return Image.fromarray(out), lo


def loop_height(chord, length):
    """How high a loop must be for a body of this length to fit over a shorter stretch of ground."""
    u = np.linspace(0, 1, 30)
    lo, hi = 0.0, length
    for _ in range(14):
        mid = (lo + hi) / 2
        got = np.hypot(np.diff(u * chord), np.diff(mid * np.sin(np.pi * u) ** 2)).sum()
        lo, hi = (mid, hi) if got < length else (lo, mid)
    return lo


def draw(frame, name, d, t, point_at):
    m = MOTION[name]
    kind, stride = m["kind"], m.get("stride", 1)
    if kind == "inch":  # each loop carries it exactly as far as it shortens
        box = still(name).getbbox()
        length = (box[3] - box[1]) * m["size"]
        stride = length * m["squeeze"]
    phase = d / stride % 1.0
    start = d - phase * stride
    step = lambda anim, p: anim[int(p * len(anim)) % len(anim)]
    move = frames(f"{name}_move")

    if kind == "fly":
        beat = move[int(t * WING_FPS) % len(move)]
        bob, weave = m.get("bob", [0, 1]), m.get("weave", [0, 1])
        side = weave[0] * (math.sin(math.tau * t / weave[1]) + 0.5 * math.sin(math.tau * t / weave[1] * 1.7 + 1)) / 1.5
        lift = m["height"] + bob[0] * math.sin(math.tau * t / bob[1])
        if "dart" in m:  # hovers, then darts ahead
            s = m["dart_stride"]
            p = d / s % 1.0
            d += m["dart"] * s * (smooth((p - 0.55) / 0.45) - p + 0.27)
        x, y, h = along(point_at, d, side)
        im = turned(beat, h)
        paste(frame, shadow(im, max(0.45, 0.85 - lift / 110), 95), x, y)
        paste(frame, im, x, y - lift)
        return

    if kind == "hop":
        jump = [f for a in m["anims"] for f in frames(a)]
        go = max(0.0, (phase - m["rest"]) / (1 - m["rest"]))
        # Pushes off before leaving the ground, and folds its legs just after landing
        air = max(0.0, min(1.0, (go - 0.12) / 0.76))
        x, y, h = point_at(start + stride * (air + (0.12 + 0.88 * m["rest"]) / 2))
        lift = m["height"] * 4 * air * (1 - air)
        im = turned(step(jump, min(go, 0.999)) if go > 0 else still(name), h)
        if air in (0.0, 1.0):
            lift = 0
        else:
            paste(frame, shadow(im, 0.85 - 0.25 * lift / m["height"], 95), x, y)
        paste(frame, im, x, y - lift)
        return

    if kind in ("inch", "glide", "wave"):
        n = 24
        if kind == "inch":
            # First half: the tail comes up to the planted head. Second half: the head reaches out.
            tex = still(name).crop(box)
            tex = tex.resize((round(tex.width * m["size"]), round(length)), Image.NEAREST)
            reach = smooth(phase * 2 - 1)
            chord = length - stride * (smooth(phase * 2) - reach)
            head = start + stride * reach + length / 2
            high = loop_height(chord, length)
            _, _, h = point_at(d)
            up = 1 if math.sin(math.radians(h)) < 0 else -1  # the side that looks like up
            line = [along(point_at, head - chord * k / n, up * high * math.sin(math.pi * k / n) ** 2)[:2] for k in range(n + 1)]
        else:
            tex, box = step(move, phase), still(name).getbbox()
            length = box[3] - box[1]
            if kind == "glide":
                length *= 1 + m["stretch"] * math.sin(math.tau * phase)
            wave = m.get("wave", 0)
            line = [along(point_at, d + length * (0.5 - k / n),
                          wave * math.sin(math.tau * (k / n * 1.1 - d / (stride * 2))) * (0.4 + 0.6 * k / n))[:2] for k in range(n + 1)]
        im, at = bent(tex, line)
        paste(frame, im, at[0] + im.width / 2, at[1] + im.height / 2)
        return

    side = lift = 0.0
    if kind == "walk":
        side = m.get("waddle", 0) * math.sin(math.tau * d / (stride * m.get("waddle_strides", 1)))
        lift = m.get("bob", 0) * abs(math.sin(math.tau * phase))
        d += m.get("surge", 0) * stride * 0.5 * (smooth(phase) - phase)
        im = step(move, phase)
    elif kind == "scurry":
        go = min(1.0, phase / (1 - m["rest"]))
        d = start + stride * (go - 0.5 * m["rest"])
        im = step(move, go * m["steps"] % 1.0)
    elif kind == "rock":
        d += m["rock"] * math.sin(math.tau * phase)
        im = step(move, phase)
    x, y, h = along(point_at, d, side)
    if m.get("side"):
        im = im if math.sin(math.radians(h)) < 0 else im.transpose(Image.FLIP_LEFT_RIGHT)
    else:
        im = turned(im, h)
    paste(frame, im, x, y - lift)
