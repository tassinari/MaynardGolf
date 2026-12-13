# 04 — New Round

**Artboards:** New round — stroke; New round — match or stroke copy
**Entry:** Home › "New round" (full-screen cover).
**Exit:** "Cancel" → Home. "Tee off" → Hole play (hole 1).

## 1. Overview
A `background` (Gray 50) screen with a `DSNavigationBar` (Cancel / "New round"), **Setup** (Format, Holes and Match’s Team format in one card), then **Players** cards, **Handicap**, and a sticky "Tee off" button. It replaces the v1 `NewGameView` + `TeeSelectorView`.

## 2. Navigation bar
| ID | Requirement |
|----|-------------|
| NR-NAV-01 | Leading `NeutralPillButton` "Cancel" dismisses with no changes and no confirmation (nothing is saved yet). It's disabled while Tee off saves, so a cancelled screen never starts a round. |
| NR-NAV-02 | Centered title "New round". A trailing 76 pt spacer keeps the title centered. |
| NR-NAV-03 | The bar is translucent `background` @ 78 % + 16 pt blur. Content scrolls underneath it. The native table adds the measured custom-bar space to UIKit’s automatic safe-area insets, so Setup is fully visible at the top and the last controls can scroll clear of Tee off. |

## 3. Holes section (9 / 18)
Maynard GC is a **9-hole course**. An 18-hole round plays the 9 holes twice. The control is drawn on the New round artboard.

| ID | Requirement |
|----|-------------|
| NR-HOL-01 | The Setup card’s second row is "Holes" with a compact trailing two-segment `DSSegmented` control ("9", "18"; `segmentTrack` track, the selected segment `segmentSelected`). Accessibility: a picker labeled "Holes to play". |
| NR-HOL-02 | Default: the last value used (stored in `SettingsStore` as `lastHoleCount`). A first-time user sees **9 holes** selected. |
| NR-HOL-03 | Choosing **18** builds the round from holes 1–9 followed by holes 1–9 again, numbered **10–18**. Holes 10–18 reuse par, yardage, green coordinates and aerial from holes 1–9. |
| NR-HOL-04 | Handicaps come from the official scorecard ([course-maynard-gc.md](course-maynard-gc.md) §3). **18 holes:** holes 1–9 use the front values (2, 10, 12, 6, 4, 18, 14, 8, 16) and holes 10–18 use the back values (1, 11, 13, 5, 3, 17, 7, 9, 15). **9 holes:** the 1–9 rank of the front values (1, 5, 6, 3, 2, 9, 7, 4, 8). |
| NR-HOL-05 | Per-tee yardage (NR-TEE-06) and the round's par update live: 9 holes → front-nine totals, 18 → double. |
| NR-HOL-06 | The CTA label includes the hole count and format: "Tee off · 18 holes · Match". |
| NR-HOL-07 | The hole count is stored on `Round.holeCount` and can't be changed after tee off. |

## 4. Format, sides and per-player tees
| ID | Requirement |
|----|-------------|
| NR-FMT-01 | Setup is the first section: one card with Format, Holes and (in Match) Team format rows, separated by dividers. Each row has a leading label and compact right-aligned segmented control. Format is Stroke / Match. Stroke has four positions; Match groups the positions by side A then B around VS: an `inverseFill` capsule with `onInverseFill` text between two dividers. |
| NR-FMT-02 | Default is the last successfully started format (`SettingsStore.lastFormat`), first time Stroke. Unsaved/cancelled changes are not remembered. |
| NR-FMT-03 | Stroke → Match splits selected players in card order: one on A; two 1v1; three first two vs third; four 2v2. Match → Stroke preserves A then B and every player's tee. |
| NR-TM-01 | Each match side has 1–3 players at tee off. Adding can build an incomplete setup; cross-side drags that empty a side or create a side of four are refused without mutation. Within-side drags reorder. A native UITableView owns insertion positions and row movement, including first-to-last moves and moves between team sections. Add player rows cannot be dragged. Invalid destinations are refused before committing the move. |
| NR-TM-02 | Best ball / Scramble appears as the third Setup row in Match, including singles, matching the artboard. The choice applies to RoundSetup and is remembered (`lastTeamFormat`) only with more than two players; singles keep their existing individual scoring. First choice is Best ball; a pending choice remains available when a team grows. |
| NR-TEE-01 | Tees belong to each filled player slot; there is no round-wide Tees grid. |
| NR-TEE-02 | Each filled slot has inline buttons for the course’s available tees, ordered Red, Yellow, White, Blue. |
| NR-TEE-03 | Each tee button shows a colored dot; the selected dot has an outer ring (dark for White, tee-colored otherwise), with a clear gap around the dot. Reorder mode hides the whole tee selector until Done, and Done redraws every row's tees at once, with no row needing a touch. Swiping a row to show Remove is not Reorder: its tees stay drawn, and cancelling the swipe leaves them drawn. Confirmed native long-press drag sessions also hide selectors until the drag/drop settles or is cancelled. Releasing an unstarted lift never latches the hidden state or blocks later format changes. |
| NR-TEE-04 | Changing a slot's tee changes only that player. Reordering and switching formats preserve it. |
| NR-TEE-05 | Newly filled slots use Settings › Default tees, or the first course tee when unavailable. |
| NR-TEE-06 | Per-tee yardage and rating remain course-derived for the chosen hole count. No shared tee is persisted at tee off. |

## 5. Players section
| ID | Requirement |
|----|-------------|
| NR-PLY-01 | Header "Players · {selected} OF 4". Stroke shows four positions; Match shows two side cards with Add player rows while capacity remains. |
| NR-PLY-02 | Filled row: avatar 40 (marquee ring), first name, manager's "HCP {index}", own inline tee dots. Reorder (shown with at least two selected players) / Done exposes the native three-line drag handles; outside reorder mode, native long-press dragging and swipe-to-remove are available. |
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
| NR-CTA-04 | Weather: when the website's `weatherData` switch is on (X-23), request the current WeatherKit conditions at the course. Tee off **never waits** for them: the round is saved without weather and Hole play opens at once; the weather is added to the saved round when it arrives, even after New round has closed. If it fails, can't be saved or takes longer than 30 seconds, the round keeps no weather and nothing is shown. Weather arriving for a round deleted meanwhile is dropped. When the switch is off, or hasn't been read (it defaults to off), WeatherKit is never called and the round is saved without weather. |
| NR-CTA-05 | A save failure shows the alert "The round couldn't be started. Try again." with OK and keeps the screen open. From the tap until the screen has closed, Tee off shows a spinner and ignores a second tap, and the holes, tees and players can't be changed; a failed save makes them available again. The round uses what was selected when Tee off was tapped. |

## 7. Data
| ID | Requirement |
|----|-------------|
| NR-DT-01 | `NewRoundViewModel` is injected with `PlayerRepository`, `RoundRepository`, `CourseProvider`, `SettingsStore`, `WeatherProviding` and `HandicapManager` (the rows' "HCP" values, HC-MG-01). `PlayerSlots` is the pure, 100%-covered membership/order/tee/side value shared by picker, drag and Tee off. It saves nothing until Tee off. |
| NR-DT-02 | The tees come from the course data: each `TeeInfo` has the stored `Tee`, a catalog name key, a color token, the rating and the slope. No data migration is needed (12-data-model §8). |
| NR-DT-03 | The course JSON has per-tee `rating` and `slope` (`MaynardGC.json`). |
| NR-DT-04 | If the players or course can't be read, "The players couldn't be loaded." shows with "Try again"; nothing on screen changes until a read succeeds. |

## 8. Accessibility identifiers
`newRound.cancel`, `newRound.format.{stroke|match}`, `newRound.slot.{0…3}`, `.tee`, `.tee.{tee}`, `.handle`, `.remove`, `newRound.side.{a|b}`, `.add`, `newRound.vs`, `newRound.teamFormat.{bestBall|scramble}`, `newRound.holes` (segments `.0`/`.1`), `newRound.teeOff`, `newRound.saveError.ok`, `newRound.error`, `newRound.error.retry`; Handicap: `newRound.handicap.toggle`, `newRound.handicap.allowance`, `newRound.handicap.row.{playerId}`, `.strokes`, `.zeroed`, `newRound.handicap.side.{a|b}.team`, `.zeroed`, `newRound.handicap.noIndex`, `newRound.handicap.override`; Override strokes: `overrideStrokes.sheet`, `overrideStrokes.done`, `overrideStrokes.row.{playerId}`, `.decrement`, `.increment`, `.index`, `.strokes`, `.error`, `overrideStrokes.plus`, `overrideStrokes.mode`, `overrideStrokes.reset`.

## 9. Implementation slices
#325 supplies pure slots and RoundSetup construction. #326 supplies the Fairway C screen, independent inline tee selectors, swipe/context removal and drag handles with row/side drop destinations; the picker fills the originating position or side. #327 supplies the full pushed all-players picker with search, exact-ID creation and repository error/retry states (AP-PP). Handicap section and override controls are delivered by #329–#331.


## 10. Handicap (#328)
| ID | Requirement |
|----|-------------|
| NR-HC-01 | Handicap follows the player cards. The switch defaults to `lastUsesHandicaps`, first time off. Off hides all allowance, table, caption and override controls. The switch sits on the right of the "Handicap" header, vertically centered on it, and never moves; turning it on opens the details under it like a drawer (the space grows while the content, already at full size, is uncovered from the top and fades in), and off closes them the same way in reverse, in one animation with no jump (#452). Reduce Motion opens and closes at once. Pending overrides remain local but do not affect saved handicap inputs while off. |
| NR-HC-02 | All numbers come from `PlayingHandicaps`. Stroke columns: Name, HCP, Strokes. Individual match (1v1/best ball): Name, HCP, Strokes, Zeroed. Scramble: one table per side, Name with HCP caption, Strokes/share, Team, Zeroed; side totals appear once. |
| NR-HC-10 | **Layout** (#330; boards "New round — stroke", "… match or stroke copy", "… match scramble variation"): the section sits under the player cards. Header "Handicap" with a trailing system switch (VoiceOver "Use handicaps"). The allowance card is white: "Handicap allowance" with the value ("85%") trailing, a full-width slider (VoiceOver "Handicap allowance percent"), and "0%" / "100%" under its ends. Each table is a white card with a Gray 50 (`tableStripe`) caps header row (NAME, HCP, STROKES, ZEROED / TEAM), 36 pt tall, then 48 pt rows (56 pt in scramble, where the name carries "HCP {index}"). Number columns have a fixed, Dynamic-Type-scaled width; the name takes the rest. In scramble each side's share caption sits above its table, side A above side B, with Team and Zeroed once per side, vertically centered across its rows. The no-index caption follows the tables, then the blue **Override** link (NR-OV-03). With no player picked yet, the tables, caption and Override are hidden; the switch and allowance stay. Tokens only, Light and Dark. |
| NR-HC-03 | Allowance is a 0–100 whole percentage, default `lastAllowance` (first time 85). The slider has a smooth track with no extra row of native step ticks (#396); its binding still rounds to whole percentages. It snaps to 85 within ±3 percentage points, with one injected selection haptic on entering the detent. Invalid/nonfinite input is ignored; endpoints clamp to the valid range. |
| NR-HC-04 | Stroke and individual match show the allowance. Scramble hides it and retains the preference without applying it. |
| NR-HC-05 | Scramble side captions: Full handicap (one); Team handicap = 35% low + 15% high (two); Team handicap = 20% low + 15% middle + 10% high (three). Rows preserve side/card order; shared arithmetic ranks/rounds shares and sums/zeroes teams. |
| NR-HC-06 | Indexes come only from HandicapManager or round-local index overrides. Missing indexes display — and calculated strokes 0; show "Players without an index get no strokes. Use Override to set them." while a player without an index has no override. Any active override wins in every corresponding setup column/caption. |
| NR-HC-07 | Remember the switch and allowance only after a successful Tee off. Cancel/save failure remembers neither. Format changes, hidden allowance and switch off preserve pending local choices; overrides never persist into the next setup. |
| NR-HC-08 | Tee off freezes current manager inputs, own tees, holes, format, allowance and active overrides when it's tapped. RoundSetup persists index/source, CH, effective player or team strokes and override flags. With handicaps off pass no overrides and save no effective strokes/override flags. Later index changes cannot alter the frozen round. |
| NR-HC-09 | Rows recompute on index, tee, holes, side/order, format, team format, allowance or override changes. Removing/deleting a selected player drops their override; a later re-add starts calculated. Override/allowance writes are refused while Tee off saves. |

## 11. Override state
| ID | Requirement |
|----|-------------|
| NR-OV-01 | One pending override per selected player: strokes −10…54 or index −10.0…54.0 at one decimal. Either kind replaces the other; invalid values preserve the previous valid override. They never mutate Player or HandicapManager. |
| NR-OV-02 | Reset clears every override. Closing/reopening the sheet retains overrides; tee, holes, sides, allowance and format changes retain them, and PlayerSlots membership removal clears them. |
| NR-OV-03 | **Override strokes sheet** (#331; board "New round — override strokes sheet"), from Override under the tables: title **Override strokes**, trailing **Done**, which only dismisses (every change applies as it's made). Message: "Set the strokes each player gets, instead of the handicap calculation." Then a row per selected player in card order: first name over "HCP {index}" (an Index override shows the typed index) and the strokes the main table shows (the playing handicap, or the player's share in scramble; the side totals follow in the tables). Rows have no avatar, as the board draws them. |
| NR-OV-04 | **Strokes mode** (the default each time the sheet opens): a − / + stepper per row sets a Strokes override one below or above the shown value, clamped to −10…54 (a button at its bound is disabled). VoiceOver: "Decrease strokes" / "Increase strokes". |
| NR-OV-05 | **Change by Index** switches every row to an index field (the link then reads **Change by strokes**): the decimal pad with the ± key, AP-HC-02's input rules, prefilled with the index in use (blank without one). A valid entry becomes an Index override, replacing a Strokes one, and strokes follow through `PlayingHandicaps`; blank clears the player's override; invalid text stays in the field with "Enter a number from +10.0 to 54.0" under the row and puts back the override the field had when the edit began (a valid prefix typed on the way, like the "6" of "60", never sticks; leaving the field ends the edit). Switching modes changes no override. |
| NR-OV-06 | **Reset to calculated** clears every override and any typed index. Overrides are for this round only: they never change `Player.handicapIndex`, and Tee off saves them with `strokesOverridden` / `indexOverridden` set (NR-HC-08). The sheet's logic is `OverrideStrokesViewModel` (pure over NewRoundViewModel, 100 %). |
