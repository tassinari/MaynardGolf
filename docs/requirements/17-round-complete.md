# 17 — Round completion

**Entry:** Hole play, when the final required score is saved (07-hole-play HP-NAV-03).
**Screen:** [Round detail](10-round-detail.md), with its completion navigation (RD-TOP-06).
**Exit:** Top-left X (accessibility “Done”) → Home.

## 1. Overview
Completing a round opens its full Round detail directly (#459). The former standalone summary screen,
check badge, result rows and bottom “View scorecard” / “Done” buttons are removed. The earlier Round
complete artboards are superseded by this flow. Header, results, scorecard, Edit and Share follow
10-round-detail in both entry modes.

## 2. Behavior
| ID | Requirement |
|----|-------------|
| RC-BH-01 | About 600 ms after the final required score is saved, replace the playing navigation stack with Round detail in completion mode, directly above Home. The delay lets the last score be seen; it applies whether auto-advance is on or off. Hole play performs this only for a save outcome of `.finished`, and cancels the pending transition if the screen goes away first. No completion sheet or full-screen cover is presented. |
| RC-BH-02 | Before navigation, the round is already marked complete and `finishedAt` is set (12-data-model). Quitting here leaves the saved round in Recent rounds, with no in-progress card. |
| RC-BH-03 | Only the save that first completes every authoritative player/side card triggers completion navigation. Editing an already completed round never triggers it again (HP-ED-04). A match close-out alone does not finish the round. |
| RC-BH-04 | Saving the final score plays the normal `.success` save haptic. Opening Round detail adds no second haptic, sound or confetti. |
| RC-BH-05 | The top-left X closes to Home. The finished Hole play screen is removed from the stack and cannot be resumed by navigating back. |

## 3. Presentation and data
| ID | Requirement |
|----|-------------|
| RC-CT-01 | Use Round detail's full content, with the leading-aligned title “Round Complete” between the X and Edit and a top-left X button labeled “Done” (RD-TOP-06). Normal history entry keeps “Round detail” and its usual back button. |
| RC-DT-01 | Use `RoundDetailViewModel` and `RoundDetailContent` for loading, observation, results, errors, Edit and Share. There is no separate completion view, view model or content builder. Frozen net totals remain in the scorecard; match sides/results and authoritative scramble totals follow RD-PL and MP-SC. |

## 4. Testing
| ID | Requirement |
|----|-------------|
| RC-TS-01 | Unit: completion requires every required score, sets `finishedAt` once and never retriggers in edit mode. Router completion replaces play/setup navigation, dismisses any sheet and closes to Home. |
| RC-TS-02 | UI: save the final score → full Round detail with “Round Complete”, X, results and scorecard, with the title clear of the X and trailing actions → X → Home with no in-progress card. Cover individual stroke and match completion. |
| RC-TS-03 | UI: reopening the finished round from Recent rounds uses the normal title and back button. Editing from completion returns to the same completion detail. Match results, halved matches, net scorecards and shared scramble totals use Round detail's existing presentation. |

## 5. Accessibility identifiers
Use the `roundDetail.*` identifiers in 10-round-detail. Completion's leading control is
`roundDetail.done`; normal entry uses `roundDetail.back`. The old `roundComplete.*` identifiers are removed.
