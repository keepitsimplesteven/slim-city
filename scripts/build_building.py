#!/usr/bin/env python3
"""Builds a Slim City building from a layout in art/layouts/<id>.json.

A layout names parts (a Kenney piece, a turn, a scale, a position) and lists
which parts show at each of the four build stages. This script joins the pieces
into ONE merged mesh per stage and writes `<modelName>.usdz` with one child node
per stage: `stage1` .. `stage4`.

    python3 scripts/build_building.py house [--out DIR] [--usdz] [--install] [--update-data]

    --usdz         write the USDZ (and a plain OBJ beside it for inspection)
    --install      also copy the USDZ into SlimCity/SlimCity/Models/
    --update-data  write the layout's parts, stages and pieces-per-tile-side into
                   SlimCityCore/Sources/SlimCityCore/Resources/game-data.json

Why the USDZ is written here and not by scripts/obj_to_usdz.swift: SceneKit's OBJ
importer merges every object of an OBJ into one mesh, so a USDZ made that way
loses the `stageN` node names the stage renderer needs. This script writes the
USD text itself (one Xform per stage, one Mesh each, one shared material) and
packs it as an aligned, uncompressed USDZ. Check a result with `usdchecker` and
`scripts/inspect_usdz.swift`.

Kenney models are CC0 and live in the git-ignored Assets/ folder. Point
KENNEY_PACK at the folder that holds `Models/OBJ format` if it is elsewhere.
scripts/build_house.py is the older one-tile house builder and still works.
"""
import argparse
import json
import os
import shutil
import struct
import subprocess
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_house as bh  # noqa: E402  (reuses its OBJ reader and turn math)

ROOT = bh.ROOT
LAYOUTS = os.path.join(ROOT, "art", "layouts")
DATA = os.path.join(ROOT, "SlimCityCore", "Sources", "SlimCityCore", "Resources", "game-data.json")
MODELS = os.path.join(ROOT, "SlimCity", "SlimCity", "Models")


def load_layout(id_):
    with open(os.path.join(LAYOUTS, id_ + ".json")) as f:
        layout = json.load(f)
    ids = [p["id"] for p in layout["parts"]]
    assert len(ids) == len(set(ids)), "duplicate part ids"
    for n, stage in enumerate(layout["stages"], 1):
        missing = set(stage) - set(ids)
        assert not missing, f"stage {n} names unknown parts: {sorted(missing)}"
    assert len(layout["stages"]) == 4, "a layout has exactly four stages"
    return layout


PACKS = {
    # A layout names its Kenney pack with "pack". Default is Fantasy Town Kit, which bh.PIECES points at.
    "tower-defense": os.path.join(ROOT, "Assets", "kenney_tower-defense-kit", "Models", "OBJ format"),
}


def pieces_dir(layout):
    return PACKS[layout["pack"]] if "pack" in layout else bh.PIECES


def texture_path(layout):
    """The palette image: the pack's, or the layout's own "texture" (a path from the repo root)."""
    if "texture" in layout:
        return os.path.join(ROOT, layout["texture"])
    return os.path.join(pieces_dir(layout), "Textures", "colormap.png")


def parts_limit():
    with open(DATA) as f:
        return json.load(f)["art"]["partsLimit"]


def geometry(layout):
    """Per stage: (points, normals, uvs, faces). A face is a list of (point, normal, uv) indexes, 0-based
    into the stage's own lists. Pieces are turned, scaled and moved here, then merged."""
    by_id = {p["id"]: p for p in layout["parts"]}
    pieces = pieces_dir(layout)
    cache, materials = {}, {}
    stages = []
    for stage in layout["stages"]:
        pts, nrm, uvs, faces = [], [], [], []
        for name in stage:
            part = by_id[name]
            piece = part["piece"]
            if piece not in cache:
                cache[piece] = bh.load_obj(os.path.join(pieces, piece + ".obj"))
                materials.update(bh.read_materials(os.path.join(pieces, piece + ".mtl")))
            v, vt, vn, items = cache[piece]
            s, turn = part["scale"], part["turn"]
            ov, ovt, ovn = len(pts), len(uvs), len(nrm)
            for p in v:
                x, y, z = bh.turn_y(p[0] * s, p[1] * s, p[2] * s, turn)
                pts.append((x + part["x"], y + part["y"], z + part["z"]))
            uvs += [(u, w) for u, w in vt]
            nrm += [bh.turn_y(nx, ny, nz, turn) for nx, ny, nz in vn]
            for kind, data in items:
                if kind == "f":
                    faces.append([(vi - 1 + ov, (ti - 1 + ovt) if ti else -1, (ni - 1 + ovn) if ni else -1)
                                  for vi, ti, ni in data])
        stages.append((pts, nrm, uvs, faces))
    assert len(materials) == 1, f"expected one shared material, got {sorted(materials)}"
    return stages


def write_obj(layout, stages, out_dir):
    """A plain OBJ with objects stage1..stage4, for looking at in any viewer."""
    path = os.path.join(out_dir, layout["modelName"] + ".obj")
    lines = [f"# built by scripts/build_building.py from art/layouts/{layout['id']}.json"]
    ov = ovt = ovn = 0
    for n, (pts, nrm, uvs, faces) in enumerate(stages, 1):
        lines.append(f"o stage{n}")
        lines += [f"v {x:.5f} {y:.5f} {z:.5f}" for x, y, z in pts]
        lines += [f"vt {u:g} {w:g}" for u, w in uvs]
        lines += [f"vn {x:.5f} {y:.5f} {z:.5f}" for x, y, z in nrm]
        for face in faces:
            lines.append("f " + " ".join(
                f"{p + 1 + ov}/{(t + 1 + ovt) if t >= 0 else ''}/{(q + 1 + ovn) if q >= 0 else ''}" for p, t, q in face))
        ov, ovt, ovn = ov + len(pts), ovt + len(uvs), ovn + len(nrm)
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")
    return path


def usda_text(layout, stages):
    name = layout["modelName"]

    def arr(rows, fmt):
        return "[" + ", ".join(fmt % r if isinstance(r, tuple) else fmt % (r,) for r in rows) + "]"

    out = ['#usda 1.0', '(', f'    defaultPrim = "{name}"', '    metersPerUnit = 1', '    upAxis = "Y"', ')', '',
           f'def Xform "{name}"', '{']
    for n, (pts, nrm, uvs, faces) in enumerate(stages, 1):
        counts = [len(f) for f in faces]
        indices = [p for f in faces for p, _, _ in f]
        fv_normals = [nrm[q] if q >= 0 else (0, 1, 0) for f in faces for _, _, q in f]
        fv_uvs = [uvs[t] if t >= 0 else (0, 0) for f in faces for _, t, _ in f]
        out += [
            f'    def Xform "stage{n}"', '    {',
            '        def Mesh "mesh" (', '            prepend apiSchemas = ["MaterialBindingAPI"]', '        )', '        {',
            '            uniform bool doubleSided = 1',
            f'            int[] faceVertexCounts = {arr(counts, "%d")}',
            f'            int[] faceVertexIndices = {arr(indices, "%d")}',
            f'            point3f[] points = {arr(pts, "(%.5f, %.5f, %.5f)")}',
            f'            normal3f[] normals = {arr(fv_normals, "(%.4f, %.4f, %.4f)")} (interpolation = "faceVarying")',
            f'            texCoord2f[] primvars:st = {arr(fv_uvs, "(%g, %g)")} (interpolation = "faceVarying")',
            f'            rel material:binding = </{name}/Looks/Mat>',
            '        }', '    }']
    out += [
        '    def Scope "Looks"', '    {',
        '        def Material "Mat"', '        {',
        f'            token outputs:surface.connect = </{name}/Looks/Mat/Pbr.outputs:surface>',
        '            def Shader "Pbr"', '            {',
        '                uniform token info:id = "UsdPreviewSurface"',
        f'                color3f inputs:diffuseColor.connect = </{name}/Looks/Mat/Tex.outputs:rgb>',
        '                float inputs:roughness = 0.9', '                float inputs:metallic = 0',
        '                token outputs:surface', '            }',
        '            def Shader "Tex"', '            {',
        '                uniform token info:id = "UsdUVTexture"',
        '                asset inputs:file = @Textures/colormap.png@',
        f'                float2 inputs:st.connect = </{name}/Looks/Mat/St.outputs:result>',
        '                token inputs:wrapS = "clamp"', '                token inputs:wrapT = "clamp"',
        '                float3 outputs:rgb', '            }',
        '            def Shader "St"', '            {',
        '                uniform token info:id = "UsdPrimvarReader_float2"',
        '                string inputs:varname = "st"', '                float2 outputs:result', '            }',
        '        }', '    }', '}']
    return "\n".join(out) + "\n"


def pack_usdz(path, usda, texture):
    """Uncompressed zip, each file's data starting on a 64-byte boundary (the USDZ rule)."""
    # Binary USD (usdc) is several times smaller than text. Fall back to text
    # when usdcat (Xcode command line tools) is missing.
    main_name, main_data = "model.usda", usda.encode()
    if shutil.which("usdcat"):
        tmp = path + ".tmp.usda"
        with open(tmp, "w") as f:
            f.write(usda)
        subprocess.run(["usdcat", tmp, "-o", path + ".tmp.usdc"], check=True)
        main_name, main_data = "model.usdc", open(path + ".tmp.usdc", "rb").read()
        os.remove(tmp)
        os.remove(path + ".tmp.usdc")
    with zipfile.ZipFile(path, "w", zipfile.ZIP_STORED) as z:
        for name, data in ((main_name, main_data), ("Textures/colormap.png", open(texture, "rb").read())):
            base = z.fp.tell() + 30 + len(name.encode())
            need = (-base) % 64
            if 0 < need < 4:
                need += 64
            extra = struct.pack("<HH", 0x1986, need - 4) + b"\0" * (need - 4) if need else b""
            info = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            info.extra = extra
            info.compress_type = zipfile.ZIP_STORED
            z.writestr(info, data)


def update_data(layout):
    with open(DATA) as f:
        data = json.load(f)
    row = next((b for b in data["buildings"] if b["id"] == layout["id"]), None)
    assert row, f"{layout['id']} is not in game-data.json"
    row["art"] = {
        "piecesPerTileSide": layout["piecesPerTileSide"],
        "parts": [p["id"] for p in layout["parts"]],
        "stages": layout["stages"],
    }
    with open(DATA, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("id")
    ap.add_argument("--out", default=None)
    ap.add_argument("--usdz", action="store_true")
    ap.add_argument("--install", action="store_true")
    ap.add_argument("--update-data", action="store_true")
    a = ap.parse_args()

    layout = load_layout(a.id)
    limit = parts_limit()
    biggest = max(len(s) for s in layout["stages"])
    if biggest > limit:
        sys.exit(f"{a.id}: a stage lists {biggest} parts, over the parts limit of {limit} in game-data.json")
    stages = geometry(layout)
    faces = [len(s[3]) for s in stages]
    print(f"{a.id}: {len(layout['parts'])} parts, stage parts {[len(s) for s in layout['stages']]}, "
          f"faces per stage {faces}, {layout['piecesPerTileSide']} pieces per tile side")
    out = a.out or os.path.join(ROOT, ".build-sim", "art", a.id)
    os.makedirs(out, exist_ok=True)
    if a.usdz or a.install:
        write_obj(layout, stages, out)
        usdz = os.path.join(out, layout["modelName"] + ".usdz")
        pack_usdz(usdz, usda_text(layout, stages), texture_path(layout))
        print("wrote", usdz)
        if a.install:
            os.makedirs(MODELS, exist_ok=True)
            shutil.copy(usdz, os.path.join(MODELS, layout["modelName"] + ".usdz"))
            print("installed", os.path.join(MODELS, layout["modelName"] + ".usdz"))
    if a.update_data:
        update_data(layout)
        print("updated game-data.json")


if __name__ == "__main__":
    main()
