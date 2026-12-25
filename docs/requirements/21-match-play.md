# 21 — Match play, team formats and net scoring

**Scope:** the rules shared by round setup, persistence, scoring and every result surface. This is a specification for [#317](https://github.com/tassinari/MaynardGolf/issues/317), written in [#318](https://github.com/tassinari/MaynardGolf/issues/318); its implementation follows in #319–#323 and the screen stories.
**Source:** the owner's `HandicapMatch.md` notes (local, not committed), the owner decisions in #317 dated 29 November 2026, and the calculation/scoring contracts in #320–#322.
**Design references:** iPhone C's New round — match or stroke, match scramble and override strokes sheet; Enter score modal HCP; Scorecard — HCP and +/−; Round detail match results. The older Round complete Match, Match Teams and Match TIE screens are superseded by direct Round detail on completion (#459). The rules below settle the scoring; screen-specific presentation belongs to each screen's requirements.

## 1. Formats, setup and frozen values

| ID | Requirement |
|----|-------------|
| MP-FMT-01 | A round is **Stroke** or **Match**, over 9 or 18 holes. Stroke has 1–4 distinct players playing their own balls, with no sides or team score. |
| MP-FMT-02 | Match has exactly two nonempty sides, each with 1–3 distinct players and at most four players altogether: **1v1, 2v1, 2v2 or 3v1**, including the reversed orientation. A player belongs to exactly one side. Empty slots are setup/display space, not players. Tee off is disabled until the setup is valid; an initial marquee player alone cannot start a match. |
| MP-FMT-03 | When either match side has two or more players, one **Team format** applies to the match: **Best ball** (an individual ball and gross score per player) or **Scramble** (one gross score per side per hole, including a solo side). A 1v1 uses individual balls and the best-ball handicap/zeroing rules, with no team-format selector. Stroke ignores the remembered team format. |
| MP-FMT-04 | The marquee player, when available, initially fills **slot 1** on New round; the other slots start empty. Without one all slots start empty. The golfer can move the marquee player, change the order, or remove them. Final explicit slot order determines card order; dragging across the match divider changes sides. A player is never reordered just because a marquee flag or score changed. |
| MP-FMT-05 | Each player selects **their own tee**. There is no authoritative round-level tee; a shared-tee label is derived only when every entry has the same tee, otherwise it is **Mixed tees**. Side membership never silently changes an entry's tee. Each player's tee supplies their rating, slope, par and yardages. |
| MP-FMT-06 | A validated `RoundSetup` is the only way to start a round (#319). At tee off, freeze format, hole count, final card order, sides, team format, every entry's tee, handicaps on/off, allowance, index source/value, overrides, calculated strokes and the match reference side. Later settings, index recalculation or marquee changes do not change them. Editing hole scores is allowed; changing this setup requires a new round. |
| MP-FMT-07 | The **reference side** is the side containing the marquee player at tee off, if that player is included; otherwise the side of the player in final card position 1. Moving the marquee player before tee off changes which side is the reference. Store the reference side's identity with setup; every live/final text surface uses it consistently. |
| MP-FMT-08 | New round remembers Format, Team format, Handicaps on/off and Allowance after a successful tee off, as it remembers 9/18 holes. First use: **Stroke, Best ball, off, 85%**. The team-format and allowance preferences survive modes in which they are unused. Per-player overrides are not remembered across rounds. |
| MP-FMT-09 | Completed stroke and best-ball rounds remain eligible for the handicap index and individual Player card/Home statistics, using each player's **gross** scores and own tee, subject to the existing completeness rules. **Every scramble round is excluded from every individual index and statistic**, including the solo player's side of an unequal match. Scramble rounds still appear in round/history lists. Scores entered after match close-out still count in an eligible individual round. |
| MP-FMT-10 | Match state/result is **derived, never persisted**. Store individual scores for stroke/best ball and one `RoundTeam` score array per scramble side, plus the frozen setup needed to reproduce the result. Value snapshots carry those inputs off the main actor. No migration is introduced: #319 changes `MaynardSchemaV1` in place under X-18. |

## 2. Playing handicaps and overrides

`R(x)` means rounding to the nearest integer, with an exact half **away from zero**: `2.5 → 3`, `−2.5 → −3`. A stored negative handicap is a plus handicap; for example index `−2.1` is displayed as `+2.1`.

| ID | Requirement |
|----|-------------|
| MP-HC-01 | Setup obtains each player's current `PlayerHandicap` from `HandicapManager` (calculated index first, otherwise starting index; HC-SRC-01…04). Calculations and overrides are round-local and never change that player's stored starting index or calculated index. The tee-off snapshot retains the value/source used. |
| MP-HC-02 | **18-hole course handicap:** `CH = R(index × slope / 113 + rating18 − par18)`, using that entry's tee. Share the course-handicap calculation with `HandicapCalculator` (HC-CA-03), so match setup and handicap score adjustment cannot use different formulas. |
| MP-HC-03 | **9-hole course handicap:** `CH = R((index / 2) × slope9 / 113 + rating9 − par9)`. For the current Maynard data, `rating9 = rating18 / 2`, `slope9 = slope18` and `par9 = 35` (NR-TEE-06 / HC-CA-09); this is equivalent to halving the **unrounded** 18-hole expression, then rounding once. Do not halve an already rounded 18-hole CH. Retain the exact `index / 2` in this release's shared calculation; the separate WHS half-index rounding step is discussed below. |
| MP-HC-04 | For stroke, best ball and 1v1, **Strokes** (playing handicap before match zeroing) = `R(CH × allowance / 100)`. Allowance is a whole percentage, **0…100%**, default **85%**, with the setup slider's 85% detent. At 0% all calculated Strokes are zero; at 100% they equal CH. |
| MP-HC-05 | **Stroke:** allocate the player's Strokes directly, without zeroing. **Best ball and 1v1:** let `low = min(Strokes)` over every player in both sides; **Zeroed = Strokes − low**. The lowest player receives zero; ties at the lowest all receive zero. Do not zero each side separately, or apply the allowance to a difference already zeroed. |
| MP-HC-06 | **Chosen rounding/allowance policy (#318, #320): round CH first, then the allowance result.** This intentionally preserves the owner's examples and existing rounded-CH contract; it differs from WHS Appendix C's unrounded-CH allowance calculation. The common 85% default, including 1v1, is this app's selected allowance, not a claim that WHS recommends 85% for every format. Do not silently substitute a competition's allowance or the unrounded formula. |
| MP-HC-07 | **Scramble:** no general allowance slider is applied. Rank each side's players by signed CH, lowest to highest; equal CHs use card order as a stable tie-break. For ranking only, treat an absent CH as zero; that player's calculated share still stays zero under MP-HC-10. Assign shares: **two players 35% / 15%; three players 20% / 15% / 10%; one player 100%**. Equal indexes on different tees can have different CHs: rank the course handicaps, not the indexes. |
| MP-HC-08 | Each scramble player's **Strokes/share = R(CH × assigned share)**, independently; a side's **Team = sum of those rounded shares**. Then **Zeroed team = Team − min(Team of the two sides)**. Allocate the zeroed **team** value to the side's score, not each player's share. This per-share rounding is the explicit #320 policy; summing fractional shares and rounding just the team is not equivalent and is not used. A solo side uses its whole CH, not 35% or the remembered 85% allowance. |
| MP-HC-09 | Plus handicaps flow through as signed negatives, including scramble shares and overrides. In stroke, a negative Strokes gives strokes back (MP-ST-03). Match zeroing still subtracts the signed minimum: Strokes `−3` and `4` become `0` and `7`. Never take absolute values, clamp a calculated CH to zero, or clamp the resulting zeroed handicap to the override input range. |
| MP-HC-10 | **No index:** CH is absent, calculated Strokes/share is **0**, and `hasNoIndex` is true so setup can show **No index**. Do not feed an invented index of zero into the rating/par correction. In best ball that zero is still included in match zeroing; against a plus player it can therefore receive positive Zeroed strokes. The handicap-index calculator's existing no-index hole cap/expected-nine rules are separate and unchanged. |
| MP-HC-11 | One override per player: **Strokes** is an integer `−10…54`; **Index** is `−10.0…54.0`, at most one decimal (AP-HC-02), with plus values stored negative. A Strokes override directly replaces that player's displayed Strokes (or rounded scramble share); do not apply an allowance or share to it again. An Index override replaces the input index, then recomputes CH, scramble rank/share or allowance, as appropriate. Supplying one override kind replaces the other. |
| MP-HC-12 | Zeroing and scramble team sums use overridden values. A Strokes override with no index leaves CH absent and `hasNoIndex` true, but its explicit Strokes are used. An Index override supplies the missing calculation input and clears `hasNoIndex`. Overrides survive changes of tee, holes, sides, format, team format and allowance; remove them when their player leaves setup or on **Reset**. Reset returns to the manager-supplied inputs and current setup settings. `PlayingHandicaps.Overrides` stores pending overrides by player ID: `set` validates/replaces either kind, `retainPlayers` removes departed players, and `reset` clears them. The setup owner retains that value while changing settings. |
| MP-HC-13 | **Handicaps off:** all effective hole strokes are zero and net equals gross; no override, percentage or scramble share affects scoring. Setup may retain its pending overrides while toggled off, but the saved round records handicaps off and zero effective strokes. Turning it back on before tee off recomputes using the retained setup. |
| MP-HC-14 | `PlayingHandicaps` (#320, in `MaynardGolf/Handicap/`) is pure: setup values and course data in; per-player index used, optional CH, Strokes, Zeroed and `hasNoIndex`, plus scramble Team/Zeroed values, out. No SwiftData, system clock or view calculations. Share it between New round, the override sheet and tee off, with **100%** coverage (`playing handicap logic`). The value API accepts ordered `PlayingHandicaps.Player` inputs with manager provenance and resolved `TeeInfo`, plus calculation-only Format/TeamFormat/Side choices; #319 adapters own persisted setup validation. `players` preserves card order and `teams` contains only scramble sides. `handicapStrokes` is the effective input to `StrokeAllocation`: signed Strokes for stroke, Zeroed for individual match, Zeroed team for scramble, and nil while handicaps are off. Scramble players have no individual effective strokes. No-index metadata and index/CH preview values remain available while off; all Strokes/team values are zero. New round/override-sheet/tee-off wiring belongs to their setup stories. |

`PlayingHandicaps` also supports transient setup previews (MP-FMT-02): a scramble side with more than three players has zero calculated shares and no team result. Pending overrides and index/CH metadata remain available for editing, and valid-side calculations resume when players move back. Empty or oversized sides do not participate in team zeroing. `RoundSetup` still prevents tee off until the complete setup is valid.

### WHS check and the app's chosen policy

Checked on **29 November 2026** against [WHS Appendix C — Handicap Allowances](https://www.randa.org/en/roh/appendices/appendix-c) and [Rule 6 — Course Handicap and Playing Handicap Calculation](https://www.randa.org/en/roh/the-rules-of-handicapping/rule-6). Appendix C applies an allowance to the unrounded CH and rounds later; the app deliberately uses MP-HC-06 instead. Its match-zeroing and plus-stroke allocation principles inform MP-HC-05 and MP-ST-03. The fixed scramble shares come from the owner's #317/#320 decisions; **round each share separately**, as #320 requires.

[USGA Rule 6.1b — 9-hole rounds](https://www.usga.org/content/usga/home-page/handicapping/roh/Content/rules/6%201b%209%20holes.htm) rounds half the index to one decimal and uses the rated nine's actual rating/slope. Maynard's existing half-rating, unchanged-slope convention and exact half-index are retained by MP-HC-03 for agreement with HC-CA-09. The worked examples specify this app policy, not full WHS competition certification. All four current Maynard tees have the same par, so no extra different-par adjustment is introduced.

## 3. Strokes per hole and net scores

Let `N` be 9 or 18, `h` the hole's handicap rank in `1…N`, and `S` the **effective** handicap strokes frozen at tee off.

| ID | Requirement |
|----|-------------|
| MP-ST-01 | `S` is a player's Strokes in stroke, their **Zeroed** in best ball/1v1, or the scramble side's **Zeroed team**. With handicaps off `S = 0`. Use the hole handicaps for the selected hole count, NR-HOL-04 / CRS-HC-01…02: the front/back 18-hole ranks differ, and 9 holes use the front-nine ranks compressed to 1…9. Do not give the second nine the first nine's 18-hole ranks. |
| MP-ST-02 | For `S ≥ 0`, let `q = S / N` (integer quotient), `r = S mod N`. Every hole receives `q` strokes, plus one on ranks `1…r`. This handles more strokes than holes without a cap; the allocation sums to `S`. |
| MP-ST-03 | For `S < 0`, let `q = abs(S) / N`, `r = abs(S) mod N`. Every hole has signed allocation `−q`, with one more given back (`−1`) on ranks `N−r+1…N`. With `r = 0` no hole gets an extra. Thus `−2` over 18 holes gives back one on ranks **18 and 17**; over 9 holes on ranks **9 and 8**. Allocation still sums to `S`. |
| MP-ST-04 | **Net per hole = gross − signed allocation**. A missing gross is a missing net, never zero or par. Preserve score gaps. OUT/IN/TOT net sums include only entered holes, and are absent when that segment has none, matching gross `ScoreFormatter.totals`. Net-to-par compares those same entered holes with their pars, never subtracts unplayed-hole par. A complete total exists only once every required gross is present. `StrokeAllocation.netScores` preserves gaps (and pads missing positions with nil); `totals` provides partial sums, `netToPar` is nil before any score, and `isComplete` distinguishes a complete card. |
| MP-ST-05 | Keep gross values authoritative and displayed; net is derived alongside them. The scorecard and PDF retain gross totals and add a **NET** total row, with **no Net switch**. Scramble has one gross/net score per side per hole. Receiving-stroke dots describe positive allocation; giving strokes back must not be presented as receiving dots. |
| MP-ST-06 | Enter score's net name comes from the existing `ScoreFormatter` relative to that hole's par: par 5, gross 7, receiving 2 → net 5 → **NET PAR**. `StrokeAllocation` (#321, `MaynardGolf/Handicap/`) provides `netScoreName(forHole:)` using `ScoreFormatter.scoreName(toPar:)`: a virtual net 1 is named relative to par, never as a physical ace. It is pure, ready for entry, live scorecard, PDF and result builders to share; test it at **100%** with the playing-handicap logic. Those screen integrations belong to their respective stories. |

## 4. Match scoring and completion

| ID | Requirement |
|----|-------------|
| MP-SC-01 | Each decided hole gives the lower-scoring side **one hole win**, independent of the score difference. Equal side scores are halved (zero margin change). Best ball/1v1 uses the lowest individual **net** score on each side; scramble uses each side's one **team net** score. With handicaps off compare gross instead. |
| MP-SC-02 | A best-ball/1v1 hole is **decided only after every player** has a gross score; a scramble hole only after **both sides** do. A missing partner score cannot be ignored just because another score is low enough to appear to win. There are no concession, picked-up-hole or penalty-result inputs in this version: enter the required gross scores. |
| MP-SC-03 | Walk decided holes in **numerical hole order**, skipping gaps. After `d` decided holes, `margin = reference-side hole wins − other-side hole wins`, `left = N − d`, and **thru = d**, not the greatest hole number played. Before any scores the match is all square thru 0. Return an undecided result and no running margin for an undecided hole. |
| MP-SC-04 | While open, margin `0` is `allSquare`; a nonzero margin is `up(leadingSide, abs(margin))`. A halved hole still advances thru and reduces left; a missing hole does neither. **Dormie** (`abs(margin) == left`, with holes left) is still open, not a close-out or a separate text state. |
| MP-SC-05 | **Close-out:** after each decided hole, if `left > 0` and `abs(margin) > left`, return `closed(winner, lead: abs(margin), left)` and `isFinal = true`, displayed **{lead}&{left}**. Use the first such point in the numerical evaluation order. The closing hole has a running margin; later decided holes retain their own hole result but have **nil running match margin** and cannot extend/change that result. |
| MP-SC-06 | When `left == 0` without an earlier close-out, nonzero margin gives `wonOnLast(winner, abs(margin))`, displayed **{lead}UP**, including **1UP** and **2UP**. Zero margin gives `halved`, displayed **Halfed**, with `isFinal = true`. Do not manufacture “1&0” or “0UP”, or extend a halved round to extra holes. |
| MP-SC-07 | Out-of-order scoring uses the same decided-count test: an unplayed earlier hole is still a hole left, not an assumed half. Rebuilding from the same score arrays always produces the same result regardless of save/sync arrival order; there is no stored “first seen closed” flag. Adding scores on holes **numerically after** the closing hole cannot change the match result. |
| MP-SC-08 | An edit, removal or late fill of a gap **in/before the evaluated closing prefix** recomputes the match from hole 1, including whether and where it closes; it may reopen the match or change its final result. Filling an earlier gap is a prefix edit for this rule, even if saved after the screen first showed a close-out. This resolves out-of-order gaps without requiring persisted event chronology. Setup and handicap snapshots stay fixed. |
| MP-SC-09 | A close-out ends the **match**, not the round's score entry. Everyone keeps playing; round completion and navigation to Round detail occur only after the final required hole scores are entered, as today. Continue storing gross/net scores and updating eligible individual totals after close-out. Round **thru** continues counting all decided holes, including post-close-out holes; the closed result's lead/left remain the values at closure, not `N − current thru`. A partial round with a final match result remains an in-progress round. |
| MP-SC-10 | `MatchScoring` (#322, `MaynardGolf/Match/`) is pure and **100%** covered (`match logic`). It returns each hole's winner/half/undecided and optional running margin, current state (`allSquare`, `up`, `closed`, `wonOnLast`, `halved`), reference side, thru and `isFinal`. Reuse the same result in Hole play, Scorecard/PDF, Round detail (including completion), round rows and Home's in-progress card. Stroke play has no match state. |

`MatchScoring` accepts pure `Card` values: one card per player on each best-ball side, or one card per scramble side, with frozen effective handicap strokes. Callers pass the frozen reference side and round holes; no current marquee flag is read. Empty sides and score gaps stay undecided. Output holes are ordered numerically, and `thru` counts all decided holes even after closure. This API is independent of persistence: #319 snapshots supply cards, while effective stroke rounds do not request match state. `MatchFormatter` supplies tags, signed scorecard margins, optional final results, side names and live/final lines from these outputs.

## 5. Text and side identity

| ID | Requirement |
|----|-------------|
| MP-TX-01 | Every new interface string goes through the String Catalog (X-01) and the pure shared `MatchFormatter` (#322), with locale supplied for tests. Leading/winning side chips and shared tie chips use `MatchFormatter.sideTag` / `sharedTag` in both Hole play and Round detail. Score cells keep their existing gross score names; matching text never changes gross scores or ranks players. |
| MP-TX-02 | Every match margin uses **{n}UP** when ahead, **{n}DN** when behind, and **All square** at zero on Hole play/Home. Scorecard, Round detail and PDF abbreviate a live tie to **AS**, including running holes, subtotals and the current live total. These are hole-win margins, not strokes. Final ties show **Halfed** (the requested label in #368); early wins use compact **3&2** format. Undecided holes show a dot and post-close-out cells remain empty. |
| MP-TX-03 | Result text is **{lead}&{left}**, **{lead}UP**, or **Halfed**, using MP-SC-05/06. Winner-labelled result chips give the winning side's positive lead even if the reference side lost; identify the winner separately. In the reference-side match column on Scorecard, Round detail and PDF, a last-hole total keeps the signed perspective: **{lead}UP** for a win and **{lead}DN** for a loss (#383). Early close-out totals retain **{lead}&{left}** and final ties retain **Halfed**. Match results may show the artboard's winning-side check mark, never a stroke-play winner or trophy. |
| MP-TX-04 | A side name is its players' **first names in card order**, using Foundation's locale-aware list formatting (`ListFormatter`; the short-width `.list(type: .and, width: .short)` style supplies the compact English ampersand). `en_US` short-width examples: one “Mark”; two “Mark & Scottie”; three “Mark, Scottie, & Tiger”. Punctuation, including the serial comma, follows the locale rather than a literal artboard separator. Do not hard-code a separator or replace a translated conjunction. Names come from player values; side order does not change with the winner. The stored side identity, not its potentially duplicated name, identifies it. |
| MP-TX-05 | Live lines: **{side} {nUP} thru {d}** names the side leading (which can be the non-reference side); tied is **All square thru {d}**, or **AS thru {d}** on Round detail. Final lines: **{side} won {result}** or **Match halved**. These same words apply to a closed match whose round is still being played. A final result is not appended with a misleading whole-round thru count. |
| MP-TX-06 | Mixed-tee labels are localized **Mixed tees**, or **MIXED TEES** through the label's existing caps styling. A single tee name is used only when all entries agree. Individual tee labels remain available; a scramble side with mixed tees must not borrow one player's tee as its shared tee. |
| MP-TX-07 | Planned strings introduced by the screen/calculation stories: **Stroke**, **Match**, **Best ball**, **Scramble**, **Handicaps**, **No index**, **Strokes**, **Zeroed**, **Team**, **Override**, **Reset**, the state/result/live-line templates above, **NET** / **NET {score name}**, and **Mixed tees**. The #317 requirements-only issue added no runtime catalog entries. Implemented history badges (#389) use spaced **{n} UP** and the compact tie abbreviation **Half**, matching All rounds; other surfaces retain their existing result wording. These two history templates are cataloged alongside the reused strings. |

## 6. Worked examples — future parameterized test vectors

These tables are normative outputs for #320–#322. Decimal values shown for explanation are not intermediate rounding instructions; only the `R` steps above round.

### 6.1 Course handicap → allowance → zeroing

Blue tees: **68.2 / 123, par 70** over 18 holes; **34.1 / 123, par 35** over nine. All rows use **85%**. In the first 1v1, Mark's 6 strokes and Scottie's 4 zero to **2 and 0**. The nine-hole pair zeroes **3 and 2** to **1 and 0**.

| Holes | Player / index used | Unrounded course expression | CH | Strokes |
|----|----|----|----|----|
| 18 | Mark 8.4 | 7.343363… | 7 | 6 |
| 18 | Scottie 6.1 | 4.839823… | 5 | 4 |
| 18 | Phil 1.2 | −0.493805… | 0 | 0 |
| 18 | Tiger 10.3 | 9.411504… | 9 | 8 |
| 9 | Mark 8.4 | 3.671681… | 4 | 3 |
| 9 | Scottie 6.1 | 2.419912… | 2 | 2 |
| 18 | Plus index +2.1 (stored −2.1) | −4.085841… | −4 | −3 |
| 18 | Index 0.0 (an actual index) | −1.8 | −2 | −2 |
| 18 | No index | absent | absent | 0 (`hasNoIndex`) |
| 18 | Rounding discriminator: index 8.6 | 7.561062… | 8 | **7**; allowance on the unrounded expression would give **6** |

| Setup / override case | Expected output |
|----|----|
| Mark CH 7 at 0% / 85% / 100%, stroke | Strokes 0 / 6 / 7; no zeroing |
| Direct CH −3 at 50% | `R(−1.5) = −2` Strokes |
| Best ball 2v1: A Strokes [6, 4], B [0] | A Zeroed [6, 4], B [0] |
| Best ball 2v2: A [6, 4], B [0, 8] | A [6, 4], B [0, 8] |
| Best ball 3v1: A [6, 4, 8], B [−3] | A [9, 7, 11], B [0] |
| 1v1: plus player's Strokes −3, other's 4 | Zeroed 0 and 7 |
| No index against Strokes −3 | No-index Strokes 0, Zeroed 3; `hasNoIndex` remains true |
| Mark index 8.4 overridden to Strokes 10; Scottie Strokes 4 | CH remains 7; effective Strokes 10 / 4; Zeroed 6 / 0 |
| Scottie index overridden to 8.4; Mark index 8.4 | Both CH 7, Strokes 6, Zeroed 0 |
| No index overridden to Strokes 5 / Index 8.4 | CH absent, Strokes 5, `hasNoIndex = true` / CH 7, Strokes 6, `hasNoIndex = false` |
| Handicaps off with either override kind | Every effective hole allocation 0; net equals gross |

### 6.2 Scramble — round each share, then sum and zero

Same 18-hole Blue tees. The remembered 85% is **not** applied.

| Side | Player | Index | CH | Share | Weighted CH | Rounded share |
|----|----|----|----|----|----|----|
| A | Phil | 1.2 | 0 | 35% (low) | 0 | 0 |
| A | Scottie | 6.1 | 5 | 15% | 0.75 | 1 |
| B | Mark | 8.4 | 7 | 35% (low) | 2.45 | 2 |
| B | Tiger | 10.3 | 9 | 15% | 1.35 | 1 |

**Team A = 1; Team B = 3; Zeroed A = 0; Zeroed B = 2.** Rounding B's fractional sum `3.8` to 4 would violate MP-HC-08.

| Other scramble case (course handicaps as inputs) | Rounded shares | Team / zeroing |
|----|----|----|
| 3v1: A [5, 7, 9], B [0] | A: `R(1)`, `R(1.05)`, `R(0.9)` = [1, 1, 1]; B: [0] at 100% | Teams 3 / 0; Zeroed 3 / 0 |
| 2v1: A [0, 5], B [7] | A [0, 1]; B [7] at 100% | Teams 1 / 7; Zeroed 0 / 6 |
| 2v1 with plus CHs: A [−4, 6], B [−2] | A [−1, 1]; B [−2] | Teams 0 / −2; Zeroed 2 / 0 |
| 2v1 with no index: A [absent, 10], B [0] | A [0, 2] (absent ranks as zero, CH 10 gets 15%); B [0] | Teams 2 / 0; Zeroed 2 / 0 |
| Side A [0, 5], Scottie's share overridden to 4; side B Team 3 | A [0, 4] | Teams 4 / 3; Zeroed 1 / 0 |

### 6.3 Stroke allocation and net

Ranges below refer to **handicap rank**, not physical hole number; rank vectors come from CRS-HC-01/02.

| Holes N | Strokes S | Allocation by rank |
|----|----|----|
| 18 | 0 | All 0 |
| 18 | 1 / 9 / 17 | 1 on ranks 1…S; 0 elsewhere |
| 18 | 18 | All 1 |
| 18 | 19 / 20 | 2 on ranks 1 / 1…2 respectively; 1 elsewhere |
| 18 | 36 | All 2 |
| 18 | −1 / −2 / −3 | −1 on ranks 18 / 17…18 / 16…18 respectively; 0 elsewhere |
| 18 | −19 | −2 on rank 18; −1 elsewhere |
| 9 | 0 | All 0 |
| 9 | 1 / 9 | 1 on rank 1 only / all 1 |
| 9 | 17 / 18 / 19 | 2 on ranks 1…8 and 1 on rank 9 / all 2 / 3 on rank 1 and 2 elsewhere |
| 9 | 36 | All 4 |
| 9 | −1 / −3 / −10 | −1 on rank 9 / ranks 7…9 / −2 on rank 9 and −1 elsewhere |

| Net example | Expected output |
|----|----|
| Par 5, gross 7, allocation 2 | Net 5; net-to-par E; NET PAR |
| Par 4, gross 4, allocation −1 | Net 5; net-to-par +1; NET BOGEY |
| Three par-4 holes; gross [5, nil, 4], allocation [1, 1, 0] | Net [4, nil, 4], partial total 8, net-to-par E over two scored holes; no complete total |
| No holes scored | All net cells and segment totals absent; no assumed halves in the match |

### 6.4 Hole results, close-out and text

`W/L/H` mean the reference side wins/loses/halves a **decided** hole; missing holes are not H.

| Scenario | Expected result |
|----|----|
| Best ball 2v2, net A [4, 6], B [5, 7] | Side A hole score 4 vs 5; A wins one hole |
| Best ball 3v1, net A [6, 4, 5], B [5] | A wins one hole |
| Best ball 2v1, net A [4, nil], B [5] | Undecided; thru does not advance |
| Scramble, side gross A 5 / B 5, hole allocations A 0 / B 1 | Net 5 / 4; B wins one hole |
| 1v1, net A 4 / B 4 | Halved hole; unchanged margin, thru advances |
| 9 holes: W, H, L | All square thru 3; All square; scorecard AS; `isFinal = false` |
| 9 holes: W, L, W, L, W, W, W | Margin +3, left 2; closed **3&2** for reference side |
| 9 holes: L, W, L, W, L, L, L | Margin −3, left 2; other side won **3&2** |
| 18 holes: eleven W followed by five L (16 scored) | First closes after ten W with lead 10 and left 8: **10&8**; later scores do not move it to 6&2 |
| 18 holes: [W, L] × 5, then W × 3, then H × 3 | Margin +3 after 16 decided; first close-out **3&2** |
| 9 holes: [W, L] × 3, W, H, H | +1 after all 9; **1UP**, no earlier close-out |
| 9 holes: [W, L] × 3, W, H, W | +2 after all 9; **2UP**, no earlier close-out |
| 9 holes: H × 9 | Final **Halfed**; live/final line **Match halved** |
| 9 holes: W, H, H, H, H, H, W | +2 with two undecided; dormie, still **2UP**, not closed |
| Only physical holes 2, 5 and 9 decided: W, H, L | All square **thru 3**, six holes left, regardless of save order |
| 9 holes, before close-out: [W, L] × 2, then W × 3 | +3 with two left: **3&2**; further losses on holes 8 and 9 cannot alter it |
| Edit hole 7 in the preceding row from W to L (holes 8/9 absent) | +1 with two left: match reopens, **1UP thru 7**, `isFinal = false` |
| Holes 3…9 first scored as [W, L] × 2, W, W, W; holes 1/2 absent | Seven decided, +3: **3&2**; entering hole 1 as L is an earlier-prefix edit, recomputes to +2 with one left: **2&1** |
| Same side wins, reference side changed in a separate setup | Winner/result magnitude unchanged; live tag and scorecard margin switch UP/+ to DN/− |

## 7. Delivery boundaries and verification

| ID | Requirement |
|----|-------------|
| MP-TS-01 | #319 implements frozen setup, per-entry tees/side/handicap snapshots and scramble `RoundTeam`s; updates [12-data-model](12-data-model.md) and the model diagram. In-memory model tests use one container per test; deletion and snapshot tests cover each format. |
| MP-TS-02 | #320/#321 implement the §6 handicap/override/allocation tables as parameterized Swift Testing, covering all four tees, both hole counts, signed half rounding, no index, each side size, share ties, every override kind and Reset. Test every allocation's sum equals S, empty/partial totals, and agreement with the shared course-handicap function. |
| MP-TS-03 | #322 tests §6.4 plus every possible close-out point for 9/18 holes, undecided holes and halves, save-order invariance, late gap fills, post-close-out scores, edits reopening/changing results, both reference-side choices, and every localized text template. |
| MP-TS-04 | #323 updates [18-handicap](18-handicap.md), [09-player-card](09-player-card.md) and [01-home](01-home.md) as the code starts excluding scramble from indexes/statistics and uses per-player tees. Test a mixed history and a solo scramble participant; retaining scramble round rows must not reintroduce them to averages, latest scores, score bins or trends. |
| MP-TS-05 | The New round/player stories update [04-new-round](04-new-round.md) and [05-add-player](05-add-player.md); Hole play updates [07-hole-play](07-hole-play.md); shared tables/export update [08-scorecard](08-scorecard.md) and [15-round-pdf](15-round-pdf.md); results update [10-round-detail](10-round-detail.md) and [17-round-complete](17-round-complete.md). Each implementing PR changes its own screen rows, string catalog, previews and primary-flow UI tests. **#318 does not rewrite these files or add runtime code.** |

The rule choices in this file are settled for #317. Screens consume these shared outputs; they must not infer another handicap, winner, reference side or rounding order from their own presentation.
