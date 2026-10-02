"""Read-only geometry audit of a live EasyEDA snapshot; never draws tracks.

Refresh live_route_snapshot.json from PCB_PrimitiveLine/Pad/Via before each run.
Native EasyEDA DRC remains authoritative for connectivity and manufacturing rules.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SNAPSHOT = ROOT / "live_route_snapshot.json"
CONTRACT = ROOT.parent / "cad" / "layout_contract.json"
MM_TO_MIL = 1000 / 25.4
EPS = 0.02  # native endpoints are not always rounded identically
MIN_COPPER_GAP = 0.2 * MM_TO_MIL
MOUNT_HEAD_RADIUS = 3 * MM_TO_MIL  # provisional Ø6 mm screw-head/washer envelope


def dist_point_segment(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    length2 = dx * dx + dy * dy
    t = 0 if length2 == 0 else max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / length2))
    return math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dy))


def cross(a, b, c):
    return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])


def intersects(a, b, c, d):
    if max(min(a[0], b[0]), min(c[0], d[0])) > min(max(a[0], b[0]), max(c[0], d[0])) + EPS:
        return False
    if max(min(a[1], b[1]), min(c[1], d[1])) > min(max(a[1], b[1]), max(c[1], d[1])) + EPS:
        return False
    return cross(a, b, c) * cross(a, b, d) <= EPS and cross(c, d, a) * cross(c, d, b) <= EPS


def dist_segments(a, b, c, d):
    if intersects(a, b, c, d):
        return 0
    return min(dist_point_segment(a, c, d), dist_point_segment(b, c, d),
               dist_point_segment(c, a, b), dist_point_segment(d, a, b))


def endpoints(track):
    return (track["startX"], track["startY"]), (track["endX"], track["endY"])


def main():
    source = Path(sys.argv[1]) if len(sys.argv) > 1 else SNAPSHOT
    board = json.loads(source.read_text(encoding="utf-8"))
    contract = json.loads(CONTRACT.read_text(encoding="utf-8"))
    tracks = [t for t in board["tracks"] if t["layer"] in (1, 2)]
    pads = [p for p in board["pads"] if p["net"] and p["metallization"]]
    issues = []
    warnings = []
    width_mm, height_mm, _ = contract["board_mm"]
    if abs(board["board"]["widthMil"] / MM_TO_MIL - width_mm) > 0.02 or abs(board["board"]["heightMil"] / MM_TO_MIL - height_mm) > 0.02:
        issues.append("Board outline differs from SolidWorks contract")
    if width_mm > 100 or height_mm > 100:
        issues.append("Board exceeds 100 × 100 mm")
    holes = [(board["board"]["left"] + x * MM_TO_MIL, board["board"]["top"] + y * MM_TO_MIL)
             for x, y in contract["board_mount_holes_local_mm"]]
    live_holes = [p for p in board["pads"] if not p["metallization"] and p.get("hole")]
    if len(live_holes) != len(holes):
        issues.append(f"Expected {len(holes)} NPTH mounting holes; live PCB has {len(live_holes)}")
    for i, wanted in enumerate(holes):
        matches = [p for p in live_holes if math.hypot(p["x"] - wanted[0], p["y"] - wanted[1]) < 0.02]
        if len(matches) != 1 or abs(float(matches[0]["hole"][1]) / MM_TO_MIL - 3.2) > 0.02:
            issues.append(f"Mount hole {i + 1} does not match SolidWorks Ø3.2 mm contract")
    for t in tracks:
        a, b = endpoints(t)
        dx, dy = abs(a[0] - b[0]), abs(a[1] - b[1])
        if t["width"] < 12 - EPS:
            issues.append(f"{t['primitiveId']}: copper width {t['width']} mil below 12 mil")
        if t["net"] in ("3V3", "GND") and t["width"] < 20 - EPS:
            issues.append(f"{t['primitiveId']}: power width below 20 mil")
        if dx > EPS and dy > EPS and abs(dx - dy) > 0.15:
            issues.append(f"{t['primitiveId']}: non-45-degree diagonal ({dx:.2f}, {dy:.2f}) mil")
        if dx < EPS and dy < EPS:
            issues.append(f"{t['primitiveId']}: zero-length copper")
        for i, hole in enumerate(holes):
            gap = dist_point_segment(hole, a, b) - t["width"] / 2 - MOUNT_HEAD_RADIUS
            if gap < MIN_COPPER_GAP - EPS:
                issues.append(f"{t['primitiveId']}: mount hole {i + 1} screw-head gap {gap / MM_TO_MIL:.2f} mm")
    for i, t in enumerate(tracks):
        a, b = endpoints(t)
        for u in tracks[i + 1:]:
            if t["layer"] != u["layer"] or t["net"] == u["net"]:
                continue
            c, d = endpoints(u)
            gap = dist_segments(a, b, c, d) - (t["width"] + u["width"]) / 2
            if gap < MIN_COPPER_GAP - EPS:
                issues.append(f"{t['primitiveId']} / {u['primitiveId']}: different-net track gap {gap:.2f} mil")
    for t in tracks:
        a, b = endpoints(t)
        for p in pads:
            if t["net"] == p["net"]:
                continue
            shape = p["shape"]
            if not isinstance(shape, list) or len(shape) < 3:
                continue
            # Conservative circumscribed circle; native DRC resolves actual pad shape.
            radius = math.hypot(float(shape[1]), float(shape[2])) / 2
            gap = dist_point_segment((p["x"], p["y"]), a, b) - radius - t["width"] / 2
            if gap < MIN_COPPER_GAP - EPS:
                warnings.append(f"{t['primitiveId']} / pad {p['primitiveId']}: conservative pad gap {gap:.2f} mil; check native DRC")
    for via in board["vias"]:
        centre = (via["x"], via["y"])
        radius = via["diameter"] / 2
        for t in tracks:
            if via["net"] == t["net"]:
                continue
            gap = dist_point_segment(centre, *endpoints(t)) - radius - t["width"] / 2
            if gap < MIN_COPPER_GAP - EPS:
                issues.append(f"via {via['primitiveId']} / track {t['primitiveId']}: different-net gap {gap:.2f} mil")
        for p in pads:
            if via["net"] == p["net"]:
                continue
            shape = p["shape"]
            if isinstance(shape, list) and len(shape) >= 3:
                pad_radius = math.hypot(float(shape[1]), float(shape[2])) / 2
                gap = math.hypot(centre[0] - p["x"], centre[1] - p["y"]) - radius - pad_radius
                if gap < MIN_COPPER_GAP - EPS:
                    warnings.append(f"via {via['primitiveId']} / pad {p['primitiveId']}: conservative gap {gap:.2f} mil")
        for i, hole in enumerate(holes):
            gap = math.hypot(centre[0] - hole[0], centre[1] - hole[1]) - radius - MOUNT_HEAD_RADIUS
            if gap < MIN_COPPER_GAP - EPS:
                issues.append(f"via {via['primitiveId']}: mount hole {i + 1} screw-head gap {gap / MM_TO_MIL:.2f} mm")
    for i, via in enumerate(board["vias"]):
        for other in board["vias"][i + 1:]:
            if via["net"] == other["net"]:
                continue
            gap = math.hypot(via["x"] - other["x"], via["y"] - other["y"]) - (via["diameter"] + other["diameter"]) / 2
            if gap < MIN_COPPER_GAP - EPS:
                issues.append(f"vias {via['primitiveId']} / {other['primitiveId']}: different-net gap {gap:.2f} mil")
    # Connected perpendicular axis-aligned segments are visually abrupt; inspect them.
    for i, t in enumerate(tracks):
        a, b = endpoints(t)
        for u in tracks[i + 1:]:
            if t["net"] != u["net"] or t["layer"] != u["layer"]:
                continue
            c, d = endpoints(u)
            joined = next((x for x in (a, b) for y in (c, d) if math.hypot(x[0] - y[0], x[1] - y[1]) < EPS), None)
            if joined is None:
                continue
            degree = sum(math.hypot(joined[0] - q[0], joined[1] - q[1]) < EPS
                         for z in tracks if z["net"] == t["net"] and z["layer"] == t["layer"]
                         for q in endpoints(z))
            if degree != 2:  # a T-branch is an intentional junction, not a corner
                continue
            if any(p["net"] == t["net"] and math.hypot(joined[0] - p["x"], joined[1] - p["y"]) < EPS for p in pads):
                continue  # the pad centre is an electrical anchor, not a free copper corner
            vx, vy = b[0] - a[0], b[1] - a[1]
            wx, wy = d[0] - c[0], d[1] - c[1]
            if abs(vx * wx + vy * wy) < EPS and min(math.hypot(vx, vy), math.hypot(wx, wy)) > 20:
                warnings.append(f"{t['net']}: 90-degree copper corner at joined segments {t['primitiveId']} / {u['primitiveId']}")
    print(f"Board {width_mm:g} × {height_mm:g} mm; {len(tracks)} copper segments, {len(pads)} connected pads, {len(board['vias'])} vias")
    print(f"Geometry errors: {len(issues)}; conservative/manual warnings: {len(warnings)}")
    for s in issues:
        print("ERROR", s)
    for s in warnings:
        print("REVIEW", s)
    return 1 if issues else 0


if __name__ == "__main__":
    raise SystemExit(main())
