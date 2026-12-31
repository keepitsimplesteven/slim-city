#!/usr/bin/env python3
"""Which road model and turn to draw for a road tile, from its four neighbors.

A road tile looks at its N, E, S, W neighbors (a road, or any building that counts as
a road) and takes the model whose open sides match, turned about Y. There are five
models (road_end, road, road_corner, road_t, road_cross) and a lone tile uses
road_end. This script reads each model's open sides from its own geometry (the dirt
colored top faces that touch a tile edge), so the table follows the art:

    python3 scripts/road_shapes.py            # print the table
    python3 scripts/road_shapes.py --sheet out.png   # draw every neighbor combination

Directions: N = -z, E = +x, S = +z, W = -x. `turn` is degrees about Y, as in the layouts.
"""
import argparse
import itertools
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_house as bh  # noqa: E402
import build_building as bb  # noqa: E402

DIRS = {"N": (0, -1), "E": (1, 0), "S": (0, 1), "W": (-1, 0)}
MODELS = ["road_end", "road", "road_corner", "road_t", "road_cross"]


def is_dirt(px):
    return px[0] > px[1] + 20 and px[0] > 90


def open_sides(model):
    """Sides of a road model, at turn 0, where dirt reaches the tile edge."""
    layout = bb.load_layout(model)
    from PIL import Image
    tex = Image.open(os.path.join(bb.pieces_dir(layout), "Textures", "colormap.png")).convert("RGBA")
    pts, _, uvs, faces = bb.geometry(layout)[3]
    sides = set()
    for f in faces:
        P = [pts[p] for p, _, _ in f]
        u = [uvs[t] for _, t, _ in f if t >= 0]
        if not u:
            continue
        cu = sum(c[0] for c in u) / len(u); cv = sum(c[1] for c in u) / len(u)
        if not is_dirt(tex.getpixel((min(511, int(cu * tex.width)), min(511, int((1 - cv) * tex.height))))):
            continue
        for name, (dx, dz) in DIRS.items():
            if any(abs(p[0] * dx + p[2] * dz - 0.5) < 0.02 for p in P):
                sides.add(name)
    return sides


def turned(sides, turn):
    out = set()
    for s in sides:
        dx, dz = DIRS[s]
        x, _, z = bh.turn_y(dx, 0, dz, turn)
        out.add(next(n for n, (a, b) in DIRS.items() if (a, b) == (round(x), round(z))))
    return out


def table():
    """mask (frozenset of sides with a neighbor) -> (model, turn)."""
    open_ = {m: open_sides(m) for m in MODELS}
    result = {}
    for n in range(5):
        for combo in itertools.combinations("NESW", n):
            mask = frozenset(combo)
            for m in MODELS:
                turn = next((t for t in (0, 90, 180, 270) if turned(open_[m], t) == set(mask)), None)
                if turn is not None:
                    result[mask] = (m, turn)
                    break
    result[frozenset()] = ("road_end", 0)   # a lone tile
    return open_, result


def pick(mask):
    return table()[1].get(frozenset(mask), ("road_end", 0))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet")
    ap.add_argument("--network", help="draw a small road network with every join picked by pick()")
    a = ap.parse_args()
    open_, result = table()
    for m, s in open_.items():
        print(f"{m:12} open at turn 0: {''.join(sorted(s, key='NESW'.index))}")
    for mask, (m, t) in sorted(result.items(), key=lambda kv: (len(kv[0]), sorted(kv[0]))):
        print(f"{''.join(sorted(mask, key='NESW'.index)) or '-':5} -> {m} turn {t}")
    print(f"{len(result)} of 16 masks covered")
    if a.network:
        import render_layout as rl
        grid = ["#######.",
                "#.....#.",
                "#.###.##",
                "#.#.#..#",
                "###.####"]
        cells = {(c, r) for r, row in enumerate(grid) for c, ch in enumerate(row) if ch == "#"}
        piece_of = {"road_end": "tile-end", "road": "tile-straight", "road_corner": "tile-corner-round",
                    "road_t": "tile-split", "road_cross": "tile-crossing"}
        parts = []
        for (c, r) in sorted(cells):
            mask = {n for n, (dx, dz) in DIRS.items() if (c + dx, r + dz) in cells}
            m, t = result[frozenset(mask)]
            parts.append({"id": f"r{c}_{r}", "piece": piece_of[m], "turn": t, "scale": 1.0,
                          "x": c - len(grid[0]) / 2 + 0.5, "y": 0, "z": r - len(grid) / 2 + 0.5})
        layout = {"id": "net", "modelName": "net", "pack": "tower-defense", "footprint": {"w": 8, "h": 5},
                  "parts": parts, "stages": [[p["id"] for p in parts]] * 4}
        rl.render(layout, 4, a.network)
    if a.sheet:
        import render_layout as rl
        cols = 4
        tiles = sorted(result.items(), key=lambda kv: (len(kv[0]), sorted(kv[0])))
        parts = []
        for i, (mask, (m, t)) in enumerate(tiles):
            x, z = (i % cols) * 1.2 - 0.6 * (cols - 1), (i // cols) * 1.2 - 0.6 * (cols - 1)
            parts.append({"id": f"t{i}", "piece": {"road_end": "tile-end", "road": "tile-straight", "road_corner": "tile-corner-round",
                                                 "road_t": "tile-split", "road_cross": "tile-crossing"}[m],
                          "turn": t, "scale": 1.0, "x": x, "y": 0, "z": z})
        layout = {"id": "sheet", "modelName": "sheet", "pack": "tower-defense", "footprint": {"w": 5, "h": 5},
                  "parts": parts, "stages": [[p["id"] for p in parts]] * 4}
        rl.render(layout, 4, a.sheet)
