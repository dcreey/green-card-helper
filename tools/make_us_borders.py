#!/usr/bin/env python3
"""Makes GreenCardCore/Sources/GreenCardCore/USBorderData.swift: the US land and lake borders with Canada and Mexico,
from Natural Earth 1:10m Admin 0 - Countries (public domain, https://www.naturalearthdata.com/about/terms-of-use/).

Run it from anywhere with plain Python 3 (no packages): `python3 -I tools/make_us_borders.py`. It downloads one pinned file
(a fixed commit of the Natural Earth repository, release v5.1.2) into a new temporary folder, refuses it unless its SHA-256
matches the one below, and writes the Swift file. `--input FILE` uses a copy already on disk (still checked). The app never
downloads anything: only the generated Swift file is committed. See DECISIONS.md #30.

What it does:
1. Takes the edges the United States polygon shares with Canada and with Mexico (identical vertices in both countries).
   Natural Earth's country polygons include the Great Lakes and border rivers, so these runs follow the boundary through them.
   Coasts and sea boundaries aren't shared edges: the app keeps its own offshore outline for those (USGeography.swift).
2. Moves the vertices that lie on straight treaty lines onto those lines (Natural Earth draws them up to about 0.8 km off):
   the 49th parallel, the 141st meridian, and the Mexico land boundary lines of 1848 and 1853. River and lake sections are
   left as Natural Earth draws them (about 1 km accuracy at 1:10m), which is what the app's 1.5 km margin allows for.
3. Drops vertices that change the line by less than 50 m (Douglas-Peucker) and rounds to 4 decimals (about 11 m).
"""
import argparse
import hashlib
import json
import math
import os
import sys
import tempfile
import urllib.request

# Natural Earth vector, tag v5.1.2 = commit f1890d9f152c896d250a77557a5751a93d494776 (pinned by commit, not tag).
COMMIT = "f1890d9f152c896d250a77557a5751a93d494776"
URL = f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector/{COMMIT}/geojson/ne_10m_admin_0_countries.geojson"
SHA256 = "239eec57ac17f100a11e2536cffc56752c318b50ae765b0918ff7aab4ce8f255"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "GreenCardCore", "Sources", "GreenCardCore", "USBorderData.swift")

TOLERANCE_KM = 0.05
SNAP_KM = 2.0  # only vertices this close to a treaty line are moved onto it

# Straight treaty lines, (lat, lon) end points. The Mexico points are the boundary's corners (Treaty of Guadalupe Hidalgo,
# 1848, and the Gadsden Purchase, 1853), the same values the hand-typed outline used.
LINES = [
    ((49.0, -123.33), (49.0, -95.153)),               # 49th parallel, Boundary Bay to Lake of the Woods
    ((69.7, -141.0), (60.3, -141.0)),                  # 141st meridian (Alaska-Yukon)
    ((31.7837, -106.5284), (31.7837, -108.2084)),      # 31°47′ line west of El Paso
    ((31.7837, -108.2084), (31.3322, -108.2084)),      # meridian south to 31°20′
    ((31.3322, -108.2084), (31.3322, -111.0749)),      # 31°20′ line
    ((31.3322, -111.0749), (32.4943, -114.8131)),      # to the Colorado River
    ((32.7186, -114.7195), (32.5343, -117.1241)),      # 1848 line, Colorado-Gila junction to the Pacific
]


def fetch(path):
    if path is None:
        tmp = tempfile.mkdtemp(prefix="natural-earth-")
        path = os.path.join(tmp, "ne_10m_admin_0_countries.geojson")
        print(f"Downloading {URL}", file=sys.stderr)
        urllib.request.urlretrieve(URL, path)
    digest = hashlib.sha256(open(path, "rb").read()).hexdigest()
    if digest != SHA256:
        sys.exit(f"SHA-256 mismatch for {path}: got {digest}, expected {SHA256}")
    return json.load(open(path, encoding="utf-8"))


def rings(feature):
    g = feature["geometry"]
    polys = g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
    return [r for p in polys for r in p]


def key(p):
    return (round(p[0], 7), round(p[1], 7))


def shared_runs(us_rings, other_rings):
    """Runs of consecutive US vertices (in the US ring's order) that are also vertices of the other country, as (lat, lon)."""
    other = {key(p) for r in other_rings for p in r}
    out = []
    for r in us_rings:
        pts = r[:-1]
        n = len(pts)
        shared = [key(p) in other for p in pts]
        if all(shared) or sum(shared) < 2:
            continue
        start = shared.index(False)
        cur = []
        for k in range(n):
            j = (start + 1 + k) % n
            if shared[j]:
                cur.append((pts[j][1], pts[j][0]))
            else:
                if len(cur) >= 2:
                    out.append(cur)
                cur = []
        if len(cur) >= 2:
            out.append(cur)
    return out


def local_km(lat0):
    return 111.2 * math.cos(math.radians(lat0)), 111.2


def snap(p, report):
    """(new point, index of the treaty line it was moved onto or None)."""
    lat, lon = p
    kx, ky = local_km(lat)
    for i, ((alat, alon), (blat, blon)) in enumerate(LINES):
        ax, ay = (alon - lon) * kx, (alat - lat) * ky
        bx, by = (blon - lon) * kx, (blat - lat) * ky
        dx, dy = bx - ax, by - ay
        t = -(ax * dx + ay * dy) / (dx * dx + dy * dy)
        if 0 <= t <= 1:
            px, py = ax + t * dx, ay + t * dy
            d = math.hypot(px, py)
            if d < SNAP_KM:
                report[i] = max(report.get(i, 0), d)
                return (lat + py / ky, lon + px / kx), i
    return p, None


def snap_run(run, report):
    """Snaps a run and puts back the treaty corners Natural Earth cuts (where the line changes, at a shared end point)."""
    out, prev = [], None
    for p in run:
        q, line = snap(p, report)
        if prev is not None and line is not None and line != prev:
            corner = set(LINES[prev]) & set(LINES[line])
            if corner:
                c = corner.pop()
                if out[-1] != c:
                    out.append(c)
        out.append(q)
        prev = line if line is not None else prev
    return out


def seg_dist_km(p, a, b):
    kx, ky = local_km(p[0])
    ax, ay = (a[1] - p[1]) * kx, (a[0] - p[0]) * ky
    bx, by = (b[1] - p[1]) * kx, (b[0] - p[0]) * ky
    dx, dy = bx - ax, by - ay
    l2 = dx * dx + dy * dy
    t = 0 if l2 == 0 else max(0, min(1, -(ax * dx + ay * dy) / l2))
    return math.hypot(ax + t * dx, ay + t * dy)


def simplify(pts, tol):
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        i, j = stack.pop()
        best, idx = 0, None
        for k in range(i + 1, j):
            d = seg_dist_km(pts[k], pts[i], pts[j])
            if d > best:
                best, idx = d, k
        if idx is not None and best > tol:
            keep[idx] = True
            stack += [(i, idx), (idx, j)]
    return [p for p, k in zip(pts, keep) if k]


def swift_array(name, doc, pts):
    lines = [f"    /// {doc}", f"    static let {name}: [Double] = ["]
    flat = [f"{v:.4f}" for p in pts for v in p]
    for i in range(0, len(flat), 12):
        lines.append("        " + ", ".join(flat[i:i + 12]) + ",")
    lines[-1] = lines[-1].rstrip(",")
    lines.append("    ]")
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", help="a copy of ne_10m_admin_0_countries.geojson already on disk")
    args = ap.parse_args()
    data = fetch(args.input)
    by = {f["properties"]["ADM0_A3"]: f for f in data["features"]}
    us = rings(by["USA"])

    canada = shared_runs(us, rings(by["CAN"]))
    mexico = shared_runs(us, rings(by["MEX"]))
    # Expected: lower 48 (Blaine to the St. Croix), Alaska (Beaufort Sea to
    # Portland Canal), a 2-vertex piece at Point Roberts (covered by the 49th parallel in the app's outline), and Mexico.
    lower48 = max((r for r in canada if r[0][1] > -125 and r[0][0] < 50), key=len)
    alaska = max((r for r in canada if r[0][0] > 60), key=len)
    mex = max(mexico, key=len)
    if not (abs(lower48[0][0] - 49) < 0.05 and lower48[-1][1] > -68):
        sys.exit("unexpected US-Canada run (lower 48)")
    if not (abs(alaska[0][1] + 141) < 0.05 and alaska[-1][0] < 56.5):
        sys.exit("unexpected US-Canada run (Alaska)")
    if not (mex[0][1] > -97.5 and mex[-1][1] < -117):
        sys.exit("unexpected US-Mexico run")

    report = {}
    out = {}
    for name, run in (("canadaLower48", lower48), ("canadaAlaska", alaska), ("mexico", mex)):
        snapped = snap_run(run, report)
        out[name] = simplify(snapped, TOLERANCE_KM)
        print(f"{name}: {len(run)} vertices, {len(out[name])} after simplifying", file=sys.stderr)
    for i, d in sorted(report.items()):
        print(f"  treaty line {i}: moved up to {d:.2f} km", file=sys.stderr)

    swift = "\n".join([
        "// Generated by tools/make_us_borders.py. Don't edit: change the script and run it again.",
        "// Source: Natural Earth 1:10m Admin 0 - Countries, v5.1.2 (commit " + COMMIT[:12] + "), public domain.",
        "// Edges the US shares with Canada and Mexico, with the straight treaty lines snapped onto them; latitude, longitude pairs.",
        "",
        "enum USBorderData {",
        swift_array("canadaLower48", "US–Canada, from Boundary Bay (49°N, east of Point Roberts) east to the St. Croix River above Calais.", out["canadaLower48"]),
        swift_array("canadaAlaska", "Alaska–Canada, from the Beaufort Sea down the 141st meridian and the panhandle to the head of Portland Canal.", out["canadaAlaska"]),
        swift_array("mexico", "US–Mexico, from the mouth of the Rio Grande west to the Pacific.", out["mexico"]),
        "}",
        "",
    ])
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(swift)
    print(f"Wrote {os.path.normpath(OUT)}", file=sys.stderr)


if __name__ == "__main__":
    main()
