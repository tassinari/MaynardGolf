# 12 — Data Model (SwiftData schema)

**Diagram:** [`../data-model.drawio`](../data-model.drawio) (page 1: models, page 2: how they fit).
**Scope:** non-UI. The persisted SwiftData models, the Codable values stored inside them, the enums, the bundled read-only course data and the test fixtures every other story builds on. There's **no data migration**: the app has never been released, so it starts with a fresh store (§8).
**Platform:** SwiftData on iOS 26, using its current APIs: `VersionedSchema`, `#Index`, persistent history (`fetchHistory`), `@ModelActor` and `ModelContext.didSave`.
**Replaces:** v1 `Player`, `Round`, `PersonRound`, `Score`, `Tee`, `ColorValues` (`MaynardGolf/Data/`). Nothing from v1 is kept or needs to stay compatible.

## 1. Overview
The app stores three `@Model` types in one SwiftData store: **Player**, **Round** and **RoundEntry** (one player's card in one round). Course data (tees, holes, handicaps, local rules) is **not** in SwiftData; it's decoded from the bundled `MaynardGC.json` (course-maynard-gc.md). Settings live in UserDefaults (02-settings). Anything that can be calculated (handicap, totals, completion, scorecard, summaries) is derived and never stored.

### 1.1 Why it's shaped this way
- **One source of truth per fact.** A round is complete when it has a `finishedAt` date; there's no separate stored flag that could disagree with it.
- **Scores are a plain array on the entry** (`strokes[hole − 1]`). A round has at most 18 numbers per player, they're always read and written together, and they sync as one small CloudKit field. A separate `@Model` per hole would mean up to 72 records per round for no query the app needs.
- **The tee belongs to the round**, because every player in a round plays the same tee (NR-CTA-03). If mixed tees are wanted later, an optional per-entry tee can be added without breaking sync (additive change, IC-DM-07).
- **UUID ids everywhere.** CloudKit can't enforce uniqueness, so every model carries an app-level `id` that `DuplicateResolver` uses (IC-DM-06), and that UI tests and navigation can refer to.
- **Changes are observed, not broadcast.** Screens update through `@Observable` view models fed by repository change streams, which come from `ModelContext.didSave` and persistent history. There's no `NotificationCenter` refresh.

## 2. Schema, container and access
| ID | Requirement |
|----|-------------|
| DM-SC-01 | One versioned schema, `MaynardSchemaV1`, conforming to `VersionedSchema` with `versionIdentifier` 1.0.0 and the models `[Player.self, Round.self, RoundEntry.self, OutsideCourse.self, OutsideScore.self]` (the outside models were added before release, so V1 still needs no migration, DM-MG-01). It's the baseline for any future change. |
| DM-SC-02 | `MaynardMigrationPlan: SchemaMigrationPlan` lists `[MaynardSchemaV1]` with **no stages**. It exists so later versions add stages without changing how the container is built. |
| DM-SC-03 | The store is the file `MaynardGolf.store` in Application Support, never the old `default.store`, so a store from an earlier development build is never opened. The live store syncs to the user's private **CloudKit** database (13-icloud-sync), so the schema follows DM-SC-08. |
| DM-SC-04 | `PersistenceController.makeContainer(_:)` builds the container: `.live` (on disk, CloudKit `.automatic`, so it syncs once the iCloud entitlement is added in #96), `.inMemory` (unit tests), `.file(URL)` (tests that need persistent history or reopening a store), `.seeded(Fixture)` (UI tests, `-uiTestSeed`) and `.preview(Fixture)` (SwiftUI previews, TS-VS-05). All but `.live` use `cloudKitDatabase: .none`; `.seeded` and `.preview` are DEBUG only. Each in-memory container is uniquely named, so two never share data. |
| DM-SC-05 | **Error boundary:** the app never crashes or calls `fatalError` if the container fails. `PersistenceLoader` (`@Observable`) holds `.loading` / `.ready(container)` / `.failed(error)`, logs the error, and Retry calls the factory again. The app shell (#14) shows a localized "Your data couldn't be opened" screen with Retry for `.failed`. A `ModelContext` doesn't keep its container alive, so whatever owns the container (the loader) lives as long as the app. |
| DM-SC-06 | **Access through repositories.** Views and view models never touch `ModelContext`, and views don't use `@Query`. `PlayerRepository`, `RoundRepository` (#16) and `OutsideScoreRepository` (#252, all in `MaynardGolf/Repositories/`) do every fetch and write and are injected as protocols through `AppDependencies`, so view models are tested against an in-memory store. A failed write is rolled back with `ModelContext.discardChanges()`, which also refreshes models already in memory (SwiftData's `rollback()` alone leaves them showing the discarded values). |
| DM-SC-07 | **Concurrency.** UI reads and writes go through the main context on the main actor. Background work runs on a `@ModelActor` `BackgroundStore` with its own context: persistent-history passes now, duplicate merging (`DuplicateResolver`, #94) later. Only `PersistentIdentifier`s and `Sendable` snapshots (`PlayerSnapshot`, `RoundSnapshot`) cross actors, never `@Model` instances. Handicap and PDF work use snapshots (HC-MG-04, 15-round-pdf). The data layer compiles in Swift 6 language mode with complete concurrency checking (`Config/Shared.xcconfig`). |
| DM-SC-08 | **CloudKit-compatible schema** (13-icloud-sync §3): no `@Attribute(.unique)` or `#Unique`; every stored property optional or defaulted; every relationship optional with an inverse; photos in `@Attribute(.externalStorage)`; only additive changes after release. All six sync entities have optional `syncRecordID: UUID?` and `modifiedAt: Date?`, stamped by the repository clock for duplicate-id repair (IC-DM-06/07); missing timestamps precede dated records. |
| DM-SC-09 | **Change tracking.** `ModelChangeTracker` publishes one `AsyncStream<ModelChanges>` (inserted / updated / deleted `PersistentIdentifier`s): local saves of the main context come from `ModelContext.didSave`, and changes made anywhere else (CloudKit imports, the background store) come from **persistent history** through `HistoryProcessor`, which reads `ModelContext.fetchHistory` on the `BackgroundStore` from the last saved `DefaultHistoryToken`. The main context stamps its transactions with the author `app`, and history passes skip that author, so nothing is reported twice. The token is saved (UserDefaults) after each pass, so each change is processed once; if the token's transaction was pruned, the pass reads all remaining history. `ModelChanges.only(_:)` narrows to one model type, so `HandicapManager` (HC-MG-02) recalculates only the players whose entries changed, and `DuplicateResolver` checks only newly inserted ids. Passes run one after another, so a burst of remote-change notifications never publishes a change twice or moves the token backwards. **History pruning:** the CloudKit-synced live store keeps all history, because CloudKit mirroring reads it to find local changes it still has to export (deleting unexported history, e.g. after a week offline, forces a sync reset); stores without CloudKit can prune processed history older than 7 days (`HistoryProcessor.localRetention`). The retention comes from `PersistenceController.Configuration.historyRetention` (nil for `.live`), so the caller can't pick the wrong one. Revisit with #96. The app shell (#14) runs a pass on launch, on foreground and on remote-change notifications; repositories (#16) expose the stream. |
| DM-SC-10 | **No structs on models.** Every stored property is a plain value (text, number, date, `UUID`, `Data`, `Bool`) or an array of them; a struct's fields are stored one by one, with a computed property that puts them together (`Round.weather`). *Why: before iOS 27.2, SwiftData traps when a change to a stored struct is read from history ("Failed to materialize a keypath for weather.condition.condition from Round"), so adding the weather after tee off crashed the app, and did again on each launch because the change stays in history.* |
| DM-SC-10 | **Indexes:** `#Index<Round>([\.startedAt], [\.finishedAt])` for the newest-first lists and the in-progress query; `#Index<Player>([\.firstName])` for the alphabetical lists. |

## 3. Models (`@Model`)

### 3.1 Player
| ID | Property | Type | Rule |
|----|----------|------|------|
| DM-PL-01 | `id` | `UUID` = `UUID()` | Not unique-constrained (CloudKit); de-duplicated by `DuplicateResolver`. |
| DM-PL-02 | `firstName` | `String` = "" | Trimmed, 1–30 characters (AP-NM-03), set through `rename(first:last:)`, which throws `PlayerError.invalidName` otherwise. |
| DM-PL-03 | `lastName` | `String` = "" | 0–30 characters; empty string, not nil. |
| DM-PL-04 | `colorRaw` | `String` = "lake" | Stores `PlayerColor` by raw value (§4); exposed as the computed `color`. Stored as a raw value so it works in `#Predicate` and sorts. |
| DM-PL-05 | `photoData` | `Data?`, `@Attribute(.externalStorage)` | The cropped square photo, JPEG, at most 1024 × 1024 px (AP-PH-04). Syncs through iCloud. Nil = no photo. |
| DM-PL-06 | `handicapIndex` | `Double?` | The **starting index** entered in Add / Edit player (AP-HC-*, #268), −10.0 … 54.0, one decimal; plus handicaps stored negative. Shown until the player has 3 usable rounds and seeds those rounds' calculation (18-handicap HC-SRC-02, HC-CA-14). Nil = not entered. The calculated index is never stored. |
| DM-PL-07 | `createdAt` | `Date` = `.now` | Set on insert. Breaks ties in ordering; not shown. |
| DM-PL-08 | `entries` | `[RoundEntry]?` | `@Relationship(deleteRule: .cascade, inverse: \RoundEntry.player)`. |
| DM-PL-09 | Computed | `color`, `fullName`, `hasStartingIndex` | `fullName` = "first last" trimmed (first name only when there's no last name). `hasStartingIndex` = `handicapIndex != nil`. |
| DM-PL-10 | Invariant | | `handicapIndex`, when set, is within −10.0 … 54.0 and has one decimal; `setHandicapIndex(_:)` throws `PlayerError.invalidHandicapIndex` for anything else and changes nothing. `parseHandicapIndex(_:)` reads a typed index: one or two digits, an optional single decimal after a dot or a comma, an optional sign; "+2.1" is stored as −2.1. |
| DM-PL-11 | `isMarquee` | `Bool` = `false` | Stored on Player, included in PlayerSnapshot and synced with player data. At most **one** player may be the effective marquee; all false means **None**, a valid persisted state. No unique attribute / constraint (IC-DM-02). Implemented in [story #197](https://github.com/tassinari/MaynardGolf/issues/197). |
| DM-PL-12 | Default | Repository creation | Creating the first player in an **empty local** store sets that player's flag true in the same save. Later creations default false, even when all existing flags are false (explicit None or deletion). Merely fetching / launching / importing an all-false store never selects a player. After every player has been deleted, creating a new first player uses the default again. |
| DM-PL-13 | Mutation / invariant | Repository selection by `UUID?` | Selecting a player clears all other flags and sets theirs in **one save**; nil clears all. Reject an unknown / deleted id without changes. Failure restores every affected flag via DM-SC-06 and leaves observers showing the prior choice. A no-op choice doesn't write. Imports with multiple true flags resolve as IC-DM-09 before presentation and repair the losing flags. |
| DM-PL-14 | Delete / scope | | Deleting the marquee player leaves all remaining players false; never auto-promote another player. Normal delete restrictions and rollback still apply (DM-RL-03, 04). Marquee only affects Home presentation; it never marks a device owner or changes round player order. |
| DM-PL-15 | `outsideScores` | `[OutsideScore]?` | `@Relationship(deleteRule: .cascade, inverse: \OutsideScore.player)`: the scores this player posted from outside courses (#252). Deleting the player deletes them (DM-RL-06). |

### 3.2 Round
| ID | Property | Type | Rule |
|----|----------|------|------|
| DM-RD-01 | `id` | `UUID` = `UUID()` | Not unique-constrained (CloudKit). Active lookup and All rounds resolve the same oldest copy. Moving a round to Trash marks every stored copy of its id in one save; permanent deletion from Trash removes all trashed copies (DM-RL-02). |
| DM-RD-02 | `courseID` | `String` = "MaynardGC" | Resolved through `CourseProvider`. |
| DM-RD-03 | `holeCountRaw` | `Int` = 9 | `HoleCount` raw value (9 or 18), exposed as `holeCount`. Set at tee off and never changed (NR-HOL-07). |
| DM-RD-04 | `sharedTee` | `Tee?` (derived) | No stored round tee. Each entry owns its tee (MP-FMT-05). A shared label exists only when every entry agrees; otherwise show **Mixed tees** (caps where required) and omit ambiguous shared yardage. |
| DM-RD-05 | `startedAt` | `Date` = `.now` | The tee time. Indexed. |
| DM-RD-06 | `finishedAt` | `Date?` | Set **once**, when the last missing score of the round is saved (RC-BH-02). Nil = in progress. Unchanged by edit mode (HP-ED-04). Indexed. |
| DM-RD-07 | `currentHole` | `Int` = 1 | 1…`holeCount`. Saved on every hole change, for resume (HP-NAV-04). |
| DM-RD-08 | `weather` | `WeatherSnapshot?`, stored as `weatherConditionRaw: String?`, `weatherTemperatureF: Int?`, `weatherCapturedAt: Date?` | Computed from the three stored fields (DM-SC-10); nil when any is missing. Requested at tee off and added to the saved round when it arrives (`RoundRepository.addWeather`); nil until then, and if WeatherKit failed or the `weatherData` switch was off (NR-CTA-04, X-23). Screens that show weather leave it blank when nil. |
| DM-RD-09 | `entries` | `[RoundEntry]?` | `@Relationship(deleteRule: .cascade, inverse: \RoundEntry.round)`. 1–4 entries. |
| DM-RD-10 | Computed | `holeCount`, `sharedTee`, `isComplete`, `isInProgress`, `thru`, `duration`, `sortedEntries` | `isComplete` = `finishedAt != nil`; `isInProgress` = its opposite. `thru` = holes scored on every authoritative `scoreRows` card: entries for individual balls, surviving team cards for original scrambles. Empty archived sides do not block progress. `duration` = `finishedAt − startedAt` or nil. `sortedEntries` = by `cardPosition`. |
| DM-RD-11 | Queries | | Normal reads (in progress, completed, paged history, per-player rounds, recency and id lookup) exclude `deletedAt != nil`. In-progress and completed predicates also check `finishedAt` and sort newest played first. Trash has its own paged query. Handicaps, player stats, charts and Home ordering ignore trashed rounds. |
| DM-RD-12 | `deletedAt` | `Date?` = nil, indexed | Nil is active. Every user-facing round delete or discard sets the injected clock’s date, preserving the round and its cards (#224). `isTrashed` is computed from this field; completion remains solely `finishedAt`. The timestamp is synced as round data and copied into RoundSnapshot. Only Deleted rounds exposes these records. Restore (#239) clears `deletedAt` for all trashed copies of the logical id in one save; scores, completion and other fields stay intact. |
| DM-RD-13 | Start / validation | `RoundSetup` | Pure validated input: 1–4 distinct player IDs; stroke has no sides/team format; match has two sides of 1–3, and a team format exactly when a side has 2+. Resolve all players before insertion. Freeze own tees, card order, handicap calculations/overrides and reference side; later index/marquee changes do not alter the round. Typed `RoundError`s reject invalid setup. |
| DM-RD-14 | `formatRaw` | `String` = "stroke" | `RoundFormat.stroke / match`; unknown raw values read as stroke. |
| DM-RD-15 | `teamFormatRaw` | `String?` | `TeamFormat.bestBall / scramble`; nil for stroke or an initial 1v1. Frozen after tee off. |
| DM-RD-16 | Handicap policy | `usesHandicaps = false`, `allowancePercent = 85` | Frozen setup values; scramble uses fixed shares, not allowance (MP-HC). |
| DM-RD-17 | `referenceSide` | `Int?` | Marquee player's side at tee off when included, else first card's side; nil for stroke. |
| DM-RD-18 | `teams` | `[RoundTeam]?` | Optional cascade relationship, inverse `RoundTeam.round`. Exactly two for scramble (a solo side included), none otherwise. |
| DM-RD-19 | Effective format | derived | With a missing side after deletion, `effectiveFormat` is stroke, but `usesTeamCards` still follows the frozen `format == match && teamFormat == scramble`. The surviving side’s original team card is exposed as one stroke-style score row. Both original team cards and all handicap inputs remain stored; an empty side is not displayed. `isScramble` controls match scoring only, never storage ownership. |

### 3.3 RoundEntry (one player's card in one round)
| ID | Property | Type | Rule |
|----|----------|------|------|
| DM-RE-01 | `id` | `UUID` = `UUID()` | Not unique-constrained (CloudKit). |
| DM-RE-02 | `player` | `Player?` | Inverse of `Player.entries`. |
| DM-RE-03 | `round` | `Round?` | Inverse of `Round.entries`. |
| DM-RE-04 | `cardPosition` | `Int` = 0 | 0-based selection order; sets the column order everywhere. |
| DM-RE-05 | `strokes` | `[Int?]` = [] | One element per hole, `holeCount` long, created all nil at tee off. `strokes[hole − 1]` is that hole's score; nil = not played yet. |
| DM-RE-06 | Mutation | `setStrokes(_:forHole:at:)` | The only write path. Validates 1…12 and the hole range and throws `ScoreError` otherwise, changing nothing. Reassigns the array so SwiftData records the change. If it filled the round's last missing score, the round's `finishedAt` becomes `at` (DM-RD-06); `at` defaults to now and is injected in tests. |
| DM-RE-07 | Computed | `strokes(forHole:)`, `grossTotal`, `toPar(pars:)`, `isComplete`, `front`, `back` | Totals count **scored holes only**; `toPar(pars:)` is against the par of those holes (HP-DT-04), with `pars[hole − 1]` coming from the course data through `RoundHoleBuilder` (#16). `front` / `back` = holes 1–9 / 10–18 (`back` is nil for a 9-hole round). |
| DM-RE-08 | `teeRaw` | `String` = "white" | Own tee; unknown raw values read as white. |
| DM-RE-09 | `side` | `Int?` | Match side 0/1; nil in stroke. |
| DM-RE-10 | `handicapIndexUsed`, `handicapSourceRaw` | `Double?`, `String` = "none" | Frozen input and manager provenance; unknown sources read as none in snapshots. |
| DM-RE-11 | `courseHandicap` | `Int?` | Shared MP-HC calculation, absent with no index. |
| DM-RE-12 | `handicapStrokes` | `Int?` | Playing strokes in stroke, zeroed strokes in individual match, nil while off or when scramble team owns scores. |
| DM-RE-13 | Override flags | `strokesOverridden = false`, `indexOverridden = false` | Freeze the round-local override kind; never change the player's stored index. |
| DM-RE-14 | Scramble entry | scores all nil | Ownership never changes after tee off: individual writes always throw `ScoreError.teamScoreRequired` on an original scramble, even after effective stroke fallback. Entries remain all nil; team cards own gross scores forever. Never copy team scores onto surviving entries. Team-card/empty-entry invariants still apply after fallback, including in Trash. |

### 3.4 OutsideCourse (a course other than Maynard, #252)
Entered by the user in Add course (19-handicap-screen) so scores played there count toward the handicap. Shared by every player. The pure rules are `OutsideScoreRules` (100 %); a refusal throws `OutsideScoreError`, which screens map to messages.
| ID | Property | Type | Rule |
|----|----------|------|------|
| DM-OC-01 | `id` | `UUID` = `UUID()` | Not unique-constrained (CloudKit). |
| DM-OC-02 | `name` | `String` = "" | Trimmed, 1–60 characters; otherwise `invalidCourseName`. |
| DM-OC-03 | Unique name and tee | | A course is **one tee** of one course: `OutsideScoreRepository.addCourse` refuses a **name and tee** another course already has together, each ignoring case and surrounding spaces (`duplicateCourseName`, `OutsideScoreRules.sameCourse`); the same name with another tee is another course (#296). The store has no unique constraint (DM-SC-08): a sync conflict that brings in two the same keeps both, listed oldest first. |
| DM-OC-04 | `courseRating` | `Double` = 72.0 | The 18-hole course rating, 50.0…85.0 with at most one decimal, stored rounded to one (`ratingOutOfRange`). |
| DM-OC-05 | `slope` | `Int` = 113 | 55…155, the WHS range (`slopeOutOfRange`). |
| DM-OC-06 | `createdAt` | `Date` = `.now` | The injected clock's time on insert. Breaks ties in ordering. |
| DM-OC-07 | `scores` | `[OutsideScore]?` | `@Relationship(deleteRule: .nullify, inverse: \OutsideScore.course)`. `deleteCourse(_:)` deletes a course permanently in one save (swiped away on Add score, HS-AS-04): its scores stay, their `course` set to nil explicitly, with the values they copied (DM-OS-06); a failed save rolls back (#296). |
| DM-OC-08 | Queries | | `courses()`: A–Z by name, then by tee (case- and diacritic-insensitive), then oldest first. |
| DM-OC-09 | `teeName` | `String` = "" | The tee played, as the scorecard or GolfCore names it ("White", "Championship"), trimmed, at most 30 characters (`invalidTeeName`); empty means unknown. Shown as "{tee} tees". Set when the course is added: from the tee sheet, the rating sheet or Add course (19-handicap-screen HS-FC, HS-AC), never edited (#296). A tee name GolfCore lists more than once for a layout is saved as "{Tee} (Men)" / "{Tee} (Women)", or "{Tee} {rating}/{slope}" without a telling gender, so each saved name is unique (HS-FC-06). Names from Find course are grouped by their first 30 characters, trimmed and ignoring case; when a suffix distinguishes rows, format it in the current language first and shorten only the base until the full saved tee name fits 30 characters, preserving the suffix. |

### 3.5 OutsideScore (one score posted from an outside course, #252)
A gross total only: no hole-by-hole card. Its course is one tee, so the rating and slope are that tee's.
| ID | Property | Type | Rule |
|----|----------|------|------|
| DM-OS-01 | `id` | `UUID` = `UUID()` | Not unique-constrained (CloudKit). |
| DM-OS-02 | `gross` | `Int` = 0 | 40…200 for 18 holes, 20…100 for 9 (`grossOutOfRange`). |
| DM-OS-03 | `holeCountRaw` | `Int` = 18 | `HoleCount` raw value; exposed as `holeCount`, an unknown value reads as `.nine` (DM-EN-05). |
| DM-OS-04 | `playedOn` | `Date` = `.now` | The **calendar day** played, not an instant: stored as 12:00 UTC on the date the user's calendar shows (`OutsideScoreRules.storedDay`), and read back and shown only through `OutsideScoreRules.dayCalendar` (the user's calendar system in UTC). Local midnight would read as the day before anywhere west of where it was saved (a synced device, or after travel). "Today" comes from the injected clock in the repository's calendar, `Calendar.autoupdatingCurrent` by default, so it follows a time zone change without relaunching; a later day is refused (`futureDate`). |
| DM-OS-05 | `createdAt` | `Date` = `.now` | The injected clock's time on insert. |
| DM-OS-06 | `courseName`, `teeName`, `courseRating`, `slope` | `String` = "", `String` = "", `Double` = 72.0, `Int` = 113 | **Copied from the course when the score is saved**, so a later change to the course, or its deletion, never changes this score's differential, and the score still has a name to show. |
| DM-OS-07 | Queries | | `scores(for:)`: a player's scores, newest `playedOn` first, then newest `createdAt`. |
| DM-OS-08 | `player`, `course` | `Player?`, `OutsideCourse?` | Inverses of `Player.outsideScores` and `OutsideCourse.scores`; `course` is nil once the course is gone. |
| DM-OS-09 | Delete | | `delete(_:)` removes the score permanently in one save: there's no Trash for outside scores (no round to restore). |
| DM-OS-10 | Repository | `OutsideScoreRepository` | Protocol on `AppDependencies.outsideScores` with a SwiftData implementation on the main context: `courses()`, `addCourse(name:teeName:courseRating:slope:)`, `deleteCourse(_:)`, `scores(for:)`, `addScore(for:course:gross:holeCount:playedOn:)`, `delete(_:)`, `changes()`. Every write validates first and rolls back with `discardChanges()` on a failed save (DM-SC-06); `-uiTestFailPersistence` fails its saves too. Inserts and deletes reach observers on the shared change stream (DM-SC-09). |

### 3.6 RoundTeam (scramble side)
| ID | Property / rule |
|----|-----------------|
| DM-TM-01 | Defaulted `id: UUID`, `side: Int = 0`, optional `round: Round?`, and optional already-zeroed `handicapStrokes: Int?`. One card for every scramble side, including a side of one. |
| DM-TM-02 | `strokes: [Int?]` is created with one nil per hole. Snapshots preserve gaps; no derived match result is stored. |
| DM-TM-03 | `setStrokes(_:forHole:at:)` accepts 1…12 on an existing hole, changes nothing on error, reassigns the array for tracking, and completes the parent once all side cards are complete. `thru` counts holes scored by both sides while both survive, or by the surviving side after fallback. Repository writes honor Trash and atomic save/rollback rules. |

## 4. Values and enums stored in models
| ID | Type | Fields / cases | Rule |
|----|------|----------------|------|
| DM-VT-01 | `WeatherSnapshot` (Codable struct; `Round` stores its fields, DM-SC-10) | `condition: WeatherKind`, `temperatureF: Int`, `capturedAt: Date` | Explicit `CodingKeys`, so renaming a Swift property never breaks stored data; unknown future keys are ignored. Shown in °F (no unit setting). |
| DM-EN-01 | `PlayerColor: String` | `lake`, `sand`, `flag`, `fairway`, `moss` | Maps to design tokens (DS-CL-*). |
| DM-EN-02 | `HoleCount: Int` | `nine = 9`, `eighteen = 18` | |
| DM-EN-03 | `Tee: String` | `blue`, `white`, `yellow`, `red` | Matches `TeeInfo.id` in the course data (DM-CD-02). |
| DM-EN-04 | `WeatherKind: String` | `sunny`, `partlyCloudy`, `cloudy`, `rain`, `windy` | `init(weatherKit:)` maps every WeatherKit condition to one of these; unknown → `cloudy`. |
| DM-EN-05 | Stability | | Raw values are part of the stored format and **never change**. An unknown raw value reads as a documented default (`lake`, `nine`, `white`, `cloudy`) instead of failing. |

## 5. Snapshots (Sendable, never stored)
| ID | Requirement |
|----|-------------|
| DM-SN-01 | `PlayerSnapshot` (id, names, color, photo data, starting index, `isMarquee`) and `RoundSnapshot` (id, hole count, derived shared tee, dates including `deletedAt`, weather, entries with player id, card position and strokes) are plain Sendable structs made from models. Consumers exclude trashed snapshots from player statistics and handicaps. |
| DM-SN-02 | They're what crosses actors: handicap calculation, the PDF renderer, previews and the background store all work on snapshots (DM-SC-07). |
| DM-SN-03 | `OutsideCourseSnapshot` (id, name, rating, slope, `createdAt`) and `OutsideScoreSnapshot` (id, player id, course id or nil, the copied course name / rating / slope, gross, hole count, `playedOn`, `createdAt`) are the outside models' Sendable copies (#252); handicap calculation reads the score snapshots (18-handicap). |
| DM-SN-04 | `RoundSnapshot` carries format, effective format, team format, handicap policy, frozen reference side and ordered `TeamSnapshot`s. Each entry carries its own tee, side, frozen index/provenance, CH, effective strokes and override flags. `TeamSnapshot` carries id, side, gross array and effective handicap. All are immutable Sendable/Hashable values. |
| DM-SN-05 | `RoundSnapshot.usesTeamCards` retains frozen score ownership. `scoreRows` is a pure projection of entry cards for stroke/best ball, or one team card per surviving scramble side. Rows carry id, side, player IDs in card order, gross scores and frozen handicap strokes. Empty sides are omitted without deleting their stored cards. The data layer uses this projection for progress/completion. Screen stories under #317 will consume these rows for side-cell labels, Home summaries, scorecards and PDF; their current entry-based layouts are not claimed as final scramble output. |

## 6. Bundled course data (read-only, not SwiftData)
| ID | Requirement |
|----|-------------|
| DM-CD-01 | `Course` (`id`, `name`, `coordinate` (for weather), `tees: [TeeInfo]`, `holes: [Hole]`, `localRules: [LocalRule]`) is decoded from `MaynardGC.json` by `BundleCourseProvider` (the `CourseProvider` protocol), once per course, and cached. `localRules` are String Catalog keys in the JSON (LR-DT-02). |
| DM-CD-02 | `TeeInfo` (`id: Tee`, `name` (a String Catalog key, shown as `localizedName`), `colorToken`, `rating`, `slope`): Blue / White 68.2 / 123, Yellow / Red 71.5 / 124 (course-maynard-gc.md §2). `rating(for: .nine)` is half the 18-hole rating. |
| DM-CD-03 | `Hole` (`number` 1…9, `par`, `yardage: [Tee: Int]`, `handicapFront`, `handicapBack`, `greenCoordinates`). Plus the shot-line fields (14-shot-lines §6), both required: `teeBoxes` (a `TeeBoxes` with one `Coordinate` per tee) and `approachShots: [Coordinate]` (two on a par 5, one otherwise). A hole missing either, or with the wrong number of approach shots, fails to decode with a `CourseDataError`, so the course doesn't load; the hole `camera` comes with the hole map (16-hole-map §6). |
| DM-CD-04 | `RoundHole` (derived) = `number` 1…18, `source: Hole`, `handicap`. Built by `RoundHoleBuilder(course:holeCount:)`: 18 holes → 1–9 front handicaps, 10–18 back handicaps; 9 holes → the 1–9 rank (CRS-HC-01…03). |
| DM-CD-05 | The JSON corrections in course-maynard-gc.md §4 (handicaps, hole 7 Yellow / Red yards, per-tee rating, trailing comma) are made (#16, PR for #14). |
| DM-CD-06 | A failed decode is a programmer error caught by tests. At runtime it surfaces as the DM-SC-05 error screen, not a crash. |

## 7. Relationships and delete rules
| ID | Requirement |
|----|-------------|
| DM-RL-01 | Player 1 → 0..* RoundEntry, **cascade**. Active Round 1 → 1..4 RoundEntry; a trashed round may have zero after player deletion. Round → RoundEntry retains its cascade relationship for permanent removal. |
| DM-RL-02 | Every normal round delete (All rounds, Home discard, or an orphan after player deletion) moves the record to Trash. `RoundRepository.delete` stamps all stored copies of a logical id atomically and keeps their scores. Only confirmed Deleted rounds actions physically remove records: a swipe purges all trashed copies of one id; the top-right action purges all of Trash in one save. Active records and players are protected. Purging deletes entries explicitly before the round so SwiftData can roll back safely (X-11); a failed move, restore or purge rolls back the entire operation. Restore validates every trashed copy before changing any deletion timestamp; an empty orphan from player deletion cannot be restored to an invalid active round. Deleted records cannot be resumed, edited or shared by normal id routes. RoundTeam children are deleted explicitly with entries before the round, so rollback never relies on cascades. |
| DM-RL-03 | Deleting a player removes their cards. A round left with no cards moves to Trash in the same save; shared rounds retain the other players with positions re-packed. An already trashed round keeps its deletion date. PlayerRepository supplies its clock to ModelDeletion and rolls the whole operation back on failure. Match format stays frozen; if either side loses its last player, effective display/scoring becomes stroke. A fallen-back scramble exposes only its surviving side’s team card as a stroke-style row; the emptied side’s card stays stored, never copied onto entries. Both sides surviving keeps match play. |
| DM-RL-04 | Deleting a player in an **active** round in progress is refused (`PlayerError.inRoundInProgress`). A trashed unfinished round does not block player deletion (AL-LS-06, AP-ED-07). |
| DM-RL-05 | A player's photo lives in the model (`photoData`), so it's deleted with the player; there are no photo files to clean up. |
| DM-RL-06 | Player 1 → 0..* OutsideScore, **cascade**: deleting a player deletes their outside scores, explicitly in `ModelDeletion` (rolling back a cascaded delete crashes SwiftData). OutsideCourse 1 → 0..* OutsideScore, **nullify**: a score outlives its course with its copied values (DM-OS-06). |

## 8. No data migration
| ID | Requirement |
|----|-------------|
| DM-MG-01 | There's **no migration from earlier builds**. The app has never been released; every install starts with an empty store. |
| DM-MG-02 | On first launch, leftovers from an earlier development build are deleted: `default.store` and its `-wal` / `-shm` files in Application Support, and the `Documents/pics/` folder. This runs once, never touches `MaynardGolf.store`, and a failure to delete is logged and ignored. |
| DM-MG-03 | After the first release, any schema change adds a new `VersionedSchema` and a stage in `MaynardMigrationPlan`, with a migration test (TS-UT-05). Changes stay additive for CloudKit (IC-DM-07). |

## 9. Unit testing (required, ≥ 90 % coverage of the data layer; 100 % for the pure parts)
All tests use **Swift Testing**, an **in-memory** container (`PersistenceController.inMemory`) per test, and fixture factories. Nothing touches the on-disk store, network or real dates (an injected `Clock`).

### 9.1 Fixtures
| ID | Requirement |
|----|-------------|
| DM-TS-01 | `ModelFixtures` (DEBUG only): `player(...)`, `round(players:holeCount:tee:startedAt:weather:thru:scores:seed:)`, `completedRound(...)`, `inProgressRound(thru:)` builders with fixed values (no `random`, reference date 1 June 2026). Named data sets (`Fixture`) shared with UI tests and previews (TS-VS-05): `freshInstall` (empty), `onePlayer` (1 player, 3 rounds), `twoPlayers` (2 players, 3 rounds together), `noRound` (3 players), `inProgress` (3 players, 2 finished + 1 in progress), `twoInProgress` (3 players, 1 finished + 2 in progress), `fullHistory` (7 players, 6 with 20+ rounds each, 9 and 18, all tees, every weather kind and no weather, 1–4 players, a diacritic name, starting and calculated indexes); `marquee` (fullHistory with Nina featured; players have fixed UUIDs ending 0001…0007); `twoPlayersMarquee` (twoPlayers with Mark featured); `outsideScores` (onePlayer plus two outside courses, Cedar Ridge 71.2 / 128 and Heron Bay 69.8 / 121, and four outside scores for Mark: three 18-hole, one 9-hole, between his rounds). `outsideCourse(...)` and `outsideScore(...)` build them; a score's day is the UTC date, stored as the repository stores it (DM-OS-04), so tests agree in every time zone. Existing fixtures explicitly keep all marquee flags false so count-based layouts stay covered. `ModelFixtures.player(..., isMarquee:)` creates the selected / None variants; equal-date conflict tests use fixed UUIDs. |

### 9.2 Model tests
| ID | Test |
|----|------|
| DM-TS-10 | `Player`: defaults on insert (including `isMarquee = false`; repository first-player default in DM-TS-39); `fullName` (no last name); `color` from `colorRaw`, unknown raw → `lake`; `hasStartingIndex`; `setHandicapIndex` accepts −10.0 / 54.0 / "+2.1" → −2.1 and throws for 54.1, −10.1 and two decimals (DM-PL-10). |
| DM-TS-11 | `Round`: `isComplete` / `isInProgress` follow `finishedAt`; `thru` with 0 / partial / all holes for 1–4 entries; `duration` nil vs set; `sortedEntries` order; `holeCount` and `tee` from their raw values with fallbacks. |
| DM-TS-12 | `RoundEntry.setStrokes`: accepts 1 and 12; throws for 0, 13 and an out-of-range hole; overwrites an existing score; after a save the change is visible in a fresh context (the array change is persisted). |
| DM-TS-13 | `RoundEntry` totals: `grossTotal` / `toPar` count scored holes only; `front` / `back` for 18; nil `back` for 9; `isComplete`. |
| DM-TS-14 | Round completion: saving the last missing score sets `finishedAt` once; a later edit leaves it unchanged. |
| DM-TS-15 | Queries: the in-progress and completed predicates return the right rounds, newest first. |
| DM-TS-16 | CloudKit compatibility check (IC-TS-01): reflection over the schema finds no unique attributes or constraints, every attribute optional or defaulted, every relationship optional with an inverse, no stored struct (DM-SC-10), and the photo in external storage. It covers every model. `DuplicateResolver` (IC-TS-02) is tested with its story, #94. |

### 9.3 Values, enums and snapshots
| ID | Test |
|----|------|
| DM-TS-20 | `WeatherSnapshot` Codable round-trip with its stored key names; extra keys are ignored; an unknown condition reads as `cloudy`. Its current fields are all required; any field added later must be optional, so stored weather without it still decodes. |
| DM-TS-21 | **Raw-value snapshot test:** every `PlayerColor`, `HoleCount`, `Tee` and `WeatherKind` raw value equals a hard-coded list. The test fails if anyone renames a case. |
| DM-TS-22 | Unknown raw values read as the documented defaults (DM-EN-05). |
| DM-TS-23 | `WeatherKind(weatherKit:)` covers every WeatherKit condition (parameterized). |
| DM-TS-24 | `PlayerSnapshot` / `RoundSnapshot` copy every field (including `isMarquee`) and are usable off the main actor. |

### 9.4 Relationships and deletes

Trash regression tests (#224) cover completed/unfinished records, duplicate ids, retained scores, fresh-context persistence, all active read filters, stale edit protection, player recency, stats/handicaps, permanent single deletion, empty Trash, active-record protection and atomic rollback after either purge fails.
| ID | Test |
|----|------|
| DM-TS-30 | Delete a Player → their entries are gone; other players' entries remain. |
| DM-TS-31 | Delete the final player in a round → retain an empty trashed round. Shared rounds remain with positions re-packed. A player may be deleted when their only unfinished round is trashed. |
| DM-TS-32 | Delete a Player in a round in progress → throws `inRoundInProgress`; nothing is deleted. |
| DM-TS-33 | Delete a Round → its entries are gone; its Players remain with their other rounds. |
| DM-TS-34 | Player delete removes `photoData` with the player (external-storage blob gone after save). |
| DM-TS-35 | Round invariants (DM-RD-13) hold after create, delete-player and re-pack. |

### 9.5 Change tracking and concurrency
| ID | Test |
|----|------|
| DM-TS-36 | A local save emits the changed ids on the repository stream once. |
| DM-TS-37 | Persistent history: changes written by a second context (standing in for a CloudKit import) are found from the saved history token, processed once, and the token advances; a second pass finds nothing new; the main context's own saves aren't reported again; pruning history doesn't lose the place. Weather added to a saved round, by this phone or an import, is read back from history without a crash (DM-SC-10; run it on an iOS 27.0 or 26 simulator to see the bug). |
| DM-TS-38 | `BackgroundStore` (`@ModelActor`) returns snapshots, and no `@Model` instance crosses actors (Swift 6 strict concurrency compiles clean). Merging duplicates on it is tested with `DuplicateResolver` (#94). |
| DM-TS-39 | Marquee selection (in-memory container per test): first-player default; later additions preserve a selection or None; replacing / clearing / no-op; unknown or vanished id; read-back / reopen; delete selected / unselected / final player; create a new first player after deleting all; failed save restores all flags; snapshots copy the flag; conflicting imported flags normalize deterministically and idempotently (IC-TS-07). Pure selection logic 100 % coverage. |

### 9.5a Outside courses and scores (#252, `OutsideScoreTests`)
| ID | Test |
|----|------|
| DM-TS-70 | `OutsideScoreRules` (100 %): names trimmed, empty / 61 characters refused, same name ignoring case and spaces; rating 50.0 / 85.0 accepted, 49.9 / 85.1 / two decimals / NaN / infinity refused; slope 55 / 155 accepted, 54 / 156 refused; gross bounds per hole count; `playedOn` is the day at noon UTC, reads back as the same date from UTC−11 to UTC+14, keeps the calendar system, uses the user's today, and tomorrow is refused. |
| DM-TS-71 | Model defaults and the hole-count fallback; snapshots copy every field. |
| DM-TS-72 | `addCourse` validates (name, tee, rating, slope), stamps the clock and refuses a duplicate name and tee while allowing another tee; `courses()` order by name then tee, including a synced duplicate. |
| DM-TS-73 | `addScore` validates, links player and course, copies name / tee / rating / slope and stores the day; the copies survive a course change and deletion; `scores(for:)` order. |
| DM-TS-74 | Deleting a score is permanent and leaves the course; deleting a player deletes their scores only; a player delete whose save fails rolls back with the scores and the course intact (DM-RL-06). |
| DM-TS-75 | A failed save (injected) rolls back an added course, an added score, a score delete and a course delete. `deleteCourse` keeps the course's scores with their copied name, tee, rating and slope (#296). |
| DM-TS-76 | Adding a course, posting and deleting a score each publish on the change stream; the `outsideScores` fixture has what its name says. |

### 9.6 Course data
| ID | Test |
|----|------|
| DM-TS-40 | The bundled `MaynardGC.json` decodes and matches the official card: 4 tees, 9 holes, pars (35), yardages per tee (Blue 3,013, Yellow 2,718, Red 2,601), front / back handicaps, rating / slope per tee, 12 local rules as String Catalog keys (course-maynard-gc.md). |
| DM-TS-41 | `RoundHoleBuilder`: 9 holes → numbers 1–9 with ranks 1, 5, 6, 3, 2, 9, 7, 4, 8; 18 holes → numbers 1–18, holes 10–18 sourced from 1–9 with back handicaps; par 35 / 70; Blue yards 3,013 / 6,026. |
| DM-TS-42 | A malformed course JSON (e.g. trailing comma) fails decoding with a typed error, not a crash. |

### 9.7 Fresh store, cleanup and container
| ID | Test |
|----|------|
| DM-TS-50 | A fresh install creates an empty `MaynardGolf.store` with `MaynardSchemaV1` and the stage-less `MaynardMigrationPlan`; reopening it keeps the data written. |
| DM-TS-51 | With a leftover `default.store` (+ `-wal`, `-shm`) and `Documents/pics/` in a temp sandbox, first launch removes them, creates the new store, and doesn't run again on the next launch. |
| DM-TS-52 | A cleanup failure (injected file-system error) is logged and doesn't stop the app from opening its store. |
| DM-TS-60 | `PersistenceController.inMemory`, `.seeded(fixture)` and `.preview(fixture)` create isolated containers (two in parallel don't share data). |
| DM-TS-61 | A container failure (injected) produces the error state, not a crash; Retry calls the factory again. |

### 9.8 Injected store (`-screenshotStore`, #400, #401)
| ID | Requirement and test |
|----|------|
| DM-TS-80 | `-screenshotStore <path>` opens a provided SwiftData store file instead of a seed or the live store, for App Store screenshots and demos. **Debug only**, like every launch option: Release and TestFlight builds ignore it. An absolute path is read as is (a simulator reads the Mac's disk); a relative one is in the app's `Documents/` folder, where `devicectl device copy to` puts it on a phone. It counts as a UI-test launch (mocked services, in-memory settings, no CloudKit) and wins over `-uiTestSeed`. Test: parsing, path resolution, the store wins over a seed. |
| DM-TS-81 | The app opens a **copy**: the file, its `-wal` / `-shm` siblings and its external-storage folder (`.<name>_SUPPORT`, where large player photos are kept) go to `{tmp}/ScreenshotStore/`, replacing the previous copy, on every open (Try again too). The file given is never written, so a run can be repeated, and the live `MaynardGolf.store` and iCloud are never opened (`.file(URL)`, no CloudKit). Test: the copy has all three files, the source is unchanged after the app opened and used it, and a player's 500 KB photo opens intact. |
| DM-TS-82 | A missing file, or one that isn't a `MaynardSchemaV1` store, shows the store error screen (DM-SC-05) and logs why; there's no fallback to the live store. Test: missing and junk files give the error state. |
| DM-TS-83 | `-uiTestRoutePlayer` (`first`, `marquee`, UUID) and `-uiTestRouteRound` (`latest`, `inProgress`, `latestComplete`, `latestMatch`, UUID) pick what a `-uiTestRoute` opens, so a screenshot or test needn't know a store's UUIDs (`RouteSelector`); `-uiTestHole <n>` makes hole n the round's current hole first, so Hole play opens on it. Without them a route opens the first player and the newest round, as before. Test: each selector against the `appStore` fixture, a selector of the wrong kind finds nothing, a hole out of range leaves the round alone. |

## 10. Definition of done (this story)
- All DM-TS tests pass in CI on iOS 26 with Swift 6 strict concurrency; data-layer coverage ≥ 90 %, pure code (values, enums, snapshots, builders) 100 %.
- `data-model.drawio` is updated in the same PR if any property, relationship or delete rule changes.

#319 fixtures: `strokeNet`, `matchSingles`, `matchTwoVsOne`, `matchBestBall`, `matchScramble`, `matchScrambleThreeVsOne`, `matchClosedEarly`, `matchHalved`, `matchBestBallClosedEarly` are available through LaunchArguments and matching Home previews. The closed-early seeds have five reference-side wins over nine holes (singles and four-player best ball), leaving the round in progress with a 5&4 result; the halved seed has nine equal holes. Unit tests exercise every seed; no full UI suite is required for this implementation run.
