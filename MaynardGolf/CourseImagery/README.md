# CourseImagery (generated)

Every other file in this folder is written by `tools/cut-course-map.py` from the course master (a large
aerial that isn't in the repository): `hole1…9.heic`, `transition-1-2…9-1.heic`, `overview.heic` and
`CourseImagery.json`.
Don't edit them by hand; re-run the script (16-hole-map HM-CD-02):

```sh
python3 -m venv .venv && .venv/bin/pip install -r tools/requirements.txt
.venv/bin/python tools/cut-course-map.py /path/to/course-master.png
```

To refresh only `overview.heic` (and its entry in `CourseImagery.json`), add `--overview-only`.

**Overview rotation:** every run also writes `overviewRotationDegrees`, how far the Course map turns the
north-up overview on screen so the course fits a portrait iPhone (16-hole-map HM-OV-01, #227). It comes from
`--overview-rotation` (default -105, from the design's Course map artboard: the clubhouse at the bottom). The app
keeps every hole's badge on screen at that turn; check the Course map on a small and a large iPhone after changing it.

**Framing the cameras** (`tools/course-cameras.json`): `tools/frame-hole-cameras.py` moves each hole's camera, and
turns or zooms it a little only when it must, so the hole's tee boxes, approach shots and pin clear Hole play's
controls and the whole green clears the hole card (#230) on every supported iPhone (including the Out of order button's bottom-leading corner, HP-OO-08, #192) and the view stays on
the master (16-hole-map HM-CAM-02, #186). Run it after the course
data's points or the master change, then re-cut:

```sh
.venv/bin/python tools/frame-hole-cameras.py --dry-run   # shows each hole's shift and zoom
.venv/bin/python tools/frame-hole-cameras.py             # rewrites tools/course-cameras.json
.venv/bin/python tools/cut-course-map.py /path/to/fullmapFull.png
```

**The master** is `fullmapFull_extended_filled_v3.png` (11720 × 9181, kept out of the repository with the hole
portraits it was stitched from). v3 is v2 with hole 1's redrawn tees (#230). When a hole portrait is redrawn,
`tools/paste-hole-art.py` pastes only its changed pixels into a new master, so every other crop stays the same; then
re-frame and re-cut as above:

```sh
.venv/bin/python tools/paste-hole-art.py fullmapFull_extended_filled_v3.png finalHoles/hole1.png v4.png \
    --changed-from old-hole1.png      # or --mask mask.png [--mask-crop crop.png]
```

It stops with "can't fit its points" when a hole's points are too close to the master's edge to frame; extend the
master there first.

**What ships:** all of it, added to the app target file by file (not as a folder, and not through the
asset catalog, which re-encodes images several times larger): the nine hole crops (`hole1…9.heic`,
1434 × 2868, upright: tee at the bottom, green at the top), the nine transition crops (half the master's
resolution), `overview.heic` (the whole master, north up, at a sixth of its resolution, for the Course map
overview) and `CourseImagery.json`, which places every piece on the master. `BundleCourseImageryLoader`
reads them and Hole play's map draws them through the hole cameras (16-hole-map).
