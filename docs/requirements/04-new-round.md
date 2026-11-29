# 04 — New Round

**Artboard:** New round
**Entry:** Home › "New round" (full-screen cover).
**Exit:** "Cancel" → Home. "Tee off" → Hole play (hole 1).

## 1. Overview
A `background` (Gray 50) screen with a `DSNavigationBar` (Cancel / "New round"), **Format**, four **Players** slots, conditional **Team format**, then **Holes** (9 / 18) and a sticky "Tee off" button. It replaces the v1 `NewGameView` + `TeeSelectorView`.

## 2. Navigation bar
| ID | Requirement |
|----|-------------|
| NR-NAV-01 | Leading `NeutralPillButton` "Cancel" dismisses with no changes and no confirmation (nothing is saved yet). It's disabled while Tee off saves, so a cancelled screen never starts a round. |
| NR-NAV-02 | Centered title "New round". A trailing 76 pt spacer keeps the title centered. |
| NR-NAV-03 | The bar is translucent `background` @ 78 % + 16 pt blur. Content scrolls underneath it. |

## 3. Holes section (9 / 18)
Maynard GC is a **9-hole course**. An 18-hole round plays the 9 holes twice. The control is drawn on the New round artboard.

| ID | Requirement |
|----|-------------|
| NR-HOL-01 | `SectionHeader` "Holes" below Team format, then a full-width two-segment `DSSegmented` control ("9 holes", "18 holes"; `segmentTrack` track, the selected segment `segmentSelected`). Accessibility: a picker labeled "Holes to play". |
| NR-HOL-02 | Default: the last value used (stored in `SettingsStore` as `lastHoleCount`). A first-time user sees **9 holes** selected. |
| NR-HOL-03 | Choosing **18** builds the round from holes 1–9 followed by holes 1–9 again, numbered **10–18**. Holes 10–18 reuse par, yardage, green coordinates and aerial from holes 1–9. |
| NR-HOL-04 | Handicaps come from the official scorecard ([course-maynard-gc.md](course-maynard-gc.md) §3). **18 holes:** holes 1–9 use the front values (2, 10, 12, 6, 4, 18, 14, 8, 16) and holes 10–18 use the back values (1, 11, 13, 5, 3, 17, 7, 9, 15). **9 holes:** the 1–9 rank of the front values (1, 5, 6, 3, 2, 9, 7, 4, 8). |
| NR-HOL-05 | Per-tee yardage (NR-TEE-06) and the round's par update live: 9 holes → front-nine totals, 18 → double. |
| NR-HOL-06 | The CTA label includes the hole count and format: "Tee off · 18 holes · Match". |
| NR-HOL-07 | The hole count is stored on `Round.holeCount` and can't be changed after tee off. |

## 4. Format, sides and per-player tees
| ID | Requirement |
|----|-------------|
| NR-FMT-01 | Format is Stroke / Match, the first section. Stroke has four positions; Match groups the positions by side A then B around VS. |
| NR-FMT-02 | Default is the last successfully started format (`SettingsStore.lastFormat`), first time Stroke. Unsaved/cancelled changes are not remembered. |
| NR-FMT-03 | Stroke → Match splits selected players in card order: one on A; two 1v1; three first two vs third; four 2v2. Match → Stroke preserves A then B and every player's tee. |
| NR-TM-01 | Each match side has 1–3 players at tee off. Adding can build an incomplete setup; cross-side drags that empty a side or create a side of four are refused without mutation. Within-side drags reorder. Row drops insert before the target in its upper half and after it in its lower half, so a direct downward drag reaches the final slot. Card padding and empty Add player rows append to the destination card/side, with the same side limits. |
| NR-TM-02 | Best ball / Scramble is offered only in Match with more than two players. Remember the last successful choice (`lastTeamFormat`), first time Best ball. Hidden means no team format in RoundSetup; the remembered choice remains available when a team grows. |
| NR-TEE-01 | Tees belong to each filled player slot; there is no round-wide Tees grid. |
| NR-TEE-02 | Each filled slot has a tee pill/menu listing the course's available tees. |
| NR-TEE-03 | The pill shows tee dot, localized tee name and up/down chevrons. |
| NR-TEE-04 | Changing a slot's tee changes only that player. Reordering and switching formats preserve it. |
| NR-TEE-05 | Newly filled slots use Settings › Default tees, or the first course tee when unavailable. |
| NR-TEE-06 | Per-tee yardage and rating remain course-derived for the chosen hole count. No shared tee is persisted at tee off. |

## 5. Players section
| ID | Requirement |
|----|-------------|
| NR-PLY-01 | Header "Players · {selected} OF 4". Stroke shows four positions; Match shows two side cards with Add player rows while capacity remains. |
| NR-PLY-02 | Filled row: avatar 40 (marquee ring), first name, manager's "HCP {index}", own tee pill and three-line drag handle. |
| NR-PLY-03 | At most four distinct players. Removing leaves an empty stroke position; match compacts each side. Order is top-to-bottom in Stroke, A then B in Match, used as cardPosition. |
| NR-PLY-04 | On first successful load, only the marquee fills position 1 (side A in Match). Without marquee all positions are empty. Prior rounds never select players. Reloads retain edited slots and drop deleted players. |
| NR-PLY-05 | Picker order: repository's most-recently-played order, then first name/full name A–Z ignoring case and accents. |
| NR-PLY-06 | An empty position/side pushes the Add player picker for that exact destination (#327). A player already in any slot cannot be selected again. Creation in the picker fills that destination. |
| NR-PLY-07 | Empty positions remain available even with no players; the picker supplies no-players/New player, search, read-error and retry states (#327). |

## 6. Tee off button
| ID | Requirement |
|----|-------------|
| NR-CTA-01 | `StickyBottomCTA` with a full-width 56 pt `PrimaryButton` "Tee off · {9 \| 18} holes · {Stroke \| Match}". The label updates live with the hole count and format. |
| NR-CTA-02 | Enabled with at least one player in Stroke or both sides populated in Match, with course loaded and no save in progress. |
| NR-CTA-03 | Freeze `RoundSetup` from slots in card order: own tees, sides, format, conditional team format, manager indices and marquee reference. Save through RoundRepository, dismiss, and push Hole play at hole 1. Remember holes/format/team format only after success. |
| NR-CTA-04 | Weather: request the current WeatherKit conditions at the course, waiting at most 4 seconds. If that fails or takes longer, save the round without weather (non-blocking). |
| NR-CTA-05 | A save failure shows the alert "The round couldn't be started. Try again." with OK and keeps the screen open. Tee off shows a spinner while it saves and ignores a second tap; the holes, tees and players can't be changed meanwhile, and the round uses what was selected when Tee off was tapped. |

## 7. Data
| ID | Requirement |
|----|-------------|
| NR-DT-01 | `NewRoundViewModel` is injected with `PlayerRepository`, `RoundRepository`, `CourseProvider`, `SettingsStore`, `WeatherProviding` and `HandicapManager` (the rows' "HCP" values, HC-MG-01). `PlayerSlots` is the pure, 100%-covered membership/order/tee/side value shared by picker, drag and Tee off. It saves nothing until Tee off. |
| NR-DT-02 | The tees come from the course data: each `TeeInfo` has the stored `Tee`, a catalog name key, a color token, the rating and the slope. No data migration is needed (12-data-model §8). |
| NR-DT-03 | The course JSON has per-tee `rating` and `slope` (`MaynardGC.json`). |
| NR-DT-04 | If the players or course can't be read, "The players couldn't be loaded." shows with "Try again"; nothing on screen changes until a read succeeds. |

## 8. Accessibility identifiers
`newRound.cancel`, `newRound.format.{stroke|match}`, `newRound.slot.{0…3}`, `.tee`, `.tee.{tee}`, `.handle`, `.remove`, `newRound.side.{a|b}`, `.add`, `newRound.vs`, `newRound.teamFormat.{bestBall|scramble}`, `newRound.holes` (segments `.0`/`.1`), `newRound.teeOff`, `newRound.saveError.ok`, `newRound.error`, `newRound.error.retry`.

## 9. Implementation slices
#325 supplies pure slots and RoundSetup construction. #326 supplies the Fairway C screen, independent tee menus, swipe/context removal and drag handles with row/side drop destinations; the picker fills the originating position or side. #327 supplies the full pushed all-players picker with search, exact-ID creation and repository error/retry states (AP-PP). Handicap controls follow in their own story.
