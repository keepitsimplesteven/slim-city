#!/usr/bin/env python3
"""Headless layout check: every part of every layout must lie inside its footprint,
and the farm fence rails must sit on the footprint edge ring (outer face 0.05 inside
the tile edge) and cover exactly one tile each.

    KENNEY_PACK=<pack folder> python3 scripts/check_layouts.py

Exits 1 and prints each offender. Needs the Kenney OBJ pieces (git-ignored Assets/).
"""
import glob
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_house as bh  # noqa: E402
import build_building as bb  # noqa: E402

TOL = 0.06           # allowed overhang past the footprint (roof eaves, wall thickness)
RAIL_TOL = 0.01
_cache = {}
STRUCTURE = ("base", "pole", "w0_", "w1_", "roof", "fence")
NOTES = []


def bounds(part, pieces=bh.PIECES):
    piece = part["piece"]
    if (pieces, piece) not in _cache:
        _cache[(pieces, piece)] = bh.load_obj(os.path.join(pieces, piece + ".obj"))[0]
    s, t = part["scale"], part["turn"]
    pts = [bh.turn_y(p[0] * s, p[1] * s, p[2] * s, t) for p in _cache[(pieces, piece)]]
    xs = [p[0] + part["x"] for p in pts]
    zs = [p[2] + part["z"] for p in pts]
    return min(xs), max(xs), min(zs), max(zs)


def check(layout):
    errs = []
    hw, hh = layout["footprint"]["w"] / 2, layout["footprint"]["h"] / 2
    for part in layout["parts"]:
        x0, x1, z0, z1 = bounds(part, bb.pieces_dir(layout))
        if x0 < -hw - TOL or x1 > hw + TOL or z0 < -hh - TOL or z1 > hh + TOL:
            msg = (f"{layout['id']}:{part['id']} outside footprint "
                   f"x[{x0:.2f},{x1:.2f}] z[{z0:.2f},{z1:.2f}] limit +-{hw}/+-{hh}")
            # decor (rocks, banners, wheel) may hang over on purpose: report, do not fail
            (errs if part["id"].startswith(STRUCTURE) else NOTES).append(msg)
        if part["id"].startswith("fence_"):
            side = part["id"][6]
            k = int(part["id"][7:])
            # rail center is 1.45 from center on the farm; the slab is 0.075 thick, so its outer face is 1.4875
            face = {"n": -z0, "s": z1, "w": -x0, "e": x1}[side]
            edge = (hh if side in "ns" else hw) - 0.05 + 0.0375
            if abs(face - edge) > RAIL_TOL:
                errs.append(f"{layout['id']}:{part['id']} rail outer face {face:.3f}, want {edge:.3f}")
            span = (x0, x1) if side in "ns" else (z0, z1)
            if abs(span[0] - (-1.5 + k)) > RAIL_TOL or abs(span[1] - (-0.5 + k)) > RAIL_TOL:
                errs.append(f"{layout['id']}:{part['id']} along-edge span {span}, not tile {k}")
    return errs


if __name__ == "__main__":
    errs = []
    for path in sorted(glob.glob(os.path.join(bb.LAYOUTS, "*.json"))):
        errs += check(bb.load_layout(os.path.basename(path)[:-5]))
    for n in NOTES:
        print("note:", n)
    print("\n".join(errs) if errs else "layouts ok")
    sys.exit(1 if errs else 0)
