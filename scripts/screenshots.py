#!/usr/bin/env python3
"""Takes the App Store screenshots (#400): the screens you name, on every simulator you name, with a clean
status bar, copied to build/appstore/screenshots/<device>/<NN>-<type>[-dark].png and checked against the pixel sizes
App Store Connect accepts.

    scripts/screenshots.sh                                   # the listing's six shots on iPhone 18 Pro Max
    scripts/screenshots.sh --types homeScreen,hole4,scoreEntry,roundDetail
    scripts/screenshots.sh --types playerCard --appearance both --devices "iPhone 18 Pro Max,iPhone 18 Pro"
    scripts/screenshots.sh --store ~/Desktop/my.store        # data from another store file
    scripts/screenshots.sh --seed                            # the made-up appStore seed instead of the store
    scripts/screenshots.sh --types all                       # every type (hole1 and hole4 for hole<N>)
    scripts/screenshots.sh --list                            # every type

Types (ScreenshotUITests.ScreenshotType; hole<N> is Hole play on hole N of the round in progress):
  homeScreen, hole<N>, scoreEntry, courseMap, scorecard, roundDetail, playerCard, handicap, newRound,
  allRounds, allPlayers, settings
`all` stands for every type above in that order, with hole1 and hole4 (the round in progress's first and current
holes) for hole<N>; it can be
combined with others (`all,hole7`), and a type named twice is shot once.

Data: appstore/appstore.store (Mark, Scottie, Phil and Tiger). It holds real photos, so it and appstore/avatars/
stay on this Mac and are never committed; when it's missing, scripts/make-appstore-store.sh writes it first.
`--store FILE` names another SwiftData store file and `--seed` shows the `appStore` seed (made-up golfers). Either way there's a match in progress on hole 4. A store is opened as a copy
(`-screenshotStore`, with its .<name>_SUPPORT photo folder) and never synced. The clock is fixed, weather and location are mocked
and nothing touches the network, so the same arguments give the same images.

Exit codes: 0 every shot taken and sized right, 1 a shot failed (screen missing, store won't open, build or
test failure), 2 a PNG has a size App Store Connect doesn't accept or an alpha channel, 64 usage error.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Tuple

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
DIAGNOSTICS = BUILD / "appstore" / "diagnostics"
UI_TEST_SOURCE = ROOT / "MaynardGolfUITests" / "ScreenshotUITests.swift"

EXIT_SHOT = 1
EXIT_SIZE = 2
EXIT_USAGE = 64

# Every type the runner knows, in `--list` order; `hole<N>` stands for hole1…hole18. Kept in step with
# ScreenshotUITests.ScreenshotType (the self-test reads the Swift file to check).
TYPES = ["homeScreen", "hole<N>", "scoreEntry", "courseMap", "scorecard", "roundDetail", "playerCard", "handicap",
         "newRound", "allRounds", "allPlayers", "settings"]
# The listing's shots (#121): Home, Hole play, Enter score, Scorecard, Round detail, Player card.
# What `--types all` means: every type in TYPES order, hole<N> as hole1 and hole4 (the round in progress's first
# hole, already scored, and the hole it's on).
ALL_HOLES = ["hole1", "hole4"]
ALL_TYPES = [name for t in TYPES for name in (ALL_HOLES if t == "hole<N>" else [t])]
DEFAULT_TYPES = ["homeScreen", "hole4", "scoreEntry", "scorecard", "roundDetail", "playerCard"]
DEFAULT_DEVICES = ["iPhone 18 Pro Max"]
# The listing's data, used unless --store or --seed is given. It holds real photos, so it's gitignored and
# scripts/make-appstore-store.sh writes it on each Mac (MAKE_STORE runs it when the file is missing).
DEFAULT_STORE = ROOT / "appstore" / "appstore.store"
MAKE_STORE = ROOT / "scripts" / "make-appstore-store.sh"

# Portrait pixel sizes App Store Connect accepts for iPhone, by display (App Store Connect Help › Screenshot
# specifications, checked 2026-12-09). Landscape is the same pairs swapped.
ACCEPTED_SIZES: Dict[str, List[Tuple[int, int]]] = {
    'iPhone 6.9" (Dynamic Island, large)': [(1260, 2736), (1290, 2796), (1320, 2868)],
    'iPhone 6.5" (Face ID, large)': [(1284, 2778), (1242, 2688)],
    'iPhone 6.3" (Dynamic Island, medium)': [(1179, 2556), (1206, 2622)],
    'iPhone 5.8" (Face ID, medium)': [(1170, 2532), (1125, 2436), (1080, 2340)],
    'iPhone 5.5" (Home Button, large)': [(1242, 2208)],
    'iPhone Duo outer display': [(1398, 2034)],
    'iPhone Duo inner display': [(2007, 2853)],
}

STATUS_BAR = ["--time", "9:41", "--dataNetwork", "wifi", "--wifiMode", "active", "--wifiBars", "3",
              "--cellularMode", "active", "--cellularBars", "4", "--batteryState", "charged", "--batteryLevel", "100",
              "--operatorName", ""]


def parse_types(text: str) -> List[str]:
    """`"homeScreen, hole4"` → ["homeScreen", "hole4"]; `all` expands to ALL_TYPES, and a name given twice is kept
    once, where it first appears. Raises ValueError naming an unknown type."""
    names = [t.strip() for t in text.split(",") if t.strip()]
    if not names:
        raise ValueError("--types needs at least one type")
    result: List[str] = []
    for name in names:
        if name != "all" and not is_known_type(name):
            raise ValueError(f"Unknown screenshot type '{name}'. Known: {', '.join(TYPES)} (hole1…hole18) or all")
        for each in (ALL_TYPES if name == "all" else [name]):
            if each not in result:
                result.append(each)
    return result


def is_known_type(name: str) -> bool:
    m = re.fullmatch(r"hole(\d+)", name)
    if m:
        return 1 <= int(m.group(1)) <= 18
    return name in TYPES and name != "hole<N>"


def appearances(choice: str) -> List[str]:
    return {"light": ["light"], "dark": ["dark"], "both": ["light", "dark"]}[choice]


def display_for(width: int, height: int) -> Optional[str]:
    """The display App Store Connect files a screenshot of this size under, or None if it isn't accepted."""
    portrait = (min(width, height), max(width, height))
    for display, sizes in ACCEPTED_SIZES.items():
        if portrait in sizes:
            return display
    return None


def png_info(data: bytes) -> Tuple[int, int, bool]:
    """(width, height, has_alpha) from a PNG's IHDR chunk; raises ValueError for anything else."""
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError("not a PNG")
    width, height, _depth, color_type = struct.unpack(">IIBB", data[16:26])
    # Color types 4 and 6 carry alpha; a tRNS chunk adds it to the others.
    return width, height, color_type in (4, 6) or b"tRNS" in data[:4096]


def attachment_entries(manifest: object) -> Iterable[Tuple[str, str]]:
    """(exported file, human-readable name) for every attachment in `xcresulttool export attachments`' manifest."""
    if isinstance(manifest, dict):
        if "exportedFileName" in manifest:
            yield manifest["exportedFileName"], manifest.get("suggestedHumanReadableName", "")
        for value in manifest.values():
            yield from attachment_entries(value)
    elif isinstance(manifest, list):
        for value in manifest:
            yield from attachment_entries(value)


SHOT_NAME = re.compile(r"^(\d{2})-([A-Za-z0-9]+)-(light|dark)")


def output_name(attachment_name: str) -> Optional[str]:
    """`01-homeScreen-light_0_ABC.png` → `01-homeScreen.png`; dark shots keep `-dark`. None for other attachments."""
    m = SHOT_NAME.match(attachment_name)
    if not m:
        return None
    number, kind, appearance = m.groups()
    return f"{number}-{kind}{'-dark' if appearance == 'dark' else ''}.png"


def device_folder(device: str) -> str:
    return re.sub(r"[^A-Za-z0-9.]+", "-", device).strip("-")


def run(cmd: List[str], **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, **kwargs)


def simulator_udid(name: str, os_version: str) -> Optional[str]:
    sys.path.insert(0, str(ROOT / "scripts"))
    import simulator  # noqa: E402  (scripts/simulator.py)
    listing = json.loads(run(["xcrun", "simctl", "list", "devices", "available", "-j"],
                             check=True, capture_output=True, text=True).stdout)
    return simulator.pick(listing["devices"], name, os_version)


def shoot(device: str, udid: str, types: List[str], looks: List[str], store: Optional[Path], out: Path) -> List[Path]:
    """Runs the UI test on one simulator and copies its shots to `out`. Raises RuntimeError on failure."""
    print(f"== {device} ({udid})")
    if run(["xcrun", "simctl", "bootstatus", udid, "-b"], stdout=subprocess.DEVNULL).returncode != 0:
        raise RuntimeError(f"{device}: the simulator didn't boot")
    run(["xcrun", "simctl", "status_bar", udid, "override", *STATUS_BAR], check=True)
    slug = device_folder(device)
    result = DIAGNOSTICS / f"screenshots-{slug}.xcresult"
    log = DIAGNOSTICS / f"screenshots-{slug}.log"
    shutil.rmtree(result, ignore_errors=True)
    env = dict(os.environ, TEST_RUNNER_SCREENSHOT_TYPES=",".join(types),
               TEST_RUNNER_SCREENSHOT_APPEARANCES=",".join(looks),
               TEST_RUNNER_SCREENSHOT_STORE=str(store) if store else "")
    cmd = ["xcodebuild", "test", "-project", str(ROOT / "MaynardGolf.xcodeproj"), "-scheme", "MaynardGolf",
           "-destination", f"id={udid}", "-derivedDataPath", str(BUILD / "DerivedData"),
           "-resultBundlePath", str(result), "-only-testing:MaynardGolfUITests/ScreenshotUITests",
           "-parallel-testing-enabled", "NO"]
    print(f"   xcodebuild test, log: {log.relative_to(ROOT)}")
    with open(log, "w") as handle:
        status = run(cmd, env=env, stdout=handle, stderr=subprocess.STDOUT).returncode
    run(["xcrun", "simctl", "status_bar", udid, "clear"])
    if status != 0:
        failures = [line.strip() for line in log.read_text(errors="replace").splitlines()
                    if ": error: " in line or "RequestError" in line][:5]
        raise RuntimeError(f"{device}: the screenshot test failed\n   " + "\n   ".join(failures or [f"see {log}"]))
    exported = DIAGNOSTICS / f"screenshots-{slug}-attachments"
    shutil.rmtree(exported, ignore_errors=True)
    run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(result), "--output-path", str(exported)],
        check=True, stdout=subprocess.DEVNULL)
    manifest = json.loads((exported / "manifest.json").read_text())
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    written = []
    for exported_name, human in attachment_entries(manifest):
        name = output_name(human)
        if name:
            shutil.copyfile(exported / exported_name, out / name)
            written.append(out / name)
    expected = len(types) * len(looks)
    if len(written) != expected:
        raise RuntimeError(f"{device}: expected {expected} screenshots, the result bundle has {len(written)}")
    return sorted(written)


def check_sizes(paths: List[Path]) -> List[str]:
    """One problem per PNG that App Store Connect would refuse; empty when all are fine."""
    problems = []
    for path in paths:
        width, height, alpha = png_info(path.read_bytes())
        display = display_for(width, height)
        label = f"{path.relative_to(ROOT) if path.is_relative_to(ROOT) else path}: {width}×{height}"
        if display is None:
            problems.append(f"{label} isn't a size App Store Connect accepts")
        elif alpha:
            problems.append(f"{label} has an alpha channel, which App Store Connect refuses")
        else:
            print(f"   ✔ {label} → {display}")
    return problems


def default_store(given: Optional[Path], seed: bool, default: Path) -> Optional[Path]:
    """The store to show: the one given, none with --seed, else `default` when that file exists (else the seed)."""
    if given is not None:
        return given.expanduser().resolve()
    if seed or not default.is_file():
        return None
    return default


def needs_default_store(given: Optional[Path], seed: bool, default: Path) -> bool:
    """Whether the default store is wanted (no --store, no --seed) but isn't on this Mac yet."""
    return given is None and not seed and not default.is_file()


def generate_default_store(default: Path, run=subprocess.run) -> bool:
    """Writes `default` with scripts/make-appstore-store.sh; true when it ran and the file is there. The store and
    the photos it holds stay local (gitignored), so a fresh checkout makes its own."""
    name = default.relative_to(ROOT) if default.is_relative_to(ROOT) else default
    print(f"No {name} yet: writing it with scripts/make-appstore-store.sh (photos from appstore/avatars/)", flush=True)
    return run([str(MAKE_STORE)], cwd=ROOT).returncode == 0 and default.is_file()


def main(argv: List[str]) -> int:
    # `-types` reads like the other `-flag` options people type; accept it as `--types`.
    argv = ["--types" if a == "-types" else a for a in argv]
    parser = argparse.ArgumentParser(prog="scripts/screenshots.sh", description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--types", default=",".join(DEFAULT_TYPES),
                        help=f"comma-separated screens, in output order, or `all` for every one (default {','.join(DEFAULT_TYPES)})")
    parser.add_argument("--appearance", choices=["light", "dark", "both"], default="light")
    parser.add_argument("--devices", default=",".join(DEFAULT_DEVICES),
                        help='comma-separated simulator names (default "iPhone 18 Pro Max", the 6.9" set)')
    parser.add_argument("--os", default="27", help="iOS runtime of the simulators (default 27; `any` for the newest)")
    parser.add_argument("--store", type=Path,
                        help="a SwiftData store file to show (default appstore/appstore.store, written first when missing)")
    parser.add_argument("--seed", action="store_true", help="show the made-up appStore seed instead of appstore/appstore.store")
    parser.add_argument("--out", type=Path, default=BUILD / "appstore" / "screenshots", help="output folder (default build/appstore/screenshots)")
    parser.add_argument("--list", action="store_true", help="print every screenshot type and exit")
    try:
        args = parser.parse_args(argv)
    except SystemExit as exit_:
        return 0 if exit_.code == 0 else EXIT_USAGE
    if args.list:
        print("\n".join(TYPES + ["all (every type above, hole1 and hole4 for hole<N>)"]))
        return 0
    try:
        types = parse_types(args.types)
    except ValueError as error:
        print(error, file=sys.stderr)
        return EXIT_USAGE
    if args.store and args.seed:
        print("--store and --seed can't be used together", file=sys.stderr)
        return EXIT_USAGE
    if needs_default_store(args.store, args.seed, DEFAULT_STORE) and not generate_default_store(DEFAULT_STORE):
        print("✘ scripts/make-appstore-store.sh didn't write the store (build/make-appstore-store.log); "
              "--seed shows the made-up golfers instead", file=sys.stderr)
        return EXIT_SHOT
    store = default_store(args.store, args.seed, DEFAULT_STORE)
    if store is not None:
        if not store.is_file():
            print(f"No store at {store}", file=sys.stderr)
            return EXIT_USAGE
    print(f"Data: {store if store else 'the appStore seed'}")
    devices = [d.strip() for d in args.devices.split(",") if d.strip()]
    DIAGNOSTICS.mkdir(parents=True, exist_ok=True)
    written: List[Path] = []
    for device in devices:
        udid = simulator_udid(device, args.os)
        if udid is None:
            print(f"No available '{device}' simulator on iOS {args.os} (python3 scripts/simulator.py lists them)", file=sys.stderr)
            return EXIT_SHOT
        try:
            written += shoot(device, udid, types, appearances(args.appearance), store, args.out / device_folder(device))
        except (RuntimeError, subprocess.CalledProcessError) as error:
            print(f"✘ {error}", file=sys.stderr)
            return EXIT_SHOT
    problems = check_sizes(written)
    for problem in problems:
        print(f"✘ {problem}", file=sys.stderr)
    if problems:
        return EXIT_SIZE
    print(f"== {len(written)} screenshots in {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
