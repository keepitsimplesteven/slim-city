#!/usr/bin/env python3
"""Draws a layout from art/layouts/<id>.json to a PNG, with no app or simulator.

    python3 scripts/render_layout.py house out.png [--stage 4] [--turn 0] [--grid]

Needs Pillow (`pip install pillow`). It builds the same merged geometry as
scripts/build_building.py, projects it isometrically (camera at the south-east, high
up) and paints each face in the color found at its texture coordinates, with simple
sun shading. It is a review aid, not the game's renderer.
"""
import argparse
import math
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_building as bb  # noqa: E402

SS = 3            # supersampling
SIZE = 700
YAW = math.radians(45)
PITCH = math.radians(35)
SUN = (-0.4, 0.8, 0.45)


def norm(v):
    n = math.sqrt(sum(c * c for c in v)) or 1
    return tuple(c / n for c in v)


def project(p, turn):
    x, y, z = p
    t = math.radians(turn)
    x, z = x * math.cos(t) + z * math.sin(t), -x * math.sin(t) + z * math.cos(t)
    a = x * math.cos(YAW) - z * math.sin(YAW)
    d = x * math.sin(YAW) + z * math.cos(YAW)
    sy = y * math.cos(PITCH) - d * math.sin(PITCH)
    depth = -d * math.cos(PITCH) - y * math.sin(PITCH)
    return a, sy, depth


def render(layout, stage, out, turn=0, grid=False, water_from=None):
    geo = bb.geometry(layout)[stage - 1]
    tex = Image.open(os.path.join(bb.pieces_dir(layout), "Textures", "colormap.png")).convert("RGBA")
    pts, nrm, uvs, faces = geo
    sun = norm(SUN)
    scale = SIZE * SS / (max(layout["footprint"]["w"], layout["footprint"]["h"], 2) * 2.1 + 1.5)
    img = Image.new("RGB", (SIZE * SS, SIZE * SS), (255, 255, 255))
    d = ImageDraw.Draw(img)

    def to_px(a, sy):
        return SIZE * SS / 2 + a * scale, SIZE * SS * 0.55 - sy * scale

    # ground: the footprint tiles on a lawn
    hw, hh = layout["footprint"]["w"] / 2, layout["footprint"]["h"] / 2
    lawn = [(-hw - 0.6, -hh - 0.6), (hw + 0.6, -hh - 0.6), (hw + 0.6, hh + 0.6), (-hw - 0.6, hh + 0.6)]
    d.polygon([to_px(*project((x, 0, z), turn)[:2]) for x, z in lawn], fill=(158, 196, 120))
    if water_from is not None:
        # paint the ground past z = water_from as water, to see a shore building in place
        wl = [(-hw - 0.6, water_from), (hw + 0.6, water_from), (hw + 0.6, hh + 0.6), (-hw - 0.6, hh + 0.6)]
        d.polygon([to_px(*project((x, 0, z), turn)[:2]) for x, z in wl], fill=(92, 156, 214))
    if grid:
        for i in range(int(layout["footprint"]["w"]) + 1):
            x = -hw + i
            d.line([to_px(*project((x, 0.001, -hh), turn)[:2]), to_px(*project((x, 0.001, hh), turn)[:2])],
                   fill=(120, 160, 90), width=SS)
        for j in range(int(layout["footprint"]["h"]) + 1):
            z = -hh + j
            d.line([to_px(*project((-hw, 0.001, z), turn)[:2]), to_px(*project((hw, 0.001, z), turn)[:2])],
                   fill=(120, 160, 90), width=SS)

    polys = []
    for f in faces:
        P = [pts[p] for p, _, _ in f]
        proj = [project(p, turn) for p in P]
        depth = sum(q[2] for q in proj) / len(proj)
        n = [nrm[q] for _, _, q in f if q >= 0]
        if n:
            nx = sum(c[0] for c in n) / len(n); ny = sum(c[1] for c in n) / len(n); nz = sum(c[2] for c in n) / len(n)
        else:
            nx, ny, nz = 0, 1, 0
        t = math.radians(turn)
        nx, nz = nx * math.cos(t) + nz * math.sin(t), -nx * math.sin(t) + nz * math.cos(t)
        shade = 0.62 + 0.38 * max(0.0, sum(a * b for a, b in zip(norm((nx, ny, nz)), sun)))
        u = [uvs[t_] for _, t_, _ in f if t_ >= 0]
        if u:
            cu = sum(c[0] for c in u) / len(u); cv = sum(c[1] for c in u) / len(u)
            px = tex.getpixel((min(tex.width - 1, max(0, int(cu * tex.width))),
                               min(tex.height - 1, max(0, int((1 - cv) * tex.height)))))
        else:
            px = (200, 200, 200, 255)
        col = tuple(min(255, int(c * shade)) for c in px[:3])
        polys.append((depth, [to_px(q[0], q[1]) for q in proj], col))
    for _, poly, col in sorted(polys, key=lambda t: -t[0]):
        d.polygon(poly, fill=col)
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    img.save(out)
    print("wrote", out)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("id")
    ap.add_argument("out")
    ap.add_argument("--stage", type=int, default=4)
    ap.add_argument("--turn", type=float, default=0)
    ap.add_argument("--grid", action="store_true")
    ap.add_argument("--water-from", type=float, help="paint the ground south of this z as water")
    a = ap.parse_args()
    render(bb.load_layout(a.id), a.stage, a.out, a.turn, a.grid, a.water_from)
