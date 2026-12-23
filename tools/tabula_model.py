#!/usr/bin/env python3
"""Carry this port's dragon Tabula geometry into Rust source.

The upstream models are Tabula data (`model.json` inside a `.tbl` zip), not code:
a tree of boxes, each with a pivot (`position`), a local rotation, a box offset
and a texture offset. This tool flattens that tree into one part per box --
absolute pivot, one axis-angle rotation, box offset and size, texture offset,
mirror flag -- and writes the Rust const tables the renderers draw.

Only geometry is carried; the renderers, the UV layout and the frame transform
are the port's own (`src/render.rs`, `src/runtime.rs`).

Usage (the pack jar is the evidence, no extracted copy is kept):

    python3 tools/tabula_model.py \
        --jar ../_shared/licence-cache/iceandfire-2.0-beta.17.jar \
        --model PARTS=assets/iceandfire/models/tabula/firedragon/firedragon_base_male.tbl \
        --model ICE_PARTS=assets/iceandfire/models/tabula/icedragon/icedragon_base_male.tbl \
        --check src/model_data.rs

`--check` compares the generated text with the file instead of printing it and
exits 1 when they differ (so a carried model cannot drift from the jar).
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


def parts_of(jar, path):
    with zipfile.ZipFile(jar) as archive:
        with zipfile.ZipFile(io.BytesIO(archive.read(path))) as tbl:
            model = json.loads(tbl.read("model.json"))
    parts = []
    flatten(model["cubes"][0], IDENTITY, parts)
    sys.stderr.write(
        f"{len(parts)} parts carried from {path} "
        f"(texture space {model['textureWidth']}x{model['textureHeight']})\n"
    )
    return parts


def generate(jar, models):
    lines = [
        "//! This port's carried Tabula dragon geometry, generated by",
        "//! `tools/tabula_model.py` from the pack jar's base model files.",
        "//! Every part is one box in the model's own frame (texels, +y down, front -z),",
        "//! with its pivot, one axis-angle rotation, box offset and size, the texture",
        "//! offset and the mirror flag. The renderers draw them; nothing here is code.",
        "",
        "/// One carried box of a dragon model, in model texels.",
        "pub struct Part {",
        "    /// The upstream part name, for the generated table's readability.",
        "    pub name: &'static str,",
        "    /// The box's pivot, absolute in the model frame.",
        "    pub pivot: [f32; 3],",
        "    /// The rotation axis and its angle in degrees, from the pivot.",
        "    pub axis: [f32; 3],",
        "    pub degrees: f32,",
        "    /// The box's min corner relative to the pivot, after the rotation.",
        "    pub from: [f32; 3],",
        "    /// The box's size.",
        "    pub size: [f32; 3],",
        "    /// The texture offset in the model's declared texture space.",
        "    pub uv: [u16; 2],",
        "    /// The upstream's mirrored UV flag (the left side of the body).",
        "    pub mirror: bool,",
        "}",
    ]
    for name, path in models:
        parts = parts_of(jar, path)
        lines += [
            "",
            f"/// Every box of `{path.rsplit('/', 1)[-1]}`, in tree order ({len(parts)}).",
            f"pub const {name}: [Part; {len(parts)}] = [",
        ]
        for p in parts:
            f = lambda v: "[" + ", ".join(num(x) for x in v) + "]"
            lines += [
                "    Part {",
                f'        name: "{p["name"]}",',
                f'        pivot: {f(p["pivot"])},',
                f'        axis: {f(p["axis"])},',
                f'        degrees: {num(p["degrees"])},',
                f'        from: {f(p["from"])},',
                f'        size: {f(p["size"])},',
                f'        uv: [{p["uv"][0]}, {p["uv"][1]}],',
                f'        mirror: {"true" if p["mirror"] else "false"},',
                "    },",
            ]
        lines.append("];")
    return "\n".join(lines) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jar", required=True)
    ap.add_argument("--model", action="append", required=True, metavar="CONST=PATH",
                    help="one model: the Rust const name and the .tbl path inside the jar")
    ap.add_argument("--check", metavar="FILE",
                    help="compare with FILE instead of printing; exit 1 on a difference")
    args = ap.parse_args()
    models = []
    for spec in args.model:
        name, _, path = spec.partition("=")
        if not name or not path:
            ap.error(f"--model wants CONST=PATH, got {spec!r}")
        models.append((name, path))
    text = generate(args.jar, models)
    if args.check:
        with open(args.check, encoding="utf-8") as f:
            carried = f.read()
        if carried != text:
            sys.stderr.write(
                f"{args.check} differs from the jar's carried geometry; "
                "regenerate it with this tool\n"
            )
            return 1
        sys.stderr.write(f"{args.check} matches the jar's carried geometry\n")
        return 0
    sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
