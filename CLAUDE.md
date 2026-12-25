# CLAUDE.md

Guidance for Claude Code (and people) working in this repository. Every non-obvious rule
says **why**, and names the issue or PR that produced it where there is one. Keep the
reason when you edit a rule: a rule without one gets "simplified" away.

## Project at a glance

Maynard Golf is an iPhone scorekeeping app for Maynard Golf Club. It is being rebuilt
("v2", the project name). Its first App Store release was **version 1.2** (2026-12-11); the next
is **1.2.2** (docs/README.md X-18). `MARKETING_VERSION` is in `Config/App.xcconfig`.

- **Source of truth for v2:** `docs/requirements/` (one file per screen or system, every
  requirement has an ID) and `docs/README.md` (index + cross-cutting rules X-01…X-23).
- **Design:** the canvas at https://claude.ai/artifact/S7TQE9RtU8K2aRWSNeDvz3. Artboards
  win over prose when they disagree, unless a requirement says otherwise in italics. The app
  uses the **Fairway C** design system: pages "Design system C" (tokens, type, components) and
  "iPhone C" (every screen). The older pages ("Design system", "iPhone", "B") have the same
  layouts in earlier colors; take layout from any of them, color and type only from C.
- **Work items:** GitHub issues in `tassinari/MaynardGolf`, project "v2" (#4). Each
  `[Story]` issue has sub-issues, acceptance criteria, UI tests and a requirements
  coverage table. Implement a story's sub-issues; cite requirement IDs in PRs.
- **Data model diagram:** `docs/data-model.drawio`.

## Build & Test

GitHub Actions `testflight.yml` runs automation self-tests and optimized Release unit tests only
when a PR into `main` is
opened, reopened, or updated, using Xcode 27.2 and iPhone 18 Pro / iOS 27. Pushes and merges into
`main` do not trigger a TestFlight build. Manual runs default to tests only; uploading requires
selecting `main` and explicitly enabling `upload_to_testflight`, after which tests must pass
before the archive/upload job runs. UI tests, lint, and the combined coverage gate run locally
through `scripts/build.sh test`; hosted unit coverage is partial-suite reporting only.
GitHub excludes performance/timing budgets for course search, handicap calculation, and PDF rendering
from the hosted Release run. Keep new performance tests in the workflow exclusion list; local
runs retain all benchmarks. Correctness tests, including timeout/cancellation behavior, remain enabled. Signing setup and artifacts are documented in `scripts/README.md`.

**Use `scripts/build.sh`** (details in `scripts/README.md`). It picks an iPhone 18 Pro simulator on
the newest iOS 27 runtime (the app targets iOS 26, X-12), boots it, and keeps logs and result bundles under `build/`.

```bash
scripts/build.sh test        # before every PR: unit + UI tests, coverage gate, String Catalog lint
scripts/build.sh test-unit   # the usual inner loop (coverage printed, not gated)
scripts/build.sh test-optimized  # unit tests in an optimized Release build (test runs it too, #407)
scripts/build.sh test-ui     # UI tests only (slow; when the change touches UI or flows)
scripts/build.sh lint        # String Catalog lint only
scripts/build.sh release     # TestFlight upload (--dry-run first); key setup in scripts/README.md
scripts/screenshots.sh --types homeScreen,hole4,scoreEntry  # App Store screenshots → build/appstore/screenshots/ (#400)
scripts/make-appstore-store.sh  # rebuild appstore/appstore.store, the screenshots' data; local only, gitignored (appstore/README.md)
scripts/appstore-images.sh      # App Store images: screenshots on the AS-1 artboard → build/appstore/marketing/6.9/, 1320×2868 (--size; appstore/appstore-images.json)
```

Exit codes: 0 pass, 1 test failure, 2 coverage below the gate, 3 lint failure, 4 release
failure. The App Store Connect key (`.p8`) and its IDs live in `~/.appstoreconnect/`, never in
the repo. Paste
`build/tests/test-coverage.md` into the PR body (TS-CI-03). For a single suite, call `xcodebuild`
directly with the simulator `scripts/simulator.py` prints:

```bash
xcodebuild test -scheme MaynardGolf -destination "id=$(python3 scripts/simulator.py)" \
  -only-testing:MaynardGolfTests/AppShellTests
```

To try GPS features without the course, run from Xcode and pick a spot (Hole 3 Tee, Hole 3 Approach, Hole 3 Walk…) from the
debug bar's Simulate Location arrow; `Simulation/README.md` has the details. Any other coordinate: the Simulator's
Features › Location › Custom Location….

App Store screenshots: the screens are the `ScreenshotUITests.ScreenshotType` enum (`--list`; `--types all` takes every one); data is the `appStore`
seed (made-up golfers, never real names) or `--store FILE` (`-screenshotStore`, a copy, no CloudKit). A new screen is a
new enum case plus its name in `scripts/screenshots.py`'s `TYPES`; scripts/README.md has the rest.

The deployment target lives in `Config/Shared.xcconfig`. New pure-logic folders get a 100 %
group in `scripts/coverage.json` in the story that creates them.

### Testing rules (docs/requirements/testing-standards.md)
- **Swift Testing** (`@Test`, `#expect`) for new tests; parameterized tests for tables.
- **≥ 90 % line coverage** for v2 code, **100 %** for pure logic (formatters, scorecard
  model, score entry, handicap calculator). Report coverage per target, never one blended
  number: view code drowns the signal.
- New or changed models always get unit tests, with an in-memory `ModelContainer`, one per
  test.
- UI tests subclass `MaynardUITestCase`, find elements by `accessibilityIdentifier` (never
  localized text) and launch with a seed and mocks (`Options`).
- **No accessibility testing.** Don't add accessibility audits, Dynamic Type or VoiceOver
  tests, and don't report missing ones in reviews. `accessibilityIdentifier` stays: it's how
  UI tests find elements, not an accessibility check.
- **UI tests run on iPhone 18 Pro only** (the `build.sh` default). Don't run them on every device;
  add `--devices "iPhone 17e,iPhone 18 Pro Max"` only when a change affects layout across sizes.
- **UI tests run in parallel** on 3 clones of the simulator (`--workers N`; `--workers 1` for one at
  a time when debugging). Every UI test must stand alone: its own `launch` and seed, nothing left
  for the next test. *Why: run serially they took 30 minutes, 32 s a test.*
- **UI tests check what only a running app can show**: navigation, sheets, gestures and wiring. A
  rule a view model or pure type decides (validation, limits, defaults, formatting) is unit-tested
  there and not repeated through the UI. Open a screen directly (`-uiTestRoute`,
  `-uiTestCatalogSection`) instead of scrolling or tapping your way to it.
- **Never claim green without the counts.** Quote passed / failed numbers.
- **Flakes:** re-run the failing suite alone before calling it a regression. Hundreds of
  failures across every suite point at the environment (simulator, a concurrent run), not
  the code. Run test suites one at a time.
- **XCUITest lists accessibility-hidden elements** (iOS 27 simulator), and `opacity(0)` or `clipShape` don't remove
  them or shrink a container's frame. A view kept alive while off screen (the score board's pages, #209) sets its
  identifier only while shown, and a tap target's identifier goes on the visible part, not a container that also
  holds hidden content. *Why: `assertMissing` passed and a tap missed the card until this was done.*
- **Never write a SwiftData `#Predicate` against a generic model type** (`Model: SyncRecord`) on a protocol
  property: optimized builds can't map the key path and trap (`Couldn't find \Player.<computed …>`). Build
  the predicate on the concrete model (`SyncRecord.withIDs`). *Why: it passed every Debug test and crashed
  TestFlight 1.2 (637) on launch once CloudKit imported data (#407); `build.sh test` now also runs the unit
  tests optimized (TS-CI-04).*
- **Distrust tests that pass vacuously** (file not in the target, asserting only that a
  call happened). See a new assertion fail once before trusting it.

## Architecture: MVVM with composition and dependency injection

This is the required architecture for all v2 code.

- **MVVM.** Views are SwiftUI and hold no business logic. Each screen has an `@Observable`
  ViewModel (never `ObservableObject`) that turns model data into display values. Logic
  that can be pure (scorecard model, score entry, handicap, round summaries, PDF model)
  lives in plain value types the ViewModel calls, so it's tested without UI.
- **Composition over inheritance.** Build screens from small views and MaynardUI
  components; build behavior from small types passed in. No base-class ViewModels, no
  subclassing for reuse.
- **Dependency injection.** Every dependency (repositories, `CourseProvider`,
  `HandicapManager`, weather, location, haptics, clock, iCloud, file system, settings) is a
  protocol passed in through `init`, defaulting to the live implementation. One dependency
  container builds the live graph at app start; tests and previews build theirs with fakes.
  No singletons reached from inside a type, no `Date()` or `UserDefaults.standard` in logic.
  *Why: everything must be testable with fakes and previewable with fixed data
  (TS-UT-04, TS-VS-05).*
- **Data:** SwiftData (`MaynardSchemaV1`), synced through the user's private CloudKit
  database. Views get value snapshots, not live `@Model` objects, wherever work happens
  off the main actor (12-data-model DM-SC-07).
- **Updates through observation.** Screens update by observing ViewModels and managers.
  Don't add `NotificationCenter` refreshes; v1's `refreshListener` / `didImport` go away.
- **Error boundaries.** Persistence and service failures are caught at the ViewModel or
  manager, shown with a way to retry, and never swallowed in an empty `catch`.
- **UI library.** Screens use only the `MaynardUI` framework's components and tokens: colors
  as `Color.ds.<role>` (semantic tokens only), type as `.dsFont(.title)`, materials as
  `.dsGlass()` / `.dsScrim()`. No hex or RGB literals and no palette colors: the palette
  (`DSPaletteColor`) is internal to MaynardUI, and `scripts/hex_lint.py` fails on it outside
  `MaynardUI/Tokens/` and `Catalog/` (DS-CL-04). A color with a new purpose gets a new role in
  `ColorTokens.swift` with Light and Dark values; never reach for a raw color, which also breaks
  Dark mode. *Why: changing the look to Fairway C touched ~100 call sites that used palette colors
  directly.* The DEBUG catalog (`-uiTestCatalog`) shows every token and component.
- **Device-agnostic layouts.** iPhone only for 1.2, but no hard-coded screen sizes or
  device checks (X-19).
- Explain **why** before introducing a new protocol, abstraction or pattern.
- Use the `swiftui-pro` skill for any SwiftUI work.

### Where things live (Foundation, #14)
- `MaynardGolf/LaunchScreen.storyboard` and `Assets.xcassets/LaunchArtwork.imageset`: the approved golf-ball/M launch
  artwork (DS-BR-03), aspect-fill to the full screen. `Config/App.xcconfig` selects the storyboard; never add a timed
  in-app splash view.
- `MaynardGolf/App/`: `AppModel` (launch: leftover cleanup, store, error state), `OrientationController` and
  `AppDelegate` (portrait everywhere but the Scorecard, SC-BH-05), `AppDependencies`
  (the container; `.make(container:arguments:)` live or UI-test mocks, `.preview(_:)` for
  previews), `Router` (typed `Destination` stack + `SheetRoute`), `LaunchArguments` (the
  `-uiTest…` options, documented on the type), `RootView`, `Plurals`. Screens read
  `@Environment(\.dependencies)` and `@Environment(Router.self)` to build their view models;
  previews use `.previewDependencies(.fixture)`.
  Router sheets (Add / Edit player, Local rules) are presented by the screen on top of the stack (`RootView`'s
  `routerSheets(depth:)`, matched by stack depth); only the full-screen covers are presented from the root, and
  every `Router` pop (`pop`, `popToRoot`, `close`) takes the popped screen's sheet with it. Never move a sheet back onto the root `NavigationStack`: shown
  over a pushed screen, it left Home's glass buttons undrawn after Back (#240, like the share sheet in #228).
- **CloudKit duplicate repair (#94):** `DuplicateResolver` selects from immutable identity/timestamp/record-UUID metadata; `BackgroundStore` transfers relationships and deletes losing records before `HistoryProcessor` publishes or advances its token. Every sync model has optional `modifiedAt` and `syncRecordID`; repository saves stamp the injected clock and fill missing record UUIDs. Equal-date decisions use the persisted UUID, never a device-local SQLite ID; indistinguishable legacy ties are deferred to avoid opposite deletions on two devices. Player/round parent merges run before entry/team/outside-score repair, and clear losing cascade arrays before deletion.
- `MaynardGolf/Data/`: models, persistence, change tracking (12-data-model). `RoundSetup` validates/finalizes tee-off values; entries own tees and frozen handicaps, `RoundTeam` owns scramble scores (#319). Snapshots derive Mixed tees and effective stroke fallback after a side disappears. `usesTeamCards` freezes original scramble ownership; never use effective format for storage writes or invariants. `scoreRows` exposes surviving authoritative cards for progress and future screen side-cell layouts.
- `MaynardGolf/Repositories/`: `PlayerRepository` / `RoundRepository` / `OutsideScoreRepository` protocols and their
  SwiftData implementations. Only repositories touch `ModelContext`. Outside courses and scores (#252) are
  `OutsideCourse` / `OutsideScore` in `Data/Models/`, with their rules in `Data/Values/OutsideScoreRules.swift`; a score
  copies its course's name, rating and slope when it's saved, so its differential never changes.
- `MaynardGolf/Course/`: `Course`, `CourseProvider`, `RoundHoleBuilder` (read-only course data).
- `MaynardGolf/CourseImagery/`: the course map's hole and transition crops and `CourseImagery.json`,
  generated by `tools/cut-course-map.py` from the course master; its README says how to regenerate them.
- `MaynardGolf/CourseSearch/`: the course list Find course searches (20-course-search, #287). `CourseDirectory` (pure,
  100 %: the sorted token index over names and cities, ranking, the home course left out) and `CourseDirectoryStore`
  (`CourseDirectorySearching` on `AppDependencies.courseDirectory`: `BundleCourseDirectory` loads
  `CourseDirectory.tsv.deflate` off the main actor; `StaticCourseDirectory` with `CourseDirectoryEntry.fixtures` for
  tests and previews). The resource is written by `tools/make-course-directory.py` from the OpenGolf release it pins
  (ODbL); refresh it **before every release** (`tools/README-course-directory.md`); the app never downloads it.
  The rating lookup is here too (#299): `CourseRatingProviding` on `AppDependencies.courseRatings`, the pure
  `GolfCoreResponse` (JSON, URLs, matching, which tees count, statuses) and `GolfCoreBackoff`, the live
  `GolfCoreCourseRatingProvider` with `CourseRatingCache`, and `MockCourseRatingProvider`
  (`-uiTestMockCourseRatings`; a UI test without it gets `fail`). **No API key is sent**: the marked spot in
  `GolfCoreCourseRatingProvider.get` is where the owner adds it, from the gitignored `Config/Secrets.xcconfig`.
  Find course is here too (#301): `FindCourseView` / `FindCourseViewModel` (search, the activity view, the tee and rating
  sheets) and the pure `CourseEntry` (`ManualCourseEntry`, `ManualTee`, `TeeSheet`, `TeeSwatch`, 100 %); its sheets save
  the course and hand it to Add score through `OutsideCourseHandoff`.
- `website/`: the public home, Support and Privacy pages at https://maynardgolf.tassinari.org (the App Store marketing,
  support and privacy URLs; `AppLinks.privacyPolicy`). Static HTML in Fairway C colors, deployed with Firebase Hosting;
  `.github/workflows/website.yml` validates PRs and deploys main to Firebase using GitHub OIDC. `website/README.md`
  covers deployment and updates. Its Full policy is `privacy policy.txt`.
- `tools/frame-hole-cameras.py`: frames the hole cameras so tee boxes, approach shots and pins clear the controls
  and every green clears the hole card (HM-CAM-02, #186, #230); then re-cut with `cut-course-map.py`. A redrawn hole
  portrait goes into the master with `tools/paste-hole-art.py` first (#230). The course master isn't in the repository.
- `Simulation/`: GPX files for Xcode's Simulate Location menu, one per hole tee, approach (two on the par 5, halfway on a par 3), green and tee-to-green run (`Hole N Walk`, 8 m/s), plus
  the course coordinate (#245). Generated from `MaynardGC.json` by `tools/make-gpx.py`; never edit them by hand. They're
  in the project's Simulation group but in no target, so they never ship. `selftest` fails when they're stale.
- `MaynardGolf/CourseMap/`: the hole map (16-hole-map): `ScreenCamera` and its blend, the manifest types,
  `BundleCourseImageryLoader`, `CourseImageryStore` (the pieces next to the current hole) and `MapSwipe`.
  `CourseOverview` is the Course map (#227): turned by the manifest's `overviewRotationDegrees` and cropped to fill a
  portrait screen (no ground past the master shows), badges in the fairways kept clear of its controls. While it's browsed (`HolePlayViewModel.isBrowsingOverview`)
  Hole play shows only the map, badges, Exit and Show my location (`CourseOverviewChrome`); an Out of order flight
  through it isn't browsing. Open it inside the same `withAnimation` as `overviewProgress`: opened just before, the map
  jumped with no zoom (#227).
- `MaynardGolf/Services/`: `AppClock`, `WeatherProviding`, `LocationProviding`,
  `HapticsProviding`, each with a live and a mock implementation. `AppControl.swift` holds the website's feature switches
  (X-23, #420): `RemoteAppControl` reads `website/appcontrol.json` from maynardgolf.tassinari.org once per launch and
  `SwitchedWeatherService` wraps weather behind `weatherData`. Every switch defaults to **off** when the file is missing
  or unreadable; never default one to on. Editing the JSON takes effect after the main workflow deploys it (or a manual
  `firebase deploy --only hosting`) and the app relaunches.
- `MaynardGolf/Handicap/`: `HandicapCalculator` (pure WHS, #86; outside scores count too and `breakdown` lists the
  rounds behind an index, #253) and `HandicapManager` (every player's current index and breakdown, the only source
  screens read; on `AppDependencies.handicaps`, started by `AppNavigation`, #126). The Handicap screen
  (`HandicapView`, pure `HandicapExplanation`), Add score and Add course (`OutsideScoreForms`, with `OutsideCourseHandoff` carrying a saved or picked course back to Add score, which opens with nothing selected, #300) are here too
  (19-handicap-screen, #253), pushed from the Player card's profile card or Handicap History card.
  `HandicapViewModel` reads its player in `init`, unlike the other screens, which wait for `observe()`: the read in
  the view's task landed after the push started and the header jumped (#437). SwiftUI rebuilds and drops spare
  copies of a screen's view model, so a read in `init` must be one cheap fetch by id (`PlayerRepository.player(id:)`);
  don't copy this to a screen that reads lists or rounds.
- **Match foundation (#317):** `MaynardGolf/Match/` (#322) holds pure `MatchScoring` and
  localized `MatchFormatter` (100 %, `match logic`). Their contract is `docs/requirements/21-match-play.md`:
  derive hole results, reference-side margins and close-out from frozen setup and score snapshots, never stored results.
  `StrokeAllocation` now lives in `MaynardGolf/Handicap/` (#321, 100 %, `playing handicap logic`): frozen effective
  strokes and round holes in, signed hole allocations, optional net scores, partial totals, net-to-par and names out.
  Its distribution helper is shared with `HandicapCalculator`; it does not calculate an index or allowance.
  `PlayingHandicaps` (#320, same 100 % group) uses `HandicapCalculator.courseHandicap` for CH, then allowances,
  global individual-match zeroing or independently rounded scramble shares and team zeroing. Its ID-keyed
  `Overrides` value validates replacements and supports player removal/Reset; setup owns its lifetime.
  `RoundSnapshot.isIndividualScoreEligible` excludes original scrambles (even solo sides or effective stroke
  fallback) from individual handicap/stat inputs; history lists keep them (#323).
  Calculation inputs are pure values, independent of the persisted setup types and future UI adapters.
  Transient oversized scramble sides preview with zero calculated shares and no team result; inputs/overrides
  survive editing. Never trap while players move across sides; RoundSetup validates before tee off (#345).
- Match result summaries (#340): `RoundSummaryBuilder` projects frozen net totals, ordered `RoundSideSummary` values, format lines and live/final text for Home, Round detail (including completion) and history. Scramble rows/progress use authoritative team scorecards; `PlayerAvatarStack` supplies ordered portraits, never fabricated individual scramble scores. `MatchFormatter.rowLine` owns history wording.
- `MaynardGolf/Home/`: `HomeViewModel` (round state, players layout, recent rounds) and the pure
  `RoundSummaryBuilder` / `PlayerSummaryBuilder` shared with All rounds and the Player card (#28).
  `HomeNavigationBar` (#212) pins Settings and New round over the hero photo; scroll geometry switches the
  large hero title / full action label to the bar title / plus icon, using `DSBarBackground.systemMaterial` (Apple’s untinted ultra-thin material, #232).
  The hero draws the photo once and extends it upward during overscroll; never add a separate pinned crop
  behind the bar, which exposes a seam when pulling down (#212).
- `MaynardGolf/Players/`: the Add / Edit player form (`PlayerFormView`, `PlayerFormViewModel`, #42) and its
  photo flow in `Photo/` (`PlayerPhotoModel`, Move and Scale's `PhotoCropModel` / `PhotoCropView`,
  `PhotoEncoder`, and the injected `PhotoLoading` on `AppDependencies.photos`; `-uiTestMockPhoto` mocks it).
- `MaynardGolf/Scorecard/`: `ScorecardModel` (#337) retains real-player columns/rows and adds authoritative scoreColumns/displayRows plus display-only portrait spans. StrokeAllocation and MatchScoring supply net/winner/margin values. Screen score cells use 30 pt square marks, 5 pt allocated-stroke dots and 13 pt net annotations without a winning-cell outline (#365). Views and PDF use that shared projection; never pad real score arrays or turn team scores into individual cards. Round detail/print pass highlightsCurrentHole: false.
- `MaynardGolf/RoundDetail/`: `RoundDetailContent` projects ordered side groups and shared scramble totals from `ScorecardModel`, using its frozen-net match result for the winning chip (#369). `RoundMatchResultsStrip` and `RoundResultTeam` lay out best-ball, scramble and three-versus-one headers; `RoundResultPlayer` keeps every member tappable. Individual stroke results retain their original grid and to-par values.
- `MaynardGolf/RoundPDF/`: the round PDF (15-round-pdf, #109). `RoundPDFModel` / `RoundPDFModelBuilder` (pure, 100 %)
  turn a round snapshot into the page's header, columns and rows, with totals from `ScorecardModel` (#110).
  `RoundPDFPage` draws it (print style: fixed light primitives and `PrintScoreMark`) and `LiveRoundPDFRenderer` turns
  it into one vector 792 × 306 pt page (#78). Reference images for the fidelity tests are in
  `MaynardGolfTests/Fixtures/PDF/` (test-target resources, read from the bundle so CI can run them). After an intended
  change the test fails and attaches the new page (`<name>-actual.png` in the result bundle): compare it with the
  artboard, copy it over the reference and commit it. A new reference (not yet a resource) is written to that folder
  by the test; add it to `MaynardGolfTests`' resources (RP-TS-06).
  `RoundPDFExporter` (on `AppDependencies.pdf`) writes the PDF to `{tmp}/RoundPDF/{UUID}/` for Round detail's Share and
  removes it when the share ends (`ShareSheetCompletion`); launch clears leftovers. UIKit presents the share sheet
  (`ShareSheetPresenter`); never wrap `UIActivityViewController` in a SwiftUI `.sheet`, which broke Home's glass after Back (#228). `-uiTestMockPDF fail|slow` fakes a failure or a slow PDF (#111, #79).
- `MaynardGolf/AllRounds/`: All rounds (#84): `AllRoundsViewModel` reads every page, searches full player names
  and course names, and reuses `RoundMonthGrouping` / `RoundSummaryBuilder`. Native grouped list sections
  keep rows lazy and support per-round swipe deletion. Load failures retain data; duplicate ids resolve through the same oldest-copy lookup as navigation.
  Normal round deletion marks every copy with `deletedAt` and retains scores (#224). Deleted rounds is a separate
  scope of AllRoundsViewModel/View, reached from the history bar; only its confirmed swipe/delete-all actions
  permanently purge trashed records/cards. Active reads, recency, stats and handicaps exclude Trash. Orphaned
  rounds after player deletion also move to Trash; trashed unfinished rounds do not block deleting a player.
  Trash’s blue Restore swipe action clears `deletedAt` for all copies atomically, preserving scores and progress (#239).
  Validate every copy before restoring; empty playerless orphans stay in Trash. Failed restores retain rows and offer retry.
  Home keeps “See all” available while Trash is nonempty, so deleting the final active round cannot strand it.
  Home’s confirmed discard wraps its synchronous save/refresh in SwiftUI’s default animation, so the card
  removal and surrounding layout animate together, including the final card (#233).
  Failed moves/purges retain all data. Empty/unrelated changes skip
  history reloads; rows receive cached image values instead of photo closures.
- `MaynardGolf/AllPlayers/`: All players (#80): `AllPlayersViewModel` (pure filter / sort / count, 100 %) and
  `AllPlayersView` (search with MaynardUI's `DSSearchField`, swipe-to-delete).
- `MaynardGolf/PlayerCard/`: the Player card (09-player-card, #69). `PlayerCardStats` (pure, 100 %: completed rounds,
  the 9 / 18 default, Avg / Best; Home's `PlayerSummaryBuilder.stats` uses it too), `LatestScores` (pure, 100 %: the last 10
  Maynard rounds per hole count; outside scores never appear, #285), `ScoresByHole` (pure, 100 %: each hole 1–9's average and 3–5 bins by score against par from completed rounds of both lengths, #270, #288), `HandicapTrend` (pure, 100 %: Handicap History's points, labels and summary over `HandicapManager.history`: a point
  per day with a round, drawn like Latest Scores, capped at 2 years, #284) and
  `PlayerCardViewModel`, with the views `PlayerCardView`, `PlayerProfileHeader` (profile card with the index; a tap
  anywhere opens Handicap), `LatestScoresCard` (with the All-time best / Average tiles), `ScoresByHoleCard`, `HandicapTrendCard`
  (Handicap History: always shown, a hint without a chart, a tap opens Handicap) and `PlayerCardRoundsSection` (Previous rounds: month groups of the
  shared `RoundRow`, from `Home/RoundMonthSection.swift`'s `RoundMonthGrouping`, which All rounds reuses). Edit's Delete and a vanished player
  close the card with `Router.close(.playerCard(id))`, back to the screen it came from. The pinned bar is MaynardUI's `dsNavigationBar`
  with a leading title and a `.scrollEdge` background.
- `MaynardGolf/ShotLines/`: the shot lines' pure logic (14-shot-lines, #108, 100 %): `ShotProjection` (GPS ↔ screen
  through the hole camera at rest), `YardageCalculator` (haversine yards, leg rules, from the player's position),
  `ShotTargets` (the hole's line from the course data, the pin and the dragged waypoints of the hole shown, kept on
  `HolePlayViewModel.shot`; a par 3 has no waypoint, its pin is the target), `ShotRoute` (the line drawn: from the
  player once past the tee, par 3s too; one waypoint, calculated 250 yd along the hole's line but never within 100 yd
  of the green, only while the green is more than 250 yd away; a par 5 adds a layup the same way after it when that's
  a shot of more than 50 yd; a dragged waypoint lasts until the player is 30 yd from where they
  dragged it (from the tee without GPS); nothing within 10 yd of the green; recomputed per fix, #185, #422.
  Never make a waypoint leave the line only by distance from the player: walking past it brought it back on the green),
  `HoleLine` (distances along the hole's line), `ShotLayout`
  (playable area, panel position) and `ShotOverlayVisibility`. The view is `HolePlay/ShotLineOverlay.swift`.
- `MaynardGolf/HolePlay/`: Hole play. Exit / Done and the hole card share the top row; the symbol-only Card,
  Course map and Show my location buttons form the row beneath the hole card (#218, HP-TOP-02, HP-HOLE-01, HP-CTL-01).
  `FlippingHoleInfoCard` follows the map’s interpolated progress with a top-to-bottom turn about its horizontal center
  (#238); its face switches only while edge-on, including during release/cancel animations. Never restore the old
  halfway `.id` / slide transition. Keep its perspective at zero so the turn cannot distort horizontal positions.
  The bottom card (`Leaderboard.swift`) has a layout per player count from the pure
  `LeaderboardLayout` (100 %), which also decides what a tap opens and what follows a save. Match layouts (#333) use side rows and `MatchLeaderboard` for frozen-data tags; scramble cards project stored team scoreRows, never individual entries. Players groups match sides around VS. Best-ball teams use MatchTeamGroup outlines on both the compact board and Players panel; only the leader has a side chip, while ties share one All square/Halfed chip (#364). Entry handicap presentation (#334) uses pure `ScoreEntryHandicap` over frozen StrokeAllocation: positive dots, signed NET names, no physical-ace exception for net 1. Names across every leaderboard, Players row and entry header draw frozen positive per-hole allocations immediately to their right through the shared MaynardUI HandicapStrokeDots and app HandicapName (#384). Entry subtitles show only the hole number; positive allocations alone show “Enter gross score, net is calculated.” above the gross numeral. Saving always writes gross. Scramble entry (#335) saves RoundTeam cards, stacks surviving side avatars and counts scoreRows for progress/edit/completion. Resolve next-card/advance decisions from the saved snapshot even if reload fails; archived empty-side cards cannot accept stale entry writes. Score entry is no system sheet: the
  card and the panel it grows into are one `ScoreBoard` (#184, #209): five states from the pure `ScoreBoardState` (100 %, the phase is
  `HolePlayViewModel.board`), all pages kept in the view (`LeaderboardPage`, and `ScoreBoardPages.swift`'s Players and Enter score) and sized by
  the page shown, with only 1–2 player avatars drawn over them and moved to their spots (`AvatarSpotView`). With 3–4 players,
  each page draws its own name and avatar; never match or morph these identities between Players and Enter score.
  With 2 players, every saved score returns to the leaderboard; never open the other player’s entry automatically
  (#225, HP-ES-07). Auto-advance still waits for all players to score. Show my location (`toggleLocation()` / `playerPosition` over the injected
  `LocationProviding`, #57) and edit mode for completed rounds (`mode: .edit`, `Destination.editRound`, #87) live in
  `HolePlayViewModel`. The Out of order button goes back to the lowest earlier hole
  missing a score; the pure `MissedHoles` (100 %) decides that and where auto-advance goes, and `MapMotion.jump` flies there (#192).
- `MaynardGolf/Marquee/`: `MarqueeSelection` (pure conflict resolution and picker order), `MarqueePlayerViewModel`
  (selection, observed snapshots, error / retry) and its picker screen / content. `PlayerRepository.setMarquee` owns
  atomic writes; `normalizeMarquee` runs after history passes. `marquee` / `twoPlayersMarquee` are the selected seeds;
  the original seeds keep None. `-uiTestFailMarqueeOnce` makes the first selection fail and Retry succeed.
- `MaynardGolf/NewRound/`: `PlayerSlots` is the pure four-position setup value (#325): membership, card order, per-player tees and match-side moves. `NewRoundViewModel` freezes `RoundSetup` and saves the round at the tap; the weather follows in `weatherTask` through `RoundRepository.addWeather` (NR-CTA-04). Never make Tee off wait for it: on the course's weak signal that held golfers on New round for up to 4 s. It prefills only the marquee, and remembers holes/format/team format only after a successful save. The Fairway C screen (#326) uses per-player inline tee dots and a native UITableView as the screen’s scrolling surface, with Format, Holes and Match’s Team format grouped in one Setup card in its SwiftUI header; only Handicap remains in the non-reorderable footer row. Tee dots hide during Reorder mode and confirmed native drag sessions, then return after Done or drag settling. Rows read Reorder from their cell's configuration state (`state.isEditing`), never a captured binding, which left tees undrawn after Done until a row was touched; preparing or abandoning a lift does not latch drag state. The table bridge reads its observable inputs before deferring native updates, so handle moves cannot drop its format/slot observation dependencies. NewRoundPlayerTable bridges UIKit into SwiftUI; NewRoundTableContent maps native final row indices (including empty Add rows) to PlayerSlots moves. The table extends under both bars; SwiftUI passes its measured safe-area insets to the native controller, which adds only the custom-bar space beyond UIKit’s automatic insets. Its concrete hosted header ignores safe-area regions to avoid double insets. Refreshes wait for active drag/drop and pending UIKit updates to finish, including moves made with reorder handles. Done remains available if sync removes the last selected player. Reorder / Done exposes system handles; normal mode supports native local single-player dragging and swipe removal. Team limits remain in PlayerSlots and invalid destinations are refused before a native move commits. The pushed `PickPlayerViewModel`/`PickPlayerView` (#327) search every player in recency order and disable current members. PlayerFormSheet returns `savedPlayerID` through `onSaved`; the exact UUID fills the originating slot after sheet dismissal. Never infer creation from a difference between player lists. DSSegmented accepts explicit option identifiers where semantic IDs are needed. `NewRoundHandicapSection` (#329) arranges shared PlayingHandicaps results for stroke, individual match and scramble. NewRoundViewModel owns round-local overrides and the 85% detent; display and RoundSetup use the same frozen choices, with no active overrides when handicaps are off. The Override strokes sheet (#331) is `OverrideStrokesSheet` over `OverrideStrokesViewModel`, which writes straight into NewRoundViewModel's overrides (Done only dismisses); its index field reuses AP-HC-02's parsing (`Player.parseHandicapIndex`). The section's views (#330) are `NewRoundHandicapHeader` (title and switch), `NewRoundHandicapDetails` (allowance, captions, Override) and `NewRoundHandicapTables` (the individual and per-side scramble tables); they only lay out the model's values. The header and details are two native rows (#452): the details always draw the "on" layout (`handicapDetails`) and the coordinator's `syncHandicapDetails` opens or closes their row's height in one table batch animation, while `NewRoundHandicapDetailsCell` keeps the content pinned to the top at full height and clips it (a cell's own `contentConfiguration` re-centers its content in the animating row, which slid the details out from behind the switch). Never put the details back inside the switch's row or let them change height with the switch: a SwiftUI insert inside a self-sizing cell resized the content and the cell separately, and the section jumped.
- `MaynardGolf/Services/CloudAccountProvider.swift` and its live/mock implementations (#95) supply iCloud status and import state, and `isAwaitingFirstSync` (#447): until an import has ever succeeded on the device (`SettingsStore.hasCompletedInitialICloudImport`), Home shows "Syncing iCloud…" instead of its empty state until this launch's first import ends, or 15 s pass with none started (`-uiTestCloud firstSync`). Live observes account changes and Core Data mirroring events; errors only log and update Settings. AppNavigation starts/refreshes it. Every non-live store uses a mock, and `-uiTestCloud on|signedOut|storageFull|syncing|syncError|importing` selects UI states. Home's restore caption uses `CloudStoreReading` from the repository layer so hidden Trash or outside-course data isn't mistaken for an empty store.
- `MaynardGolf/Settings/`: `SettingsStore` (observable, over injected `UserDefaults` or in-memory
  storage; on `AppDependencies.settings`), `SettingsViewModel` (#30; the version and device come from
  `AppDependencies.about`, an `AboutInfo`) and `SettingsView` (#29). Outside links and the support address are in `App/AppLinks.swift`
  (SET-AB-07); web links open in the in-app browser through `OpenURLAction.inAppBrowser`. The Local rules
  sheet is `LocalRules/LocalRulesView.swift` (#34). UI tests and previews get
  in-memory defaults.
- **SwiftData gotchas** (both bit us): a `ModelContext` doesn't keep its container alive (keep
  the container), and `rollback()` leaves models in memory showing discarded values until the
  next fetch (use `ModelContext.discardChanges()`). Rolling back a delete that relied on a
  cascade rule crashes SwiftData, so `ModelDeletion` deletes child records explicitly.
- **Never store a struct on a `@Model`** (DM-SC-10): store its fields and compute the value, as `Round.weather` does.
  *Why: before iOS 27.2 SwiftData traps reading a change to one from history; adding weather after tee off crashed on
  iOS 27.0.1, and every launch after. The default simulator (27.2) doesn't show it: check model changes on 27.0 too.*
- Temporary placeholders (`DestinationPlaceholderView`, `SheetPlaceholderView` in
  `App/PlaceholderViews.swift`) stand in for screens until their stories replace them. Home is real
  (`MaynardGolf/Home/`, #23); UI tests reach screens Home doesn't link to with `-uiTestRoute`.

### Previews
Every SwiftUI view has `#Preview`s for **every state and data variation** it can show,
plus Dark, built from the shared preview data in `Preview Content/`,
which mirrors the UI-test seeds. Previews never touch the network, the real store or the
clock (TS-VS-01, 03…06, X-20).

### v1 leftovers
The v1 Swift code is gone from `main`. What's left of v1 is non-code: image assets in
`Assets.xcassets` (the v1 hole images are gone, replaced by the crops in `MaynardGolf/CourseImagery/`)
and the course data file `MaynardGC.json`,
which v2's course data reuses until its story replaces it. #122 removes the remaining assets.
Don't reintroduce v1 patterns (`NavDestinations`, `NotificationCenter` refreshes, ZIPFoundation).

## Localization
Every user-facing string goes in the String Catalog (`Localizable.xcstrings`, #19) and is
referenced with `String(localized:)` or a `LocalizedStringKey`. Plans, implementations and
PR descriptions **list every new or changed user-facing string** so it can be translated.

## Workflow

### Lifecycle of a change
```
issue ──► fresh base ──► feature branch ──► plan (if non-trivial)
      ──► implement + tests ──► run tests ──► atomic conventional commits
      ──► push ──► PR ──► swift-review posts a PR comment ──► stop: the user decides fixes and merge
```

1. **Start from a fresh base.** v2 work branches from and merges into **`main`**
   (`git checkout main && git pull`). *Why: v2 became `main` on 2026-11-24; the v1 line is
   frozen on the `v1` branch (tag `v1-final`). Don't branch from or merge into `v1`.*
2. **Always a new branch,** named by type and issue: `feat/56-hole-number-card`,
   `fix/63-score-save-race`, `docs/…`. Never commit to `main` or `v1` directly.
3. **Plan before anything non-trivial,** and say why a new pattern is needed.
4. **Implement with tests,** then run them (see Build & Test) before committing.
5. **Commit atomically** with conventional commits (`feat:`, `fix:`, `docs:`,
   `refactor:`, `test:`, `chore:`), one logical change each, with a message that explains
   why.
6. **Open a PR into `main`** when done. Opening or updating the PR triggers hosted tests only.
   TestFlight uploads require the explicit manual workflow option on `main`. The body covers: what changed and why, the
   linked issue (`Closes #n`), the requirement IDs implemented, test results with counts
   and the coverage table from `build/tests/test-coverage.md`, the previews added, the
   documentation added or updated, and **every new or changed user-facing string**.
7. **Review every PR once with the `swift-review` skill** (below), then **stop**. The user reads the review
   and decides what's fixed, whether it's re-reviewed and when it merges. *Why: cost; an unattended
   fix → re-review → merge loop across several stories burned credits fast (2026-11-18).*
8. Before pushing a follow-up, check the PR is still open (`gh pr view <n>`). If it merged,
   start a new branch and PR.
9. **Keep the project board current** (below) when work starts and when its PR merges.

### Project board (v2, #4)
Statuses are Backlog, Open, In Progress and Done. Move items yourself:
- **In Progress** when development starts: the issue's branch is created or a PR is open.
- **Done** when its PR has merged into `main`. Move the story's sub-issues that the
  PR delivered too.

*Why: `Closes #n` closes the issue when the PR merges into `main` (the default branch), but the
board's status field doesn't follow unless the project's "Item closed" workflow sets it, and
sub-issues the PR delivered aren't named in `Closes`.*

```sh
gh project item-list 4 --owner tassinari --limit 200 --format json   # item ids + status
gh project item-edit --project-id PVT_kwHOACJw584Brdr- --id <item id> \
  --field-id PVTSSF_lAHOACJw584Brdr-zhpwT7M \
  --single-select-option-id 47fc9ee4   # In Progress; Done is 98236657
```

### Definition of done: documentation is part of the work
**A feature without documentation, or with documentation that no longer matches the code,
is not done** (docs/README.md X-21). Every story and task lists this as an acceptance
criterion, and a PR isn't ready to merge until it's met. Documentation means:
- **Requirements:** the rows in `docs/requirements/` describe what was actually built.
  Behavior that changed during implementation is changed in the rows (not added as a note)
  in the same PR, along with the story's acceptance criteria.
- **Code:** every new type, and every method or property whose purpose isn't obvious from
  its name, has a `///` doc comment saying what it's for and, where it matters, why. Cite
  the requirement IDs it implements.
- **Diagrams and data:** `docs/data-model.drawio` changes with the models; generated or
  bundled data (for example `CourseImagery.json`) says what produces it.
- **How to work on it:** any new or changed script, tool, build step, test command or
  asset pipeline is documented where people look for it (`--help`, a README next to it,
  and this file when it changes the workflow).
- The PR body names the documentation that was added or updated.

*Why: the requirements docs are the source of truth for v2, and they're only useful if
they match the code; undocumented behavior gets "fixed" back by the next change.*

### Reviews
- **Every PR gets a `swift-review` review, posted as a PR comment**, including an explicit
  pass comment when nothing is wrong. A review that never left the terminal counts as not
  done. Review one PR at a time.
- `swift-review` reads this file first, so a documented decision here isn't a finding.
- Use the built-in `/code-review` on local work before a PR exists.
- Findings are reported, not fixed, unless the user asks for fixes. No re-review unless the user asks.
- **One story at a time, started by the user.** Don't chain stories or pick the next one.

After opening a PR, run its review in the background so the session isn't blocked:

```sh
tmux new-session -d -s "review-$(date +%H%M%S)" -c /Users/tassinari/Developer/MaynardGolf \
  'for pr in {PR NUMBERS}; do echo "=== PR #$pr $(date)" >> /tmp/maynardgolf-review.log; \
   claude -p "/swift-review $pr" \
     --allowedTools "Bash(gh pr view:*)" "Bash(gh pr diff:*)" "Bash(gh pr comment:*)" \
       "Bash(git log:*)" "Bash(git diff:*)" "Bash(git show:*)" "Bash(diff:*)" "Bash(cat:*)" \
       Read Grep Glob Skill \
     >> /tmp/maynardgolf-review.log 2>&1; done'
```

### Git safety
- **Stage files explicitly** (`git add <path>`), then commit. Never `git add -A`,
  `git add docs/` or `git commit -- <dir>`. *Why: the working tree often holds the user's
  own uncommitted edits (`PreviewData.swift`, `MaynardGolf/Specs/`, `xcodecloud/`), and
  staging a whole folder once swept the user's requirement edits into a docs commit
  (PR #83).*
- **Check the branch in the same command as the commit** (`git branch --show-current &&
  git commit …`); Xcode or another session can switch the checkout.
- **Stacked PRs:** check `baseRefName` before merging; one merged right after its base can
  land in a dead branch.
- **Look before you delete or overwrite,** and confirm anything hard to undo or visible to
  others.
- **Build settings go in config files** (xcconfig), not Xcode's UI, which writes inline
  overrides that drift.
- Running `gh` from outside the repo needs `GH_REPO=tassinari/MaynardGolf`.

## Requirements docs conventions
- Each requirement is a table row with an ID (`HOME-RR-03`). Change the row, don't append
  a contradicting note.
- **No "Resolved questions" sections.** When a question is answered, fold the answer into
  the requirement rows and delete the question.
- When behavior changes during implementation, update the requirements file and the
  story's acceptance criteria in the same PR.

## Product hazards
Decisions that look like gaps but aren't. Don't "fix" them.
- **No migration from builds before 1.2:** their leftovers are deleted. Since 1.2 shipped (2026-12-11), golfers'
  rounds live in `MaynardGolf.store`, so every model change must open a 1.2 store with nothing lost and comes with a
  migration test (X-18, DM-MG-03, TS-UT-05).
- **No device-owner concept; marquee has explicit roles** (#197, #317). No "This is me" or "You" labels.
  The persisted marquee selection (`Player.isMarquee`, or None; synced player data) supplies Home's detailed card,
  initially fills slot 1 on New round and, when included, determines the match reference side. It is chosen in
  Settings › Marquee player, which the Settings artboard omits: keep the row (#460). *Why: #417 dropped it to match
  the artboard, and nobody could change or clear the marquee.* The artboard also omits the Show to-par scores switch,
  which stays out; preserve its saved value and default. The selected golfer can be moved or
  removed before tee off; otherwise the reference is card position 1's side. Freeze that reference at tee off.
  Marquee never reorders players by itself: the golfer's final setup order wins (21-match-play MP-FMT-04/07).
  *Why: #317 gives marquee a setup/reference role without introducing a device owner or changing past results.*
- **Portrait scorecards have four-player capacity** (#204, #283, #317). Stroke keeps four display slots, with
  unused slots blank and semantic dividers around HOLE, PAR and each slot (SC-PT-01, RD-SC-01). In match, the sides
  sit either side of a +/− column; scramble merges a side's score slots into one cell. Real score arrays never gain
  fake players or scores for display padding. *Why: match and scramble have side scores, so the original four
  independent score cells must not be imposed on them (21-match-play MP-ST-05).* The scorecard/PDF stories own layout changes.
- **No winner in stroke play; match shows its result** (#317). Stroke has no "won", trophy, winner highlight
  or personal ranking cue. Its `RoundRow` score chips may still run lowest gross to highest with no highlight
  (DS-CN-04, #275). Match may show a winning-side check mark, "3&2", UP / DN or "Halfed", using the shared derived
  result; it does not rank/reorder individual players. *Why: #317 adds side-versus-side results while preserving
  stroke play's presentation (21-match-play MP-SC / MP-TX).*
- **Tees are per player** (#317). Round setup fixes the tee on each entry; there is no single authoritative
  `Round.tee` once #319 lands. Use the entry's tee for handicaps and yardages; derive a shared tee label only when all
  agree, otherwise "Mixed tees". *Why: players on different tees need different course handicaps; a round-wide tee
  gives the wrong strokes and history (21-match-play MP-FMT-05, MP-HC-02/03).* #319 updates legacy callers together.
- **Course name comes from data.** "Maynard Golf Club" is read from `Course.name`, never a
  literal in a view. The app name on the Home hero stays "Maynard Golf" (X-16).
- **Handicap only from `HandicapManager`.** Screens never calculate an index. The calculated
  index wins from a player's third usable round; before that the **starting index** (`Player.handicapIndex`,
  typed in Add / Edit player) stands in and seeds those rounds, and Edit player hides the field once there's a
  calculated index (#268). *Why: a typed index that always won hid every new score.* 9-hole rounds use an
  expected score for the unplayed nine (18-handicap, #125).
- **Weather attribution appears only in Settings › About** (SET-AB-09).
- **Keep the WeatherKit entitlement** (`com.apple.developer.weatherkit` in `MaynardGolf.entitlements`). Tests
  mock weather, and live calls fail silently into rounds saved without weather, so only
  `scripts/tests/test_entitlements.py` (`build.sh selftest`, which CI runs on every PR) notices when it's gone.
  *Why: it was dropped as "unused" on 2026-11-15 and every TestFlight build after that had no weather.*
- **Permissions** are asked only when the user taps the feature that needs them, with
  localized usage descriptions (X-17, #124).
