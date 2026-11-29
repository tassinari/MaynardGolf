# make-course-directory.py

Writes `MaynardGolf/CourseSearch/CourseDirectory.tsv.deflate`, the course list Find course searches on the device
(20-course-search CS-DIR, story #287, #297). Its source is the [OpenGolf dataset](https://github.com/opengolfapi/data)
(**ODbL 1.0**): the resource is a derivative database, so it carries the attribution in its header, the app shows it in
Settings › About, and this tool (how it was made) stays in the repository.

## Every release
The app never downloads the list; it changes only with app releases (CS-DIR-03).

1. Find the newest release at https://github.com/opengolfapi/data/releases and copy the `opengolfapi-us.csv.gz` and
   `opengolfapi-us.csv` lines from its `SHA256SUMS`.
2. In the tool, set `TAG`, `SOURCE_SHA256` (the `.csv.gz`) and `CSV_SHA256` (the `.csv`) to them.
3. `python3 tools/make-course-directory.py`: downloads the release, checks it, rewrites the resource.
4. Commit the tool and the resource together. `scripts/build.sh selftest` (part of `scripts/build.sh test`) fails until
   the resource matches the pinned release.

## Commands
```sh
python3 tools/make-course-directory.py              # download the pinned release, rewrite the resource
python3 tools/make-course-directory.py --check      # exit 1 if the resource is stale or was edited (no network)
python3 tools/make-course-directory.py --csv FILE   # build from a local copy of the pinned release's opengolfapi-us.csv or .csv.gz
                                                    # (refused unless its SHA-256 is the pinned release's)
```

## Format (CS-DIR-02)
Raw DEFLATE (no zlib header; `NSData.decompressed(using: .zlib)` inflates it) of UTF-8 lines. The first is the header:
`#MaynardGolf course directory 1`, `opengolfapi/data {tag}`, `source-sha256=…`, `rows=…`, `body-sha256=…` and the
attribution, tab-separated. Then one course per line: id (32 hex digits, no dashes), name, city, state, holes (empty when
unknown), latitude, longitude (4 decimals), tab-separated. Unknown header fields are ignored; a new layout raises the format
number, which `CourseDirectoryStore` checks. Self-tests: `scripts/tests/test_make_course_directory.py`.
