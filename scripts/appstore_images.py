#!/usr/bin/env python3
"""Makes the App Store images (#400): each screenshot in a phone on the "App Store 1 — Score together" artboard
(the design canvas's project/AS-1-Score.dc.html), with a colored background, a chip and a headline above it, at an
exact pixel size App Store Connect accepts: 1320×2868 by default (6.9", iPhone Pro Max), or --size.

    scripts/appstore-images.sh                                     # appstore/appstore-images.json → build/appstore/marketing/6.9/
    scripts/appstore-images.sh --config my.json --out ~/Desktop/shots
    scripts/appstore-images.sh --size 1206x2622 --out build/appstore/marketing/6.3   # the 6.1"/6.3" slot
    scripts/appstore-images.sh --size 1242x2688                    # the 6.5" set instead
    scripts/appstore-images.sh --colors                            # the colors a screen may use

Sizes (--size, portrait pixels): 1320x2868 (default), 1290x2796 and 1260x2736 for the 6.9" display; 1284x2778 and
1242x2688 for 6.5"; 1206x2622 and 1179x2556 for 6.1"/6.3". App Store Connect may ask for the 6.1"/6.3" slot rather than
6.9" (its drop area names the sizes it takes): 1206x2622 there. The artboard is 1290×2796; another size draws the same layout scaled to its width, and the
phone runs off the bottom edge either way. Every PNG is opaque RGB at 72 dpi, checked after drawing.

The config is JSON:

    {
      "output": "../build/appstore/marketing/6.9",  optional; relative to the config file (default build/appstore/marketing/6.9)
      "screens": [
        {
          "color": "blue500",                   a Fairway C palette color (DSPaletteColor, --colors lists them)
          "chipText": "Golf scoring",           the pill above the headline, shown in capitals
          "headline": "Keep Score on Your Phone",
          "img": "../build/appstore/screenshots/iPhone-18-Pro-Max/02-hole1.png"   relative to the config file, or absolute
        }
      ]
    }

Each screen becomes <out>/NN-<headline slug>.png, in order. A dark color gets the artboard's white headline and a
white chip in the background color; a light one (orange100, gray50, …) gets them in gray900, as the light artboards
do. Colors are read from MaynardUI's asset catalog, so they're the app's. Shoot the screenshots first with
`scripts/screenshots.sh --types all` (iPhone 18 Pro Max by default). Drawing is scripts/appstore_images.swift.

Exit codes: 0 every image made and checked, 1 drawing failed, 2 an image has the wrong size or an alpha channel,
64 a usage or config error.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import screenshots

ROOT = Path(__file__).resolve().parent.parent
TOKENS = ROOT / "MaynardUI" / "Tokens" / "ColorTokens.swift"
COLORSETS = ROOT / "MaynardUI" / "Resources" / "Colors.xcassets"
RENDERER = ROOT / "scripts" / "appstore_images.swift"
DEFAULT_CONFIG = ROOT / "appstore" / "appstore-images.json"
DEFAULT_OUT = ROOT / "build" / "appstore" / "marketing" / "6.9"
# Portrait sizes App Store Connect accepts for the 6.9", 6.5" and 6.1"/6.3" iPhone displays (screenshots.ACCEPTED_SIZES),
# the default first: 1320×2868 is the iPhone 16–18 Pro Max's own size; 1206×2622 is the iPhone 18 Pro's (6.3").
SIZES = [(1320, 2868), (1290, 2796), (1260, 2736), (1284, 2778), (1242, 2688), (1206, 2622), (1179, 2556)]
DEFAULT_SIZE = SIZES[0]
# The dark text the light artboards use (gray900), and white for the dark ones.
DARK_TEXT = "gray900"
WHITE = "#FFFFFF"

EXIT_DRAW = 1
EXIT_SIZE = 2
EXIT_USAGE = 64


class ConfigError(ValueError):
    """A config the images can't be made from; the message says what to fix."""


@dataclass(frozen=True)
class Screen:
    color: str
    chip: str
    headline: str
    img: Path


def palette_names(tokens: Path = TOKENS) -> List[str]:
    """The `DSPaletteColor` cases, in declaration order: the colors a screen may use."""
    text = tokens.read_text()
    match = re.search(r"enum DSPaletteColor\b[^{]*\{(.*?)\n\}", text, re.S)
    if not match:
        raise ConfigError(f"no DSPaletteColor in {tokens}")
    return re.findall(r"^\s*case (\w+)", match.group(1), re.M)


def colorset_hex(name: str, colorsets: Path = COLORSETS) -> str:
    """`#RRGGBB` of the color set's universal (light) color."""
    contents = json.loads((colorsets / f"{name}.colorset" / "Contents.json").read_text())
    entry = next(c for c in contents["colors"] if not c.get("appearances"))
    components = entry["color"]["components"]

    def channel(value: str) -> int:
        return int(value, 16) if value.lower().startswith("0x") else round(float(value) * 255)

    return "#" + "".join(f"{channel(components[k]):02X}" for k in ("red", "green", "blue"))


def palette(tokens: Path = TOKENS, colorsets: Path = COLORSETS) -> Dict[str, str]:
    """Every palette color's hex, by name."""
    return {name: colorset_hex(name, colorsets) for name in palette_names(tokens)}


def is_light(hex_color: str) -> bool:
    """Whether dark text reads better on it: relative luminance (WCAG) above 0.5."""
    def linear(c: int) -> float:
        s = c / 255
        return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4
    r, g, b = (int(hex_color[i:i + 2], 16) for i in (1, 3, 5))
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) > 0.5


def slug(text: str) -> str:
    """`"Every round, saved."` → `every-round-saved`."""
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-") or "screen"


def parse_config(data: object, base: Path, colors: Dict[str, str]) -> List[Screen]:
    """The screens in a loaded config; image paths resolved against `base`, the config's folder."""
    if not isinstance(data, dict) or not isinstance(data.get("screens"), list) or not data["screens"]:
        raise ConfigError('the config needs a non-empty "screens" array')
    result = []
    for number, screen in enumerate(data["screens"], 1):
        where = f"screen {number}"
        if not isinstance(screen, dict):
            raise ConfigError(f"{where} isn't an object")
        missing = [key for key in ("color", "chipText", "headline", "img")
                   if not isinstance(screen.get(key), str) or not screen[key].strip()]
        if missing:
            raise ConfigError(f"{where} needs {', '.join(missing)} (non-empty text)")
        if screen["color"] not in colors:
            raise ConfigError(f"{where}: unknown color {screen['color']!r}; use one of {', '.join(colors)}")
        img = Path(screen["img"]).expanduser()
        img = img if img.is_absolute() else (base / img).resolve()
        if not img.is_file():
            raise ConfigError(f"{where}: no image at {img} (shoot it with scripts/screenshots.sh --types all)")
        result.append(Screen(screen["color"], screen["chipText"].strip(), screen["headline"].strip(), img))
    return result


def output_folder(data: dict, base: Path, given: Optional[Path]) -> Path:
    """--out, else the config's "output" (relative to the config), else build/appstore/marketing/6.9."""
    if given is not None:
        return given.expanduser().resolve()
    if isinstance(data.get("output"), str) and data["output"].strip():
        out = Path(data["output"]).expanduser()
        return out if out.is_absolute() else (base / out).resolve()
    return DEFAULT_OUT


def parse_size(text: str) -> Tuple[int, int]:
    """`"1320x2868"` → (1320, 2868); only the sizes in SIZES."""
    match = re.fullmatch(r"\s*(\d+)\s*[x×]\s*(\d+)\s*", text)
    size = (int(match.group(1)), int(match.group(2))) if match else None
    if size not in SIZES:
        raise ConfigError(f"--size {text!r} isn't one of {', '.join(f'{w}x{h}' for w, h in SIZES)}")
    return size


def jobs(screens: List[Screen], colors: Dict[str, str], out: Path, size: Tuple[int, int] = DEFAULT_SIZE) -> List[dict]:
    """What the Swift renderer draws, one per screen, with the text colors worked out."""
    result = []
    for number, screen in enumerate(screens, 1):
        background = colors[screen.color]
        text = colors.get(DARK_TEXT, "#1D1D1F") if is_light(background) else WHITE
        result.append({"width": size[0], "height": size[1], "background": background, "headlineColor": text, "chipBackground": text, "chipText": background,
                       "chip": screen.chip, "headline": screen.headline, "img": str(screen.img),
                       "out": str(out / f"{number:02d}-{slug(screen.headline)}.png")})
    return result


def check(paths: List[Path], size: Tuple[int, int] = DEFAULT_SIZE) -> List[str]:
    """Problems with the written PNGs, read from each file's IHDR: wrong pixel size (a @2x drawing, say) or alpha."""
    problems = []
    for path in paths:
        width, height, alpha = screenshots.png_info(path.read_bytes())
        if (width, height) != size:
            problems.append(f"{path}: {width}×{height}, not {size[0]}×{size[1]}")
        elif alpha:
            problems.append(f"{path} has an alpha channel, which App Store Connect refuses")
    return problems


def main(argv: List[str]) -> int:
    parser = argparse.ArgumentParser(prog="scripts/appstore-images.sh", description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG,
                        help="the JSON config (default appstore/appstore-images.json)")
    parser.add_argument("--out", type=Path, help="output folder (default the config's \"output\", else build/appstore/marketing/6.9)")
    parser.add_argument("--size", default="1320x2868",
                        help="pixel size: 1320x2868 (default), 1290x2796, 1260x2736 (6.9\"); 1284x2778, 1242x2688 (6.5\"); "
                             "1206x2622, 1179x2556 (6.1\"/6.3\")")
    parser.add_argument("--colors", action="store_true", help="list the palette colors with their hex values and exit")
    try:
        args = parser.parse_args(argv)
    except SystemExit as exit_:
        return 0 if exit_.code == 0 else EXIT_USAGE
    colors = palette()
    if args.colors:
        print("\n".join(f"{name:14} {value}" for name, value in colors.items()))
        return 0
    try:
        size = parse_size(args.size)
    except ConfigError as error:
        print(f"✘ {error}", file=sys.stderr)
        return EXIT_USAGE
    config = args.config.expanduser().resolve()
    try:
        data = json.loads(config.read_text())
        screens = parse_config(data, config.parent, colors)
    except (OSError, json.JSONDecodeError, ConfigError) as error:
        print(f"✘ {config}: {error}", file=sys.stderr)
        return EXIT_USAGE
    out = output_folder(data, config.parent, args.out)
    out.mkdir(parents=True, exist_ok=True)
    # Earlier runs' numbered images would mix with these; clear them only in a folder under build/.
    if out.is_relative_to(ROOT / "build"):
        for stale in out.glob("[0-9][0-9]-*.png"):
            stale.unlink()
    work = jobs(screens, colors, out, size)
    job_file = ROOT / "build" / "appstore-images-job.json"
    job_file.parent.mkdir(exist_ok=True)
    job_file.write_text(json.dumps(work, indent=2))
    print(f"== {len(work)} images from {config.relative_to(ROOT) if config.is_relative_to(ROOT) else config}", flush=True)
    if subprocess.run(["xcrun", "swift", str(RENDERER), str(job_file)]).returncode != 0:
        return EXIT_DRAW
    paths = [Path(job["out"]) for job in work]
    problems = check(paths, size)
    for problem in problems:
        print(f"✘ {problem}", file=sys.stderr)
    if problems:
        return EXIT_SIZE
    for path in paths:
        print(f"   ✔ {path.relative_to(ROOT) if path.is_relative_to(ROOT) else path}: {size[0]}×{size[1]}, opaque")
    print(f"== {len(paths)} App Store images in {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
