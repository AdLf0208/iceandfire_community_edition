#!/usr/bin/env python3
"""Count the dragon's red pixels in a `horizon-ctl screenshot` PNG.

The model assertion is a parsed pixel count, not a glance: the fire dragon's
carried skin is red, so a frame with the dragon centred in view has many
pixels whose red clearly leads green and blue, and the frame taken just
before the summon has none added. Only the middle of the frame is counted:
the chat (left, below the horizon), the hotbar and the first-person hand sit
at the edges and change between frames for reasons of their own.

Usage:
    shot_stats.py count FILE [--window X0,Y0,X1,Y1]
    shot_stats.py compare BEFORE AFTER [--min N] [--min-red N] [--min-delta N] [--wide]
                     [--invert] [--window X0,Y0,X1,Y1]

`compare` prints both counts, the delta, how many pixels changed at all, how
many changed pixels are red in the after frame and the changed box; it exits 0
when at least `--min` pixels changed, at least `--min-red` of them red, and
(with `--wide`) the changed box is wider than tall. A pixel counts as changed
only when its largest channel difference is at least `--min-delta` (default 0:
any difference): a scrolling sky or a dither changes every pixel by one or two
levels, which is not a drawn feature. `--invert` is the deliberate wrong
expectation of a SELFTEST run (it exits 1 when the assertion does hold, so a
scenario that cannot fail is visible).

Pure Python: a PNG (8-bit, non-interlaced, colour types 0/2/4/6) decoded with
zlib, no image library.
"""

import argparse
import json
import struct
import sys
import zlib

# A pixel is the dragon's when red clearly leads the other channels.
RED_LEAD = 30
RED_MIN = 60


def read_png(path):
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit(f"{path}: not a PNG")
    pos = 8
    idat = b""
    w = h = None
    while pos < len(data):
        (length,) = struct.unpack(">I", data[pos : pos + 4])
        kind = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            w, h, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", chunk)
            if depth != 8 or interlace != 0 or colour not in (0, 2, 4, 6):
                raise SystemExit(
                    f"{path}: unsupported PNG (depth {depth}, colour {colour}, interlace {interlace})"
                )
            bpp = {0: 1, 2: 3, 4: 2, 6: 4}[colour]
        elif kind == b"IDAT":
            idat += chunk
        elif kind == b"IEND":
            break
    raw = zlib.decompress(idat)
    stride = w * bpp
    rows = []
    prev = bytearray(stride)
    p = 0
    for _ in range(h):
        f = raw[p]
        p += 1
        line = bytearray(raw[p : p + stride])
        p += stride
        if f == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 255
        elif f == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif f == 3:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + (a + prev[i]) // 2) & 255
        elif f == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                pp = a + b - c
                pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 255
        rows.append(bytes(line))
        prev = line
    return w, h, bpp, rows


def is_red(pixel):
    r, g, b = pixel
    return r >= RED_MIN and r >= g + RED_LEAD and r >= b + RED_LEAD


def window_of(size, window):
    """The counted rectangle: an explicit one, or the middle of the frame."""
    w, h = size
    if window:
        return window
    return (w // 4, h * 15 // 100, w * 3 // 4, h * 65 // 100)


def rgb_at(rows, bpp, x, y):
    row = rows[y]
    i = x * bpp
    if bpp >= 3:
        return (row[i], row[i + 1], row[i + 2])
    return (row[i],) * 3


def frame_stats(path, window=None):
    w, h, bpp, rows = read_png(path)
    x0, y0, x1, y1 = window_of((w, h), window)
    red = 0
    for y in range(y0, y1):
        for x in range(x0, x1):
            if is_red(rgb_at(rows, bpp, x, y)):
                red += 1
    return {"file": path, "size": [w, h], "window": [x0, y0, x1, y1], "red": red,
            "pixels": max(0, x1 - x0) * max(0, y1 - y0)}


def compare(before_path, after_path, window, min_delta=0):
    before = frame_stats(before_path, window)
    after = frame_stats(after_path, window)
    w, h, bpp, ra = read_png(before_path)
    _, _, _, rb = read_png(after_path)
    x0, y0, x1, y1 = after["window"]
    changed = red_changed = 0
    (bx0, by0, bx1, by1) = (x1, y1, x0, y0)
    for y in range(y0, y1):
        for x in range(x0, x1):
            a = rgb_at(ra, bpp, x, y)
            b = rgb_at(rb, bpp, x, y)
            if a != b and max(abs(a[i] - b[i]) for i in range(3)) >= min_delta:
                changed += 1
                bx0, by0 = min(bx0, x), min(by0, y)
                bx1, by1 = max(bx1, x), max(by1, y)
                if is_red(b):
                    red_changed += 1
    return {"before": before, "after": after, "delta": after["red"] - before["red"],
            "changed": changed, "red_changed": red_changed,
            "changed_box": [bx0, by0, bx1 + 1, by1 + 1] if changed else [0, 0, 0, 0]}


def selftest():
    def png(rgb, w, h):
        raw = b"".join(b"\x00" + bytes(rgb) * w for _ in range(h))

        def chunk(kind, body):
            return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

        return (
            b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw))
            + chunk(b"IEND", b"")
        )

    import tempfile

    with tempfile.TemporaryDirectory() as tmp:
        red = f"{tmp}/red.png"
        blue = f"{tmp}/blue.png"
        open(red, "wb").write(png((200, 20, 20), 40, 40))
        open(blue, "wb").write(png((20, 20, 200), 40, 40))
        window = (0, 0, 40, 40)
        r, b = frame_stats(red, window), frame_stats(blue, window)
        pair = compare(blue, red, window)
    assert r["red"] == 40 * 40, r
    assert b["red"] == 0, b
    assert pair["delta"] == 40 * 40 and pair["red_changed"] == 40 * 40, pair
    print("selftest: a red frame counts every pixel, a blue frame none, the delta is the difference")


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("count")
    c.add_argument("file")
    c.add_argument("--window")
    cmp_ = sub.add_parser("compare")
    cmp_.add_argument("before")
    cmp_.add_argument("after")
    cmp_.add_argument("--min", type=int, default=150, help="the least changed pixels")
    cmp_.add_argument("--min-red", type=int, default=20, help="the least changed pixels that are red")
    cmp_.add_argument("--min-delta", type=int, default=0,
                      help="a pixel counts only when its largest channel difference is at least this")
    cmp_.add_argument("--wide", action="store_true", help="require the changed box to be wider than tall")
    cmp_.add_argument("--invert", action="store_true")
    cmp_.add_argument("--window")
    sub.add_parser("selftest")
    args = ap.parse_args()
    window = None
    if getattr(args, "window", None):
        window = tuple(int(v) for v in args.window.split(","))
        assert len(window) == 4, "--window takes X0,Y0,X1,Y1"
    if args.cmd == "selftest":
        selftest()
        return 0
    if args.cmd == "count":
        print(json.dumps(frame_stats(args.file, window)))
        return 0
    result = compare(args.before, args.after, window, args.min_delta)
    bw = result["changed_box"][2] - result["changed_box"][0]
    bh = result["changed_box"][3] - result["changed_box"][1]
    result.update({"min": args.min, "min_red": args.min_red, "min_delta": args.min_delta,
                   "wide": args.wide})
    print(json.dumps(result))
    reached = result["changed"] >= args.min and result["red_changed"] >= args.min_red
    if args.wide and not bw > bh:
        reached = False
    named = (
        f"changed {result['changed']} (>= {args.min}), red_changed {result['red_changed']} "
        f"(>= {args.min_red}), changed box {bw}x{bh}"
        + (f", min delta {args.min_delta}" if args.min_delta else "")
        + (" (wider than tall required)" if args.wide else "")
    )
    if args.invert:
        if reached:
            print(
                f"FAIL: SELFTEST: {named}: the assertion CAN fail, as required",
                file=sys.stderr,
            )
            return 1
        print(f"PASS: SELFTEST: {named}", file=sys.stderr)
        return 0
    if not reached:
        print(f"FAIL: the dragon's frame did not draw: {named}", file=sys.stderr)
        return 1
    print(f"PASS: the dragon's frame drew: {named}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
