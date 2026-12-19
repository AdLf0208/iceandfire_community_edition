#!/usr/bin/env python3
"""Carry the fire dragon's Tabula model geometry into Rust source.

The upstream model is Tabula data (`model.json` inside a `.tbl` zip), not code:
a tree of boxes, each with a pivot (`position`), a local rotation, a box offset
and a texture offset. This tool flattens that tree into one part per box --
absolute pivot, one axis-angle rotation, box offset and size, texture offset,
mirror flag -- and writes the Rust const table the renderer draws.

Only geometry is carried; the renderer, the UV layout and the frame transform
are the port's own (`src/render.rs`, `src/runtime.rs`).

Usage (the pack jar is the evidence, no extracted copy is kept):

    python3 tools/tabula_model.py \
        --jar ../_shared/licence-cache/iceandfire-2.0-beta.17.jar \
        --model assets/iceandfire/models/tabula/firedragon/firedragon_base_male.tbl \
        > src/model_data.rs
"""

import argparse
import io
import json
import math
import sys
import zipfile

# 4x4 row-major matrices, applied to column vectors.
IDENTITY = [[1.0 if i == j else 0.0 for j in range(4)] for i in range(4)]


def matmul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def translate(x, y, z):
    m = [row[:] for row in IDENTITY]
    m[0][3], m[1][3], m[2][3] = x, y, z
    return m


def rot_x(deg):
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    m = [row[:] for row in IDENTITY]
    m[1][1], m[1][2], m[2][1], m[2][2] = c, -s, s, c
    return m


def rot_y(deg):
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    m = [row[:] for row in IDENTITY]
    m[0][0], m[0][2], m[2][0], m[2][2] = c, s, -s, c
    return m


def rot_z(deg):
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    m = [row[:] for row in IDENTITY]
    m[0][0], m[0][1], m[1][0], m[1][1] = c, -s, s, c
    return m


def rotation(x, y, z):
    """Minecraft's ModelRenderer order: pose = pose * Rz * Ry * Rx."""
    return matmul(matmul(rot_z(z), rot_y(y)), rot_x(x))


def apply(m, p):
    return [m[i][0] * p[0] + m[i][1] * p[1] + m[i][2] * p[2] + m[i][3] for i in range(3)]


def axis_angle(m):
    """A rotation matrix as (axis, degrees): the renderer's rotate_about form."""
    trace = m[0][0] + m[1][1] + m[2][2]
    angle = math.acos(max(-1.0, min(1.0, (trace - 1.0) / 2.0)))
    if angle < 1e-6:
        return [0.0, 1.0, 0.0], 0.0
    if abs(angle - math.pi) < 1e-4:
        # 180 degrees: the axis comes from the diagonal.
        axis = [math.sqrt(max(0.0, (m[i][i] + 1.0) / 2.0)) for i in range(3)]
        k = max(range(3), key=lambda i: axis[i])
        for j in range(3):
            if j != k and m[k][j] < 0:
                axis[j] = -axis[j]
        return axis, math.degrees(angle)
    axis = [(m[2][1] - m[1][2]), (m[0][2] - m[2][0]), (m[1][0] - m[0][1])]
    n = math.sqrt(sum(a * a for a in axis)) or 1.0
    return [a / n for a in axis], math.degrees(angle)


def flatten(node, parent, out):
    pos = node.get("position") or [0.0, 0.0, 0.0]
    rot = node.get("rotation") or [0.0, 0.0, 0.0]
    world = matmul(parent, matmul(translate(*pos), rotation(*rot)))
    dims = node.get("dimensions")
    if dims and not node.get("hidden") and all(d >= 0 for d in dims):
        # The part's absolute rotation is the parent's times its own, and its
        # pivot is the parent's transform of its position.
        local = rotation(*rot)
        abs_rot = [
            [sum(parent[i][k] * local[k][j] for k in range(3)) for j in range(3)]
            for i in range(3)
        ]
        pivot = apply(parent, pos)
        axis, degrees = axis_angle(abs_rot)
        uv = node.get("txOffset") or [0, 0]
        out.append({
            "name": node.get("name") or "part",
            "pivot": pivot,
            "axis": axis,
            "degrees": degrees,
            "from": node.get("offset") or [0.0, 0.0, 0.0],
            "size": [float(d) for d in dims],
            "uv": [int(uv[0]), int(uv[1])],
            "mirror": bool(node.get("txMirror")),
        })
    for child in node.get("children") or []:
        flatten(child, world, out)


def num(x):
    """A Rust f32 literal: `2` must be `2.0` for a float field."""
    s = f"{x:.6g}"
    if not any(c in s for c in ".eE"):
        s += ".0"
    return s


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jar", required=True)
    ap.add_argument("--model", required=True)
    args = ap.parse_args()
    with zipfile.ZipFile(args.jar) as jar:
        with zipfile.ZipFile(io.BytesIO(jar.read(args.model))) as tbl:
            model = json.loads(tbl.read("model.json"))
    parts = []
    flatten(model["cubes"][0], IDENTITY, parts)
    corners = [apply(translate(*p["pivot"]), list(p["from"])) for p in parts]
    sys.stderr.write(
        f"{len(parts)} parts carried from {args.model} "
        f"(texture space {model['textureWidth']}x{model['textureHeight']})\n"
    )
    print("//! The fire dragon's carried Tabula geometry, generated by")
    print("//! `tools/tabula_model.py` from the pack jar's `firedragon_base_male.tbl`.")
    print("//! Every part is one box in the model's own frame (texels, +y down, front -z),")
    print("//! with its pivot, one axis-angle rotation, box offset and size, the texture")
    print("//! offset and the mirror flag. The renderer draws them; nothing here is code.")
    print()
    print("/// One carried box of the dragon model, in model texels.")
    print("pub struct Part {")
    print("    /// The upstream part name, for the generated table's readability.")
    print("    pub name: &'static str,")
    print("    /// The box's pivot, absolute in the model frame.")
    print("    pub pivot: [f32; 3],")
    print("    /// The rotation axis and its angle in degrees, from the pivot.")
    print("    pub axis: [f32; 3],")
    print("    pub degrees: f32,")
    print("    /// The box's min corner relative to the pivot, after the rotation.")
    print("    pub from: [f32; 3],")
    print("    /// The box's size.")
    print("    pub size: [f32; 3],")
    print("    /// The texture offset in the model's 256x128 texture space.")
    print("    pub uv: [u16; 2],")
    print("    /// The upstream's mirrored UV flag (the left side of the body).")
    print("    pub mirror: bool,")
    print("}")
    print()
    print(f"/// Every box of the base model, in tree order ({len(parts)}).")
    print(f"pub const PARTS: [Part; {len(parts)}] = [")
    for p in parts:
        f = lambda v: "[" + ", ".join(num(x) for x in v) + "]"
        print("    Part {")
        print(f'        name: "{p["name"]}",')
        print(f'        pivot: {f(p["pivot"])},')
        print(f'        axis: {f(p["axis"])},')
        print(f'        degrees: {num(p["degrees"])},')
        print(f'        from: {f(p["from"])},')
        print(f'        size: {f(p["size"])},')
        print(f'        uv: [{p["uv"][0]}, {p["uv"][1]}],')
        print(f'        mirror: {"true" if p["mirror"] else "false"},')
        print("    },")
    print("];")


if __name__ == "__main__":
    main()
