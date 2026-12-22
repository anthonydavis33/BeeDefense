"""Draws the effect sprites and the hollow log tunnel with code: python tools/art/make_effects.py

Writes art/style/effects/fx_*.png, which pack_world.py puts in the game's sheet. Most are in greys, for the
game to tint with a honey color. Things that fly point up. Frames end in _1, _2...
"""
import math
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "art/style/effects"
W, L, M, D = (255, 255, 255), (222, 222, 222), (170, 170, 170), (112, 112, 112)
DARK = (28, 22, 34)


def hashed(x, y, seed=0):
    n = (x * 374761393 + y * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535


def noise(x, y, seed=0, wrap=0):
    """Smooth noise from 0 to 1; repeats every `wrap` cells along x."""
    xi, yi = math.floor(x), math.floor(y)
    fx, fy = x - xi, y - yi
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    at = lambda a, b: hashed(a % wrap if wrap else a, b, seed)
    top = at(xi, yi) * (1 - fx) + at(xi + 1, yi) * fx
    low = at(xi, yi + 1) * (1 - fx) + at(xi + 1, yi + 1) * fx
    return top * (1 - fy) + low * fy


def paint(name, w, h, f):
    im = Image.new("RGBA", (w, h))
    for y in range(h):
        for x in range(w):
            c = f(x, y)
            if c:
                im.putpixel((x, y), tuple(c) + ((255,) if len(c) == 3 else ()))
    im.save(OUT / f"{name}.png")


def rows(name, text, colors):
    lines = text.split()
    paint(name, len(lines[0]), len(lines), lambda x, y: colors.get(lines[y][x]))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    grey = {"W": W, "L": L, "M": M, "D": D, "k": DARK}
    rows("fx_stinger", "..k.. .kWk. .kWk. .kWk. kWLMk kWLMk kWLMk kLLMk .kMk. .kDk. ..k..", grey)
    bee = {"k": DARK, "Y": (250, 206, 74), "O": (214, 140, 40), "w": (236, 244, 250)}
    rows("fx_bee_1", "...kkk... ..kOOOk.. wwkYYYkww wwwkkkwww .wkYYYkw. ..kkkkk.. ..kYOYk.. ...kkk... ....k....", bee)
    rows("fx_bee_2", "...kkk... ..kOOOk.. ..kYYYk.. .wwkkkww. .wkYYYkw. .wkkkkkw. .wkYOYkw. ...kkk... ....k....", bee)

    # A worker seen from the side, wings up and down, facing right; _l faces left. Pollen hangs at its legs.
    worker = {"k": DARK, "Y": (250, 206, 74), "O": (214, 140, 40), "w": (236, 244, 250), "s": (170, 196, 214), "e": (255, 255, 255)}
    up = ".....ww...... ....wwsw..k.. ....wsww.k... ....wwwkkk... ..kkkkkYYYk.. .kOkYYkYYeYk. kkYkOYkYYkYk. .kOkYOkOYYk.. ..kkkkkkkk... ....k.k......"
    down = "............. ..........k... .........k... ......kkkk... ..kkkkkYYYk.. .kOkwwwYYeYk. kkYkwswwYkYk. .kOkwwwOYYk.. ..kkkwwkkk... ....k.k......"
    for n, text in ((1, up), (2, down)):
        rows(f"fx_worker_{n}", text, worker)
        rows(f"fx_worker_l{n}", " ".join(r[::-1] for r in text.split()), worker)
    rows("fx_pollen", ".kkk. kWWLk kWLMk .kkk.", grey)
    # Blossoms in the crown (main honey), little flowers at the roots (third)
    rows("fx_blossom", "..DD.DD.. .DWWDWWD. DWWWWWWWD DWWLMLWWD .DLMMMLD. DWWLMLWWD DWWWWWWWD .DWWDWWD. ..DD.DD..", grey)
    rows("fx_bloom", ".DDD. DWWWD DWMWD DWWWD .DDD.", grey)

    def drip(x, y, w):  # honey run over a hive w pixels wide: a wavy sheet with a few long strands
        far = 3 + [1, 4, 5, 2, 3, 6, 4, 1][int(x * 8 / w)] * (1 if w < 9 else 1.3)
        edge = abs(x + 0.5 - w / 2) > w / 2 - 1
        if y < 1 and edge or y > far:
            return None
        return D if y > far - 1.2 or edge else W if y < 2 or x == int(w * 0.65) else L
    for w in (7, 11, 15):
        paint(f"fx_drip_{w}", w, 12, lambda x, y, w=w: drip(x, y, w))

    def ball(r, ramp):
        def f(x, y):
            dx, dy = x + 0.5 - r - 1, y + 0.5 - r - 1
            d = math.hypot(dx, dy)
            if d > r + 1:
                return None
            if d > r:
                return DARK
            light = math.hypot(dx + r * 0.35, dy + r * 0.4) / r
            return ramp[0] if light < 0.35 else ramp[1] if light < 0.85 else ramp[2] if light < 1.25 else ramp[3]
        return f
    paint("fx_glob", 12, 12, ball(5, (W, L, M, D)))
    paint("fx_shell", 14, 14, ball(6, ((150, 132, 124), (96, 80, 78), (66, 54, 58), (46, 38, 46))))
    paint("fx_orb", 12, 12, lambda x, y: (lambda d: W if d < 2.6 else L + (200,) if d < 4 else M + (90,) if d < 5.3 else None)(math.hypot(x - 5.5, y - 5.5)))

    # A long spear of wax for Lance
    def spear(x, y):
        half = min(3, y // 3) if y < 10 else 1.6
        d = abs(x - 4)
        if d > half + 1 or y > 37:
            return None
        return DARK if d > half else (W if x < 4 else L if x == 4 else M) if y < 28 else (M if x <= 4 else D)
    paint("fx_spear", 9, 38, spear)

    # Impact star, burst and puff
    for f in range(3):
        def star(x, y, f=f):
            dx, dy = x - 8, y - 8
            d, a = math.hypot(dx, dy), math.atan2(dy, dx)
            spike = 3 + f * 1.8 + (4.0 if round(a / (math.pi / 4)) % 2 == 0 else 1.0) * max(0, 1 - abs(((a / (math.pi / 4) + 0.5) % 1) - 0.5) * 3.2)
            if d > spike or d < f * 2.6 - 1.5:
                return None
            return W if d < spike * 0.55 else L if d < spike * 0.8 else M
        paint(f"fx_hit_{f + 1}", 17, 17, star)
    for f in range(6):
        k = (f + 0.6) / 5.6

        def burst(x, y, k=k):
            dx, dy = x + 0.5 - 32, (y + 0.5 - 32) * 1.12
            d, a = math.hypot(dx, dy), math.atan2(dy, dx)
            outer = 31 * (1 - (1 - k) ** 2.4) * (0.78 + 0.3 * noise(a * 2.6 + 9, 0.5, 4))
            inner = 30 * max(0, k - 0.25) ** 1.15 * 1.18
            if d > outer or d < inner * (0.75 + 0.5 * noise(a * 3 + 5, 2.5, 8)):
                return None
            if k > 0.55 and noise(dx / 4 + 40, dy / 4 + 40, 3) < (k - 0.5) * 1.35:
                return None
            r = d / outer
            return DARK + (150,) if r > 0.96 and k < 0.8 else D if r > 0.88 else M if r > 0.7 else L if r > 0.45 else W
        paint(f"fx_burst_{f + 1}", 64, 64, burst)
    for f in range(4):
        lumps = [(16 + math.cos(n * 1.26 + 0.4) * (5 + f * 1.6), 16 + math.sin(n * 1.26 + 0.4) * (4 + f * 1.4), 7 - f * 0.9 + n % 2 * 1.5) for n in range(5)]

        def puff(x, y, f=f, lumps=lumps):
            best = max((r - math.hypot(x + 0.5 - cx, y + 0.5 - cy), cx, cy, r) for cx, cy, r in lumps)
            if best[0] < 0 or (f > 1 and noise(x / 3, y / 3, 6) < (f - 1) * 0.24):
                return None
            lit = (x - best[1]) * 0.5 + (y - best[2]) * 0.85
            return W if lit < -2.2 else L if lit < 1.5 else M
        paint(f"fx_puff_{f + 1}", 32, 32, puff)
    for f in range(3):
        def gust(x, y, f=f):  # a crescent of wind, blowing up
            dx, dy = x + 0.5 - 16, y + 0.5 - 19
            d, a = math.hypot(dx, dy), math.atan2(dx, -dy)
            thick = 3.4 * math.cos(min(math.pi / 2, abs(a) * 1.15))
            if abs(d - 14) > thick or thick < 0.5 or (f and noise(a * 5 + 9, d / 2, f) < f * 0.24):
                return None
            return W if d > 14 else L if d > 12.6 else M
        paint(f"fx_gust_{f + 1}", 32, 20, gust)

    def web(x, y):
        dx, dy = x - 12, y - 12
        d, a = math.hypot(dx, dy), math.atan2(dy, dx)
        part = (a / (math.pi / 4)) % 1
        ring = d + 1.8 * math.sin(part * math.pi)
        spoke = min(part, 1 - part) * d * (math.pi / 4) < 0.55
        return W if d < 12.4 and (spoke or min(abs(ring - r) for r in (4.5, 8.5, 12)) < 0.55) else None
    paint("fx_web", 25, 25, web)
    rows("fx_drop", "..k.. ..k.. .kWk. .kLk. kLLMk kLMMk .kkk.", grey)
    rows("fx_spark", "..W.. ..L.. WLWLW ..L.. ..W..", grey)
    rows("fx_bubble_1", ".LL. L..L L..L .LL.", grey)
    rows("fx_bubble_2", ".LWLL. L....L W....L L....L .LLLL.", grey)
    rows("fx_flame_1", "...W... ...W... ..WL... ..WLW.. .WLLW.. .WLLLW. WLMMLLW WLMDMLW .LMDML. ..LLL..", grey)
    rows("fx_flame_2", "....W.. ...W... ...WL.. ..WLW.. ..WLLW. .WLLLW. WLLMMLW WLMDMLW .LMDML. ..LLL..", grey)
    rows("fx_ice", "...W... ..WLW.. ..WLM.. .WWLMD. .WLLMD. WLLMMDD .LLMMD. ..LMD..", grey)
    gold = {"k": (92, 54, 30), "Y": (255, 224, 102), "O": (232, 164, 50), "r": (217, 69, 43), "W": (255, 248, 214)}
    rows("fx_crown", """...........k..........
.k........kWk.......k.
kYk......kWYOk.....kYk
.kYk....kWYYOk....kYk.
.kYYk..kWYYYOk...kYOk.
.kWYYkkWYYYYOOkkkYYOk.
.kWYYYWYYYYYYOYYYYYOk.
.kWYYYYYYYYYYYYYYYYOk.
..kWYrrYYYrrYYYrrYOk..
..kWYrrYYYrrYYYrrYOk..
..kOOOOOOOOOOOOOOOOk..
...kkkkkkkkkkkkkkkk...""", gold)

    # Puddles: a base and a slightly smaller top, laid in rows along the path
    def puddle(r, tones):
        def f(x, y):
            dx, dy = x + 0.5 - 20, (y + 0.5 - 20) * 1.08
            a = math.atan2(dy, dx)
            edge = r + 2.2 * (noise(math.cos(a) * 2 + 5, math.sin(a) * 2 + 5, 2) - 0.5)
            if math.hypot(dx, dy) > edge:
                return None
            return tones[1] if noise(x / 5, y / 3, 11) > 0.66 else tones[0]
        return f
    paint("fx_pool_edge", 40, 40, puddle(17.2, (D, D)))
    paint("fx_pool", 40, 40, puddle(15.0, (L, W)))
    paint("fx_slime", 24, 24, lambda x, y: (W if noise(x / 3, y / 3, 5) > 0.62 else L) if math.hypot(x - 11.5, (y - 11.5) * 1.1) < 8.5 + 2 * noise(x / 3, y / 3, 9) else None)
    earth = ((156, 112, 74), (124, 84, 56), (92, 60, 46))
    paint("fx_mound", 26, 18, lambda x, y: (lambda d: None if d > 1 else DARK if d > 0.86 and y > 8 else earth[0] if noise(x / 3, y / 2, 3) - y / 18 > 0.05 else earth[1] if y < 12 else earth[2])(((x - 12.5) / 12.5) ** 2 + ((y - 10) / (9.5 if y < 10 else 7)) ** 2))
    tunnel()
    print(f"{len(list(OUT.glob('*.png')))} sprites")


BARK = [(44, 28, 34), (68, 44, 42), (94, 62, 50), (120, 82, 58), (146, 104, 70)]
MOSS = [(38, 78, 44), (58, 108, 48), (92, 146, 58)]
WOOD = [(222, 178, 122), (190, 140, 92), (156, 106, 70)]


def tunnel():
    """A hollow log lying along x: 64 px that repeat, and its left end. 46 px across."""
    high = 46

    def body(x, y, wrap=64):
        v = (y + 0.5 - high / 2) / (high / 2)
        if abs(v) > 0.97:
            return None
        if abs(v) > 0.91:
            return BARK[0]
        round_ = math.sqrt(1 - v * v) * 0.62 - v * 0.36  # lit from above
        groove = noise(x / 8, y / 2.1 + 1.6 * noise(x / 16, y / 9, 2, 4), 7, 8)
        tone = round_ * 4.6 + (groove - 0.5) * 2.4
        for kx, ky in ((19, 27), (47, 15)):  # knots
            d = math.hypot((x - kx) / 1.5, y - ky)
            if d < 5:
                tone = 0 if d < 1.6 else 3.4 if 2.4 < d < 3.6 else 1
        moss = noise(x / 8, y / 7, 21, 8) + (0.16 - v * 0.30)
        if moss > 0.84:
            return MOSS[2] if moss > 1.0 and groove > 0.4 else MOSS[1] if groove > 0.35 else MOSS[0]
        return BARK[max(0, min(4, round(tone)))]
    paint("fx_tunnel", 64, high, body)

    def mouth(x, y):  # the cut end, seen at a slant
        d = math.hypot((x + 0.5 - 11) / 10.5, (y + 0.5 - high / 2) / (high / 2))
        if d > 1:
            return body(x, y) if x > 11 else None
        if d > 0.9:
            return BARK[1]
        if d > 0.66:
            ring = math.sin(d * 42 + noise(x / 4, y / 4, 3) * 2)
            return WOOD[0] if ring > 0.1 else WOOD[1] if ring > -0.7 else WOOD[2]
        return (20, 14, 22) if d < 0.54 or y < high * 0.6 else (48, 32, 36)
    paint("fx_tunnel_end", 24, high, mouth)


if __name__ == "__main__":
    main()
