#!/usr/bin/env python3
"""Draws part of the terrain map with the Kenney terrain models, plus a few roads and
buildings on top, to check the look and the heights without the app.

    python3 scripts/render_terrain.py out.png [--cols -9 0] [--rows -9 0]

Uses the same hash and weights as SlimCity/SlimCity/Render/TerrainLook.swift. Needs Pillow.
"""
import argparse
import json
import math
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_building as bb  # noqa: E402
import render_layout as rl  # noqa: E402

DETAILS = {
    "plains": [("detail_plains_1", 7), ("detail_plains_2", 7), ("detail_plains_3", 6)],
    "woods": [("detail_woods_1", 30), ("detail_woods_2", 25), ("detail_woods_3", 30), ("detail_woods_4", 15)],
    "fields": [("detail_fields_1", 20), ("detail_fields_2", 15), ("detail_fields_3", 10)],
    "mountains": [("detail_mountains_1", 35), ("detail_mountains_2", 25), ("detail_mountains_3", 15),
                  ("detail_mountains_4", 25)],
    "water": [],
}
GROUND = {"plains": "ground_plains", "woods": "ground_plains", "fields": "ground_fields",
          "mountains": "ground_mountains", "water": None}
M32 = 0xFFFFFFFF


def cell_hash(c, r):
    h = ((c * 73856093) ^ (r * 19349663)) & M32
    h ^= h >> 13
    h = (h * 0x5BD1E995) & M32
    h ^= h >> 15
    return h


def pick(terrain, c, r):
    h = cell_hash(c, r)
    roll = (h >> 2) % 100
    chosen = None
    for name, share in DETAILS[terrain]:
        if roll < share:
            chosen = name
            break
        roll -= share
    return GROUND[terrain], chosen, (h & 3) * 90


_geo = {}


def model_faces(model, x, z, turn, tex_cache):
    if model not in _geo:
        layout = bb.load_layout(model)
        tex_path = os.path.join(bb.pieces_dir(layout), "Textures", "colormap.png")
        if tex_path not in tex_cache:
            tex_cache[tex_path] = Image.open(tex_path).convert("RGBA")
        _geo[model] = (bb.geometry(layout)[3], tex_cache[tex_path])
    (pts, nrm, uvs, faces), tex = _geo[model]
    out = []
    t = math.radians(turn)
    for f in faces:
        P = []
        for p, _, _ in f:
            px, py, pz = pts[p]
            P.append((px * math.cos(t) + pz * math.sin(t) + x, py, -px * math.sin(t) + pz * math.cos(t) + z))
        n = [nrm[q] for _, _, q in f if q >= 0]
        nx, ny, nz = (sum(c[i] for c in n) / len(n) for i in range(3)) if n else (0, 1, 0)
        nx, nz = nx * math.cos(t) + nz * math.sin(t), -nx * math.sin(t) + nz * math.cos(t)
        u = [uvs[k] for _, k, _ in f if k >= 0]
        if u:
            cu = sum(c[0] for c in u) / len(u); cv = sum(c[1] for c in u) / len(u)
            col = tex.getpixel((min(tex.width - 1, max(0, int(cu * tex.width))),
                                min(tex.height - 1, max(0, int((1 - cv) * tex.height)))))[:3]
        else:
            col = (200, 200, 200)
        out.append((P, (nx, ny, nz), col))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--cols", nargs=2, type=int, default=[-9, 0])
    ap.add_argument("--rows", nargs=2, type=int, default=[-9, 0])
    ap.add_argument("--demo", action="store_true", help="add roads and buildings on top")
    a = ap.parse_args()
    data = json.load(open(bb.DATA))
    legend, rows = data["terrain"]["legend"], data["terrain"]["rows"]
    half = len(rows) // 2
    c0, c1 = a.cols
    r0, r1 = a.rows
    cx, cz = (c0 + c1) / 2, (r0 + r1) / 2
    occupied, items = set(), []
    if a.demo:
        # a house, a mill on woods, and a road line, around the middle of the window
        def put(model, c, r, w, h):
            for i in range(w):
                for j in range(h):
                    occupied.add((c + i, r + j))
            items.append((model, c + (w - 1) / 2, r + (h - 1) / 2, 0, 0.9))
        put("house", c0 + 1, r1 - 3, 2, 2)
        put("mill", c0 + 3, r0 + 3, 2, 3)
        roads = [(c0 + 3, r1 - 2), (c0 + 4, r1 - 2), (c0 + 5, r1 - 2), (c0 + 5, r1 - 3), (c0 + 5, r1 - 4)]
        import road_shapes as rs
        _, table = rs.table()
        dirs = {"N": (0, -1), "E": (1, 0), "S": (0, 1), "W": (-1, 0)}
        joins = set(roads) | occupied
        for (c, r) in roads:
            mask = frozenset(n for n, (dx, dz) in dirs.items() if (c + dx, r + dz) in joins)
            m, t = table[mask]
            items.append((m, c, r, t, 1.0))
        occupied |= set(roads)
        road_cells = set(roads)
    else:
        road_cells = set()
    tex_cache, polys = {}, []
    for r in range(r0, r1 + 1):
        for c in range(c0, c1 + 1):
            terrain = legend[rows[r + half][c + half]]
            g, d, turn = pick(terrain, c, r)
            if terrain == "water":
                y = -0.08
                quad = [(c - 0.5, y, r - 0.5), (c + 0.5, y, r - 0.5), (c + 0.5, y, r + 0.5), (c - 0.5, y, r + 0.5)]
                polys.append((quad, (0, 1, 0), (92, 156, 214)))
                continue
            if g and (c, r) not in road_cells:
                polys += model_faces(g, c, r, turn, tex_cache)
            if d and (c, r) not in occupied:
                polys += model_faces(d, c, r, turn, tex_cache)
    for model, x, z, turn, s in items:
        for P, n, col in model_faces(model, 0, 0, turn, tex_cache):
            polys.append(([(p[0] * s + x, p[1] * s, p[2] * s + z) for p in P], n, col))

    SS, SIZE = 2, 900
    span = max(c1 - c0, r1 - r0) + 1
    scale = SIZE * SS / (span * 1.5)
    img = Image.new("RGB", (SIZE * SS, SIZE * SS), (78, 181, 131))
    d = ImageDraw.Draw(img)
    sun = rl.norm(rl.SUN)
    out = []
    for P, n, col in polys:
        proj = [rl.project((p[0] - cx, p[1], p[2] - cz), 0) for p in P]
        depth = sum(q[2] for q in proj) / len(proj)
        shade = 0.62 + 0.38 * max(0.0, sum(x * y for x, y in zip(rl.norm(n), sun)))
        out.append((depth, [(SIZE * SS / 2 + q[0] * scale, SIZE * SS / 2 - q[1] * scale) for q in proj],
                    tuple(min(255, int(k * shade)) for k in col)))
    for _, poly, col in sorted(out, key=lambda t: -t[0]):
        d.polygon(poly, fill=col)
    img.resize((SIZE, SIZE), Image.LANCZOS).save(a.out)
    print("wrote", a.out)


if __name__ == "__main__":
    main()
