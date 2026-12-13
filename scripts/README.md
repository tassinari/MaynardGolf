# scripts

Command-line tools for building and testing MaynardGolf (story #99). They run on a Mac with Xcode
and the macOS system Python 3 (standard library only; nothing to install). `release` also uses `openssl` (built into macOS).

## Output and cleanup

All generated outputs are ignored under `build/`; [the root README](../README.md)
explains the folder layout and retention policy. Test reports are under `build/tests/`,
App Store images under `build/appstore/`, and archives under versioned `build/releases/`
folders. Release refuses to overwrite an existing archive or export.

`python3 scripts/clean.py tests|caches|diagnostics|scratch` previews one category;
`--apply` deletes it. Stop builds/tests first. Release archives, marketing exports,
local screenshot stores, artwork masters and archived experiments are never selected.

## Prerequisites
- Xcode with an **iOS 27** simulator runtime and an **iPhone 18 Pro** simulator (the app targets iOS
  26, X-12). Any other device works with `--device` / `--os`.
- `python3` (the one in `/usr/bin` is fine).

## `build.sh`

```sh
scripts/build.sh test        # self-tests, unit + UI tests on iPhone 18 Pro, coverage gate, lint
scripts/build.sh test-unit   # MaynardGolfTests + MaynardUITests; coverage is printed, not gated
scripts/build.sh test-optimized  # the same unit tests in an optimized (Release) build
scripts/build.sh test-ui     # UI tests only; coverage is printed, not gated
scripts/build.sh lint        # build, then String Catalog lint only
scripts/build.sh selftest    # this folder's own unit tests
scripts/build.sh release     # test, archive, upload to TestFlight (see Release below)
```

Options: `--device NAME` (default `iPhone 18 Pro`), `--os MAJOR[.MINOR]` (default `27`, the newest
installed 27.x runtime), `--udid UDID` to name an exact simulator, and `--devices "NAME,NAME"` to
also run the UI tests on each of those devices (newest runtime that has it), for example
`--devices "iPhone 17e,iPhone 18 Pro Max"` to check the smallest and largest screens (X-19).
`--workers N` runs the UI tests on N clones of the simulator at once (default `3`; `1` runs them one
at a time, which is easier to debug). The unit tests always run on the device itself.
`--skip-testing TARGET/SUITE/TEST` excludes one test (repeatable) and is forwarded to `xcodebuild`.
Local commands exclude nothing by default. A run with exclusions does not record a full-suite pass
for automatic reuse by `release`.

`test` is what runs before every PR (TS-CI-01). Its steps:
1. **Self-tests** of these scripts (`python3 -m unittest`). They include `tools/make-gpx.py`'s, and fail when
   the GPX files in `Simulation/` no longer match the course data (`python3 tools/make-gpx.py` rewrites them),
   and `tools/make-course-directory.py`'s, which fail when the bundled course list isn't the OpenGolf release the
   tool is pinned to (20-course-search CS-DIR-03; see Release below). `test_entitlements.py` fails when the app loses
   its WeatherKit entitlement, which no other test can notice.
2. **Unit and UI tests** in one `xcodebuild test` run on iPhone 18 Pro, with coverage on, plus the
   UI tests on each `--devices` device if given. Logs and result bundles go to `build/tests/test.log` /
   `build/tests/test.xcresult` (and `build/tests/test-<device>.*`). Tests come from the shared
   test plan `MaynardGolf.xctestplan` (coverage on). The unit targets run one at a time; the UI tests
   run in parallel on `--workers` clones of the simulator (the plan marks only `MaynardGolfUITests`
   parallelizable). Clones also mean a run never shares a simulator with another checkout's run.
   Then the **unit tests again in an optimized build** (`test-optimized`, TS-CI-04): Release
   configuration, as TestFlight ships, with `ENABLE_TESTABILITY=YES` for `@testable import` and `DEBUG`
   defined for MaynardUI's catalog tests. It builds in `build/OptimizedDerivedData` and logs to
   `build/tests/test-optimized.log`; a failure fails the run (exit 1). *Why: a SwiftData `#Predicate` on a
   generic model's protocol property traps only when optimized; it passed every Debug test and crashed
   TestFlight 1.2 (637) on launch (#407).*
3. **Coverage gate** (`coverage_gate.py`): prints coverage per target and per gated group, and
   fails when a group is under its minimum (TS-UT-02, TS-CI-02). It also writes
   `build/tests/test-coverage.md`, a table to paste into the PR description (TS-CI-03). The old table
   is deleted first, and the script only points you at it when tests and coverage passed.
4. **Color literal lint** (`hex_lint.py`): fails on hex color strings and `Color(red:)` /
   `UIColor(red:)` literals in `MaynardGolf/` and `MaynardUI/` (tests aren't scanned), and on palette
   colors (`Color.palette`, `DSPaletteColor`) anywhere but `MaynardUI/Tokens/` and `MaynardUI/Catalog/`.
   Colors come from the MaynardUI semantic tokens, `Color.ds.<role>` (00-design-system §3, DS-CL-04).
5. **String Catalog lint** (`catalog_lint.py`), for the app's `Localizable.xcstrings` and MaynardUI's
   `MaynardUI/Resources/Localizable.xcstrings`: fails on strings used in code but missing from
   `Localizable.xcstrings`, and on catalog entries that are stale or no longer used. An entry
   without a translator comment is a warning (X-01). It's skipped, and says so, when the build
   failed.
6. **Pass record:** when everything passed and the tree was clean (by the release rule) from
   start to end, the tree's hash goes in `.git/maynardgolf-tested/`, so `release` can skip testing
   the same source again.

A failed self-test stops the run. After that, every step runs even when an earlier one fails,
then a summary prints. **Exit codes:**

| Code | Meaning |
|---|---|
| 0 | everything passed |
| 1 | a test failed (or a self-test, or the build) |
| 2 | coverage is below the gate |
| 3 | String Catalog or color literal lint failed |
| 4 | release failed: missing key, dirty tree, archive or upload (`release` only) |
| 64 | usage error |

When more than one step fails, the lowest code wins. Everything the script writes is under
`build/`, which git ignores.

## Release (TestFlight, #98)

**Before every release, refresh the course list** (20-course-search CS-DIR-03): the app never downloads it, so a new
OpenGolf release reaches users only through an app release. Pin the newest release in `tools/make-course-directory.py`
(`TAG`, `SOURCE_SHA256`), run `python3 tools/make-course-directory.py` and commit the resource with the tool;
`tools/README-course-directory.md` has the steps. The self-tests fail until they match.

```sh
scripts/build.sh release --dry-run     # every check, then prints each step; uploads nothing
scripts/build.sh release               # tests, archive, upload, tag, What to Test
scripts/build.sh release --skip-tests  # same, without `build.sh test` (e.g. just ran it)
```

### One-time setup: the App Store Connect API key
1. In App Store Connect › Users and Access › Integrations › App Store Connect API, create a key
   with the **App Manager** role (or use an existing one). Download the `.p8` (only possible once).
2. Keep it **outside the repo** (`*.p8` is also in `.gitignore`; the script refuses a key inside
   the repo):
   ```sh
   mkdir -p ~/.appstoreconnect/private_keys && chmod 700 ~/.appstoreconnect ~/.appstoreconnect/private_keys
   mv ~/Downloads/AuthKey_<KEY_ID>.p8 ~/.appstoreconnect/private_keys/
   chmod 600 ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8
   ```
3. Put its values in `~/.appstoreconnect/maynardgolf.env` (mode 600, never committed):
   ```sh
   ASC_KEY_ID=<key id>
   ASC_ISSUER_ID=<issuer id>
   ASC_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8"
   ```
   Variables already in the environment win (handy for CI); `ASC_ENV_FILE` points at another file.
   A missing value or key file fails with exit code 4 and names what's missing.

### GitHub Actions secrets

In the repository's **Settings → Secrets and variables → Actions**, add:

| Secret | Value |
|---|---|
| `ASC_KEY_ID` | App Store Connect API key ID |
| `ASC_ISSUER_ID` | App Store Connect issuer ID |
| `ASC_PRIVATE_KEY` | Entire downloaded `.p8` file, including BEGIN/END lines and real line breaks |

Pass the secrets as environment variables on the release step (do not interpolate them into shell commands).
This example assumes a required test job has already passed for the same commit:

```yaml
- name: Archive and upload to TestFlight
  env:
    ASC_KEY_ID: ${{ secrets.ASC_KEY_ID }}
    ASC_ISSUER_ID: ${{ secrets.ASC_ISSUER_ID }}
    ASC_PRIVATE_KEY: ${{ secrets.ASC_PRIVATE_KEY }}
  run: scripts/build.sh release --skip-tests
```

The complete workflow is [`.github/workflows/testflight.yml`](../.github/workflows/testflight.yml).
It runs automation self-tests and the app/MaynardUI unit tests in optimized Release only
on pull requests into `main`, including updates to the PR branch. Pushes and merges into `main`
do not trigger this workflow. Manual runs default to tests only. To release, select **Actions →
TestFlight → Run workflow**, choose `main`, and explicitly enable **upload_to_testflight**. Only
that combination can archive and upload, after the unit-test job passes for the same commit.
Merging this workflow does not create a TestFlight build.

The hosted Release unit run excludes all current hardware-sensitive timing/performance tests:

- `BundleCourseDirectoryTests.theBudgetOnTheFullList()` — course loading and search budgets.
- `HandicapManagerTests.twoHundredRoundsAreFast()` — handicap, breakdown and history budgets.
- `RoundPDFFidelityTests.renderIsFast()` — PDF rendering budget.

These tests remain enabled in local runs. Keep the workflow exclusion list current when adding
performance tests. GitHub runs correctness tests, including screenshot-store protection, search
results, handicap calculations, PDF content/fidelity, and timeout/cancellation behavior. Test
waits used to observe asynchronous behavior are not performance benchmarks and remain enabled.

Both jobs use GitHub-hosted `xcode-27` with Xcode 27.2, matching the local compiler. Tests use
iPhone 18 Pro on the newest installed iOS 27 runtime. When GitHub retires that
Xcode/runtime, update `DEVELOPER_DIR` and the simulator options together. Full history and tags
are checked out for build numbering and notes; the release job has `contents: write` for `build/N`
tags. Release jobs share a concurrency group so GitHub uploads cannot overlap (GitHub may replace
older pending runs). This does not coordinate local or Xcode Cloud uploads; use one release path
at a time. The same source commit can receive another build number after a previous upload.

The release job creates an unlocked temporary default keychain for Xcode automatic signing and
removes it afterward. The App Store Connect key must have access to the app and permission to
manage signing assets, including cloud-managed distribution certificates; the workflow uses the
existing `-allowProvisioningUpdates` authentication flags. No Apple ID password is used. The first manual
hosted release is the verification of this team's certificate/profile access; signing failures are
reported in the retained archive/upload logs. A fresh runner may create a development signing
certificate; check certificate creation after that run and configure a reusable imported signing
identity before enabling repeated uploads if needed. TestFlight groups and CloudKit Production schema
remain configured in Apple's services.

Test diagnostics and coverage are retained for 14 days. Release archives (including dSYMs), notes,
and upload logs are packaged as a tarball and retained for 30 days, including on failure when
available. Download and back up archives outside GitHub before retention expires. The release job
skips duplicate tests because its required unit-test job passed for the same commit.
GitHub does not run UI tests, lint, or the combined coverage gate. The Release result bundle includes
partial-suite unit coverage, without enforcing the full-suite thresholds. Run `scripts/build.sh test`
locally for UI tests, lint, and the combined coverage gate before a release.

The script writes `ASC_PRIVATE_KEY` to a mode-600 file in a private temporary directory outside the
checkout and deletes that directory on exit, including failures. Use either `ASC_PRIVATE_KEY` or
`ASC_KEY_PATH`, not both. Existing local key-file setup still works; explicit environment credentials
win over the fallback env file. The API key is separate from the runner's signing identity: signing
must also be configured and verified on the runner before unattended releases work.

The Mac also needs the team's signing set up in Xcode (team `N2Z455V6H8`, automatic signing). The
key lets `xcodebuild` create or update the distribution certificate and profiles itself
(`-allowProvisioningUpdates`).

### What `release` does
1. **Key check:** asks App Store Connect for the app (`org.tassinari.MaynardGolf`) with the key.
2. **Clean tree:** refuses any change to a tracked file, and untracked files in `MaynardGolf/`,
   `MaynardUI/`, `Config/` or `scripts/` (they'd change the build). Other untracked files, such as
   Xcode's `xcshareddata/xcodecloud/`, are ignored. A build has to be reproducible from the commit
   it tags. A note prints when you aren't on `main`.
3. **Tests:** `build.sh test` (with any `--device` / `--workers` options), unless `--skip-tests`, or
   unless this exact source already passed: every `build.sh test` that passes on a clean tree records
   the tree's hash in `.git/maynardgolf-tested/` (shared by worktrees, never committed). A PR merged
   without other changes on `main` has the tree its branch passed with, so the release doesn't
   test it a second time. `--retest` runs the tests anyway. A failure stops the release with that
   step's exit code.
4. **Build number:** `git rev-list --count HEAD`, but always above the newest build already in App
   Store Connect (v1 uploaded builds 1…12). It's passed to `xcodebuild` as
   `CURRENT_PROJECT_VERSION`, so nothing in the repo changes. The marketing version is
   `MARKETING_VERSION` in `Config/App.xcconfig` (1.2, X-18). An existing `build/N` tag stops it.
5. **What to Test notes** (`build/releases/MaynardGolf-<version>-<build>/release-notes.txt`): the `feat:` and `fix:` commit subjects since
   the last `build/*` tag, as "New: …" / "Fixed: …" lines (25 at most, then "…and N more").
6. **Archive** a Release build to `build/releases/MaynardGolf-<version>-<build>/MaynardGolf.xcarchive` (log: `build/releases/MaynardGolf-<version>-<build>/archive.log`).
7. **Export and upload** with `ExportOptions.plist` (`app-store-connect`, `destination = upload`;
   Xcode doesn't touch the build number). Log: `build/releases/MaynardGolf-<version>-<build>/upload.log`.
8. **Tag** the commit `build/N` and push the tag.
9. **What to Test:** waits (up to 20 minutes) for App Store Connect to list the build, then sets
   the notes in en-US. If it times out, the upload still counts; paste the notes by hand.

The build then processes in App Store Connect for a while before it shows in TestFlight. It
doesn't stop at "Missing Compliance": `Config/App.xcconfig` sets
`ITSAppUsesNonExemptEncryption = NO` (the app only uses exempt HTTPS and CloudKit encryption). Who gets
it (testers, groups) is set up there, as part of #103.

`asc.py` (the App Store Connect API calls, signed with the key through `openssl`) and `release.py`
(build number, clean-tree rule, notes) are the helpers; both have unit tests here.

## `coverage.json`
The gate's rules. Each group names an xccov target, a minimum percentage and `include` /
`exclude` globs relative to the repo root (`fnmatch`; `*` also crosses `/`).

- **v2 app code**: all Swift under `MaynardGolf/` at **90 %**, excluding preview data and the
  app entry point.
- Add a group at **100 %** for each pure-logic folder (formatters, scorecard model, score entry,
  handicap calculator) in the story that creates it.
- A group that matches **no files fails**, unless it sets `"allowEmpty": true`. "v2 app code"
  sets it only until the first v2 source file lands; remove it then.
- The gate also fails when none of a target's files are under the repo root. Paths are compared
  after resolving symlinks, so a path mismatch can't pass at 0/0 lines.

Coverage counts unit and UI tests together, which is why only `test` is gated.
`test-unit` includes both the app and design-system unit targets. Its report and `test-ui`'s report
are labeled partial-suite coverage: neither can establish whether the combined coverage gate passes.
Use `build/tests/test-coverage.md` from `scripts/build.sh test` for the PR coverage table.

## App Store screenshots (`screenshots.sh`, #400)

```sh
scripts/screenshots.sh                                         # the listing's six shots on iPhone 18 Pro Max
scripts/screenshots.sh --types homeScreen,hole4,scoreEntry,roundDetail
scripts/screenshots.sh --types playerCard --appearance both    # Light and Dark
scripts/screenshots.sh --devices "iPhone 18 Pro Max,iPhone 18 Pro"
scripts/screenshots.sh --store ~/Desktop/my.store              # another store instead of appstore/appstore.store
scripts/screenshots.sh --seed                                  # the made-up appStore seed instead
scripts/screenshots.sh --types all                             # every screen (hole1 and hole4 for hole<N>)
scripts/screenshots.sh --list                                  # every screenshot type
```

**Types** (`ScreenshotUITests.ScreenshotType`): `homeScreen`, `hole<N>` (Hole play on hole N of the round in
progress, e.g. `hole4`), `scoreEntry`, `courseMap`, `scorecard`, `roundDetail`, `playerCard`, `handicap`,
`newRound`, `allRounds`, `allPlayers`, `settings`. `all` stands for every one in that order (13 shots), with
`hole1` and `hole4` for `hole<N>`; combined with others (`all,hole7`) they follow it, and a type named twice is shot once. Hole play, Enter score and Course map use the round in progress;
Scorecard and Round detail the latest finished match; Player card and Handicap the marquee golfer. To add a screen,
add a case to the enum (how it's opened, any taps, the identifier that means it's ready) and its name to `TYPES`
in `screenshots.py`; the self-test checks the two lists agree.

**What it does,** per device: boots the simulator, overrides the status bar (9:41, full battery and signal), runs
`MaynardGolfUITests/ScreenshotUITests` with the request in `TEST_RUNNER_SCREENSHOT_*` variables, clears the status
bar, exports the attachments from `build/appstore/diagnostics/screenshots-<device>.xcresult` and writes
`build/appstore/screenshots/<device>/<NN>-<type>[-dark].png`. Then it checks every PNG's pixel size against the sizes App
Store Connect accepts (and that it has no alpha channel). The log is `build/appstore/diagnostics/screenshots-<device>.log`. Exit codes:
0 done, 1 a shot failed (missing screen, store that won't open, build failure), 2 a size or alpha problem, 64 usage.

**Data.** By default `appstore/appstore.store` (Mark Tassinari, Scottie, Phil and Tiger; [appstore/README.md](../appstore/README.md)),
or the `appStore` seed (`AppStoreFixture`: six made-up golfers) with `--seed`. Both have a match in progress on
hole 4. The store and the photos it's made from are gitignored (real photos; the repository is public), so each Mac
makes its own: when the file is missing, `screenshots.sh` runs `make-appstore-store.sh` first.
`--store FILE` shows a SwiftData store file instead, through `-screenshotStore` (12-data-model DM-TS-80): the app
opens a copy without CloudKit and never writes the file. To make one from real play, play some rounds on a
simulator, then copy its live store (and `-wal` / `-shm`) out, with the hidden `.MaynardGolf_SUPPORT` folder beside
it: large player photos are stored there, not in the file, and without it players show their initials. It carries
real names:

```sh
app=$(xcrun simctl get_app_container booted org.tassinari.MaynardGolf data)
cp "$app/Library/Application Support/MaynardGolf.store"* ~/Desktop/
cp -R "$app/Library/Application Support/.MaynardGolf_SUPPORT" ~/Desktop/   # absent until a large photo is saved
```

The folder is named after the store: keep it next to the file and rename both together (`appstore.store` needs
`.appstore_SUPPORT`).

**On a phone** (review at the phone's size; the status bar can't be overridden). Install a Debug build from
Xcode, then:

```sh
xcrun devicectl device copy to --device <udid> --domain-type appDataContainer \
  --domain-identifier org.tassinari.MaynardGolf --source appstore.store --destination Documents/appstore.store
xcrun devicectl device copy to --device <udid> --domain-type appDataContainer \
  --domain-identifier org.tassinari.MaynardGolf --source .appstore_SUPPORT --destination Documents/.appstore_SUPPORT
xcrun devicectl device process launch --device <udid> org.tassinari.MaynardGolf -- \
  -screenshotStore appstore.store -uiTestFixedDate 2026-06-01T15:00:00Z -uiTestRoute playerCard -uiTestRoutePlayer marquee
```

A relative `-screenshotStore` path is in the app's Documents folder. The phone's live store and iCloud data aren't
opened. On a simulator, `xcrun simctl launch booted org.tassinari.MaynardGolf -screenshotStore /abs/path.store …`
works the same way. Without the runner, `-uiTestSeed appStore` shows the seed.

## App Store images (`appstore-images.sh`, #400)

Puts screenshots in a phone on the design canvas's "App Store 1 — Score together" artboard
(`project/AS-1-Score.dc.html`): a colored background, an uppercase chip and a headline above the phone, which runs off
the bottom edge. Every image is drawn into a bitmap of exactly the size asked for, opaque RGB at 72 dpi, and its PNG
header is read back and checked. `--size` picks it: `1320x2868` (default, the iPhone Pro Max's own 6.9" size),
`1290x2796` or `1260x2736` (6.9"), `1284x2778` or `1242x2688` (6.5"), `1206x2622` or `1179x2556` (6.1"/6.3"); other
sizes are refused. App Store Connect's drop area names the sizes its slot takes; when it asks for the iPhone 6.1" or
6.3" displays, upload the `1206x2622` set. Which folder goes where: 6.9" `build/appstore/marketing/6.9/`, 6.3" `build/appstore/marketing/6.3/`,
6.5" `build/appstore/marketing/6.5/` (with the `--out` folders below). The artboard is
1290×2796; another size draws the same layout scaled to its width, so only how much of the phone's bottom shows changes.

```sh
scripts/screenshots.sh --types all       # the screenshots, iPhone 18 Pro Max → build/appstore/screenshots/iPhone-18-Pro-Max/
scripts/appstore-images.sh               # appstore/appstore-images.json → build/appstore/marketing/6.9/NN-<headline>.png
scripts/appstore-images.sh --config my.json --out ~/Desktop/listing
scripts/appstore-images.sh --size 1206x2622 --out build/appstore/marketing/6.3   # the 6.1"/6.3" set
scripts/appstore-images.sh --size 1242x2688 --out build/appstore/marketing/6.5   # the 6.5" set
scripts/appstore-images.sh --colors      # the colors a screen may use, with their hex values
```

The config is `{"output": "…", "screens": [{"color", "chipText", "headline", "img"}, …]}`: `color` is a Fairway C
palette color (a `DSPaletteColor` case; its hex is read from MaynardUI's asset catalog), `img` a screenshot path
relative to the config file or absolute, `output` optional (default `build/appstore/marketing/6.9`). A dark color gets the
artboard's white headline and a white chip in the background color; a light one gets them in `gray900`, like the
light artboards. Images are numbered in config order; earlier numbered images in a folder under `build/` are removed
first. Exit codes: 0 done, 1 drawing failed, 2 a size or alpha problem, 64 a usage or config error.

`appstore_images.py` reads the config, checks it (unknown colors list the valid ones) and checks the PNGs;
`appstore_images.swift` draws with AppKit and CoreText, so the headline is SF Pro as on the artboard. The geometry is
the artboard's, in `Layout` at the top of the Swift file; change it there when the artboard changes. Tests:
`scripts/tests/test_appstore_images.py`.

## Other scripts
- `coverage_gate.py REPORT.json [--config] [--root] [--markdown FILE] [--report-only]`
- `catalog_lint.py --catalog FILE --derived-data DIR [--target MaynardGolf] [--fix]` reads the
  `*.stringsdata` files Xcode writes while building. It counts only files in the target's
  `MaynardGolf.SwiftFileList` (the compiler's input), so leftovers from deleted or moved files
  don't count. `--fix` adds strings found in code (with the code's comment) and removes unused
  ones, keeping `manual` entries (keys looked up at run time, such as local rules). Run it after a
  build, then add a translator comment to anything new.
- `simulator.py [--name] [--os]` prints the UDID `build.sh` uses.
- `make-appstore-store.sh` rebuilds `appstore/appstore.store` (four golfers, 25 rounds, target handicap indexes,
  photos from `appstore/avatars/`): it runs the `AppStoreStoreWriter` unit test with `APPSTORE_STORE_OUT` set, then
  folds the WAL into the file. The store and photos stay local (gitignored). `--help`; details in [appstore/README.md](../appstore/README.md).
- `screenshots.py` is `screenshots.sh` (above); its helpers (types, size table, PNG check) are tested in `scripts/tests/test_screenshots.py`.
- `asc.py check|latest-build|whats-new --bundle-id ID …` and `release.py build-number|dirty|notes`:
  the release helpers (`--help` on each).

Their tests and fixture reports are in `scripts/tests/`.

## CloudKit development schema (IC-DM-08, #92)

Enable the iCloud CloudKit container `iCloud.org.tassinari.MaynardGolf` and push capability
for the app ID in the Developer portal; regenerate signing profiles. Run a Debug build
on a signed-in device with `-initializeCloudKitSchema` once, then remove the argument.
The Core Data bridge unloads its store before SwiftData opens it. Release builds contain
no schema initializer. Verify all six record types in CloudKit Console and deploy the
development schema to Production before TestFlight / App Store release. Changes after
release must be additive. Publish the updated repository privacy policy to the policy site.
Two-device restore, offline edits, account changes, deletes and marquee races require
the IC-TS-06/07 TestFlight checklist; simulator tests never contact iCloud.
