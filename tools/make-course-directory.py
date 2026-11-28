#!/usr/bin/env python3
"""Write the course list that Find course searches on the device (20-course-search CS-DIR, #297).

The list comes from the OpenGolf dataset (https://github.com/opengolfapi/data, ODbL 1.0). This tool downloads the
release pinned below (TAG), checks `opengolfapi-us.csv.gz` against the release's SHA256SUMS and the pinned SOURCE_SHA256,
keeps only what search needs (id, name, city, state, holes, latitude, longitude) and writes
`MaynardGolf/CourseSearch/CourseDirectory.tsv.deflate`: raw DEFLATE of UTF-8 lines, a `#` header first, then one
course per line, tab-separated (CS-DIR-02).

**The list changes only with app releases** (CS-DIR-03): before each release, raise TAG and SOURCE_SHA256 to the newest
OpenGolf release, run the tool and commit the resource. `--check` (run by `scripts/build.sh selftest`) needs no network
and fails when the bundled resource isn't the pinned release's, its row count is off, or its body was edited:

    python3 tools/make-course-directory.py            # download the pinned release and rewrite the resource
    python3 tools/make-course-directory.py --check    # exit 1 if the bundled resource is stale or edited
    python3 tools/make-course-directory.py --csv FILE # build from a local copy of the pinned release's opengolfapi-us.csv(.gz)
"""

from __future__ import annotations

import argparse
import csv
import gzip
import hashlib
import io
import sys
import urllib.request
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "MaynardGolf" / "CourseSearch" / "CourseDirectory.tsv.deflate"

#: The OpenGolf release the app ships. Raise both together before a release (CS-DIR-03).
TAG = "v2.1.0"
#: SHA-256 of that release's `opengolfapi-us.csv.gz`, as its SHA256SUMS lists it.
SOURCE_SHA256 = "6954ca90a28c93ff516156223c9e2130e8a28cd44eb201ddcd9afa58484399ba"
#: SHA-256 of that release's uncompressed `opengolfapi-us.csv`, as its SHA256SUMS lists it, for `--csv` with the plain file.
CSV_SHA256 = "ac7e3eb1a163c88b724abdea8e90afd6533360699a1e093d234732b28d18dd4a"
RELEASE = "https://github.com/opengolfapi/data/releases/download/{tag}/{name}"
ASSET = "opengolfapi-us.csv.gz"

#: The resource's format; the app refuses another (CourseDirectoryStore).
FORMAT = "MaynardGolf course directory 1"
ATTRIBUTION = "Contains data from OpenGolfAPI (opengolfapi.org), ODbL 1.0"
COLUMNS = ("id", "name", "city", "state", "holes", "latitude", "longitude")


def clean(value: str) -> str:
    """One field: trimmed, with tabs and line breaks (which the format uses) turned into spaces."""
    return " ".join(value.replace("\t", " ").split())


def rows(csv_text: str) -> list[list[str]]:
    """The compact rows from the OpenGolf CSV, in the CSV's order. A row without an id, a name or coordinates is
    skipped (none in v2.1.0); the id loses its dashes; coordinates keep 4 decimals (about 11 m)."""
    out = []
    for row in csv.DictReader(io.StringIO(csv_text)):
        course_id = row.get("id", "").replace("-", "").strip().lower()
        name = clean(row.get("name", ""))
        try:
            latitude, longitude = float(row["latitude"]), float(row["longitude"])
        except (KeyError, TypeError, ValueError):
            continue
        if not course_id or not name:
            continue
        holes = row.get("holes", "").strip()
        out.append([course_id, name, clean(row.get("city", "")), clean(row.get("state", "")),
                    holes if holes.isdigit() else "", f"{latitude:.4f}", f"{longitude:.4f}"])
    return out


def body(compact: list[list[str]]) -> bytes:
    """The resource's lines after the header."""
    return "\n".join("\t".join(row) for row in compact).encode("utf-8")


def header(compact: list[list[str]], tag: str = TAG, source: str = SOURCE_SHA256) -> str:
    """`#{format}\\topengolfapi/data {tag}\\tsource-sha256={…}\\trows={n}\\tbody-sha256={…}\\t{attribution}`."""
    digest = hashlib.sha256(body(compact)).hexdigest()
    return "\t".join([f"#{FORMAT}", f"opengolfapi/data {tag}", f"source-sha256={source}", f"rows={len(compact)}",
                      f"body-sha256={digest}", ATTRIBUTION])


def encode(compact: list[list[str]], tag: str = TAG, source: str = SOURCE_SHA256) -> bytes:
    """The resource: raw DEFLATE (no zlib header), which `NSData.decompressed(using: .zlib)` inflates."""
    text = (header(compact, tag, source) + "\n").encode("utf-8") + body(compact)
    compressor = zlib.compressobj(9, zlib.DEFLATED, -15)
    return compressor.compress(text) + compressor.flush()


def decode(resource: bytes) -> tuple[dict[str, str], bytes]:
    """The header's fields and the body, from a resource."""
    text = zlib.decompress(resource, -15)
    first, _, rest = text.partition(b"\n")
    fields = first.decode("utf-8").split("\t")
    info = {"format": fields[0].lstrip("#")}
    for field in fields[1:]:
        key, sep, value = field.partition("=")
        if sep:
            info[key] = value
        elif field.startswith("opengolfapi/data "):
            info["tag"] = field.split(" ", 1)[1]
    return info, rest


def problems(resource: bytes, tag: str = TAG, source: str = SOURCE_SHA256) -> list[str]:
    """Why a resource isn't the pinned release's, untouched; empty when it is (CS-DIR-03)."""
    try:
        info, content = decode(resource)
    except (zlib.error, UnicodeDecodeError) as error:
        return [f"not a course directory: {error}"]
    found = []
    if info.get("format") != FORMAT:
        found.append(f"format is {info.get('format')!r}, expected {FORMAT!r}")
    if info.get("tag") != tag:
        found.append(f"built from OpenGolf {info.get('tag')}, but the tool is pinned to {tag}: run the tool")
    if info.get("source-sha256") != source:
        found.append("the source checksum isn't the pinned release's: run the tool")
    lines = content.split(b"\n") if content else []
    if info.get("rows") != str(len(lines)):
        found.append(f"header says {info.get('rows')} rows, the body has {len(lines)}")
    if info.get("body-sha256") != hashlib.sha256(content).hexdigest():
        found.append("the body doesn't match its checksum: it was edited by hand; run the tool")
    for number, line in enumerate(lines[:50], start=2):
        if len(line.split(b"\t")) != len(COLUMNS):
            found.append(f"line {number} doesn't have {len(COLUMNS)} columns")
            break
    return found


def download(name: str, tag: str = TAG) -> bytes:
    with urllib.request.urlopen(RELEASE.format(tag=tag, name=name), timeout=60) as response:
        return response.read()


def source_csv(path: Path | None) -> str:
    """The CSV text: a local copy of the pinned release, or the release downloaded and checked against SHA256SUMS. A
    local file must be the pinned release's `.csv.gz` (SOURCE_SHA256) or `.csv` (CSV_SHA256): anything else would be
    stamped with the pinned tag and pass `--check`, so it's refused (CS-DIR-03, #307's review)."""
    if path is not None:
        raw = path.read_bytes()
        digest = hashlib.sha256(raw).hexdigest()
        if digest not in (SOURCE_SHA256, CSV_SHA256):
            sys.exit(f"{path.name} isn't OpenGolf {TAG}'s opengolfapi-us.csv(.gz) (SHA-256 {digest[:12]}…); "
                     "pin its release (TAG, SOURCE_SHA256, CSV_SHA256) or use the download.")
        return (gzip.decompress(raw) if digest == SOURCE_SHA256 else raw).decode("utf-8")
    raw = download(ASSET)
    digest = hashlib.sha256(raw).hexdigest()
    sums = download("SHA256SUMS").decode("utf-8")
    listed = {name.strip(): value for value, name in (line.split(None, 1) for line in sums.splitlines() if line.strip())}
    if listed.get(ASSET) != digest or digest != SOURCE_SHA256:
        sys.exit(f"{ASSET} from {TAG} doesn't match SHA256SUMS or the pinned SOURCE_SHA256; not writing anything.")
    return gzip.decompress(raw).decode("utf-8")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if the bundled resource is stale or edited")
    parser.add_argument("--csv", type=Path, help="build from a local copy of the pinned release's opengolfapi-us.csv or .csv.gz (checked) instead of downloading")
    parser.add_argument("--output", type=Path, default=OUTPUT, help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    if args.check:
        if not args.output.exists():
            print(f"{args.output.relative_to(ROOT)} is missing: run tools/make-course-directory.py", file=sys.stderr)
            return 1
        found = problems(args.output.read_bytes())
        for problem in found:
            print(f"{args.output.name}: {problem}", file=sys.stderr)
        return 1 if found else 0
    compact = rows(source_csv(args.csv))
    resource = encode(compact)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(resource)
    shown = args.output.relative_to(ROOT) if args.output.is_relative_to(ROOT) else args.output
    print(f"Wrote {len(compact)} courses from OpenGolf {TAG} to {shown} ({len(resource):,} bytes).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
