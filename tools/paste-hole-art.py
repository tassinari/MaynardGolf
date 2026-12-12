#!/usr/bin/env python3
"""Paste an edited hole portrait's changes into the course master (16-hole-map HM-CD-02, #230).

The master (`fullmapFull_extended_filled_vN.png`) was stitched from nine 2048 x 4096 hole portraits
(`finalHoles/hole1...9.png`). When a portrait is redrawn in places (hole 1's tees, #230), this puts only the
redrawn pixels into the master, so the rest of the master, and every other hole's crop, stays as it was:

1. It finds where the portrait sits on the master by matching features (SIFT, a rotation, scale and shift fitted
   with RANSAC) and prints the fit, which should show hundreds of inliers.
2. It takes the area to replace from `--mask` (a grey mask the size of the portrait or of a crop of it found with
   `--mask-crop`; white = replace, soft edges blend), or from `--changed-from OLD_PORTRAIT` (every pixel that
   differs, grown by `--grow` px and feathered).
3. It warps that part of the new portrait onto the master and writes a new master. The input is never changed.

Then re-cut the imagery (`tools/cut-course-map.py`, see MaynardGolf/CourseImagery/README.md).

Usage:
    .venv/bin/python tools/paste-hole-art.py MASTER NEW_PORTRAIT OUT --changed-from OLD_PORTRAIT
    .venv/bin/python tools/paste-hole-art.py MASTER NEW_PORTRAIT OUT --mask edit-mask.png --mask-crop tee-edit-target.png
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
MATCH_SCALE = 4  # features are matched on images shrunk this much


def load(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGB"))


def register(portrait: np.ndarray, master: np.ndarray) -> np.ndarray:
    """The 2 x 3 similarity that takes portrait pixels to master pixels."""
    shrink = lambda im: cv2.cvtColor(cv2.resize(im, None, fx=1 / MATCH_SCALE, fy=1 / MATCH_SCALE,
                                                interpolation=cv2.INTER_AREA), cv2.COLOR_RGB2GRAY)
    sift = cv2.SIFT_create(8000)
    k1, d1 = sift.detectAndCompute(shrink(portrait), None)
    k2, d2 = sift.detectAndCompute(shrink(master), None)
    good = [a for a, b in cv2.BFMatcher().knnMatch(d1, d2, k=2) if a.distance < 0.75 * b.distance]
    if len(good) < 20:
        raise SystemExit(f"only {len(good)} feature matches: is this portrait part of this master?")
    src = np.float32([k1[m.queryIdx].pt for m in good]) * MATCH_SCALE
    dst = np.float32([k2[m.trainIdx].pt for m in good]) * MATCH_SCALE
    fit, inliers = cv2.estimateAffinePartial2D(src, dst, ransacReprojThreshold=12, maxIters=20000)
    scale = float(np.hypot(fit[0, 0], fit[1, 0]))
    angle = float(np.degrees(np.arctan2(fit[1, 0], fit[0, 0])))
    print(f"fit: {int(inliers.sum())} of {len(good)} matches, scale {scale:.4f}, rotation {angle:.3f}°")
    if inliers.sum() < 50:
        raise SystemExit("fewer than 50 inliers: the fit isn't trustworthy")
    return fit


def mask_from(args: argparse.Namespace, portrait: np.ndarray) -> np.ndarray:
    """The area to replace, 0...255, the size of the portrait."""
    if args.changed_from:
        old = load(args.changed_from)
        if old.shape != portrait.shape:
            raise SystemExit("the old and new portraits differ in size")
        changed = (np.abs(old.astype(int) - portrait.astype(int)).max(2) > 0).astype(np.uint8) * 255
        grown = cv2.dilate(changed, np.ones((2 * args.grow + 1,) * 2, np.uint8))
        return cv2.GaussianBlur(grown, (0, 0), max(1, args.grow / 2))
    mask = np.array(Image.open(args.mask).convert("L"))
    if mask.shape == portrait.shape[:2]:
        return mask
    if not args.mask_crop:
        raise SystemExit("the mask isn't the portrait's size: pass --mask-crop, the crop it was drawn on")
    crop = load(args.mask_crop)
    found = cv2.matchTemplate(portrait, crop, cv2.TM_SQDIFF_NORMED)
    score, _, (x, y), _ = cv2.minMaxLoc(found)
    print(f"mask crop at ({x}, {y}), match {score:.4f}")
    full = np.zeros(portrait.shape[:2], np.uint8)
    full[y:y + mask.shape[0], x:x + mask.shape[1]] = mask
    return full


def main(argv: list[str]) -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("master", type=Path)
    p.add_argument("portrait", type=Path, help="the edited hole portrait")
    p.add_argument("out", type=Path, help="the new master (never the input's path)")
    group = p.add_mutually_exclusive_group(required=True)
    group.add_argument("--changed-from", type=Path, metavar="OLD_PORTRAIT")
    group.add_argument("--mask", type=Path)
    p.add_argument("--mask-crop", type=Path, help="the crop of the portrait that --mask was drawn on")
    p.add_argument("--grow", type=int, default=12, help="px to grow and feather --changed-from's area (default 12)")
    args = p.parse_args(argv)
    if args.out.resolve() == args.master.resolve():
        raise SystemExit("write the new master to a new file")

    master, portrait = load(args.master), load(args.portrait)
    fit = register(portrait, master)
    mask = mask_from(args, portrait)
    ys, xs = np.nonzero(mask)
    if len(xs) == 0:
        raise SystemExit("nothing to paste: the mask is empty")
    corners = np.array([[x, y, 1] for x in (xs.min(), xs.max() + 1) for y in (ys.min(), ys.max() + 1)]).T
    on_master = fit @ corners
    x0, y0 = np.maximum(np.floor(on_master.min(1)).astype(int) - 2, 0)
    x1, y1 = np.ceil(on_master.max(1)).astype(int) + 2
    x1, y1 = min(x1, master.shape[1]), min(y1, master.shape[0])
    local = fit.copy()
    local[:, 2] -= [x0, y0]
    art = cv2.warpAffine(portrait, local, (x1 - x0, y1 - y0), flags=cv2.INTER_CUBIC).astype(np.float32)
    alpha = cv2.warpAffine(mask, local, (x1 - x0, y1 - y0), flags=cv2.INTER_LINEAR).astype(np.float32)[..., None] / 255
    region = master[y0:y1, x0:x1].astype(np.float32)
    master[y0:y1, x0:x1] = np.clip(region * (1 - alpha) + art * alpha + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(master).save(args.out)
    print(f"pasted {int((alpha > 0).sum())} master px in ({x0}, {y0})-({x1}, {y1}); wrote {args.out}")


if __name__ == "__main__":
    main(sys.argv[1:])
