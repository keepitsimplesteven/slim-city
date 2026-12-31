#!/usr/bin/env python3
"""Writes art/textures/woods-colormap.png: the Tower Defense Kit palette with its grass
greens a little darker, so ground under woods reads apart from plains. Needs Pillow.

    python3 scripts/make_woods_texture.py
"""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_building as bb  # noqa: E402

DARKEN = 0.78
TOLERANCE = 30
GRASS_SPOTS = [(304, 268), (304, 371)]   # the tile's top and side greens (read from the tile's UVs)


def fill(img, start, factor):
    """Darkens the patch of near-same color around `start` (palette cells can be gradients)."""
    px = img.load()
    want = px[start]
    near = lambda c: sum(abs(c[i] - want[i]) for i in range(3)) <= TOLERANCE
    seen, stack = {start}, [start]
    while stack:
        x, y = stack.pop()
        r, g, b, a = px[x, y]
        px[x, y] = (int(r * factor), int(g * factor), int(b * factor), a)
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < img.width and 0 <= ny < img.height and (nx, ny) not in seen and near(px[nx, ny]):
                seen.add((nx, ny))
                stack.append((nx, ny))
    return len(seen)


if __name__ == "__main__":
    src = os.path.join(bb.PACKS["tower-defense"], "Textures", "colormap.png")
    img = Image.open(src).convert("RGBA")
    for spot in GRASS_SPOTS:
        print("darkened", fill(img, spot, DARKEN), "pixels from", spot)
    out = os.path.join(bb.ROOT, "art", "textures", "woods-colormap.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img.save(out)
    print("wrote", out)
