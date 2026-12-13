# 14 — Shot Lines, Target and Yardages (hole map overlays)

**Artboard:** iPhone — Hole 1 (the target cross and yardage panel are interactive there). The dark-mode, Players and Enter score artboards may still show the older landing dot; Hole 1 is the reference.
**Where:** the base layer of Hole play (07-hole-play §1.1), drawn over the hole map (16-hole-map).
**Components:** `ShotLine`, `TeeMarker`, `PinMarker`, `TargetMarker`, `YardagePanel` (00-design-system DS-OV-01, 02, 09, 10, 11).
**Setting:** Settings › "Shot line on map" (02-settings SET-OPT-02, default on).

## 1. Overview
Each hole shows a dotted line from the **round's tee box** to a **target cross**, then on to the **pin**. The player **drags the target** to where they want to hit. A small glass **yardage panel** under the target shows two numbers: how far it is **to the target**, and how far from the target **to the pin**. The target starts at the hole's suggested landing point from the course data. A par 5 has two targets (tee shot and layup). A par 3 has none: its line runs straight from the tee to the pin, and the **pin is its target** (#185). The **pin is placed on every hole** (the day's pin placement): tap the green, then touch where the pin is. Its panel shows TO PIN alone. With **Show my location** on, the line follows the player around the hole (§3a).

## 2. Shot line and pin
| ID | Requirement |
|----|-------------|
| SL-DR-01 | **ShotLine:** a white stroke, 2.5 pt wide, dash pattern [2, 8], round caps, 90 % opacity. Same in light and dark mode (the map dims in dark; the line doesn't). |
| SL-DR-02 | The line starts at the **tee box of the round's tee** (`Round.tee`; all players share one tee, NR-CTA-03), marked by a dot in that tee's color (SL-DR-09), goes through the waypoint while the green is out of reach (SL-GP-03), and ends at the **pin** (the green center until it's placed, SL-TG-08). With Show my location on, it can start at the player instead, and at the green it goes (§3a). |
| SL-DR-03 | The legs are **straight** segments (tee → target → pin), as in the design. There are no curves or bend settings. The line redraws live while a target is dragged or the pin placed, and with each new GPS fix. |
| SL-DR-04 | **By par:** par 3 → **no** waypoint: the line is tee → pin, and the pin is the target (placed after a tap on the green, SL-TG-08) (#185). Par 4 and par 5 → **one** waypoint, the TargetMarker, while the green is out of reach (SL-GP-03, #422): tee (or player) → waypoint → pin; within reach, start → pin. The waypoint and the pin are draggable. |
| SL-DR-05 | **PinMarker** at the pin: a 17 pt Orange 500 dot, 3 pt Ink ring and an 8.5 pt Orange 500 @ 35 % halo. While the line shows it takes a tap to be placed (SL-TG-08, 10); with the setting off it's decorative. When the next shot is to the green (a par 3, or no waypoint on the line, SL-GP-03; `ShotRoute.pinIsTarget`) the placeable pin is drawn as the TargetMarker crosshair (SL-TG-01) instead of the dot, so it reads as the thing to move. |
| SL-DR-06 | With Settings › "Shot line on map" **off**, the line, the waypoint and the yardage panel are hidden. The **PinMarker stays** (it marks the green, not the route), but doesn't drag. At the green (SL-GP-06) the pin goes too (`ShotOverlayVisibility`). |
| SL-DR-07 | Overlays never move to avoid controls. A point under the top bar, hole card, map buttons or leaderboard is still drawn beneath the glass. The hole camera (16-hole-map §3) frames each hole so the tee and pin are visible. |
| SL-DR-08 | The line is decorative and hidden from VoiceOver, and so are the tee marker and, with the setting off, the pin. The placeable pin is an adjustable element (SL-TG-08). The map's accessibility label (HP-MAP-01) stays "Aerial view of hole {n}, par {p}". |
| SL-DR-09 | **TeeMarker** at the start of the line: a 16 pt dot in the round's tee color (Blue = Blue 500, White = white, Yellow = Tee Yellow, Red = Red 500, as `TeeDot`) with a 2.5 pt white ring, or a Gray 300 ring on White so the white dot keeps an edge (as `TeeDot`) (#186). It shows and hides with the line (SL-DR-06, SL-MO-04), is hidden once the line starts at the player (SL-GP-02), and is hidden from VoiceOver (SL-DR-08). |

## 3. Target cross
| ID | Requirement |
|----|-------------|
| SL-TG-01 | **TargetMarker:** a 44 pt crosshair: a ring (13 pt radius) and four ticks in white, 2.5 pt, over a black @ 55 % outline (5 pt) so it reads on any turf, with a 5 pt Orange 500 center dot. |
| SL-TG-02 | The target is **draggable**. It follows the finger exactly (the drag is measured in screen space, not the moving target's own, which made it lag and flicker) and the line and yardages update live. A `.selection` haptic fires when the drag starts. |
| SL-TG-03 | A drag must **start on the target** (hit area 60 × 60 pt); the pin takes a tap instead (SL-TG-10). A touch that starts anywhere else on the map is the hole swipe (HP-NAV-01), never a target move. *The artboard moves the target from a touch anywhere; that would block swiping between holes.* |
| SL-TG-04 | While dragged, the target (and the pin while placed, SL-TG-10) stays inside the playable part of the screen (`ShotLayout.playable`): at least 24 pt from the side edges, below the Exit button (not the taller hole card), off the hole card and the Card, Course map and Show my location buttons themselves (a point on one goes to its nearer free edge, left or below; the space beside them stays playable, so a pin near the top can be placed), and above the leaderboard, or above the Out of order button's badge while it shows (HP-OO-08; all measured on screen). Dragging past a limit holds it at the limit. A target's starting point from the course data is drawn where it is, even under the glass (SL-DR-07); it's only held inside once the finger moves, so a tap that doesn't drag leaves it where it is. |
| SL-TG-05 | **Starting position:** the waypoint is calculated from where the line starts (SL-GP-03, #422), and the pin starts at the green center. A dragged waypoint lasts for the shot it was dragged for (SL-GP-03). Moving to another hole and back, or reopening the round, puts them back at the start (`ShotTargets` is rebuilt when the hole changes); a score saved on the same hole keeps them where they were dragged. Waypoint and pin positions aren't saved. |
| SL-TG-06 | The waypoint drags with its own drag. The yardage panel belongs to the waypoint or pin touched last (the waypoint when the hole appears; the pin on a par 3, or whenever the line has no waypoint, `ShotRoute.active`). |
| SL-TG-07 | **VoiceOver:** the waypoint is an adjustable element, "Target, {165} yards, {220} to pin". Swiping up or down moves it 10 yards along the line toward the pin or the line's start. |
| SL-TG-08 | **Placed pin** (#185): while the line shows, the pin moves to the day's pin placement by tapping the green and placing it (SL-TG-10); it isn't dragged. Placing it makes it the active marker: its panel shows TO PIN alone (SL-YD-08), and TO PIN on the targets follows it. VoiceOver: an adjustable element "Pin, {152} yards" (`PinMarker(yards:onStep:)`); swiping up moves it 10 yards farther from the point before it, down 10 yards back toward it. |
| SL-TG-10 | **Place pin:** a tap on the green (the pin's 60 pt hit area, or 60 pt around the green's center; both are under the targets, so a target on the green still drags) makes the pin the active marker with the `.selection` haptic, zooms the map in 3 times (`GreenZoom.scale`) over 0.3 s and brings the green to the middle of the playable area (SL-TG-04), so the whole green is in frame. **Place pin** (`PlacePinLabel`, DS-OV-13) shows at the bottom of the playable area. The green then stays still, and every touch is the overlay's (Hole play's buttons and leaderboard don't take taps meanwhile): a touch anywhere places the pin under the finger and a drag moves it, held inside the playable area and off the hole card and map buttons. Its yardage panel sits above it instead of below, clear of the finger (`ShotLayout.panelCenter(above:)`, 30 pt from the pin's center to the panel's bottom edge). A separate **x** button (`GlassIconButton`, 44 pt, VoiceOver "Cancel placing the pin", identifier `hole.placePin.cancel`) sits 8 pt to the panel's right, or its left when the right would leave the screen (`ShotLayout.cancelCenter`); tapping it cancels: the pin and the active marker go back to how they were when the green was tapped, and the map zooms out. Lifting the finger (or a cancelled touch) leaves the pin there, zooms back out and announces its yards (SL-YD-06); a hole change, the course map opening, or the player reaching the green (SL-GP-06) also ends it. With VoiceOver, activating the Place pin layer cancels too. The line, tee, dot, targets and panel move with the map through the same zoom (`ShotProjection.zoomed`) and keep their size. With Reduce Motion the zoom is instant. *Tried and dropped: the pin 70 pt above the finger, dragging the pin directly (pressing it zoomed in and the pin followed the finger), the pin staying put while the green slid away from the finger, and the zoomed map panning with the finger.* |
| SL-TG-09 | **Anywhere on the map:** the waypoint goes where it's dragged, near the player or behind them too; nothing hides it mid-drag (#422). *The old 51-yard hold and the no-drag-behind limit existed only because a nearby or passed waypoint used to leave the line.* |

## 3a. Following the player (GPS, #185)
With Show my location on and a fix on the course (HP-CTL-03), the line follows the player around the hole. The pure `ShotRoute` (`ShotTargets.route(player:)`) works it out again on every fix.

| ID | Requirement |
|----|-------------|
| SL-GP-01 | **Near the tee** (within 30 yards of the round's tee box, `ShotRoute.teeClearance`), the player's dot and the line stay apart: the line starts at the tee. |
| SL-GP-02 | **Past the tee** by more than 30 yards, the line starts at the player's dot instead, and the tee marker is hidden. |
| SL-GP-03 | **The waypoint** (#422): only while the green is out of reach, more than **250 yards** along the hole's line from the line's start (`ShotRoute.reach`; the line is tee → the course data's approach shots → green center, so doglegs count), the line gets **one** waypoint. It sits on the hole's line, 250 yards on from the start's place on it, but **never closer than 100 yards** to the green (`ShotRoute.approachLeave`): 280 out → 180 then 100; 450 out → 250 then 200. It's worked out again on every fix. Within 250 yards the line goes straight to the pin, so walking onto the green never brings a waypoint back. A **dragged** waypoint lasts for the shot it was dragged for: it stays where it was put while the player is within **30 yards** of where they stood when they dragged it (`ShotRoute.dragLife`, `ShotTargets.placedFrom`), and is forgotten once they're farther (they've hit), so the calculated rule takes over and walking back there doesn't bring it back. Dragged without a position (Show my location off, or no fix yet), the player is taken to be on the tee, so the drag ends 30 yards from it. Without a waypoint the panel moves to the pin. |
| SL-GP-04 | **Par 3:** the dot always stays apart; the line is tee → pin wherever the player is. |
| SL-GP-05 | **Off the hole:** a position more than 75 yards from the hole's line (tee → approach shots → green, `ShotRoute.onHole`), for example while looking ahead at another hole, leaves the line as it is without GPS; the dot and SL-YD-04 still apply. |
| SL-GP-06 | **At the green** (#422): the line to the pin stays until the player is within **10 yards** of the green's front → center → back from the course data (`ShotRoute.greenReach`, `isAtGreen`). From there no line, waypoint, pin or panel is drawn, on every hole, par 3s included; only the player's dot shows. Walking back out past 10 yards brings the line back. The pin can't be placed meanwhile (SL-TG-08, 10); reaching the green while placing it ends placing, keeps the pin where it is and zooms the map out (`HolePlayViewModel.atGreenChanged`). *The course data has no green outline, so the edge of a wide green, more than 10 yards to the side of that line, still shows the line.* |

## 4. Yardage panel
| ID | Requirement |
|----|-------------|
| SL-YD-01 | **YardagePanel:** a Glass surface (radius 18, 150 pt wide, padding 8 / 10) centered 30 pt below the active target or pin and kept at least 12 pt inside the screen edges. It moves with the target. |
| SL-YD-02 | Two columns split by a 1 pt divider (white @ 35 %): a number (SF Pro 700 26) over a caps label (SF Pro 600 10, tracking 0.04 em, Blue 200): **TO TARGET** and **TO PIN**. Whole yards, no unit. The pin's panel has the TO PIN column alone, with no divider (SL-YD-08). |
| SL-YD-03 | **TO TARGET** is the distance from the line's start (the round's tee box, or the player, SL-GP-02) to the waypoint. **TO PIN** is the distance from the waypoint to the pin. |
| SL-YD-04 | With **Show my location** on and a precise position fix (30 m or better, Precise Location on) inside the course (HP-CTL-03), TO TARGET is measured from the **player's position** to the active target instead, and the player's position shows as a dot on the map. *Inferred; the artboard measures from the tee.* `YardageCalculator.yardages(route:…player:course:)` does the measuring, ignoring a position outside the course map's bounds. Hole play passes the position while Show my location is on (`HolePlayViewModel.playerPosition`, #57). |
| SL-YD-05 | Distances are real ground distances: screen point → GPS through the hole camera (`ShotProjection`) → great-circle (haversine) distance in yards (`YardageCalculator`). They don't depend on screen size or zoom. |
| SL-YD-06 | The panel announces changes politely to VoiceOver when a drag ends ("165 yards to target, 220 to pin"), not on every frame. |
| SL-YD-07 | A par 3 has no target, so no TO TARGET: the pin owns its panel from the start (SL-YD-08, #185). |
| SL-YD-08 | **The pin's panel** (the pin active: placed last, a par 3, or no waypoint on the line, SL-GP-03): **TO PIN** alone, from the waypoint; with none, from the player (on the course, SL-YD-04) or else the tee (`ShotYardages.pin`). VoiceOver reads "152 yards to pin" when it's placed. |

## 5. Projection
| ID | Requirement |
|----|-------------|
| SL-PJ-01 | Tee boxes, landing points and the pin are stored as **GPS coordinates**. |
| SL-PJ-02 | Points are placed on screen through the **hole camera** over the course map (16-hole-map §2–3): GPS → course map → camera → screen. A dragged target goes the other way (screen → GPS) so its yardages are real. |
| SL-PJ-03 | Overlays use the same camera transform as the map, so they stay pinned to the turf on every iPhone size, in light and dark, and while the map is moving. |
| SL-PJ-04 | Projection is the pure `ShotProjection` over the hole's `HoleCamera` at rest (16-hole-map HM-CAM-05) and the master's GPS bounds: `point(for:)` and its inverse `coordinate(for:)`. It's unit-tested without any UI. |
| SL-PJ-05 | Overlays are recomputed when the hole, the view size or a target changes, not on score updates. |

## 6. Course data (additions to `MaynardGC.json`)
| ID | Requirement |
|----|-------------|
| SL-CD-01 | Per hole: `teeBoxes: { blue, white, yellow, red }` in `MaynardGC.json`, one GPS point per tee box, all four required (`Hole.teeBoxes`, a `TeeBoxes`). A missing tee fails decoding with `CourseDataError.missingTeeBox`. |
| SL-CD-02 | Per hole: `approachShots: [Coordinate]` in `MaynardGC.json`, the suggested landing points in playing order. They no longer place the waypoint; they shape the hole's line (tee → approach shots → green) along which it's calculated (SL-GP-03, #422): **two on a par 5** (tee shot and layup), **one on every other hole, par 3s included** (`Hole.approachShotCount(par:)`). A different count fails decoding with `CourseDataError.approachShotCount`. A par 3's approach shot is on the green (within 3 yards of its center); it isn't drawn, since a par 3 has no target (SL-DR-04). |
| SL-CD-03 | The map image and each hole's `camera` come from 16-hole-map §6. No per-hole aerial is needed. |
| SL-CD-04 | The pin is `greenCoordinates.center` (already in the course data). A per-day pin position isn't supported. |
| SL-CD-05 | Holes 10–18 of an 18-hole round reuse holes 1–9 (RoundHoleBuilder, CRS-HC-01). |
| SL-CD-06 | **Data collection** for all 9 holes is part of this story: tee boxes (4 × 9) and approach shots. The tee boxes and approach shots in `MaynardGC.json` were measured and added in #104. Later changes can be captured with the calibration tool (§8) or from satellite imagery, then checked on site. |

## 7. Motion
| ID | Requirement |
|----|-------------|
| SL-MO-01 | When a hole settles (tee off, swipe, auto-advance), the line draws on from tee to pin (about 600 ms ease-out), then the targets and the yardage panel fade in. |
| SL-MO-02 | With **Reduce Motion** on, they appear at once. |
| SL-MO-03 | Toggling the setting fades the line, targets and panel in or out (200 ms). |
| SL-MO-04 | Dragging a target redraws at the display's frame rate with no lag behind the finger. During a hole transition, and over the course overview, the overlays (pin included) are hidden (HM-TR-04, `ShotOverlayVisibility`). |

## 8. Calibration tool (debug builds only)
| ID | Requirement |
|----|-------------|
| SL-CT-01 | A DEBUG-only editor on Hole play (launch argument `-shotLineEditor`). It shows handles for each tee box, each landing point and the pin; dragging them updates the points live. |
| SL-CT-02 | "Use my location" sets the selected handle to the current GPS position (for capturing tee boxes and landing points on the course). |
| SL-CT-03 | "Export" copies the hole's JSON fragment (§6) to the pasteboard for pasting into `MaynardGC.json`. |
| SL-CT-04 | Compiled out of Release builds (`#if DEBUG`). |

## 9. Testing
| ID | Requirement |
|----|-------------|
| SL-TS-01 | Unit: projection through `HoleCamera`: a tee, a landing point and the green center of each hole land where the camera math says, within 1 px; and screen → GPS → screen round-trips within 0.5 px. |
| SL-TS-02 | Unit: `ShotTargets`: the hole's line is tee → approach shots → green center (par 3: tee → green); the green line is front → center → back; the route is start → (waypoint) → pin and follows a moved waypoint or pin. `HoleLineTests`: length, progress and points along a bent line (100 %). |
| SL-TS-03 | Unit: tee selection: the path and TO TARGET start at the round's tee box (Blue vs Red give different waypoints). |
| SL-TS-04 | Unit: yardages (`YardageCalculator`, 100 %): known GPS pairs give the expected yards within 1; the waypoint's legs on a par 5; the same target gives the same yards on iPhone SE and Pro Max sizes; with a player position, TO TARGET measures from it; a position outside the course is ignored. |
| SL-TS-05 | Unit: target model: the waypoint is calculated, the pin starts at the green center; clamps to the playable area and off the hole card and map buttons; placing the pin over the zoomed green (SL-TG-10), ended by reaching the green (SL-GP-06); resets when the hole changes; the last-touched target or pin owns the panel; VoiceOver adjust moves the waypoint or the pin 10 yards along the line. |
| SL-TS-06 | Unit: settings: line, waypoint and panel hidden when "Shot line on map" is off; the pin present except at the green (SL-GP-06), the dot always. |
| SL-TS-07 | **Course data validation tests** (`CourseDataTests`): every hole has 4 tee boxes, an approach-shot count that matches its par (2 on a par 5, 1 otherwise) and a camera. At rest on **every** supported iPhone, every tee box, approach shot and pin clears Hole play's controls by HM-CAM-02's limits (`everyPointClearsTheControls`): 24 pt from the sides, 110 pt below the top and 150 pt above the bottom (74 / 116 pt without a home indicator), and the whole green left of the hole card (the pin plus half the green's front-to-back depth at least 220 pt from the right edge, #230). The tests fail if any hole's data is missing or a camera puts a point under the controls. |
| SL-TS-08 | UI (`ShotLineUITests`): the hole shown has `hole.target.1` and `hole.yardage`; dragging `hole.target.1` changes `hole.yardage.toTarget` and moves the target as far as the finger (80 pt, ± 6); a horizontal drag that starts away from the target changes the hole; tapping `hole.pin` shows `hole.placePin`, and a touch on the zoomed green places the pin, hides `hole.placePin`, shows the TO PIN-only panel and changes `hole.yardage.toPin`; `hole.placePin.cancel` leaves the pin and gives the panel back to the target; a target dragged onto the green drags again; with Show my location on in hole 5's fairway (the location mock), `hole.tee` goes. `hole.shotLine` is hidden from accessibility (SL-DR-08); the route is unit-tested (SL-TS-02, 11). |
| SL-TS-09 | UI: setting off → no `hole.target.1` or `hole.yardage`; hole 2 (par 5) has `hole.target.1` and no `hole.target.2` (#422); hole 3 (par 3) has no `hole.target.1` and a panel with `hole.yardage.toPin` alone; leaving a hole and coming back resets the target. |
| SL-TS-11 | Unit (`ShotRouteTests`, 100 %): without a position the line is tee → waypoint → pin, 250 yards along the hole, on a par 4 and a par 5; within 30 yards of the tee it starts at the tee, past it at the player; the waypoint is 250 ahead but never within 100 of the green (400, 280, 251 out), follows the dogleg, and is gone within 250 yards and all the way onto the green (the reported bug); the pin is drawn as the target without one (SL-DR-05); a dragged waypoint goes where it's dragged, stays within 30 yards of where it was dragged and is forgotten past that, for good; dragged without a position it counts from the tee; within 10 yards of the green nothing is drawn, at 11 the line is back, par 3 too (SL-GP-06); a par 3 keeps the tee line; a position more than 75 yards off the hole is ignored. |
| SL-TS-10 | Preview: hole 1 in light and dark on two device sizes, checked by hand against the artboard. 100 % coverage for `ShotLinePath`, `YardageCalculator` and the target model; ≥ 90 % for the overlay views and calibration logic. |

## 10. Accessibility identifiers
`hole.shotLine`, `hole.tee`, `hole.target.{n}`, `hole.yardage`, `hole.yardage.toTarget`, `hole.yardage.toPin`, `hole.pin`, `hole.myLocation`, `shotLineEditor.*` (debug).
