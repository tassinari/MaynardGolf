#!/usr/bin/env python3
"""Preview disposable outputs; pass --apply to delete the selected category.

Release archives, marketing exports, local inputs and pre-cleanup archives are never selected.
Stop builds and simulators' test runs before applying cleanup.
"""

import argparse
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parent.parent
CATEGORIES = {
    "tests": ("tests",),
    "caches": ("DerivedData", "OptimizedDerivedData", "ReleaseDerivedData"),
    "diagnostics": ("appstore/diagnostics",),
    "scratch": ("scratch",),
}


def targets(root, category):
    build = root / "build"
    if build.is_symlink():
        raise ValueError("Refusing a symlinked build directory")
    selected = []
    for name in CATEGORIES[category]:
        path = build / name
        if any(parent.is_symlink() for parent in [path, *path.parents] if parent != root):
            raise ValueError(f"Refusing symlinked cleanup path: {path}")
        if path.exists():
            selected.append(path)
    return selected


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("category", choices=CATEGORIES)
    parser.add_argument("--apply", action="store_true", help="delete the previewed category")
    args = parser.parse_args(argv)
    try:
        paths = targets(ROOT, args.category)
    except ValueError as error:
        parser.error(str(error))
    for path in paths:
        print(f"{'Deleting' if args.apply else 'Would delete'} {path.relative_to(ROOT)}", flush=True)
        if args.apply:
            if path.is_dir():
                shutil.rmtree(path)
            else:
                path.unlink()
    if not paths:
        print("Nothing to clean")
    elif not args.apply:
        print("Preview only. Repeat with --apply after stopping active builds and test runs.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
