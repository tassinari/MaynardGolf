# 19 — Handicap screen, Add score and Add course

**Artboards:** Handicap, Add score, Add course; the profile card and Handicap History in Player card — score graph.
**Entry:** Player card › profile card or Handicap History (09-player-card PC-HDR-06, PC-HC-07) › Handicap › Add score › Find course › (Add course). Each is pushed.
**Story:** [#253](https://github.com/tassinari/MaynardGolf/issues/253); the data is [#252](https://github.com/tassinari/MaynardGolf/issues/252) (12-data-model §3.4, §3.5).

## 1. Overview
A player's handicap with the rounds behind it, and a way to add scores shot at other courses so they count too. Maynard rounds are counted automatically from the rounds played in the app; outside courses and their scores are entered by hand. The index, the list and which rounds count all come from `HandicapManager` (18-handicap HC-MG-01, 08), so every screen shows the same number.

## 2. Handicap
| ID | Requirement |
|----|-------------|
| HS-TOP-01 | Leading 44 pt back circle ("Back to player card", `handicap.back`), the title "Handicap" leading (`DSNavigationBar`), and a trailing primary pill **Add score** with a plus (`handicap.addScore`), which pushes Add score. |
| HS-HDR-01 | A white `ContentCard`: a 64 pt `PlayerAvatar`, the full name (`cardName`, two lines), and right-aligned "HCP INDEX" over the index (`titleXL`, `emphasis`). |
| HS-HDR-02 | The index is the one every screen shows (calculated, else the starting index, else "—"), with PC-HDR-05's accessibility label (`handicap.index`). |
| HS-HDR-03 | Under a hairline, a sentence from `HandicapExplanation` (pure, 100 %) (`handicap.explanation`): "Your index is the average of the {k} lowest differentials from your {n} most recent rounds." (one differential: "Your index is the lowest differential from your {n} most recent rounds"), with ", minus 2.0" / ", minus 1.0" for the table's adjusted rows (HC-CA-05), then "Rounds that count are highlighted below." Fewer than 3 rounds: "Post {n} more scores to get an index." (plural variants). A starting index with fewer than 3 rounds: "This is the starting index from Edit player. Post {n} more scores to get an index from your rounds." (plural variants, #268). |
| HS-LS-01 | A native inset-grouped list. Its header is "Last 20 rounds", or "Last {n} rounds" with fewer (`handicap.listTitle`), over the column captions SCORE / COURSE / DIFF. |
| HS-LS-02 | The rows are `HandicapManager.breakdown(for:)`: the newest 20 usable rounds and outside scores together, newest first (HC-CA-13). |
| HS-LS-03 | Each row (`HandicapRoundRow`, `handicap.row.{id}`): the gross (`holeStat`); the course name, then the tee for a Maynard round ("Blue") and "9 holes" for a nine ("Blue · 9 holes"; an outside 18-hole score has no second line); the date played in the locale's numeric format (an outside score's stored day read in UTC, DM-OS-04, so it's the date that was picked); and the differential, one decimal. One accessibility element: "Score 77, Cedar Ridge, 11/8/2026, differential 8.2, counts toward index" (or "doesn't count"). |
| HS-LS-04 | The rows that count toward the calculated index have a Blue 50 (`countingHighlight`) background and a bold Blue differential; the others are white with a `textSecondary` differential. |
| HS-LS-05 | Tapping a Maynard row pushes Round detail. Outside rows don't open anything. |
| HS-LS-06 | An outside row has a trailing swipe **Delete score** (`handicap.delete.{id}`, not the destructive role, which would remove the row before the answer). It asks "Delete this score?" with "It won't count toward the handicap any more. This can't be undone." and **Delete score** (`handicap.confirmDelete`); confirming deletes it permanently (DM-OS-09) and the index follows by observation. Maynard rows have no swipe; rounds are deleted in All rounds. A failed delete, or one that finds no score (already deleted on another device, or on a duplicate player copy), shows "The score couldn't be deleted." |
| HS-LS-07 | No rounds and no outside scores: "No scores yet", "Finish a round or add a score from another course." (`handicap.empty`). |
| HS-DT-01 | `HandicapViewModel` (injected `PlayerRepository`, `OutsideScoreRepository`, `HandicapManager`, locale and calendar) reads the player again on every store change; a player who's gone closes the screen (`Router.close(.handicap(id))`). |

## 3. Add score
| ID | Requirement |
|----|-------------|
| HS-AS-01 | As the iPhone C **Add score** board: a navigation bar with the text back link "‹ Handicap" (`addScore.back`, VoiceOver "Back to handicap"), the title "Add score" centered, and **Save** trailing (`addScore.save`). An inset-grouped list on the page background (#300). |
| HS-AS-02 | The intro: "Outside courses can be tracked here by manually adding" (`bodyEmphasized`) over "Scores from {home course} tracked by this app do not need to be entered" (`caption`, `textSecondary`; the course name from the course data, X-16; the line is left out without it). |
| HS-AS-03 | The fields card (white rows with hairlines): **Score** (number pad, right-aligned, placeholder 78, `addScore.score`), **Date** (a compact date picker, today by the injected clock, no later day, `addScore.date`), **Tee** (**read-only**: the selected course's tee, "White tees", or "—" with no course or an unknown tee, `addScore.tee`; the tee belongs to the course and is set when the course is added, HS-FC, HS-AC) and **Holes played** (a compact 9 / 18 `DSSegmented`, 140 pt wide, 18 by default, `addScore.holes`). There's no tee picker. |
| HS-AS-04 | **Courses**: the header "COURSES" with **+ Add** trailing (`addScore.addCourse`, pushes Find course, HS-FC). Under it one row per outside course, A–Z by name then tee (DM-OC-08): the name over "{Tee} Tees: {rating}/{slope}" (e.g. "White Tees: 70.8/130"; just "70.8/130" with an unknown tee; the rating to one decimal in the locale), with a checkmark on the selected row (`addScore.course.{id}`). **Nothing is selected when the screen opens**, not even the newest course. A tap selects a row, one at a time. Coming back from Find course or Add course selects the course they saved or picked (`OutsideCourseHandoff`), so the golfer can save straight away; the course stays handed over until a read lists it, so a failed read in between (then Try again) still selects it. **Swipe to delete** (`addScore.course.{id}.delete`) deletes the course permanently (DM-OC-07): its posted scores keep their copied name, tee, rating and slope; deleting the selected course clears the selection. A failed delete shows "The course couldn't be deleted." under the card. With no courses the card reads "No courses yet. Tap Add to find one." (`addScore.noCourses`). |
| HS-AS-05 | Only outside courses are listed: Maynard scores come from rounds, so posting one here would count it twice (Find course leaves Maynard out too, 20-course-search CS-DIR-04). A failed read shows "The courses couldn't be loaded." in the Courses card instead, with **Try again** (`addScore.loadError`, `addScore.reloadCourses`), which reads again; the next read that succeeds clears it. |
| HS-AS-06 | **Save** is disabled until a course is selected **and** the score is in the hole count's range (DM-OS-02). A score out of range shows "Enter a score from 40 to 200." (or 20 to 100) under the fields card. Saving copies the course's name, tee, rating and slope onto the score (DM-OS-06) and goes back to Handicap. |
| HS-AS-07 | A failed save keeps the values and shows "Your score couldn't be saved." with **Try again** (`addScore.error`, `addScore.retry`); a future day (only possible through a clock change) says "The date can't be in the future." |
| HS-AS-08 | `AddOutsideScoreViewModel` (injected repositories, clock and the `OutsideCourseHandoff` from `AppDependencies.courseHandoff`) validates through `OutsideScoreRules`. |

## 4. Add course
| ID | Requirement |
|----|-------------|
| HS-AC-01 | Back circle ("Back to add score", `addCourse.back`) and the title "Add course". |
| HS-AC-02 | **COURSE NAME** (placeholder "Course name", `addCourse.name`), then **RATING** (decimal pad, placeholder 71.2, a dot or a comma, one decimal, `addCourse.rating`) and **SLOPE** (number pad, placeholder 113, `addCourse.slope`) side by side. |
| HS-AC-03 | **Save course** (`addCourse.save`) is enabled with a name and a valid rating (50.0…85.0) and slope (55…155) (DM-OC-02…05). Invalid values show "Enter a rating from 50.0 to 85.0." / "Enter a slope from 55 to 155." under their field. Saving goes back to Add score, which selects the course. |
| HS-AC-04 | A name another course has, ignoring case and spaces (DM-OC-03), shows "A course with this name already exists." under the name (`addCourse.name.error`) and stays; editing the name clears it. A failed save shows "The course couldn't be saved." with **Try again**. |
| HS-AC-05 | `AddOutsideCourseViewModel` (injected `OutsideScoreRepository`). |

## 5. Testing
| ID | Test |
|----|------|
| HS-TS-01 | Unit (`HandicapScreenTests`): the explanation for every wording of the WHS table, too few rounds (plural variants) and a starting index with too few rounds (plural variants). |
| HS-TS-02 | Unit: the Handicap view model's rows, title, empty state, delete (outside only), a failed delete, a delete that finds nothing and a missing player. |
| HS-TS-03 | Unit: Add score's defaults (nothing selected, Save off), validation per hole count, the row details and Tee row, no courses, save (copies the tee), the handed-over course selected once, deleting a course (the selected one, a failed delete, one already gone), failures keeping the values, a failed course read with Try again, the store observed. |
| HS-TS-04 | Unit: Add course's parsing (dot and comma), validation, duplicate name and failed save. |
| HS-TS-05 | UI (`HandicapScreenUITests`, seed `outsideScores`): the Player card row opens Handicap with the same index; Add score opens with nothing selected and Save off, a score alone keeps it off, selecting a course turns it on and shows its tee, Save lists the new score on Handicap; swipe to delete an outside score; swipe to delete a course on Add score, and + Add opens Find course; a Maynard row opens Round detail. Find course and Add course: `FindCourseUITests` (HS-FC, HS-AC). |
