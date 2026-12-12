#!/usr/bin/env python3
"""Frame each hole's camera so the shot line's points clear Hole play's controls (16-hole-map HM-CAM-02, #186).

For every hole it takes the camera in `tools/course-cameras.json` and the hole's tee boxes, approach shots and
pin (green center) from `MaynardGolf/MaynardGC.json`, and finds the smallest change to the camera (a shift; only
when no shift fits, also a small turn and zoom) after which, on every supported iPhone at rest:

* every point is at least SIDE pt from the left and right edges;
* every point is at least TOP_CLEAR pt below the top (under the Exit / Card bar) and at least BOTTOM_CLEAR pt
  above the bottom (over the bottom card);
* the whole green is left of the hole card and the map buttons beneath it: the pin plus the green's radius (half
  its front-to-back depth) is at least HOLE_CARD pt from the right edge (#230);
* no point is under the Out of order button, the bottom-leading corner OUT_OF_ORDER_W pt wide and OUT_OF_ORDER_H pt
  above BOTTOM_CLEAR (07-hole-play HP-OO-08);
* everything the screen shows is inside the master, so the crop never has an empty edge.

When no shift fits (usually because the view would leave the master), it tries turning the camera up to MAX_TURN
degrees and zooming between MIN_ZOOM and MAX_ZOOM_OUT, and takes the smallest such change, a degree of turn
weighing as much as 2 % of zoom (#230). A hole whose camera you turn by hand (hole 3, #230) keeps that turn
unless it can't be framed.

It rewrites the cameras file in place (or prints the changes with --dry-run). Then re-cut the imagery from
the master, which writes the new cameras into `CourseImagery.json`:

    .venv/bin/python tools/frame-hole-cameras.py
    .venv/bin/python tools/cut-course-map.py /path/to/fullmapFull.png

The same limits are checked by `CourseDataTests` (SL-TS-07), so data or cameras that break them fail the build.
The camera math mirrors `ScreenCamera` and `tools/cut-course-map.py`.
"""

from __future__ import annotations

import argparse
import cmath
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CAMERAS = ROOT / "tools" / "course-cameras.json"
COURSE = ROOT / "MaynardGolf" / "MaynardGC.json"

# Supported iPhone screens in points (as tools/cut-course-map.py), and whether each has a home indicator.
SCREENS = [(375, 667, False), (375, 812, True), (390, 844, True), (393, 852, True), (402, 874, True),
           (414, 896, True), (428, 926, True), (430, 932, True), (440, 956, True)]
SIDE = 24            # pt from the left and right edges (SL-TG-04)
# pt from the right edge that the hole card and the map buttons beneath it cover, plus a small gap (HP-HOLE, HP-CTL).
# The card is about 185 pt wide with a 16 pt margin, so 220 leaves about 20 pt; 150 let greens sit half under it (#230).
HOLE_CARD = 220
# The Out of order button's corner (HP-OO-03, 08): 12 pt inset + 52 pt button + 10 pt badge + 12 pt margin, both ways.
OUT_OF_ORDER_W = 86  # pt from the left edge
OUT_OF_ORDER_H = 86  # pt above BOTTOM_CLEAR
ZOOM_STEP = 0.005    # how finely the zoom out is searched
MAX_ZOOM_OUT = 1.25  # how far it may zoom out when a shift alone doesn't fit
MAX_TURN = 20       # degrees the camera may turn when nothing else fits (#230)
MIN_ZOOM = 0.85     # how far it may zoom in when nothing else fits (#230)
GRID = 60            # shifts tried along each axis inside the allowed range, for the master-edge rule


def clears(home_indicator: bool) -> tuple[float, float]:
    """(TOP_CLEAR, BOTTOM_CLEAR) in pt: below the top bar, above the bottom card (its tallest, one player)."""
    return (110.0, 150.0) if home_indicator else (74.0, 116.0)


def map_point(lat: float, lon: float, master: dict) -> complex:
    """A GPS coordinate on the master, as `CourseOverview.mapPoint`."""
    s, w, n, e = master["boundsSWNE"]
    return complex((lon - w) / (e - w) * master["width"], (n - lat) / (n - s) * master["height"])


def fill(screen_w: float, screen_h: float, hole: dict) -> float:
    """Screen pt per hole-image pixel (aspect-fill), as `ScreenCamera`."""
    return max(screen_w / hole["width"], screen_h / hole["height"])


def inside_master(center: complex, theta: float, per_pt: dict, master: dict) -> bool:
    """Whether every screen's visible corners, around `center`, are on the master."""
    rot = cmath.exp(1j * theta)
    for (w, h), pp in per_pt.items():
        for sx in (-1, 1):
            for sy in (-1, 1):
                corner = center + rot * complex(sx * w / 2 * pp, sy * h / 2 * pp)
                if not (0 <= corner.real <= master["width"] and 0 <= corner.imag <= master["height"]):
                    return False
    return True


def clears_corner(delta: complex, rel: list[tuple[str, complex]], scales: dict) -> bool:
    """Whether, after shifting by `delta`, no point is under the Out of order button on any screen (HP-OO-08)."""
    for w, h, home in SCREENS:
        _, bottom = clears(home)
        per_pt = scales[(w, h)]
        for _, r in rel:
            p = (r - delta) / per_pt
            x, y = p.real + w / 2, p.imag + h / 2
            if x < OUT_OF_ORDER_W and y > h - bottom - OUT_OF_ORDER_H:
                return False
    return True


def frame(cam: dict, holes_points: list[tuple[str, complex]], hole_image: dict, master: dict,
          green_radius: float = 0.0, max_zoom: float = 3.0) -> dict:
    """The smallest shift (and zoom out, if needed) that puts every point inside the limits on every screen.

    `green_radius` is in master pixels: the pin keeps that much more room from the hole card, so the whole green
    clears it (#230)."""
    theta = math.radians(cam["rotationDegrees"])
    center = complex(*cam["mapCenter"])
    mppp = cam["mapPixelsPerHolePixel"]
    # Each point in frame axes, relative to the center, in master pixels (x right, y down on screen).
    rel = [(kind, cmath.exp(-1j * theta) * (p - center)) for kind, p in holes_points]
    zoom = 1.0
    while zoom <= max_zoom:
        lo_x, hi_x, lo_y, hi_y = -math.inf, math.inf, -math.inf, math.inf
        scales = {}
        for w, h, home in SCREENS:
            top, bottom = clears(home)
            per_pt = mppp * zoom / fill(w, h, hole_image)  # master px per screen pt with this zoom
            scales[(w, h)] = per_pt
            for kind, r in rel:
                # On screen: offset = (r - delta) / per_pt, about the screen's middle; delta is the shift.
                left = SIDE - w / 2
                right = (w - HOLE_CARD - green_radius / per_pt if kind == "pin" else w - SIDE) - w / 2
                lo_x, hi_x = max(lo_x, r.real - right * per_pt), min(hi_x, r.real - left * per_pt)
                lo_y, hi_y = max(lo_y, r.imag - (h - bottom - h / 2) * per_pt), min(hi_y, r.imag - (top - h / 2) * per_pt)
        if lo_x <= hi_x and lo_y <= hi_y:
            # The allowed shift nearest no shift whose view stays on the master.
            xs = [lo_x + (hi_x - lo_x) * i / GRID for i in range(GRID + 1)] + [min(max(0.0, lo_x), hi_x)]
            ys = [lo_y + (hi_y - lo_y) * i / GRID for i in range(GRID + 1)] + [min(max(0.0, lo_y), hi_y)]
            options = sorted((complex(x, y) for x in xs for y in ys), key=abs)
            for delta in options:
                new_center = center + cmath.exp(1j * theta) * delta
                if inside_master(new_center, theta, scales, master) and clears_corner(delta, rel, scales):
                    return {**cam, "mapCenter": [round(new_center.real, 2), round(new_center.imag, 2)],
                            "mapPixelsPerHolePixel": round(mppp * zoom, 5)}
        zoom += ZOOM_STEP
    raise CantFit(f"hole {cam['hole']}: can't fit its points even zoomed out {max_zoom}x")


class CantFit(Exception):
    pass


def frame_nearby(cam: dict, points: list[tuple[str, complex]], hole_image: dict, master: dict,
                 green_radius: float) -> dict:
    """`frame`, or when it can't fit, the nearest turn (whole degrees) and zoom for which it can (#230)."""
    try:
        return frame(cam, points, hole_image, master, green_radius, max_zoom=1.0)  # a shift alone
    except CantFit:
        pass
    tries = sorted(((turn, zoom) for turn in range(-MAX_TURN, MAX_TURN + 1)
                    for zoom in [MIN_ZOOM + 0.01 * i for i in range(int(round((MAX_ZOOM_OUT - MIN_ZOOM) * 100)) + 1)]),
                   key=lambda t: abs(t[0]) / 2 + abs(1 - t[1]) * 100)  # 1 degree of turn weighs as much as 2 % of zoom
    for turn, zoom in tries:
        nearby = {**cam, "rotationDegrees": round(cam["rotationDegrees"] + turn, 3),
                  "mapPixelsPerHolePixel": round(cam["mapPixelsPerHolePixel"] * zoom, 5)}
        try:
            return frame(nearby, points, hole_image, master, green_radius, max_zoom=1.0)
        except CantFit:
            continue
    raise SystemExit(f"hole {cam['hole']}: can't fit its points, even turned {MAX_TURN} degrees or zoomed {MIN_ZOOM}...{MAX_ZOOM_OUT}x")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--cameras", type=Path, default=CAMERAS)
    p.add_argument("--course", type=Path, default=COURSE)
    p.add_argument("--dry-run", action="store_true", help="print the changes; don't write")
    args = p.parse_args()
    data = json.loads(args.cameras.read_text())
    course = json.loads(args.course.read_text())
    holes = {h["number"]: h for h in course["holes"]}
    framed = []
    for cam in data["holes"]:
        hole = holes[cam["hole"]]
        pt = lambda c: map_point(c["latitude"], c["longitude"], data["master"])
        points = [("tee", pt(c)) for c in hole["teeBoxes"].values()] + [("approach", pt(c)) for c in hole["approachShots"]]
        points.append(("pin", pt(hole["greenCoordinates"]["center"])))
        green = hole["greenCoordinates"]
        radius = abs(pt(green["back"]) - pt(green["front"])) / 2
        new = frame_nearby(cam, points, data["holeImage"], data["master"], radius)
        moved = abs(complex(*new["mapCenter"]) - complex(*cam["mapCenter"]))
        turn = new["rotationDegrees"] - cam["rotationDegrees"]
        print(f"hole {cam['hole']}: shift {moved:6.1f} master px, zoom {new['mapPixelsPerHolePixel'] / cam['mapPixelsPerHolePixel']:.3f}, "
              f"turn {turn:+.0f}°")
        framed.append(new)
    if not args.dry_run:
        data["holes"] = framed
        args.cameras.write_text(json.dumps(data, indent=2) + "\n")
        print(f"wrote {args.cameras}")


if __name__ == "__main__":
    main()
