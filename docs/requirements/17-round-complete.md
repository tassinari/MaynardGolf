# 17 — Round Complete

**Artboards:** Round complete · Round complete Match · Round complete Match Teams · Round complete Match TIE.
**Entry:** Hole play, when the last hole has a score for every player (07-hole-play HP-NAV-03).
**Exit:** "View scorecard" → Round detail. "Done" → Home.

## 1. Overview
A short summary shown once, when a round finishes: the date and round facts, each player's final stroke score or the match sides and result, and two buttons (#340). It replaces the v1 `RoundCompleteView`.

## 2. Behavior
| ID | Requirement |
|----|-------------|
| RC-BH-01 | Shown as a full-screen cover (`SheetRoute.roundComplete`) over Hole play about 600 ms after the final score is saved, so the last score is seen (auto-advance between holes has no pause, #171), whether or not auto-advance is on. Hole play presents it when a save's outcome is `.finished`. |
| RC-BH-02 | Before it appears, the round is marked complete and `finishedAt` is set (12-data-model). If the app quits while the screen is showing, the round is already complete: Home shows no in-progress card for it and it's in Recent rounds. |
| RC-BH-03 | It's never shown twice for the same round: Hole play presents it only for the save that completes the round (`.finished`), and a later edit of a complete round can't produce that. Edit mode (HP-ED-04, #87) doesn't exist yet; when it does, it mustn't present it. |
| RC-BH-04 | A `.success` haptic fires when it appears. No sound and no confetti. |
| RC-BH-05 | Swipe-down is disabled; the user leaves with one of the two buttons. |

## 3. Content
| ID | Requirement |
|----|-------------|
| RC-CT-01 | Centered header, 72 pt below the top safe area: a 64 pt Gray 100 (`surfaceRaised`) circle with a Green 500 (`success`) check mark (decorative); the title "Round complete" (Title, SF Pro 700 28); "{Sat, Nov 8} · Maynard Golf Club" (Body, `textSecondary`); and the caps line "{BLUE} TEES · {18} HOLES · {4H 12M}" (or "MIXED TEES" when players used different tees) (Label, `textSecondary`; the duration, from tee off to the last score, is left out if unknown). |
| RC-CT-02 | In stroke play, a white `CardContainer` (radius 22) with one 72 pt row per player in round order, separated by hairlines: 48 pt `PlayerAvatar`, first name (SF Pro 600 17), then `ToParText` (SF Pro 600 18; under par `underPar`, otherwise `textSecondary`) and the gross total (SF Pro 700 30) right-aligned. With handicaps, show "Net {n}" under the gross, calculated from frozen strokes. |
| RC-CT-03 | **Stroke play has no winner, ranking, trophy or "won" text.** Players stay in round order. Matches use RC-MP-01…04. |
| RC-CT-04 | At the bottom: a 56 pt `PrimaryButton` "View scorecard" that opens **Round detail** for this round; its back button then returns to Home. |
| RC-CT-05 | Under it, a 50 pt `TertiaryButton` "Done" (Blue 100 / Blue 600; accessibility "Back to home") that dismisses to Home. |
| RC-CT-06 | Light and Dark from the semantic tokens; Dynamic Type to AX3 (the player rows scroll if needed). |

### 3.1 Match results (#341)
| ID | Requirement |
|----|-------------|
| RC-MP-01 | Show one row per side, side A then B. Singles have one avatar/name per row; teams have overlapping avatars and a localized side name in card order ("Mark & Scottie"). Keep both sides in setup order. |
| RC-MP-02 | Only the winning side receives a green check beside its name and its final "n UP" or "n & left" result at the trailing edge, using frozen-net MatchScoring/MatchFormatter. No gross or to-par on individual match rows. A scramble row additionally shows its authoritative team gross (and net when enabled), never empty individual card totals. |
| RC-MP-03 | Halved matches show "Halfed" on both rows and no winning check. *The two result labels follow #341's explicit requirement.* |
| RC-MP-04 | Close-out is fixed at the deciding hole, but Round complete still appears only after all authoritative cards have all holes scored. Later gross scores cannot change the result; edits to earlier scores recompute it. A surviving scramble side keeps its shared score without a match winner. Mixed tees never become "Mixed tees tees". |

## 4. Data and testing
| ID | Requirement |
|----|-------------|
| RC-DT-01 | `RoundCompleteContent.make(round:players:course:)` builds header strings, stroke/net rows and ordered match sides from snapshots with the shared `RoundSummaryBuilder` / `RoundSideSummary`, ScorecardModel, StrokeAllocation and MatchFormatter: pure, 100 % unit coverage (1–4 players, 9 / 18 holes, no duration). `RoundCompleteViewModel` reads the round by id, builds the content and plays the haptic once; if the round can't be read it shows "The round's scores couldn't be shown, but they're saved." with Try again, and both buttons still work. |
| RC-TS-01 | Unit: completion is detected only when every player has a score on every hole; `finishedAt` is set once (so `isComplete` turns true); edit mode never triggers it. |
| RC-TS-02 | UI: score the last hole for every player → Round complete shows each player's total → View scorecard → Round detail → back → Home with no in-progress card. |
| RC-TS-03 | UI: Done → Home; the round is the first row of Recent rounds. In stroke rounds no element contains "won"; match rows retain their result in Recent rounds. |

## 5. Accessibility identifiers
`roundComplete.side.{a|b}`, `roundComplete.result.{a|b}`, `roundComplete.check.{a|b}`, `roundComplete.net.{playerId}`, `roundComplete.teamGross.{a|b}`, `roundComplete.net.side.{a|b}`, `roundComplete.sheet`, `roundComplete.player.{playerId}`, `roundComplete.viewScorecard`, `roundComplete.done`, `roundComplete.error`, `roundComplete.error.retry`.
