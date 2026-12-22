"""Convert an older map file (path points and coordinates) into a hex tile map.

    python tools/maps/to_hex.py game/data/map.json            # prints the new file
    python tools/maps/to_hex.py game/data/map.json --write    # replaces it

Corners of the path snap to hex centers and the stretches between them are drawn as hex lines.
Trees, saplings and flowers move to the nearest free hex. Check the result in the game and with
the simulator: things move by up to half a hex. The grid matches game/scripts/core/hex_map.gd.
"""
import json
import math
import re
import sys

H = math.sqrt(3) / 2
LETTERS = {"red": "r", "purple": "p", "green": "g", "blue": "b", "amber": "a"}


def center(c):
    return (c[0] + 0.5 * (c[1] & 1), c[1] * H)


def cell_at(x, y):
    r = y / H
    q = x - r * 0.5
    s = -q - r
    rq, rr, rs = round(q), round(r), round(s)
    dq, dr, ds = abs(rq - q), abs(rr - r), abs(rs - s)
    if dq > dr and dq > ds:
        rq = -rr - rs
    elif dr > ds:
        rr = -rq - rs
    return (int(rq) + (int(rr) - (int(rr) & 1)) // 2, int(rr))


def hex_line(a, b):
    """Hexes on the straight line between the centers of a and b."""
    pa, pb = center(a), center(b)
    n = max(1, int(math.dist(pa, pb) * 4))
    out = []
    for k in range(n + 1):
        t = k / n
        c = cell_at(pa[0] + (pb[0] - pa[0]) * t + 1e-6, pa[1] + (pb[1] - pa[1]) * t + 1e-6)
        if not out or out[-1] != c:
            out.append(c)
    return out


HIVE_RANGE = 3.5  # balance.json hive.range
FORAGE_RANGE = 4.5  # balance.json forage.range
MAX_FLOWERS = 3  # balance.json forage.max_flowers


def neighbors(c):
    """In the same order as hex_map.gd, so both walk the same route."""
    odd = c[1] & 1
    out = [(c[0] + 1, c[1]), (c[0] - 1, c[1])]
    for dy in (-1, 1):
        out += [(c[0] + odd - 1, c[1] + dy), (c[0] + odd, c[1] + dy)]
    return out


def axial(c):
    return (c[0] - (c[1] - (c[1] & 1)) // 2, c[1])


def straight_on(a, b):
    """The hex on the far side of b from a."""
    qa, qb = axial(a), axial(b)
    q, r = 2 * qb[0] - qa[0], 2 * qb[1] - qa[1]
    return (q + (r - (r & 1)) // 2, r)


def walk(nest, queen, walkable, crossings=()):
    """The shortest walk from the nest to the queen, as hex_map.gd finds it."""
    if crossings:
        return walk_crossing(nest, queen, walkable, set(crossings))
    steps = {queen: 0}
    todo = [queen]
    while todo:
        c = todo.pop(0)
        for n in neighbors(c):
            if n not in steps and n in walkable:
                steps[n] = steps[c] + 1
                todo.append(n)
    out = [nest]
    c = nest
    while steps[c] > 0:
        c = next(n for n in neighbors(c) if steps.get(n, -1) == steps[c] - 1)
        out.append(c)
    return out


def walk_crossing(nest, queen, walkable, crossings):
    """As hex_map.gd's _route_crossing: straight through a crossing, and hexes around one only
    connect through it."""
    def around(a, b):
        return any(c in crossings and c != b and b in neighbors(c) for c in neighbors(a))
    start = (nest, nest)
    came = {start: None}
    todo = [start]
    end = None
    while todo:
        now = todo.pop(0)
        cell, prev = now
        if cell == queen:
            end = now
            break
        nxt = [n for n in neighbors(cell) if n in walkable]
        if cell in crossings and prev != cell:
            nxt = [n for n in nxt if n == straight_on(prev, cell)]
        else:
            nxt = [n for n in nxt if not around(cell, n)]
        for n in nxt:
            st = (n, cell)
            if st not in came:
                came[st] = now
                todo.append(st)
    out = []
    while end is not None:
        out.insert(0, end[0])
        end = came[end]
    return out


def draw_route(points):
    """Hexes along path points, with a crossing straightened where the path meets itself."""
    corners = [cell_at(x, y) for x, y in points]
    route = [corners[0]]
    for a, b in zip(corners, corners[1:]):
        route += hex_line(a, b)[1:]
    crossings = []
    for k, c in enumerate(route):
        if c in route[:k - 1] and 0 < k < len(route) - 1:
            # The second pass goes straight through: move the hex before it opposite the one after
            before = straight_on(route[k + 1], c)
            if before not in neighbors(route[k - 2]):
                sys.exit("Can't straighten the crossing at %s: draw it by hand" % (c,))
            route[k - 1] = before
            crossings.append(c)
    return route, crossings


def progress(path, p):
    """How far along path the nearest point to p is."""
    best, out, walked = None, 0.0, 0.0
    for a, b in zip(path, path[1:]):
        ax, ay = b[0] - a[0], b[1] - a[1]
        L = math.hypot(ax, ay)
        t = 0.0 if L == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * ax + (p[1] - a[1]) * ay) / (L * L)))
        d = math.dist(p, (a[0] + ax * t, a[1] + ay * t))
        if best is None or d < best - 1e-6:
            best, out = d, walked + L * t
        walked += L
    return out


def off_segment(p, a, b):
    ax, ay = b[0] - a[0], b[1] - a[1]
    t = 0.0 if ax == ay == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * ax + (p[1] - a[1]) * ay) / (ax * ax + ay * ay)))
    return math.dist(p, (a[0] + ax * t, a[1] + ay * t))


def smooth(pts, eps=0.51):
    """Ramer-Douglas-Peucker, as in hex_map.gd."""
    if len(pts) < 3:
        return pts
    far, at = max((off_segment(pts[k], pts[0], pts[-1]), k) for k in range(1, len(pts) - 1))
    if far <= eps:
        return [pts[0], pts[-1]]
    return smooth(pts[:at + 1], eps)[:-1] + smooth(pts[at:], eps)


def gap(path, p):
    return min(off_segment(p, a, b) for a, b in zip(path, path[1:]))


def coverage(path, p, radius=HIVE_RANGE, step=0.05):
    """Length of path within radius of p, sampled like path_curve.gd."""
    total = 0.0
    for a, b in zip(path, path[1:]):
        n = max(1, int(math.dist(a, b) / step))
        for k in range(n):
            t = (k + 0.5) / n
            if math.dist((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), p) <= radius:
                total += math.dist(a, b) / n
    return total


def colors(flowers, p):
    near = sorted((math.dist(q, p), color) for q, color in flowers if math.dist(q, p) <= FORAGE_RANGE)
    return {color for _, color in near[:MAX_FLOWERS]}


def nearest_free(x, y, taken, cols, rows):
    best = None
    for col in range(cols):
        for row in range(rows):
            if (col, row) in taken:
                continue
            d = math.dist(center((col, row)), (x, y))
            if best is None or d < best[0]:
                best = (d, (col, row))
    return best[1]


def convert(m):
    trails = m.get("trails") or [{"points": m["path"], "from_wave": 0}]
    m = {k: v for k, v in m.items() if k not in ("trails", "path", "path2", "second_from")}
    width, height = m["size"]
    cols = int(round(width))
    rows = int(math.floor(height / H)) + 1
    cells = {}
    nests = {}
    old_paths, new_paths, walkable, crossings = [], [], set(), []
    routes = []
    for t in trails:
        route, cross = draw_route(t["points"])
        routes.append(route)
        crossings += cross
        walkable |= set(route)
        for c in route:
            if cells.get(c) not in ("N", "Q"):
                cells[c] = "#"
        cells[route[0]] = "N"
        if t.get("from_wave", 0) > 0:
            nests["%d,%d" % route[0]] = t["from_wave"]
    queen = routes[0][-1]
    cells[queen] = "Q"
    for c in crossings:
        cells[c] = "+"
    # Tunnels, given as [from, to] (or [from, to, trail]) distances along the old trails
    for tun in m.pop("tunnels", []):
        lane = tun[2] if len(tun) > 2 else 0
        pts = [tuple(p) for p in trails[lane]["points"]]
        for c in routes[lane]:
            if cells[c] == "#" and tun[0] <= progress(pts, center(c)) <= tun[1]:
                cells[c] = "="
    for t, route in zip(trails, routes):
        old_paths.append([tuple(p) for p in t["points"]])
        new_paths.append(smooth([center(c) for c in walk(route[0], queen, walkable, crossings)]))
    # Hexes too close to the path for a tree or a flower
    near_path = {(col, row) for col in range(cols) for row in range(rows)
                 if min(gap(p, center((col, row))) for p in new_paths) < 0.85}
    taken = set(near_path)
    flowers = []
    for x, y, color in m.get("flowers", []):
        c = nearest_free(x, y, taken, cols, rows)
        cells[c] = LETTERS[color]
        taken.add(c)
        flowers.append((center(c), color))
    old_flowers = [((x, y), color) for x, y, color in m.get("flowers", [])]
    chosen = []

    def place(x, y):
        """The free hex near (x, y) that best keeps the tree's path coverage and flower colors."""
        want_cover = sum(coverage(p, (x, y)) for p in own(old_paths))
        want_colors = colors(old_flowers, (x, y))
        best = None
        for col in range(cols):
            for row in range(rows):
                c = (col, row)
                p = center(c)
                if c in taken or math.dist(p, (x, y)) > 1.6 or any(math.dist(p, q) < 1.4 for q in chosen):
                    continue
                score = (abs(sum(coverage(q, p) for q in own(new_paths)) - want_cover) + 3 * len(want_colors ^ colors(flowers, p))
                         + 6 * math.dist(p, (x, y)))
                if best is None or score < best[0]:
                    best = (score, c)
        c = best[1] if best else nearest_free(x, y, taken, cols, rows)
        taken.add(c)
        chosen.append(center(c))
        return c

    saplings = {}
    for x, y in m.get("trees", []):
        cells[place(x, y)] = "T"
    for x, y, wave in m.get("saplings", []):
        c = place(x, y)
        cells[c] = "s"
        saplings["%d,%d" % c] = wave
    for x, y, r in m.get("water", []):
        for col in range(cols):
            for row in range(rows):
                if (col, row) not in cells and math.dist(center((col, row)), (x, y)) <= r:
                    cells[(col, row)] = "~"
    lines = []
    for row in range(rows):
        chars = [" "] * (2 * cols + 1)
        for col in range(cols):
            chars[2 * col + (row & 1)] = cells.get((col, row), ".")
        lines.append("".join(chars).rstrip())
    out = {}
    if nests:
        out["_nests_note"] = "\"col,row\": the wave a nest opens on."
        out["nests"] = nests
    for k, v in m.items():
        if k in ("path", "trees", "flowers", "water", "_saplings_note"):
            continue
        if k == "saplings":
            out["_tiles_note"] = ("Hex tiles, two characters per hex; odd rows sit half a hex right. "
                                  "Legend in scripts/core/hex_map.gd: # path, N nest, Q queen, T tree, "
                                  "s sapling, ~ water, r p g b a flowers.")
            out["tiles"] = lines
            out["_saplings_note"] = "\"col,row\": the wave a sapling can hold a hive from."
            out["saplings"] = saplings
            continue
        out[k] = v
    if "tiles" not in out:
        out["tiles"] = lines
    return out


def own(paths):
    """Each trail up to where it joins an earlier one, so shared stretches count once."""
    out = []
    for k, p in enumerate(paths):
        if k == 0:
            out.append(p)
            continue
        back = 1
        while back < len(p) and any(back < len(q) and p[-back - 1] == q[-back - 1] for q in paths[:k]):
            back += 1
        out.append(p[:len(p) - back + 1])
    return out


def dump(m):
    """JSON with one tile row per line."""
    text = json.dumps(m, indent=2)
    return re.sub(r"\[\s*([-\d.]+),\s*([-\d.]+)\s*\]", r"[\1, \2]", text)


if __name__ == "__main__":
    src = sys.argv[1]
    with open(src) as f:
        result = convert(json.load(f))
    text = dump(result) + "\n"
    if "--write" in sys.argv:
        with open(src, "w", newline="\n") as f:
            f.write(text)
    else:
        print(text)
