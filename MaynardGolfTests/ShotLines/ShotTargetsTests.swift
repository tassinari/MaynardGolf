//
//  ShotTargetsTests.swift
//  MaynardGolfTests
//

import CoreGraphics
import Foundation
import Testing
@testable import MaynardGolf

/// 14-shot-lines §2–3 (#106, #422): the hole's line, the start, moves, VoiceOver steps, layout and visibility (100 %).
struct ShotTargetsTests {
    private let course: Course

    init() throws { course = try BundleCourseProvider().course(id: "MaynardGC") }

    private func targets(_ number: Int, tee: Tee = .white, holeCount: HoleCount = .nine) -> ShotTargets {
        let hole = RoundHoleBuilder.holes(course: course, holeCount: holeCount).first { $0.number == number }!
        return ShotTargets(hole: hole, tee: tee)
    }

    /// SL-TS-02, SL-DR-04, SL-TG-05 (#422): the hole's line is tee → approach shots → green center, a par 3's tee →
    /// green; the green line is front → center → back. The panel starts on the waypoint, or the pin on a par 3.
    @Test func linesAndStarts() {
        let four = targets(1), five = targets(2), three = targets(3)
        let h1 = course.holes[0], h2 = course.holes[1], h3 = course.holes[2]
        #expect(four.line == [h1.teeBoxes.white, h1.approachShots[0], h1.greenCoordinates.center])
        #expect(five.line == [h2.teeBoxes.white] + h2.approachShots + [h2.greenCoordinates.center])
        #expect(three.line == [h3.teeBoxes.white, h3.greenCoordinates.center])
        #expect(four.greenLine == [h1.greenCoordinates.front, h1.greenCoordinates.center, h1.greenCoordinates.back])
        #expect(four.active == .waypoint(0) && four.hole == 1 && four.par == 4 && four.placed.isEmpty && four.pin == four.green)
        #expect(three.active == .pin)
    }

    /// SL-TS-03: the line starts at the round's tee box.
    @Test func theRoundsTee() {
        #expect(targets(1, tee: .blue).tee == course.holes[0].teeBoxes.blue)
        #expect(targets(1, tee: .red).tee == course.holes[0].teeBoxes.red)
    }

    /// SL-CD-05: hole 10 of an 18-hole round replays hole 1 and keeps its own number.
    @Test func backNineReplaysTheFront() {
        let ten = targets(10, holeCount: .eighteen)
        #expect(ten.hole == 10 && ten.line == targets(1).line)
    }

    /// SL-TG-02, 06, 08: a move puts the waypoint or the pin there and makes it the active one; a par 3 has no
    /// waypoint to move.
    @Test func movesAndActive() {
        var shot = targets(2)
        let spot = Coordinate(latitude: 42.444, longitude: -71.450)
        shot.activate(.pin)
        shot.move(.waypoint(0), to: spot)
        #expect(shot.placed[0] == spot && shot.active == .waypoint(0) && shot.route(player: nil).waypoints.first == spot)
        shot.move(.pin, to: spot)
        #expect(shot.pin == spot && shot.active == .pin && shot.route(player: nil).coordinate(of: .pin) == spot)
        shot.move(.waypoint(1), to: spot) // a par 5's layup
        #expect(shot.placed[1] == spot && shot.active == .waypoint(1) && shot.route(player: nil).waypoints == [spot, spot])
        var three = targets(3)
        let before = three
        three.move(.waypoint(0), to: spot)
        three.step(.waypoint(0), towardPin: true)
        #expect(three == before && three.route(player: nil).coordinate(of: .waypoint(0)) == nil)
        var four = targets(1) // a par 4 has no second waypoint
        let one = four
        four.move(.waypoint(1), to: spot)
        #expect(four == one && four.route(player: nil).coordinate(of: .waypoint(1)) == nil)
    }

    /// SL-DR-04, SL-GP-07: no waypoint on a par 3, one on a par 4, two on a par 5.
    @Test(arguments: [(3, 0), (4, 1), (5, 2), (6, 1)])
    func waypointsByPar(par: Int, count: Int) {
        #expect(ShotRoute.waypointCount(par: par) == count)
    }

    /// SL-TG-07, SL-GP-07: on a par 5, waypoint 1 steps toward the layup and the layup toward the pin.
    @Test func voiceOverStepsTowardTheLayup() throws {
        var five = targets(2)
        let route = five.route(player: nil)
        let (first, layup) = (try #require(route.coordinate(of: .waypoint(0))), try #require(route.coordinate(of: .waypoint(1))))
        five.step(.waypoint(0), towardPin: true)
        let stepped = try #require(five.placed[0])
        #expect(abs(YardageCalculator.yards(from: first, to: layup) - YardageCalculator.yards(from: stepped, to: layup) - 10) < 0.1)
        let nowLayup = try #require(five.route(player: nil).coordinate(of: .waypoint(1)))
        five.step(.waypoint(1), towardPin: true)
        let steppedLayup = try #require(five.placed[1])
        #expect(abs(YardageCalculator.yards(from: nowLayup, to: five.pin) - YardageCalculator.yards(from: steppedLayup, to: five.pin) - 10) < 0.1)
    }

    /// SL-TG-07: the waypoint goes 10 yards toward the pin or the line's start, never past the end.
    @Test func voiceOverStepsTheWaypoint() throws {
        var shot = targets(1)
        let start = try #require(shot.route(player: nil).waypoints.first)
        shot.step(.waypoint(0), towardPin: true)
        let stepped = try #require(shot.placed[0])
        #expect(abs(YardageCalculator.yards(from: start, to: stepped) - 10) < 0.1)
        #expect(YardageCalculator.yards(from: stepped, to: shot.pin) < YardageCalculator.yards(from: start, to: shot.pin))
        shot.step(.waypoint(0), towardPin: false, yards: 100_000) // a long step stops at the tee
        #expect(shot.placed[0] == shot.tee)
        shot.step(.waypoint(0), towardPin: false) // already there: nothing to step toward
        #expect(shot.placed[0] == shot.tee)
    }

    /// SL-TG-08 (#185): the pin steps 10 yards farther from the point before it, or back toward it, stopping there.
    @Test func voiceOverStepsThePin() throws {
        var shot = targets(3)
        let start = shot.pin
        let length = YardageCalculator.yards(from: shot.tee, to: start)
        shot.step(.pin, towardPin: true)
        #expect(abs(YardageCalculator.yards(from: shot.tee, to: shot.pin) - (length + 10)) < 0.1)
        shot.step(.pin, towardPin: false)
        shot.step(.pin, towardPin: false)
        #expect(abs(YardageCalculator.yards(from: shot.tee, to: shot.pin) - (length - 10)) < 0.1)
        shot.step(.pin, towardPin: false, yards: 100_000) // stops at the tee
        #expect(shot.pin == shot.tee)
        shot.step(.pin, towardPin: true) // on the tee there's no line to extend
        #expect(shot.pin == shot.tee)
        var four = targets(1) // a par 4's pin extends from its waypoint
        let waypoint = try #require(four.route(player: nil).waypoints.first), pin = four.pin
        four.step(.pin, towardPin: true)
        #expect(abs(YardageCalculator.yards(from: waypoint, to: four.pin) - YardageCalculator.yards(from: waypoint, to: pin) - 10) < 0.1)
    }

    /// SL-TG-10: the green zoom is on while the pin is held. Fully zoomed in, the green's center sits at the focus
    /// and the rest spreads `scale` times from it; halfway, it's halfway there; at 1 (or let go) nothing moves. The
    /// points are kept for the zoom out.
    @Test func greenZoom() {
        var zoom = GreenZoom()
        #expect(!zoom.isOn && zoom.scale == 1 && zoom.settled == .identity)
        let green = CGPoint(x: 100, y: 200), focus = CGPoint(x: 200, y: 450)
        zoom.begin(green: green, focus: focus)
        #expect(zoom.isOn && zoom.scale == GreenZoom.scale && zoom.anchor == green && zoom.focus == focus)
        #expect(green.applying(zoom.settled) == focus)
        #expect(CGPoint(x: 110, y: 200).applying(zoom.settled) == CGPoint(x: 200 + 10 * GreenZoom.scale, y: 450))
        #expect(green.applying(zoom.transform(at: (1 + GreenZoom.scale) / 2)) == CGPoint(x: 150, y: 325))
        #expect(zoom.transform(at: 1) == .identity)
        zoom.end()
        #expect(!zoom.isOn && zoom.settled == .identity && zoom.anchor == green && zoom.focus == focus)
    }

    /// SL-TG-04: the playable area and clamping.
    @Test func playableAreaAndClamp() {
        let screen = CGSize(width: 402, height: 874)
        let area = ShotLayout.playable(screen: screen, top: 250, bottom: 700)
        #expect(area == CGRect(x: 24, y: 250, width: 354, height: 450))
        #expect(ShotLayout.clamp(CGPoint(x: 0, y: 100), to: area) == CGPoint(x: 24, y: 250))
        #expect(ShotLayout.clamp(CGPoint(x: 500, y: 900), to: area) == CGPoint(x: 378, y: 700))
        #expect(ShotLayout.clamp(CGPoint(x: 200, y: 400), to: area) == CGPoint(x: 200, y: 400))
        // The map buttons are kept clear: a point on them goes to the nearer free edge, left or below; beside them
        // the row stays playable.
        let buttons = CGRect(x: 200, y: 250, width: 186, height: 56)
        #expect(ShotLayout.clamp(CGPoint(x: 210, y: 260), to: area, avoiding: [buttons]) == CGPoint(x: 200, y: 260))
        #expect(ShotLayout.clamp(CGPoint(x: 300, y: 300), to: area, avoiding: [buttons]) == CGPoint(x: 300, y: 306))
        #expect(ShotLayout.clamp(CGPoint(x: 100, y: 200), to: area, avoiding: [buttons]) == CGPoint(x: 100, y: 250))
        #expect(ShotLayout.clamp(CGPoint(x: 300, y: 100), to: area, avoiding: [buttons]) == CGPoint(x: 300, y: 306))
        #expect(ShotLayout.clamp(CGPoint(x: 300, y: 100), to: area) == CGPoint(x: 300, y: 250))
        // The limit is the Exit button, so the hole card is kept clear too; a point pushed below the card onto the
        // buttons goes on below them.
        let high = ShotLayout.playable(screen: screen, top: 100, bottom: 700)
        let card = CGRect(x: 250, y: 60, width: 136, height: 130), row = CGRect(x: 190, y: 190, width: 196, height: 56)
        #expect(ShotLayout.clamp(CGPoint(x: 150, y: 120), to: high, avoiding: [card, row]) == CGPoint(x: 150, y: 120))
        #expect(ShotLayout.clamp(CGPoint(x: 260, y: 150), to: high, avoiding: [card, row]) == CGPoint(x: 250, y: 150))
        #expect(ShotLayout.clamp(CGPoint(x: 330, y: 180), to: high, avoiding: [card, row]) == CGPoint(x: 330, y: 246))
        // Unmeasured or crossed limits stay inside the screen.
        #expect(ShotLayout.playable(screen: screen, top: -10, bottom: .infinity) == CGRect(x: 24, y: 0, width: 354, height: 874))
        #expect(ShotLayout.playable(screen: screen, top: 600, bottom: 500).height == 0)
        #expect(ShotLayout.playable(screen: CGSize(width: 30, height: 100), top: 0, bottom: 100).width == 0)
    }

    /// SL-YD-01: 30 pt below the target, kept 12 pt inside the screen; a screen too small centers it.
    @Test func panelPosition() {
        let screen = CGSize(width: 402, height: 874), panel = CGSize(width: 150, height: 56)
        #expect(ShotLayout.panelCenter(target: CGPoint(x: 200, y: 300), panel: panel, screen: screen) == CGPoint(x: 200, y: 358))
        #expect(ShotLayout.panelCenter(target: CGPoint(x: 10, y: 850), panel: panel, screen: screen) == CGPoint(x: 87, y: 834))
        #expect(ShotLayout.panelCenter(target: .zero, panel: panel, screen: CGSize(width: 100, height: 40)) == CGPoint(x: 50, y: 20))
        // Above the held pin over the zoomed green (SL-TG-10), still inside the screen.
        #expect(ShotLayout.panelCenter(target: CGPoint(x: 200, y: 300), panel: panel, screen: screen, above: true) == CGPoint(x: 200, y: 242))
        #expect(ShotLayout.panelCenter(target: CGPoint(x: 200, y: 40), panel: panel, screen: screen, above: true) == CGPoint(x: 200, y: 40))
        // Place pin's cancel button: to the panel's right, or its left when the right is off screen (SL-TG-10).
        #expect(ShotLayout.cancelCenter(panel: CGPoint(x: 200, y: 242), size: panel, button: 44, screen: screen) == CGPoint(x: 305, y: 242))
        #expect(ShotLayout.cancelCenter(panel: CGPoint(x: 300, y: 242), size: panel, button: 44, screen: screen) == CGPoint(x: 195, y: 242))
    }

    /// SL-TS-06, SL-DR-06, SL-MO-04, SL-GP-06: off shows only the pin; at the green only the dot; moving hides
    /// everything.
    @Test func visibility() {
        let on = ShotOverlayVisibility(showShotLine: true, isMoving: false)
        #expect(on.showsDot && on.showsPin && on.showsRoute)
        let off = ShotOverlayVisibility(showShotLine: false, isMoving: false)
        #expect(off.showsDot && off.showsPin && !off.showsRoute)
        let green = ShotOverlayVisibility(showShotLine: true, isMoving: false, isAtGreen: true)
        #expect(green.showsDot && !green.showsPin && !green.showsRoute)
        let moving = ShotOverlayVisibility(showShotLine: true, isMoving: true)
        #expect(!moving.showsDot && !moving.showsPin && !moving.showsRoute)
    }
}

/// 14-shot-lines §3a (#185, #422): where the line starts, its waypoint, and the green, as the player walks the hole
/// (SL-GP-01…06, SL-TS-11, 100 %).
struct ShotRouteTests {
    private let course: Course

    init() throws { course = try BundleCourseProvider().course(id: "MaynardGC") }

    private func shot(_ number: Int, tee: Tee = .white) -> ShotTargets {
        let hole = RoundHoleBuilder.holes(course: course, holeCount: .nine).first { $0.number == number }!
        return ShotTargets(hole: hole, tee: tee)
    }

    /// `yards` from `a` toward `b` (or past it), along the straight line.
    private func along(_ a: Coordinate, _ b: Coordinate, yards: Double) -> Coordinate {
        let share = yards / YardageCalculator.yards(from: a, to: b)
        return Coordinate(latitude: a.latitude + (b.latitude - a.latitude) * share,
                          longitude: a.longitude + (b.longitude - a.longitude) * share)
    }

    /// The point `yards` short of the green along the hole's line.
    private func short(_ shot: ShotTargets, yards: Double) -> Coordinate {
        HoleLine.point(along: shot.line, at: HoleLine.length(of: shot.line) - yards)
    }

    /// How far along the hole's line `point` is from `from`'s place on it.
    private func ahead(_ shot: ShotTargets, _ point: Coordinate, of from: Coordinate) -> Double {
        HoleLine.progress(of: point, along: shot.line) - HoleLine.progress(of: from, along: shot.line)
    }

    /// SL-GP-01, 03, 05: without a position the line is tee → waypoint → pin on a par 4, with the waypoint 250
    /// yards along the hole from the tee; the pin isn't the target. A par 5 adds the layup.
    @Test func withoutAPosition() throws {
        for number in [1, 2] {
            let hole = shot(number)
            let route = hole.route(player: nil)
            let waypoint = try #require(route.waypoints.first)
            #expect(route == ShotRoute(shot: hole, player: nil))
            #expect(route.start == hole.tee && !route.startsAtPlayer && !route.isAtGreen && !route.pinIsTarget)
            #expect(route.points == [hole.tee] + route.waypoints + [hole.pin] && route.active == .waypoint(0))
            #expect(route.waypoints.count == (number == 2 ? 2 : 1), "hole \(number)")
            #expect(abs(ahead(hole, waypoint, of: hole.tee) - ShotRoute.reach) < 0.5, "hole \(number)")
        }
    }

    /// SL-GP-07 (#422): from hole 2's tee the par 5 has two waypoints: 250 yards along the hole, then a layup that
    /// leaves 100 yards to the green, both on the hole's line.
    @Test func aParFiveLaysUp() throws {
        let five = shot(2)
        let route = five.route(player: nil)
        let (first, layup) = (try #require(route.coordinate(of: .waypoint(0))), try #require(route.coordinate(of: .waypoint(1))))
        #expect(route.points == [five.tee, first, layup, five.pin])
        let length = HoleLine.length(of: five.line)
        #expect(abs(length - HoleLine.progress(of: layup, along: five.line) - ShotRoute.approachLeave) < 0.5)
        #expect(abs(ahead(five, layup, of: first) - (length - ShotRoute.reach - ShotRoute.approachLeave)) < 0.5)
        #expect(ShotRoute.distance(from: layup, toLine: five.line) < 0.5)
    }

    /// SL-GP-07 (#422): the layup goes 250 yards on, but never closer than 100 to the green, and only when it's a shot
    /// of more than 50 yards.
    @Test(arguments: [(700.0, 250.0), (300.0, 200.0), (160.0, 60.0), (151.0, 51.0), (149.0, nil), (120.0, nil)] as [(Double, Double?)])
    func theLayupIsCalculated(out: Double, expectedAhead: Double?) {
        // A long straight line, so the full 250 fits too.
        let line = [Coordinate(latitude: 42.40, longitude: -71.45), Coordinate(latitude: 42.42, longitude: -71.45)]
        let from = HoleLine.point(along: line, at: HoleLine.length(of: line) - out)
        let layup = ShotRoute.layup(after: from, line: line)
        if let expectedAhead {
            let ahead = layup.map { HoleLine.progress(of: $0, along: line) - HoleLine.progress(of: from, along: line) }
            #expect(ahead.map { abs($0 - expectedAhead) < 0.5 } == true, "\(out) yards out")
        } else {
            #expect(layup == nil, "\(out) yards out")
        }
    }

    /// SL-GP-07 (#422): walking hole 2, the layup goes once the first waypoint already leaves 150 yards or less; a
    /// layup dragged for a shot that's no longer on the line leaves the panel to the pin.
    @Test func theLayupGoesAsThePlayerWalks() throws {
        let five = shot(2)
        let far = five.route(player: short(five, yards: 390)) // waypoint 1 leaves 140: a 40-yard layup is too short
        #expect(far.waypoints.count == 1)
        var dragged = five
        dragged.move(.waypoint(1), to: short(five, yards: 80))
        let walked = dragged.route(player: short(five, yards: 300))
        #expect(walked.waypoints.count == 1 && walked.active == .pin)
    }

    /// SL-GP-03 (#422): the waypoint is 250 yards ahead along the hole, but never closer than 100 yards to the green.
    @Test(arguments: [(400.0, 250.0), (280.0, 180.0), (251.0, 151.0)])
    func theWaypointIsCalculated(out: Double, expectedAhead: Double) throws {
        let five = shot(2)
        let player = short(five, yards: out)
        let route = five.route(player: player)
        let waypoint = try #require(route.waypoints.first)
        #expect(route.startsAtPlayer && route.points.prefix(2) == [player, waypoint] && route.points.last == five.pin)
        #expect(abs(ahead(five, waypoint, of: player) - expectedAhead) < 0.5)
        #expect(abs(HoleLine.length(of: five.line) - HoleLine.progress(of: waypoint, along: five.line) - (out - expectedAhead)) < 0.5)
    }

    /// SL-GP-03, SL-DR-05 (#422): within 250 yards the line goes straight to the pin, which takes the panel and is
    /// drawn as the target; past the green's end there's nothing left to plan.
    @Test func withinReachTheLineGoesToThePin() {
        let four = shot(1)
        let player = short(four, yards: 240)
        let route = four.route(player: player)
        #expect(route.waypoints.first == nil && route.points == [player, four.pin] && route.active == .pin && route.pinIsTarget)
        #expect(ShotRoute.calculatedWaypoint(from: four.green, line: four.line) == nil) // past the end
    }

    /// SL-GP-03 (#422): on hole 2's dogleg the waypoint follows the hole's line, not the straight line to the pin.
    @Test func aDoglegBendsTheWaypoint() throws {
        let five = shot(2)
        let waypoint = try #require(five.route(player: nil).waypoints.first)
        #expect(ShotRoute.distance(from: waypoint, toLine: five.line) < 0.5)
        #expect(ShotRoute.distance(from: waypoint, toLine: [five.tee, five.pin]) > 20)
    }

    /// SL-GP-01, 02: within 30 yards of the tee the dot stays apart and the line starts at the tee; past that it
    /// starts at the dot (and the tee marker goes).
    @Test func theLineStartsAtThePlayerPastTheTee() {
        let four = shot(1)
        let nearTee = along(four.tee, four.line[1], yards: 25)
        let near = four.route(player: nearTee)
        #expect(!near.startsAtPlayer && near.start == four.tee && near.points == four.route(player: nil).points)
        let fairway = along(four.tee, four.line[1], yards: 90)
        let walking = four.route(player: fairway)
        #expect(walking.startsAtPlayer && walking.start == fairway && walking.waypoints.first != nil)
    }

    /// SL-GP-06 (#422): the line to the pin stays until the player is within 10 yards of the green's front → center
    /// → back; from there nothing is drawn, on a par 3 too. Walking back off brings the line back.
    @Test func atTheGreenTheLineGoes() {
        for number in [1, 3] {
            let hole = shot(number)
            let front = hole.greenLine[0]
            let onGreen = hole.route(player: hole.green)
            #expect(onGreen.isAtGreen && onGreen.waypoints.first == nil && onGreen.active == .pin, "hole \(number)")
            #expect(hole.route(player: along(front, hole.tee, yards: 9.5)).isAtGreen)
            let off = hole.route(player: along(front, hole.tee, yards: 11))
            #expect(!off.isAtGreen && off.points.last == hole.pin)
        }
        #expect(!shot(1).route(player: nil).isAtGreen)
    }

    /// SL-GP-03 (#422): the reported bug: walking from the fairway onto the green never brings a waypoint back.
    @Test func noWaypointComesBackNearTheGreen() {
        let four = shot(1)
        for out in stride(from: 240.0, through: 0, by: -20) {
            #expect(four.route(player: short(four, yards: out)).waypoints.first == nil, "\(out) yards out")
        }
    }

    /// SL-GP-03 (#422): a dragged waypoint goes where it's dragged, near the player or behind them too, and lasts
    /// for that shot: it stays while the player is within 30 yards of where they dragged it, then the calculated
    /// one takes over, and forgetting it means walking back there doesn't bring it back. Dragged without a
    /// position, it counts from the tee.
    @Test func aDraggedWaypointLastsForTheShot() throws {
        let five = shot(2)
        let player = short(five, yards: 400)
        let spot = short(five, yards: 200) // not 150, where the calculated waypoint is from 400 out
        #expect(five.route(player: player).waypoints.first != spot)
        var dragged = five
        dragged.move(.waypoint(0), to: spot, player: player)
        #expect(dragged.placed[0] == spot && dragged.placedFrom == player && dragged.route(player: player).waypoints.first == spot)
        let stillHere = short(five, yards: 380) // 20 yards on: the same shot
        #expect(dragged.route(player: stillHere).waypoints.first == spot && !ShotRoute.isStale(dragged, player: stillHere))
        dragged.forgetStaleDrag(player: stillHere)
        #expect(dragged.placed[0] == spot)
        let walked = short(five, yards: 370) // 30 yards on: that shot was hit
        #expect(ShotRoute.isStale(dragged, player: walked))
        #expect(dragged.route(player: walked).waypoints.first == ShotRoute.calculatedWaypoint(from: walked, line: five.line))
        dragged.forgetStaleDrag(player: walked)
        #expect(dragged.placed.isEmpty && dragged.placedFrom == nil)
        #expect(dragged.route(player: player).waypoints.first != spot) // back where it was dragged: not brought back
        dragged.forgetStaleDrag(player: walked) // nothing left to forget
        #expect(dragged.placed.isEmpty)

        // On the player, or behind them: where it's dragged.
        var near = five
        near.move(.waypoint(0), to: player, player: player)
        #expect(near.placed[0] == player && near.route(player: player).waypoints.first == player)
        near.move(.waypoint(0), to: five.tee, player: player)
        #expect(near.placed[0] == five.tee && near.active == .waypoint(0))

        // Without a position the player is taken to be on the tee: the drag lasts until they're 30 yards from it.
        var free = five
        free.move(.waypoint(0), to: spot)
        #expect(free.placed[0] == spot && free.placedFrom == five.tee)
        #expect(free.route(player: nil).waypoints.first == spot)
        let nearTee = along(five.tee, five.line[1], yards: 20)
        #expect(!ShotRoute.isStale(free, player: nearTee) && free.route(player: nearTee).waypoints.first == spot)
        #expect(ShotRoute.isStale(free, player: walked))
        #expect(free.route(player: walked).waypoints.first == ShotRoute.calculatedWaypoint(from: walked, line: five.line))
        #expect(!ShotRoute.isStale(dragged, player: walked)) // nothing dragged
        #expect(!ShotRoute.isStale(near, player: nil)) // no position now
    }

    /// SL-GP-04 (#422): a par 3 follows the player like any hole: past 30 yards from the tee the line starts at the
    /// dot and goes straight to the pin, with no waypoint.
    @Test func parThreeFollowsThePlayer() {
        let three = shot(3)
        let nearTee = three.route(player: along(three.tee, three.pin, yards: 20))
        #expect(!nearTee.startsAtPlayer && nearTee.points == [three.tee, three.pin])
        let halfway = along(three.tee, three.pin, yards: 80)
        let route = three.route(player: halfway)
        #expect(route.startsAtPlayer && route.points == [halfway, three.pin] && route.active == .pin)
        #expect(route.pinIsTarget && three.route(player: nil).pinIsTarget) // SL-DR-05
    }

    /// SL-GP-05: a position more than 75 yards from this hole's line (on another hole) leaves the line alone.
    @Test func aPlayerOnAnotherHoleIsIgnored() {
        let four = shot(1)
        let elsewhere = shot(5).tee
        #expect(ShotRoute.distance(from: elsewhere, toLine: four.line) > ShotRoute.onHole)
        #expect(four.route(player: elsewhere) == four.route(player: nil))
    }

    /// The distance to the line: 0 on it, the perpendicular beside it, the nearest end past it, and a point for a
    /// leg with no length.
    @Test func distanceToTheLine() {
        let a = Coordinate(latitude: 42.44, longitude: -71.45), b = Coordinate(latitude: 42.45, longitude: -71.45)
        let middle = Coordinate(latitude: 42.445, longitude: -71.45)
        #expect(ShotRoute.distance(from: middle, toLine: [a, b]) < 0.01)
        let beside = Coordinate(latitude: 42.445, longitude: -71.449)
        #expect(abs(ShotRoute.distance(from: beside, toLine: [a, b]) - YardageCalculator.yards(from: middle, to: beside)) < 0.5)
        let past = Coordinate(latitude: 42.451, longitude: -71.45)
        #expect(abs(ShotRoute.distance(from: past, toLine: [a, b]) - YardageCalculator.yards(from: b, to: past)) < 0.5)
        #expect(abs(ShotRoute.distance(from: past, toLine: [b, b]) - YardageCalculator.yards(from: b, to: past)) < 0.5)
        #expect(ShotRoute.distance(from: past, toLine: [b]) == .infinity)
    }
}

/// Distances along the hole's line (#422, 100 %).
struct HoleLineTests {
    private let a = Coordinate(latitude: 42.44, longitude: -71.45)
    private let b = Coordinate(latitude: 42.45, longitude: -71.45)
    private let c = Coordinate(latitude: 42.45, longitude: -71.44)

    /// Lengths and points along a bent line agree with the haversine within a yard; points past the ends are held
    /// to them, and a leg with no length is skipped.
    @Test func lengthAndPoints() {
        let ab = YardageCalculator.yards(from: a, to: b), bc = YardageCalculator.yards(from: b, to: c)
        #expect(abs(HoleLine.length(of: [a, b, c]) - (ab + bc)) < 1)
        let middle = HoleLine.point(along: [a, b, c], at: ab / 2)
        #expect(YardageCalculator.yards(from: middle, to: Coordinate(latitude: 42.445, longitude: -71.45)) < 1)
        #expect(abs(YardageCalculator.yards(from: HoleLine.point(along: [a, b, c], at: ab + 10), to: b) - 10) < 1)
        #expect(HoleLine.point(along: [a, b, c], at: 100_000) == c)
        #expect(YardageCalculator.yards(from: HoleLine.point(along: [a, b, c], at: -50), to: a) < 0.01)
        #expect(abs(YardageCalculator.yards(from: HoleLine.point(along: [a, a, b], at: 5), to: a) - 5) < 0.1)
    }

    /// Progress is the nearest point's distance along the line; past an end it's that end.
    @Test func progress() {
        let ab = HoleLine.length(of: [a, b])
        let beside = Coordinate(latitude: 42.445, longitude: -71.449)
        #expect(abs(HoleLine.progress(of: beside, along: [a, b, c]) - ab / 2) < 1)
        #expect(HoleLine.progress(of: Coordinate(latitude: 42.43, longitude: -71.45), along: [a, b]) == 0)
        #expect(abs(HoleLine.progress(of: Coordinate(latitude: 42.46, longitude: -71.45), along: [a, b]) - ab) < 0.01)
        #expect(abs(HoleLine.progress(of: b, along: [a, a, b]) - ab) < 0.01)
    }

    /// An empty line has no length, no progress and nowhere to be.
    @Test func emptyLine() {
        #expect(HoleLine.length(of: []) == 0 && HoleLine.progress(of: a, along: []) == 0)
        #expect(HoleLine.point(along: [], at: 10) == Coordinate(latitude: 0, longitude: 0))
        #expect(HoleLine.length(of: [a]) == 0)
    }
}
