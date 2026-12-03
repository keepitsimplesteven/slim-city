#!/usr/bin/env python3
"""Writes the art layouts in art/layouts/<id>.json.

A layout is plain data: named parts (a Kenney piece, a turn, a scale and a
position) and which parts show at each of the four build stages. Run this to
regenerate the files, or edit a layout by hand and run scripts/build_building.py.

    python3 scripts/gen_layouts.py

Units: one tile = 1.0. The model is centered on (0, 0) and sits on y = 0.
A "cell" is 1 / piecesPerTileSide of a tile (0.5 at the default 2), and every
Kenney piece is scaled to it, so a bigger detail number means more, smaller
pieces. Kenney walls are thin slabs on the +x edge of a cell (turn 0). Turning
a piece about Y moves the wall to another edge.
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "layouts")
SIDE_TURN = {"east": 0, "south": -90, "west": 180, "north": 90}
FENCE_EDGE = 1.45        # farm fence rail distance from the model center (tile edge is 1.5)
FENCE_OFFSET = 0.4625    # rail center offset from the Kenney fence piece origin (slab at x 0.425..0.5)


class Layout:
    def __init__(self, id_, w, h, ppt=2):
        self.id, self.w, self.h, self.ppt = id_, w, h, ppt
        self.cell = 1.0 / ppt
        self.cw, self.ch = w * ppt, h * ppt
        self.parts = []

    # position of a cell center (c, r) in tile units, model centered on origin
    def cx(self, c): return round((c + 0.5) * self.cell - self.w / 2, 4)
    def cz(self, r): return round((r + 0.5) * self.cell - self.h / 2, 4)

    def add(self, name, piece, x, y, z, turn=0, scale=None):
        self.parts.append({
            "id": name, "piece": piece, "turn": turn,
            "scale": round(scale if scale is not None else self.cell, 4),
            "x": round(x, 4), "y": round(y, 4), "z": round(z, 4)})
        return name

    def ring_walls(self, prefix, c0, r0, nc, nr, floor, pick):
        """Walls on the outer sides of a block of cells. `pick(floor, side, i)` names the piece."""
        names = []
        y = floor * self.cell
        for c in range(c0, c0 + nc):
            for r in range(r0, r0 + nr):
                sides = []
                if c == c0 + nc - 1: sides.append("east")
                if c == c0: sides.append("west")
                if r == r0 + nr - 1: sides.append("south")
                if r == r0: sides.append("north")
                for side in sides:
                    i = c if side in ("south", "north") else r
                    names.append(self.add(f"{prefix}{floor}_{side[0]}{c}_{r}", pick(floor, side, i),
                                          self.cx(c), y, self.cz(r), SIDE_TURN[side]))
        return names

    def roofs(self, prefix, c0, r0, nc, nr, floors, piece="roof-gable", span=2):
        """Roof pieces, each covering span x span cells."""
        names = []
        for c in range(c0, c0 + nc, span):
            for r in range(r0, r0 + nr, span):
                x = (self.cx(c) + self.cx(min(c + span - 1, c0 + nc - 1))) / 2
                z = (self.cz(r) + self.cz(min(r + span - 1, r0 + nr - 1))) / 2
                names.append(self.add(f"{prefix}_{c}_{r}", piece, x, floors * self.cell, z, 0, self.cell * span * 0.95))
        return names

    def poles(self, prefix, c0, r0, nc, nr, floors):
        names = []
        corners = [(c0, r0), (c0 + nc - 1, r0), (c0, r0 + nr - 1), (c0 + nc - 1, r0 + nr - 1)]
        for k, (c, r) in enumerate(corners):
            for f in range(floors):
                names.append(self.add(f"{prefix}{k}_{f}", "poles", self.cx(c), f * self.cell, self.cz(r), 0, self.cell))
        return names

    def base(self, prefix, c0, r0, nc, nr, span=2):
        names = []
        for c in range(c0, c0 + nc, span):
            for r in range(r0, r0 + nr, span):
                x = (self.cx(c) + self.cx(min(c + span - 1, c0 + nc - 1))) / 2
                z = (self.cz(r) + self.cz(min(r + span - 1, r0 + nr - 1))) / 2
                names.append(self.add(f"{prefix}_{c}_{r}", "planks", x, 0, z, 0, self.cell * span))
        return names

    def save(self, stages):
        known = {p["id"] for p in self.parts}
        for s in stages:
            assert set(s) <= known, set(s) - known
        data = {
            "id": self.id, "modelName": self.id, "footprint": {"w": self.w, "h": self.h},
            "piecesPerTileSide": self.ppt, "parts": self.parts, "stages": stages,
        }
        os.makedirs(OUT, exist_ok=True)
        with open(os.path.join(OUT, self.id + ".json"), "w") as f:
            json.dump(data, f, indent=1)
            f.write("\n")
        print(f"{self.id}: {len(self.parts)} parts, stages {[len(s) for s in stages]}")


def house_walls(floor, side, i):
    if side == "south":
        if floor == 0: return "wall-door" if i == 1 else "wall-window-small"
        return "wall-window-shutters"
    if side == "east": return "wall-window-small" if (floor == 1 or i % 2) else "wall"
    return "wall-window-small" if floor == 1 and i % 2 == 0 else "wall"


def house():
    L = Layout("house", 2, 2)
    base = L.base("base", 0, 0, 4, 4)
    poles = L.poles("pole", 0, 0, 4, 4, 2)
    w0 = L.ring_walls("w", 0, 0, 4, 4, 0, house_walls)
    w1 = L.ring_walls("w", 0, 0, 4, 4, 1, house_walls)
    roofs = L.roofs("roof", 0, 0, 4, 4, 2)
    chim = [L.add("chimney", "chimney", 0.25, 2 * L.cell - 0.05, -0.25, 0, L.cell)]
    L.save([base + poles, base + w0 + poles[4:], base + w0 + w1 + roofs[:2], w0 + w1 + roofs + chim])


def hall_walls(floor, side, i):
    if side == "south": return "wall-door" if i in (2, 3) else "wall-window-shutters"
    return "wall-window-small" if i % 2 else "wall"


def hall():
    L = Layout("hall", 3, 3)
    base = L.base("base", 0, 0, 6, 6)                       # 9 planks
    poles = L.poles("pole", 0, 0, 6, 6, 1)                  # 4
    walls = L.ring_walls("w", 0, 0, 6, 6, 0, hall_walls)    # 24
    roofs = L.roofs("roof", 0, 0, 6, 6, 1)                  # 9
    extras = [
        L.add("banner_l", "banner-red", L.cx(1), 0, L.cz(6) - 0.05, 0, L.cell),
        L.add("banner_r", "banner-red", L.cx(4), 0, L.cz(6) - 0.05, 0, L.cell),
        L.add("chimney", "chimney", 0.5, L.cell - 0.05, -0.5, 0, L.cell),
    ]
    L.save([base + poles, base[:4] + walls[:12] + poles, base[:2] + walls + roofs[:4], walls + roofs + extras])


def farm_walls(floor, side, i):
    if side == "south": return "wall-wood-door" if i in (2, 3) else "wall-wood"
    return "wall-wood-window-small" if i % 2 else "wall-wood"


def farm():
    L = Layout("farm", 3, 3)
    # A barn in the middle (4x4 cells) inside a fence (12 pieces, one per tile edge).
    base = L.base("base", 1, 1, 4, 4)                       # 4
    poles = L.poles("pole", 1, 1, 4, 4, 1)                  # 4
    walls = L.ring_walls("w", 1, 1, 4, 4, 0, farm_walls)    # 16
    roofs = L.roofs("roof", 1, 1, 4, 4, 1)                  # 4
    # Kenney fence pieces are a 1-tile slab on the +x edge of the piece (x 0.425..0.5), like the walls, so
    # the origin is NOT the rail. FENCE_OFFSET moves the origin so the rail itself sits FENCE_EDGE from center.
    fence = []
    for k in range(3):
        t = -1 + k                                          # tile centers on each side: -1, 0, 1
        fence.append(L.add(f"fence_n{k}", "fence", t, 0, -FENCE_EDGE + FENCE_OFFSET, SIDE_TURN["north"], 1.0))
        fence.append(L.add(f"fence_s{k}", "fence-gate" if k == 1 else "fence", t, 0, FENCE_EDGE - FENCE_OFFSET,
                           SIDE_TURN["south"], 1.0))
        fence.append(L.add(f"fence_w{k}", "fence", -FENCE_EDGE + FENCE_OFFSET, 0, t, SIDE_TURN["west"], 1.0))
        fence.append(L.add(f"fence_e{k}", "fence", FENCE_EDGE - FENCE_OFFSET, 0, t, SIDE_TURN["east"], 1.0))
    cart = [L.add("cart", "cart", 1.0, 0, 1.0, 20, 0.5)]
    L.save([base + poles, base + walls[:8] + poles + fence[:4], walls + roofs[:2] + fence, walls + roofs + fence + cart])


def mill_walls(floor, side, i):
    if side == "south": return "wall-wood-door" if i == 1 else "wall-wood"
    return "wall-wood-window-small" if i % 2 else "wall-wood"


def mill():
    L = Layout("mill", 2, 3)
    base = L.base("base", 0, 0, 4, 4)                       # 4
    poles = L.poles("pole", 0, 0, 4, 4, 1)                  # 4
    walls = L.ring_walls("w", 0, 0, 4, 4, 0, mill_walls)    # 16
    roofs = L.roofs("roof", 0, 0, 4, 4, 1)                  # 4
    wheel = [L.add("watermill", "watermill", 1.0 - 0.1, 0.9 * 0.5, 0.0, 0, 0.5)]
    logs = [L.add(f"logs{k}", "planks-half", -0.5 + 0.0, k * 0.05, 1.0, 0, 0.5) for k in range(3)]
    L.save([base + poles, base + walls[:8] + poles, walls + roofs[:2] + logs[:1], walls + roofs + wheel + logs])


def quarry():
    L = Layout("quarry", 4, 2)
    base = L.base("base", 0, 0, 8, 4)                       # 8
    poles = L.poles("pole", 0, 0, 8, 4, 1)                  # 4
    rocks = []
    for k, (x, z, piece, s) in enumerate([
        (-1.4, -0.5, "rock-large", 1.0), (-0.4, -0.6, "rock-wide", 1.0), (0.7, -0.5, "rock-large", 1.0),
        (1.5, -0.4, "rock-small", 1.0), (-1.3, 0.5, "rock-small", 1.0), (0.2, 0.2, "rock-wide", 0.8)]):
        rocks.append(L.add(f"rock{k}", piece, x, 0, z, 30 * k, s))
    steps = [L.add(f"step{k}", "stairs-stone", -0.2 + 0.5 * k, 0, 0.6, 0, 0.5) for k in range(4)]
    cart = [L.add("cart", "cart", 1.4, 0, 0.5, -30, 0.5), L.add("lantern", "lantern", 1.9, 0, 0.0, 0, 0.5)]
    L.save([base + poles, base[:4] + rocks[:3] + poles, rocks + steps[:2], rocks + steps + cart])


if __name__ == "__main__":
    for build in (house, hall, farm, mill, quarry):
        build()
