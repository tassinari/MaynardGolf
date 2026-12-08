# 08 — Scorecard (live, portrait + landscape)

**Artboards:** Scorecard · Scorecard — one player · Scorecard — landscape
**Entry:** Hole play › "Card".
**Exit:** Back (accessibility "Back to hole") → Hole play.

## 1. Overview
A live scorecard for the round in progress. In **portrait** it's a vertical table (holes as rows, players as columns). Rotating to **landscape** gives a horizontal table (holes as columns, players as rows), like a paper card. Both are **read-only**: there's no editing from the scorecard. Scores are entered and changed only in Hole play. Landscape is supported on **this screen only**.

## 2. Header (both orientations)
| ID | Requirement |
|----|-------------|
| SC-HDR-01 | Leading back circle button (accessibility "Back to hole"). |
| SC-HDR-02 | Title "Scorecard" (SF Pro 700). |
| SC-HDR-03 | Status line "PAR {72} · THRU {n}", where `n` = the number of holes where every player has a score. |
| SC-HDR-04 | Date / time line "{Wed, Nov 11} · {9:42 AM}" (the round's start). Landscape shows it on the status line: "PAR 72 · THRU 1 · WED, NOV 11 · 9:42 AM". |
| SC-HDR-05 | `WeatherIcon` with temperature ("62°"), accessibility "Sunny, 62 degrees". Hidden if the round has no weather. |

## 3. Portrait table
| ID | Requirement |
|----|-------------|
| SC-PT-01 | The table content has **8 pt horizontal insets** on both sides, shared by headers, hole rows and totals. Columns are **HOLE** (40 pt), **PAR** (34 pt), then **four equal-width player display slots**, independent of how many players are present (#204). HOLE / PAR labels are centered over their numeric cells with space from the rounded card edge. Actual players fill the slots from left to right in card order; remaining slots have blank headers, score cells and totals (no avatar, name, dot or dash). A lone player occupies the first slot, never a stretched or centered column. |
| SC-PT-02 | The player column header shows a 28 pt avatar, first name and running `ToParText` (under par `underPar`, else `textSecondary`). The header is pinned while the table scrolls. Blank player slots show nothing. |
| SC-PT-03 | Rows: holes 1–9, then an **OUT** total row, holes 10–18, an **IN** total row and a **TOT** total row (for a **9-hole round**: holes 1–9 and a TOT row only, no OUT/IN. An 18-hole round plays the 9 holes twice and shows 10–18 as the second nine). |
| SC-PT-04 | Hole rows are 40 pt with a hairline top border and alternating white / Gray 50 (`tableStripe`) backgrounds. The **current hole** row is highlighted in Blue 100 (`currentHoleHighlight`). Five 1 pt vertical lines in `tableHeaderBorder` (`#C7C7CC`, `#48484A` in Dark; the header's bottom border, a shade darker than the row hairlines, #283) separate HOLE from PAR, PAR from the first player slot (#283) and the four player slots from each other, continuously from header through totals, including blank slots; these lines are decorative and never intercept taps. |
| SC-PT-05 | Real-player score cells use `ScoreMark` in a 30 × 30 pt square frame in both the full scorecard and compact Round detail table (#365). Unplayed holes show "·" in Gray 300 (`scoreEmpty`); unoccupied player slots remain blank without a score mark. |
| SC-PT-06 | Total rows are 42 pt, Orange 100 (`surfaceTotals`) background, Orange 300 (`totalsBorder`) top border, sums in SF Pro 700, Ink. A segment with no scores yet shows "–". |
| SC-PT-07 | A `ScoreLegend` under the table: Eagle, Birdie, Bogey, Double+. |

## 4. Landscape table
| ID | Requirement |
|----|-------------|
| SC-LS-01 | Grid columns: label (112 pt), holes 1–9, **OUT** (42), holes 10–18, **IN** (42), **TOT** (46). A 9-hole round shows label, 1–9, **TOT** only. |
| SC-LS-02 | Row **HOLE** (34 pt, Gray 100 (`surfaceRaised`) background, hole numbers SF Pro 700 16). Row **PAR** (30 pt, Gray 50 (`tableStripe`), `textSecondary`). Then one 46 pt row per player with a 24 pt avatar, first name (ellipsized) and `ScoreMark`s (30 × 30 pt square frames, #365). |
| SC-LS-03 | The current hole's column is highlighted in Blue 100 across every row. Total columns use Orange 300 (header) / Orange 100 (body). |
| SC-LS-04 | The legend and weather sit in the header row to save vertical space. |
| SC-LS-05 | It fills the width on an iPhone in landscape (hole columns share the space left after the label and total columns). Handicap score columns have a 46 pt minimum width so the enlarged dots and net annotations fit beside the square score marks (#365). Where 18 holes don't fit, the grid scrolls horizontally. |

## 5. Behavior and data
| ID | Requirement |
|----|-------------|
| SC-BH-01 | Updates live when a score is saved (observation). |
| SC-BH-02 | **Landscape is for this screen only.** The rest of the app (including Round detail, which reuses the table) is portrait-locked. On the Scorecard, rotating the device switches between the portrait and landscape tables automatically (`verticalSizeClass`). |
| SC-BH-05 | Orientation lock: the app declares portrait and both landscapes (`INFOPLIST_KEY_UISupportedInterfaceOrientations` in `Config/App.xcconfig`), and `OrientationController` (in the environment, like the router, and read by `AppDelegate.application(_:supportedInterfaceOrientationsFor:)`) returns `.portrait` everywhere except while the Scorecard is on screen, where it returns `.allButUpsideDown`. The Scorecard calls `allowLandscape()` when it appears and `lockPortrait()` when it goes. |
| SC-BH-06 | Leaving the Scorecard while in landscape (Back) returns to Hole play in **portrait**, with no landscape flash of Hole play: Back calls `lockPortrait()` (a portrait geometry update and a supported-orientations refresh) before it pops; leaving any other way locks on disappear. |
| SC-BH-07 | **Read-only:** cells have no tap action, no context menu and no edit affordance. VoiceOver exposes them as static text (no button trait). |
| SC-BH-03 | `ScorecardViewModel` builds a `ScorecardModel(round:players:course:)` from value snapshots (`RoundSnapshot`, `PlayerSnapshot`) and the course: one column per player in card order (first name, color, photo, scores, running to-par, OUT / IN / TOT through `ScoreFormatter`), the rows (holes 1–9, OUT, 10–18, IN, TOT; 9 holes: 1–9, TOT) with each row's par, the round's par, THRU and the current hole (nil once the round is finished, so Round detail and the PDF show no highlight). A card whose player is missing (only possible for a moment while a deletion syncs) is left out. It's a pure transform with 100 % unit coverage. **The same model is reused by Round detail and PDF export.** `playerSlots` provides four optional columns for portrait display only. `columns`, hole scores and total arrays retain their real player count; blank display slots never create fake player records or scores. Handicap/match table and PDF integrations consume the authoritative scoreColumns/displayRows projection (SC-MD-01), including actual team cards; legacy arrays remain real-player-only. |
| SC-BH-04 | The `ScorecardTable` component takes the model plus an orientation, so it can be reused in Round detail (portrait, no current-hole highlight). |

## 6. Accessibility
- Each score cell reads "{Player}, hole {n}, {score}, {score name}". Empty cells read "not played".
- Identifiers: `scorecard.back`, `scorecard.thru`, `scorecard.cell.{hole}.{playerId}`, `scorecard.total.{out|in|tot}.{playerId}`, `scorecard.error.retry`; portrait layout: `scorecard.table`, `scorecard.player.{playerId}` for occupied headers only; alignment checks use `scorecard.header.{hole|par}`, `scorecard.hole.{n}` and `scorecard.par.{n}`.
- If the round can't be read, "The scorecard couldn't be loaded." shows with Try again.



## 7. Shared handicap/match model (#337)
| ID | Requirement |
|----|-------------|
| SC-PT-HC-01 | Handicap rounds expose the round-count-specific HCP ranks after PAR and an additional NET total beneath TOT. Headers and OUT/IN/TOT remain gross. No Net switch. Off has no HCP, dots, net annotations or NET total. |
| SC-PT-HC-02 | Each authoritative score cell exposes gross, signed allocated strokes, positive dot count, optional net (only on a nonzero-allocation hole), and net-based contributing-winner state. Missing gross stays missing; plus handicaps give strokes back and have no dots. StrokeAllocation owns net values and partial totals. Score cells draw positive stroke allocations as 5 pt dots at bottom left and the optional net as a 13 pt semibold numeral at bottom right; no outline is drawn around a contributing winning score (#365). |
| SC-PT-MP-01 | Match has a reference-side +/− column between sides. Decided holes use nUP / nDN / AS; undecided holes use ·; holes after close-out are empty. OUT/IN use the running/frozen margin at the last decided hole in that segment, and show · until that segment has a decision. TOT uses the reference-side UP / DN margin for a last-hole finish, so a reference-side loss reads 1DN rather than the winner's 1UP (#383); early close-outs use the shared compact result, and open matches use the current live tag. Running margins and subtotals use UP / DN / AS; final TOT uses Halfed for a tie or compact close-out (e.g. 3&2), shared with PDF (#368). The portrait column is 40 pt, and landscape match labels are capped to that width; a longer final-result label wraps onto two centered caption lines instead of shrinking or widening its hole (#368). |
| SC-PT-MP-02 | Portrait keeps four player positions. Individual rows group side A, match column, side B, then right-end blanks. Scramble merges each side's actual member positions into one authoritative team cell, with the same score metadata. A missing-side fallback retains only the surviving original team card, shown as stroke without match margins. |
| SC-LS-HC-01 | Landscape/PDF consume the same authoritative cards and net/match values: HCP under PAR; +/− between sides; one row per side for scramble. NET totals use the shared projection. |
| SC-MD-01 | `columns`, `rows` and `playerSlots` preserve real-player data for compatibility. `scoreColumns` and `displayRows` expose actual score owners, with no fake scores for padding. `portraitSlots` is display-only span/blank/match geometry. `thru` counts holes scored by every authoritative surviving card. All transforms are pure and 100% unit-covered. |
| SC-MD-02 | `highlightsCurrentHole: false` disables the live highlight for Round detail/print, including an unfinished round. Frozen effective strokes and reference side supply all arithmetic; current player indexes/marquee settings are not consulted. Model #337 prepares the fields; the view and PDF integrations land in #338/#339. |

### Shared scorecard surfaces (#338)

The live portrait and landscape tables and Round detail consume `scoreColumns`, `displayRows`, and `portraitSlots`. HCP is shown only with handicaps enabled. Each score cell keeps its gross mark and allocated dots. The live portrait and landscape tables retain the net corner value; Round detail alone suppresses per-hole net numerals and their spoken labels via `showsHoleNetScores: false` (#393). NET summary totals remain visible and never replace gross totals. Match margins sit between the sides and use emphasis for ahead, matchBehind for behind and primary text for even. Scramble headers stack the side's avatars and span its occupied portrait positions. Empty right positions retain their dividers. Round detail always disables current-hole highlighting, including unfinished rounds.
