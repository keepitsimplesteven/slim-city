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
    def __init__(self, id_, w, h, ppt=2, pack=None, texture=None):
        self.id, self.w, self.h, self.ppt, self.pack, self.texture = id_, w, h, ppt, pack, texture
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
        if self.pack:
            data["pack"] = self.pack
        if self.texture:
            data["texture"] = self.texture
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


def carpenter_walls(floor, side, i):
    if side == "south": return "wall-wood-door" if i == 1 else "wall-wood-window-shutters"
    return "wall-wood-window-small" if i % 2 else "wall-wood"


def carpenter():
    """A wood workshop (4 x 3 cells) with a yard in front: planks, a saw blade and a cart."""
    L = Layout("carpenter", 2, 2)
    base = L.base("base", 0, 0, 4, 4)
    poles = L.poles("pole", 0, 0, 4, 3, 1)
    walls = L.ring_walls("w", 0, 0, 4, 3, 0, carpenter_walls)
    roofs = L.roofs("roof", 0, 0, 4, 3, 1)
    chim = [L.add("chimney", "chimney", 0.5, L.cell - 0.05, -0.5, 0, L.cell)]
    yard = [
        L.add("blade", "blade", L.cx(0), 0, L.cz(3), 0, L.cell),
        L.add("plank0", "planks-half", L.cx(2), 0, L.cz(3), 0, L.cell),
        L.add("plank1", "planks-half", L.cx(2), 0.05, L.cz(3), 0, L.cell),
        L.add("plank2", "planks-half", L.cx(2), 0.1, L.cz(3), 0, L.cell),
        L.add("cart", "cart-high", L.cx(3), 0, L.cz(3), 0, L.cell * 0.9),
    ]
    L.save([base[:2] + poles, base + walls[:8] + poles, walls + roofs[:2] + yard[:2], walls + roofs + chim + yard])


def bank_walls(floor, side, i):
    if side == "south": return "wall-door" if i in (1, 2) else "wall-window-stone"
    return "wall-window-stone" if i % 2 else "wall"


def bank():
    """A stone bank (4 x 3 cells) with pillars and steps at the door and a flat vault roof."""
    L = Layout("bank", 2, 2)
    base = L.base("base", 0, 0, 4, 4)
    poles = L.poles("pole", 0, 0, 4, 3, 1)
    walls = L.ring_walls("w", 0, 0, 4, 3, 0, bank_walls)
    roofs = L.roofs("roof", 0, 0, 4, 3, 1, piece="roof-point")
    front = [
        L.add("pillar_l", "pillar-stone", L.cx(0), 0, L.cz(3), 0, L.cell * 1.0),
        L.add("pillar_r", "pillar-stone", L.cx(3), 0, L.cz(3), 0, L.cell * 1.0),
        L.add("step_l", "stairs-stone", L.cx(1), 0, L.cz(3), -90, L.cell),
        L.add("step_r", "stairs-stone", L.cx(2), 0, L.cz(3), -90, L.cell),
        L.add("banner_l", "banner-green", L.cx(0) + 0.3, 0, L.cz(2) + 0.2, 0, L.cell),
        L.add("lantern", "lantern", L.cx(3) - 0.2, 0, L.cz(3), 0, L.cell),
    ]
    L.save([base[:2] + poles, base + walls[:8] + poles, walls + roofs[:2] + front[:2], walls + roofs + front])


def board():
    """A mission board: two wood posts, a panel, a small roof, a banner and a lantern."""
    L = Layout("board", 2, 2)
    base = L.base("base", 0, 0, 4, 4)
    posts = [L.add("post_l", "pillar-wood", -0.65, 0, 0.0, 0, 1.5), L.add("post_r", "pillar-wood", 0.65, 0, 0.0, 0, 1.5)]
    panel = [L.add("panel", "wall-wood", 0.0, 0.25, -0.6, -90, 1.2)]
    top = [L.add("roof", "roof-point", 0.0, 1.45, 0.0, 0, 1.3)]
    deco = [L.add("banner", "banner-red", 0.55, 0.0, 0.5, 0, L.cell * 1.1),
            L.add("lantern", "lantern", -0.55, 0, 0.5, 0, L.cell * 1.1),
            L.add("hedge_l", "hedge", -0.9, 0, 0.0, 90, 1.0)]
    L.save([base, base + posts, base + posts + panel, base + posts + panel + top + deco])


def market():
    """A market square: three stalls round a wheel, with a cart, a bench and lanterns."""
    L = Layout("market", 3, 3)
    base = L.base("base", 0, 0, 6, 6)
    stalls = [L.add("stall_n", "stall-red", -0.9, 0, -1.0, 0, 1.0),
              L.add("stall_e", "stall-green", 1.1, 0, -0.3, 0, 1.0),
              L.add("stall_w", "stall-red", -1.1, 0, 0.6, 0, 1.0)]
    fountain = [L.add("well", "wheel", 0.2, 0.0, 0.3, 0, 0.5)]
    props = [L.add("cart", "cart", 1.0, 0, 1.0, 20, 0.6),
             L.add("bench", "stall-bench", -0.2, 0, 1.15, 0, 0.8),
             L.add("stool", "stall-stool", -0.7, 0, 1.15, 0, 0.8),
             L.add("lantern_l", "lantern", -1.4, 0, -1.4, 0, 0.6),
             L.add("lantern_r", "lantern", 1.4, 0, -1.4, 0, 0.6),
             L.add("banner", "banner-red", 0.4, 0, -1.3, 0, 0.6)]
    L.save([base, base + props[3:5], base + stalls + fountain, base + stalls + fountain + props])


def road(id_, piece, turn=0):
    L = Layout(id_, 1, 1, ppt=1, pack="tower-defense")
    part = [L.add("tile", piece, 0, TILE_SINK["tile"], 0, turn, 1.0)]   # sunk like the ground
    L.save([part, part, part, part])


def roads():
    """Road tiles from the Tower Defense Kit: one model per way a road can join its neighbors."""
    road("road", "tile-straight")
    road("road_end", "tile-end")
    road("road_corner", "tile-corner-round")
    road("road_t", "tile-split")
    road("road_cross", "tile-crossing")


def dock():
    """A dock, 2 x 3: a boat shed on the shore row (north) and a pier over the water (south two rows).
    The pier deck sits a little above the ground on wood piles, with rails, a lantern and a cart of goods."""
    L = Layout("dock", 2, 3)
    shore = L.base("base", 0, 0, 4, 2)                                  # 2 planks on the shore tile
    deck_y = 0.12
    deck = [L.add(f"deck{k}", "planks", 0.0, deck_y, -0.25 + 0.5 * k, 0, 0.5) for k in range(4)]   # 1 tile wide
    piles = [L.add(f"pile{k}_{s}", "pillar-wood", s * 0.22, -0.4, 0.0 + 0.5 * k, 0, 0.55)
             for k in range(3) for s in (-1, 1)]
    rails = [L.add(f"rail_{s}{k}", "fence", s * 0.25 - s * FENCE_OFFSET * 0.5, deck_y, 0.0 + 1.0 * k,
                   SIDE_TURN["east" if s > 0 else "west"], 0.5) for k in range(2) for s in (-1, 1)]
    walls = L.ring_walls("w", 0, 0, 4, 2, 0, lambda f, side, i: "wall-wood-door" if side == "south" and i in (1, 2)
                         else ("wall-wood-window-small" if i % 2 else "wall-wood"))
    roofs = L.roofs("roof", 0, 0, 4, 2, 1)
    props = [L.add("lantern", "lantern", 0.3, deck_y, 1.3, 0, 0.5),
             L.add("banner", "banner-green", -0.3, deck_y, 1.3, 0, 0.5),
             L.add("cart", "cart", 0.0, deck_y + 0.03, 0.55, 0, 0.35)]
    L.save([shore + piles, shore + piles + deck + walls[:6], walls + deck + piles + roofs[:1] + rails,
            walls + roofs + deck + piles + rails + props])


# Kenney tiles are 0.2 tall (tile-dirt 0.1). They are sunk so their top is at y = 0,
# where buildings stand. Road tiles share the 0.2 base, so they sink the same.
TILE_SINK = {"tile": -0.2, "snow-tile": -0.2, "tile-dirt": -0.1}


def ground(id_, piece, texture=None):
    """A bare terrain tile, top at y = 0."""
    L = Layout(id_, 1, 1, ppt=1, pack="tower-defense", texture=texture)
    part = [L.add("tile", piece, 0, TILE_SINK[piece], 0, 0, 1.0)]
    L.save([part] * 4)


def detail(id_, pieces):
    """Props that stand on a terrain tile: (piece, x, z, turn, scale). Hidden under buildings."""
    L = Layout(id_, 1, 1, ppt=1, pack="tower-defense")
    parts = [L.add(f"d{k}", piece, x, 0, z, turn, s) for k, (piece, x, z, turn, s) in enumerate(pieces)]
    L.save([parts] * 4)


def terrain():
    """Terrain from the Tower Defense Kit: one ground tile per terrain and a few detail
    sets per terrain. The app picks a set per cell from a fixed hash, so the look is
    stable (see TerrainLook.swift). Water stays a flat color in the app."""
    ground("ground_plains", "tile")
    ground("ground_woods", "tile", texture="art/textures/woods-colormap.png")   # darker grass
    ground("ground_fields", "tile-dirt")
    ground("ground_mountains", "snow-tile")
    detail("detail_plains_1", [("detail-rocks", 0.2, -0.15, 0, 0.45)])
    detail("detail_plains_2", [("detail-tree", -0.22, 0.18, 0, 0.6)])
    detail("detail_plains_3", [("detail-dirt", 0.1, 0.1, 40, 0.5)])
    detail("detail_woods_1", [("detail-tree-large", 0.0, 0.0, 0, 1.0)])
    detail("detail_woods_2", [("detail-tree-large", -0.2, -0.15, 0, 0.8), ("detail-tree", 0.22, 0.2, 30, 0.9)])
    detail("detail_woods_3", [("detail-tree", -0.22, -0.22, 0, 0.9), ("detail-tree", 0.22, -0.2, 60, 0.8),
                              ("detail-tree-large", -0.15, 0.2, 20, 0.7), ("detail-tree", 0.25, 0.25, 0, 0.7)])
    detail("detail_woods_4", [("detail-tree-large", 0.1, -0.1, 10, 0.9), ("detail-rocks", -0.25, 0.25, 0, 0.4)])
    detail("detail_fields_1", [("detail-dirt", 0.0, 0.0, 0, 0.5)])   # rare: fields stay mostly bare
    detail("detail_mountains_1", [("snow-detail-rocks-large", 0.0, 0.0, 0, 1.0)])
    detail("detail_mountains_2", [("snow-detail-rocks", -0.1, -0.1, 0, 1.0), ("snow-detail-crystal", 0.25, 0.2, 0, 0.8)])
    detail("detail_mountains_3", [("snow-detail-crystal-large", 0.0, 0.0, 0, 0.9)])
    detail("detail_mountains_4", [("snow-detail-rocks-large", 0.05, 0.0, 120, 0.8), ("snow-detail-rocks", -0.25, 0.25, 0, 0.5)])


if __name__ == "__main__":
    for build in (house, hall, farm, mill, quarry, carpenter, bank, board, market, roads, dock, terrain):
        build()
