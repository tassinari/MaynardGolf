# Maynard Golf

iPhone scorekeeping app for Maynard Golf Club. Open `MaynardGolf.xcodeproj` in Xcode.
Product requirements and architecture are indexed in [docs/README.md](docs/README.md)
and [CLAUDE.md](CLAUDE.md).

## Common commands

```sh
scripts/build.sh selftest        # Python automation tests; no simulator
scripts/build.sh test-unit       # app and UI library unit tests
scripts/build.sh test            # full validation and coverage gate
scripts/screenshots.sh          # App Store captures
scripts/appstore-images.sh      # App Store images from the captures
scripts/build.sh release --dry-run
python3 scripts/clean.py caches  # preview; --apply deletes this category
```

See [scripts/README.md](scripts/README.md) for options and release setup.

## Project layout

| Folder | Contents | Git policy |
|---|---|---|
| `MaynardGolf/`, `MaynardUI/` | App and shared UI source, shipped assets | Tracked |
| `MaynardGolfTests/`, `MaynardGolfUITests/`, `MaynardUITests/` | Tests and fixtures | Tracked |
| `Config/` | Shared build configuration | Tracked; `Secrets.xcconfig` ignored |
| `docs/` | Requirements and project documentation | Tracked |
| `scripts/` | Build, test, release and screenshot automation | Tracked |
| `tools/` | Course-data and artwork preparation | Tracked |
| `Simulation/` | Generated GPX routes used by Xcode | Tracked |
| `appstore/` | App Store image config (`appstore-images.json`) and data docs | Tracked; the generated `appstore.store`, its `.appstore_SUPPORT/` and `avatars/` photos ignored |
| `local/` | Artwork masters, reference material and archived experiments | Ignored; back up separately |
| `build/` | Generated outputs listed below | Ignored |

Generated resources that the app needs stay tracked: `MaynardGolf/CourseImagery/`,
the bundled course directory, asset catalogs and `Simulation/`. A fresh checkout
must build without running the artwork or course-data tools.

## Output and retention

```text
build/
  DerivedData/                  # Debug cache
  OptimizedDerivedData/         # optimized test cache
  ReleaseDerivedData/           # archive cache
  tests/                        # logs, xcresult bundles, coverage
  appstore/
    screenshots/<device>/       # raw captures; replaced on the next device run
    marketing/<display-size>/   # composed listing images
    diagnostics/                # capture logs, attachments and result bundles
  releases/MaynardGolf-<version>-<build>/
                                # archive, export, upload log and release notes
  scratch/                      # disposable experiments
```

`build/` keeps generated files out of source folders and Git. Caches speed up builds;
test bundles explain failures; exports are the deliverables. Retain release archives
and copy the exact submitted listing images into the corresponding release folder.
Back up release folders outside the checkout; Git does not protect ignored files.

`python3 scripts/clean.py tests|caches|diagnostics|scratch` previews one category.
Repeat with `--apply` after stopping builds/tests to remove it. The command never
selects release folders, marketing exports or local inputs. Caches regenerate;
deleted test evidence cannot be recovered by rebuilding.

The December 2026 cleanup preserved earlier experiments in `local/archive/`, artwork
in `local/artwork/`, and loose reference notes in `local/reference/`. Its move manifest
is `local/archive/cleanup-moves.json`. These archives are excluded from automatic cleanup.
Review them separately before deleting; older experimental recipes may depend on
files outside this repository.

Firebase configuration and Xcode Cloud configuration should be reviewed as deployment
source, separately from cache cleanup. Personal `xcuserdata` and Firebase caches are ignored.
