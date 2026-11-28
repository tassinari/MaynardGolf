# Maynard Golf v2 — Documentation

This folder holds the product requirements for Maynard Golf v2. Each screen has its own requirements file. The files were inferred from the v2 visual design, the design canvas (claude.ai/artifact/S7TQE9RtU8K2aRWSNeDvz3): first the **Fairway Overlay** screens (page "iPhone"), now drawn in the **Fairway C** design system (pages "Design system C" and "iPhone C", 00-design-system), and you can add detail to them over time.

## Requirements index

| # | Document | Design artboard(s) | GitHub story |
|---|----------|--------------------|--------------|
| 00 | [Design system & UI library](requirements/00-design-system.md) | Design system — palette, type, components; Design system — dark mode; Applied — Hole 1 (light + dark) | [#1](https://github.com/tassinari/MaynardGolf/issues/1) UI Library |
| 01 | [Home](requirements/01-home.md) (incl. All rounds) | Home; Home — no round in progress; Home — fresh install | [#23](https://github.com/tassinari/MaynardGolf/issues/23) Home screen |
| 02 | [Settings](requirements/02-settings.md) | Settings | [#29](https://github.com/tassinari/MaynardGolf/issues/29) Settings screen |
| 03 | [Local rules](requirements/03-local-rules.md) | Local rules modal | [#34](https://github.com/tassinari/MaynardGolf/issues/34) Local rules modal |
| 04 | [New round](requirements/04-new-round.md) | New round | [#38](https://github.com/tassinari/MaynardGolf/issues/38) New round screen |
| 05 | [Add player](requirements/05-add-player.md) | Add player | [#42](https://github.com/tassinari/MaynardGolf/issues/42) Add player screen |
| 07 | [Hole play](requirements/07-hole-play.md) | iPhone — Hole 1; Players modal; Enter score modal | [#53](https://github.com/tassinari/MaynardGolf/issues/53) Hole play screen |
| 08 | [Scorecard](requirements/08-scorecard.md) | Scorecard; Scorecard — landscape | [#64](https://github.com/tassinari/MaynardGolf/issues/64) Live scorecard |
| 09 | [Player card](requirements/09-player-card.md) | Player card; Player card — scrolled to rounds | [#69](https://github.com/tassinari/MaynardGolf/issues/69) Player card screen |
| 10 | [Round detail](requirements/10-round-detail.md) | Round detail; Round detail — share sheet | [#75](https://github.com/tassinari/MaynardGolf/issues/75) Round detail screen |
| 11 | [All players](requirements/11-all-players.md) | All players | [#80](https://github.com/tassinari/MaynardGolf/issues/80) All players screen |
| 12 | [Data model (SwiftData schema)](requirements/12-data-model.md) | — (see [data-model.drawio](data-model.drawio)) | [#91](https://github.com/tassinari/MaynardGolf/issues/91) Data model |
| 13 | [iCloud sync (CloudKit backup)](requirements/13-icloud-sync.md) | — | [#96](https://github.com/tassinari/MaynardGolf/issues/96) iCloud backup & sync |
| 14 | [Shot lines, target and yardages](requirements/14-shot-lines.md) | iPhone — Hole 1 | [#108](https://github.com/tassinari/MaynardGolf/issues/108) Shot lines |
| 15 | [Round PDF (scorecard export)](requirements/15-round-pdf.md) | Round PDF — landscape; Round PDF — 9 holes; Round detail — share sheet | [#109](https://github.com/tassinari/MaynardGolf/issues/109) Round PDF export |
| 16 | [Hole map (course map, cameras, swipe transitions)](requirements/16-hole-map.md) | iPhone — Hole 1 (at rest); no artboard for the transition | [#113](https://github.com/tassinari/MaynardGolf/issues/113) Hole map |
| 17 | [Round complete](requirements/17-round-complete.md) | Round complete | [#119](https://github.com/tassinari/MaynardGolf/issues/119) Round complete |
| 18 | [Handicap (calculator and data manager)](requirements/18-handicap.md) | — (non-UI) | [#125](https://github.com/tassinari/MaynardGolf/issues/125) Handicap |
| 19 | [Handicap screen, Add score and Add course](requirements/19-handicap-screen.md) | Handicap, Add score, Add course | [#253](https://github.com/tassinari/MaynardGolf/issues/253) Handicap screen |
| 20 | [Course search and rating lookup](requirements/20-course-search.md) | Find course, choose tees, course rating needed | [#287](https://github.com/tassinari/MaynardGolf/issues/287) Course search |
| — | [Course data — Maynard GC](requirements/course-maynard-gc.md) | Official scorecard | [#16](https://github.com/tassinari/MaynardGolf/issues/16) CourseProvider, [#85](https://github.com/tassinari/MaynardGolf/issues/85) 9 / 18 holes |
| — | [Testing standards](requirements/testing-standards.md) | — | [#20](https://github.com/tassinari/MaynardGolf/issues/20) Test infrastructure |

Left out on purpose: the iPhone springboard artboard ("iPhone home screen") and the three **Chalk** variations (Chalk — Hole 1, Chalk — Players modal, Chalk — Enter score modal).

**Marquee Player:** [#197](https://github.com/tassinari/MaynardGolf/issues/197) adds Settings › Marquee player and a detailed first card on Home, with None restoring the original layouts. Requirements span 00-design-system, 01-home, 02-settings, 05-add-player, 12-data-model and 13-icloud-sync, with the flag shown in the model diagram. Local selection and deterministic conflict repair are implemented; live CloudKit restoration and two-device QA remain with #96.
**Specified follow-up:** [#197 — Marquee Player](https://github.com/tassinari/MaynardGolf/issues/197) adds a Settings player picker and a detailed first card on Home. The related rows in 01-home, 02-settings, 12-data-model, 13-icloud-sync and the model diagram describe the planned feature; app implementation is pending in the story's sub-issues.

Stories with no requirements file of their own: [#120](https://github.com/tassinari/MaynardGolf/issues/120) App icon & launch screen (DS-BR-01, DS-BR-03), [#99](https://github.com/tassinari/MaynardGolf/issues/99) Build script, [#103](https://github.com/tassinari/MaynardGolf/issues/103) TestFlight, [#121](https://github.com/tassinari/MaynardGolf/issues/121) App Store release and [#122](https://github.com/tassinari/MaynardGolf/issues/122) v1 cleanup.

Shared foundation work (repositories, services, router) is tracked in [#14](https://github.com/tassinari/MaynardGolf/issues/14). All issues are on the [v2 project board](https://github.com/users/tassinari/projects/4).

## Build phases

v2 is built in six phases, each story one PR at a time into `main`. A phase's stories depend on the phases before it, so the order matters more than the dates. The [v2 project board](https://github.com/users/tassinari/projects/4) is the source of truth for status; this table says what's in each phase and why it comes where it does.

| Phase | Stories, in order | Why here | Status |
|---|---|---|---|
| **1. Foundations** | [#20](https://github.com/tassinari/MaynardGolf/issues/20) Test infrastructure · [#97](https://github.com/tassinari/MaynardGolf/issues/97) Build script (test half) · [#91](https://github.com/tassinari/MaynardGolf/issues/91) Data model · [#14](https://github.com/tassinari/MaynardGolf/issues/14) Foundation: app shell, repositories, services, String Catalog ([#19](https://github.com/tassinari/MaynardGolf/issues/19)), permissions ([#124](https://github.com/tassinari/MaynardGolf/issues/124)) · [#1](https://github.com/tassinari/MaynardGolf/issues/1) UI Library ([#2](https://github.com/tassinari/MaynardGolf/issues/2)–[#13](https://github.com/tassinari/MaynardGolf/issues/13)) | Everything else depends on these: screens need the data model, the architecture and the components; every PR needs the tests and the coverage gate. | ✅ Done (PRs [#132](https://github.com/tassinari/MaynardGolf/pull/132)–[#144](https://github.com/tassinari/MaynardGolf/pull/144)) |
| **2. Shared logic** | [#125](https://github.com/tassinari/MaynardGolf/issues/125) Handicap ([#86](https://github.com/tassinari/MaynardGolf/issues/86) calculator, [#126](https://github.com/tassinari/MaynardGolf/issues/126) manager) · [#85](https://github.com/tassinari/MaynardGolf/issues/85) 9 / 18 hole builder · [#65](https://github.com/tassinari/MaynardGolf/issues/65) Scorecard model · [#35](https://github.com/tassinari/MaynardGolf/issues/35) Local rules data · [#30](https://github.com/tassinari/MaynardGolf/issues/30) Settings store | Pure logic several screens share, built and tested (100 %) before the screens that show it. | ✅ Done (PRs [#146](https://github.com/tassinari/MaynardGolf/pull/146)–[#150](https://github.com/tassinari/MaynardGolf/pull/150)). Left for phase 3: [#85](https://github.com/tassinari/MaynardGolf/issues/85)'s New round part (the holes control, default and Tee off) and [#125](https://github.com/tassinari/MaynardGolf/issues/125)'s UI tests and "calculated" label, which need the screens. |
| **3. Screens, in play order** | [#42](https://github.com/tassinari/MaynardGolf/issues/42) Add player (incl. [#127](https://github.com/tassinari/MaynardGolf/issues/127) photo editor) → [#23](https://github.com/tassinari/MaynardGolf/issues/23) Home (incl. [#129](https://github.com/tassinari/MaynardGolf/issues/129) player cards) → [#29](https://github.com/tassinari/MaynardGolf/issues/29) Settings + [#34](https://github.com/tassinari/MaynardGolf/issues/34) Local rules (+ [#123](https://github.com/tassinari/MaynardGolf/issues/123) weather attribution) → [#38](https://github.com/tassinari/MaynardGolf/issues/38) New round → [#53](https://github.com/tassinari/MaynardGolf/issues/53) Hole play → [#119](https://github.com/tassinari/MaynardGolf/issues/119) Round complete → [#64](https://github.com/tassinari/MaynardGolf/issues/64) Scorecard → [#75](https://github.com/tassinari/MaynardGolf/issues/75) Round detail → [#109](https://github.com/tassinari/MaynardGolf/issues/109) Round PDF | The order a round is played, so each screen can be tried end to end as soon as it lands. Placeholder screens stand in until then. Also carried over from phase 2: New round takes [#85](https://github.com/tassinari/MaynardGolf/issues/85)'s holes control, and the screens that show an index take [#125](https://github.com/tassinari/MaynardGolf/issues/125)'s UI tests and "calculated" label. | 🟡 In progress: Add player is done ([#152](https://github.com/tassinari/MaynardGolf/pull/152), [#153](https://github.com/tassinari/MaynardGolf/pull/153)); Home is done (view model [#154](https://github.com/tassinari/MaynardGolf/pull/154), screen [#155](https://github.com/tassinari/MaynardGolf/pull/155)) and so is New round with its 9 / 18 holes control ([#85](https://github.com/tassinari/MaynardGolf/issues/85)). Settings, Local rules and the weather attribution row are done ([#29](https://github.com/tassinari/MaynardGolf/issues/29), [#34](https://github.com/tassinari/MaynardGolf/issues/34), [#123](https://github.com/tassinari/MaynardGolf/issues/123)); the iCloud row waits for sync (phase 6). Hole play is done except the map, its overlays and controls (phase 5) and edit mode ([#87](https://github.com/tassinari/MaynardGolf/issues/87), with Round detail); Round complete ([#119](https://github.com/tassinari/MaynardGolf/issues/119)), the Scorecard ([#64](https://github.com/tassinari/MaynardGolf/issues/64)) and Round detail's summary and scorecard ([#75](https://github.com/tassinari/MaynardGolf/issues/75)) are done; Round detail's Share sends the round PDF ([#109](https://github.com/tassinari/MaynardGolf/issues/109), PRs [#165](https://github.com/tassinari/MaynardGolf/pull/165)–[#167](https://github.com/tassinari/MaynardGolf/pull/167)); its Edit comes with Hole play's edit mode ([#87](https://github.com/tassinari/MaynardGolf/issues/87), phase 4). [#125](https://github.com/tassinari/MaynardGolf/issues/125)'s screen work is next. Home's All rounds ([#84](https://github.com/tassinari/MaynardGolf/issues/84)) is implemented, including search, month groups, in-progress rows and confirmed deletion. Round deletes now move to Deleted rounds (#224); only confirmed actions there permanently remove records and scores. |
| **4. History screens** | [#80](https://github.com/tassinari/MaynardGolf/issues/80) All players → [#69](https://github.com/tassinari/MaynardGolf/issues/69) Player card → [#84](https://github.com/tassinari/MaynardGolf/issues/84) All rounds → [#87](https://github.com/tassinari/MaynardGolf/issues/87) Edit mode | They read rounds that phase 3 creates. | 🟡 In progress: All players ([#80](https://github.com/tassinari/MaynardGolf/issues/80)) and All rounds ([#84](https://github.com/tassinari/MaynardGolf/issues/84)) are built. |
| **5. Map** | [#113](https://github.com/tassinari/MaynardGolf/issues/113) Hole map ([#114](https://github.com/tassinari/MaynardGolf/issues/114) crops + loader, [#115](https://github.com/tassinari/MaynardGolf/issues/115) camera math, [#116](https://github.com/tassinari/MaynardGolf/issues/116) camera data, [#117](https://github.com/tassinari/MaynardGolf/issues/117) swipe transition, [#118](https://github.com/tassinari/MaynardGolf/issues/118) course overview) → [#108](https://github.com/tassinari/MaynardGolf/issues/108) Shot lines | Hole play works with a still image first; the map and shot lines replace it once the rest of a round works. | 🟡 In progress: the course map with its hole cameras and the interactive swipe (pan, turn, zoom; Reduce Motion crossfades) is in, from the swipe test (PR #128); approach-shot coordinates merged in #138. The course overview (the Course map button, #118) is in. Still to do: shot lines (#108). |
| **6. Sync and release** | [#96](https://github.com/tassinari/MaynardGolf/issues/96) iCloud → [#120](https://github.com/tassinari/MaynardGolf/issues/120) App icon & launch screen → [#122](https://github.com/tassinari/MaynardGolf/issues/122) v1 cleanup → [#98](https://github.com/tassinari/MaynardGolf/issues/98) Release script → [#103](https://github.com/tassinari/MaynardGolf/issues/103) TestFlight → [#121](https://github.com/tassinari/MaynardGolf/issues/121) App Store 1.2 | Sync goes on a finished data flow; release work comes last. | ⬜ Partly started: the v1 Swift code is gone (#132); the old assets ([#122](https://github.com/tassinari/MaynardGolf/issues/122)) are still to remove. The release script ([#98](https://github.com/tassinari/MaynardGolf/issues/98), `scripts/build.sh release`) is done ahead of order so TestFlight builds can start early; the app is version 1.2. |

When a phase's status changes, update its row here in the same PR that changes it (X-21).

## Data model diagram

[`data-model.drawio`](data-model.drawio) (open it in draw.io, or in VS Code with the draw.io extension) has two pages:

1. **SwiftData models:** the `@Model` classes `Player`, `Round` and `RoundEntry` with their cascade relationships, the Codable value types stored inside them (`WeatherSnapshot`; scores are a `[Int?]` array on each entry), the enums, the bundled read-only course data (`Course`, `TeeInfo`, `Hole`, derived `RoundHole`), `SettingsStore`, and the derived models that are never stored.
2. **How it fits (layers):** Views → `@Observable` ViewModels → injected repositories, services and pure builders → storage (SwiftData container, bundle JSON, UserDefaults, WeatherKit).

## Conventions used in every requirements file

- **Requirement IDs** use the form `<SCREEN>-<AREA>-<NN>` (for example `HOME-HDR-01`). Tests and pull requests should cite them.
- **Must / Should / May** follow RFC 2119 meaning.
- **Inferred** marks behavior the static visual doesn't show but strongly suggests. Confirm or correct these.
- **Open questions** at the end of each file list gaps or conflicts in the design that need a decision.
- There's **no "me" / device-owner concept**. Ignore any "You" labels in the wires.
- Sample data in the visuals (Mark, Scottie, Tiger, Phil, scores, dates, handicaps) is illustrative only. Real data comes from SwiftData.
- Colors are referenced by **semantic token** (`textSecondary`, `onImagery`, `markerAccent`), which follows the appearance (X-12). Older rows also give the light-mode palette color (for example "Blue 500"); the token is what the code uses. Both are defined in [00-design-system.md](requirements/00-design-system.md) §3. Screens never use the palette or raw hex values (DS-CL-04).

## Cross-cutting requirements (apply to every screen)

| ID | Requirement |
|----|-------------|
| X-01 | All user-facing strings **must** live in the String Catalog (`Localizable.xcstrings`) and be referenced with `String(localized:)` / `LocalizedStringKey`. **v2 ships in English only**; the catalog keeps other languages possible later. |
| X-02 | Screens **must** be composed from the shared UI library (`MaynardUI`). Don't style one-off views when a library component exists. |
| X-03 | Prefer standard SwiftUI/UIKit components (`NavigationStack`, `.sheet` with detents, `Toggle`, `Picker(.segmented)`, `.searchable`, `ShareLink`, `PhotosPicker`, Swift Charts, `ContentUnavailableView`) and theme them, rather than rebuilding them. |
| X-04 | Every interactive element **must** have a touch target of at least 44×44 pt (the design uses 48 pt for primary controls). |
| X-05 | Every interactive element **must** have an accessibility label. Icon-only buttons use the labels given in each file. Decorative images are hidden from accessibility. |
| X-06 | Text **must** meet WCAG AA contrast (4.5:1 for body, 3:1 for 24 pt+). Text never sits directly on turf imagery; always use a Scrim, Glass surface or Ink chip. |
| X-07 | Layouts **must** support Dynamic Type up to at least AX3 without clipping. Numerals may cap at XXXL. |
| X-08 | ViewModels are `@Observable`, are injected with their dependencies (repositories, services, clock), and hold all presentation logic so it can be unit tested. |
| X-09 | Every new or changed model or ViewModel **must** have unit tests. Coverage for v2 code **must** be ≥ 90 % (see [testing-standards.md](requirements/testing-standards.md)). |
| X-10 | Every screen **must** have XCUITest coverage of its primary flows, using stable `accessibilityIdentifier`s. |
| X-11 | Errors (persistence, network, permissions) **must** show a user-facing, localized message and never crash. |
| X-12 | **iOS 26 only.** Every screen **must** support Light and Dark appearance, following the system setting. Colors come from the semantic tokens in [00-design-system.md §3.7](requirements/00-design-system.md#37-semantic-tokens-light--dark). There is no in-app appearance setting. Every color is a semantic token (DS-CL-04), so a screen can't fall out of Dark mode by using a fixed color; new and changed rows name the token. |
| X-13 | **No analytics, crash-reporting or tracking SDKs.** No third-party telemetry of any kind. Logging is `os_log` on device only. The privacy manifest declares no tracking and no collected data types. |
| X-14 | **Multiple rounds can be in progress at once.** Nothing blocks starting a new round while another is incomplete (01-home HOME-HDR-07 / HOME-IPR-07). |
| X-15 | Data is backed up and synced through the user's private **iCloud (CloudKit)** database ([13-icloud-sync.md](requirements/13-icloud-sync.md)). |
| X-16 | The course is shown as **"Maynard Golf Club"** everywhere it's named (Settings, Local rules, rounds lists, Round detail, the PDF). The name comes from the course data (`Course.name`), never from a literal in a view. The app's own name on the Home hero and the Home Screen stays "Maynard Golf". |
| X-17 | Every permission the app asks for has a clear, localized usage description in `Info.plist`: location when in use (distance to the green). Player photos come from the system photo picker, which needs **no** photo-library permission, and the app has no camera feature, so there are no camera or photo usage descriptions. The app never asks for a permission before the user taps the feature that needs it. |
| X-18 | "v2" is the project name for this rebuild. The app has **never been released** on the App Store; it ships as **version 1.2**, its first public release. There's **no data migration**: every install starts with an empty store, and leftovers from earlier development builds are deleted (12-data-model §8). |
| X-19 | **Device-agnostic layouts.** Version 1.2 ships for iPhone only, but no screen may assume a particular device: use size classes, safe areas and flexible layouts, never hard-coded screen sizes or device checks. iPad versions are planned for later. |
| X-20 | **Previews for every view.** Every SwiftUI view has `#Preview`s for every state and data variation it can show, plus Dark and AX3, built from shared preview data that mirrors the UI-test seeds ([testing-standards §3](requirements/testing-standards.md#3-visual-checks), TS-VS-01, 03…06). Every story with a view has this as an acceptance criterion. |
| X-21 | **Documentation is part of done.** A feature isn't done until its documentation is written or updated: the requirement rows match what was built, new types and non-obvious methods have `///` doc comments citing their requirement IDs, `docs/data-model.drawio` follows model changes, and any new or changed script, tool, build step or asset pipeline is documented. Missing or stale documentation means the story or task is not done. Every story and task has this as an acceptance criterion. |

## Data that leaves the device
Everything the app stores is on the device and in the user's private iCloud database (13-icloud-sync). Besides Apple's
own services (WeatherKit for the weather at tee off), only one feature sends anything out:

| What | Where | When | Requirement |
|----|----|----|----|
| The name and location (latitude, longitude) of a course the golfer picked in Find course, from the course list on the device, and then that course's GolfCore id | GolfCore Course Data API (`api.golfcore.org`) | Only when the golfer taps a course in Find course, at most two requests, none when the answer is cached | 20-course-search CS-RT |

Nothing about the golfer or their scores is sent; the course list itself ships with the app and is never downloaded
(CS-DIR-03). The privacy policy (https://maynardgolf.tassinari.org/privacy, SET-AB-05) and the App Store privacy answers
must say the same before release; neither is in this repository, so the owner updates them (#303).

## Deferred decisions
- **New round player order:** whether the order players are selected in New round sets the play / leaderboard order. To be decided later; until then, columns follow selection order (`RoundEntry.cardPosition`).
