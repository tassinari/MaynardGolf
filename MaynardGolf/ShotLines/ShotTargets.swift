//
//  ShotTargets.swift
//  MaynardGolf
//

import CoreGraphics
import Foundation

/// One hole's shot line and what can be moved on it (14-shot-lines §2–3): the round's tee box, the hole's line from
/// the course data, the pin, and waypoints the user dragged. The waypoints themselves are worked out from where the
/// line starts (`ShotRoute`, SL-GP-03, #422): one only while the green is out of reach, a second on a par 5 for the
/// layup, and never on a par 3 (SL-DR-04). The pin starts at the green center and moves too, placed after a tap on the green (SL-TG-08, 10).
/// Nothing is saved (SL-TG-05). Pure, 100 % unit coverage (SL-TS-02, 05).
struct ShotTargets: Equatable, Sendable {
    /// Something on the line that drags and can own the yardage panel (SL-TG-06, 08).
    enum Marker: Equatable, Hashable, Sendable {
        /// Waypoint `n` (0-based, in playing order): the next shot's, while the green is out of reach, and on a par 5
        /// the layup after it (SL-GP-03, 07).
        case waypoint(Int)
        case pin
    }

    /// The round hole (1…18) these targets belong to; a different hole starts over (SL-TG-05).
    let hole: Int
    let par: Int
    /// The round's tee box (SL-DR-02).
    let tee: Coordinate
    /// The green's center from the course data: where the pin starts, and what the green zoom frames (SL-TG-10).
    let green: Coordinate
    /// The hole's line from the course data: tee → approach shots → green center (SL-CD-03, #422). Not drawn: it
    /// gives the calculated waypoint its place, so a dogleg bends the right way, and says whether the player is on
    /// this hole (SL-GP-05). A par 3's is tee → green.
    let line: [Coordinate]
    /// The green's front → center → back from the course data: within `ShotRoute.greenReach` of it the player is
    /// at the green (SL-GP-06).
    let greenLine: [Coordinate]
    /// Where the pin is now: the green center until it's placed (SL-CD-04, SL-TG-08).
    private(set) var pin: Coordinate
    /// The waypoints the user dragged, by index; one missing is calculated (SL-GP-03, SL-TG-02). They last for the
    /// shot they were dragged for: until the player is `ShotRoute.dragLife` yards from `placedFrom`.
    private(set) var placed: [Int: Coordinate] = [:]
    /// Where the player stood when they dragged the waypoint, or the tee when there was no position: without GPS
    /// they're taken to be on the tee, so the drag still ends once they walk off (SL-GP-03, #422). Nil without a drag. A
    /// later drag of either waypoint moves it.
    private(set) var placedFrom: Coordinate?
    /// The marker the yardage panel follows: the one touched last; waypoint 1 when the hole appears, or the pin on a
    /// par 3 (SL-TG-06). `ShotRoute.active` gives it to the pin while that waypoint isn't on the line (SL-GP-03).
    private(set) var active: Marker

    init(hole: RoundHole, tee: Tee) {
        self.hole = hole.number
        par = hole.par
        self.tee = hole.source.teeBoxes[tee]
        let greens = hole.source.greenCoordinates
        green = greens.center
        greenLine = [greens.front, greens.center, greens.back]
        line = Self.line(par: hole.par, tee: self.tee, approachShots: hole.source.approachShots, green: greens.center)
        pin = green
        active = hole.par == 3 ? .pin : .waypoint(0)
    }

    /// The hole's line (#422): tee → the course data's approach shots → green center; a par 3 goes straight to the
    /// green (SL-DR-04).
    static func line(par: Int, tee: Coordinate, approachShots: [Coordinate], green: Coordinate) -> [Coordinate] {
        [tee] + (par == 3 ? [] : approachShots) + [green]
    }

    /// Makes `marker` the one the panel follows (SL-TG-06). Without a waypoint on the line the pin keeps it
    /// (`ShotRoute.active`).
    mutating func activate(_ marker: Marker) {
        active = marker
    }

    /// Moves a marker (a drag) and makes it the active one (SL-TG-02, 06, 08). A waypoint then stays where it was
    /// put for this shot: until the player walks `ShotRoute.dragLife` yards from where they are now, or from the tee
    /// when there's no `player` position (SL-GP-03, #422). A par 3 has no waypoint, a par 4 one, a par 5 two.
    mutating func move(_ marker: Marker, to coordinate: Coordinate, player: Coordinate? = nil) {
        switch marker {
        case .pin: pin = coordinate
        case .waypoint(let index):
            guard (0..<ShotRoute.waypointCount(par: par)).contains(index) else { return }
            placed[index] = coordinate
            placedFrom = player ?? tee
        }
        active = marker
    }

    /// Forgets a dragged waypoint once `player` is `ShotRoute.dragLife` yards from where it was dragged, so walking
    /// back there later doesn't bring it back (SL-GP-03, #422). Called as the position changes.
    mutating func forgetStaleDrag(player: Coordinate?) {
        guard ShotRoute.isStale(self, player: player) else { return }
        placed = [:]
        placedFrom = nil
    }

    /// VoiceOver's adjust (SL-TG-07, 08): moves a marker `yards` along the line drawn for `player`. A waypoint
    /// goes toward the next point (the pin, or waypoint 2) or back toward the one before it (the line's start, or
    /// waypoint 1), stopping there. The pin goes farther from the point before it (`towardPin`, "longer") or back
    /// toward it, stopping there.
    mutating func step(_ marker: Marker, towardPin: Bool, yards: Double = 10, player: Coordinate? = nil) {
        let route = route(player: player)
        guard let from = route.coordinate(of: marker) else { return }
        // The line is start → waypoints → pin: waypoint n is point n + 1.
        let index = switch marker {
        case .pin: route.points.count - 1
        case .waypoint(let n): n + 1
        }
        let previous = route.points[index - 1]
        let toward: Coordinate, length: Double
        if marker == .pin, towardPin {
            // Past the pin, along the line from the point before it.
            let leg = YardageCalculator.yards(from: previous, to: from)
            guard leg > 0 else { return }
            toward = Coordinate(latitude: from.latitude + (from.latitude - previous.latitude) * yards / leg,
                                longitude: from.longitude + (from.longitude - previous.longitude) * yards / leg)
            length = yards
        } else {
            toward = towardPin ? route.points[index + 1] : previous
            length = YardageCalculator.yards(from: from, to: toward)
        }
        guard length > 0 else { return }
        let share = min(1, yards / length)
        move(marker, to: Coordinate(latitude: from.latitude + (toward.latitude - from.latitude) * share,
                                    longitude: from.longitude + (toward.longitude - from.longitude) * share),
             player: player)
    }

    /// The line drawn now (SL-GP-01…06, #185, #422): from the tee, or from the player once they're on the hole and
    /// past the tee, through the waypoints while the green is out of reach, to the pin.
    func route(player: Coordinate?) -> ShotRoute {
        ShotRoute(shot: self, player: player)
    }
}

/// The shot line with GPS (SL-GP-01…06, #185, #422): where it starts, its waypoints, and whether the player is at
/// the green, where nothing is drawn. Worked out again on every fix. Pure, 100 % unit coverage (SL-TS-11).
struct ShotRoute: Equatable, Sendable {
    /// The player must be farther than this from the tee for the line to start at them (SL-GP-02).
    static let teeClearance = 30.0
    /// A dragged waypoint is dropped once the player is this many yards from where they dragged it: they've hit
    /// that shot (SL-GP-03, #422).
    static let dragLife = 30.0
    /// The player counts as on the hole within this many yards of its line (SL-GP-05).
    static let onHole = 75.0
    /// The green is out of reach, and the line gets a waypoint, beyond this many yards along the hole (SL-GP-03).
    static let reach = 250.0
    /// The calculated waypoints are never closer than this to the green along the hole (SL-GP-03, 07).
    static let approachLeave = 100.0
    /// A par 5's layup waypoint is only added when it's a shot of more than this many yards (SL-GP-07).
    static let layupMinimum = 50.0
    /// Within this many yards of the green's front → center → back the player is at the green and the line goes
    /// (SL-GP-06).
    static let greenReach = 10.0

    /// Where the line starts: the tee, or the player (`startsAtPlayer`).
    let start: Coordinate
    /// The line comes from the player's dot, so the tee marker is hidden (SL-GP-02).
    let startsAtPlayer: Bool
    /// The waypoints on the line, in playing order: each the dragged one for the shot it was dragged for, otherwise
    /// the calculated one: the first while the green is out of reach, and on a par 5 a layup after it. None on a par
    /// 3, within reach or at the green (SL-GP-03…07).
    let waypoints: [Coordinate]
    /// Where the pin is.
    let pin: Coordinate
    /// Every point of the line: start → waypoints → pin.
    let points: [Coordinate]
    /// The marker the panel follows: the active one, or the pin while that waypoint isn't on the line (SL-GP-03).
    let active: ShotTargets.Marker
    /// The player is on the green or within `greenReach` of it: no line, waypoint or pin is drawn (SL-GP-06).
    let isAtGreen: Bool

    /// The next shot is to the green: a par 3, or the green within reach. The pin is then drawn as the target
    /// crosshair (SL-DR-05).
    var pinIsTarget: Bool { waypoints.isEmpty }

    init(shot: ShotTargets, player: Coordinate?) {
        var from = shot.tee
        if let player, Self.follows(shot, player: player) {
            if YardageCalculator.yards(from: shot.tee, to: player) > Self.teeClearance { from = player }
        }
        isAtGreen = player.map { Self.distance(from: $0, toLine: shot.greenLine) <= Self.greenReach } ?? false
        start = from
        startsAtPlayer = from != shot.tee
        pin = shot.pin
        var waypoints: [Coordinate] = []
        if !isAtGreen, shot.par != 3 {
            let drags = Self.isStale(shot, player: player) ? [:] : shot.placed
            if let first = drags[0] ?? Self.calculatedWaypoint(from: from, line: shot.line) {
                waypoints.append(first)
                if shot.par == 5, let layup = drags[1] ?? Self.layup(after: first, line: shot.line) {
                    waypoints.append(layup)
                }
            }
        }
        self.waypoints = waypoints
        points = [start] + waypoints + [pin]
        active = switch shot.active {
        case .waypoint(let index) where waypoints.indices.contains(index): shot.active
        default: .pin
        }
    }

    /// Where `marker` is on this line, or nil for a waypoint it doesn't have.
    func coordinate(of marker: ShotTargets.Marker) -> Coordinate? {
        switch marker {
        case .pin: pin
        case .waypoint(let index): waypoints.indices.contains(index) ? waypoints[index] : nil
        }
    }

    /// How many waypoints a hole of `par` can have: none on a par 3, two on a par 5 (the layup), one otherwise
    /// (SL-DR-04).
    static func waypointCount(par: Int) -> Int {
        switch par {
        case 3: 0
        case 5: 2
        default: 1
        }
    }

    /// Whether the line follows `player` at all: not from a position off this hole (SL-GP-05). Par 3s follow too
    /// (SL-GP-04, #422).
    static func follows(_ shot: ShotTargets, player: Coordinate) -> Bool {
        distance(from: player, toLine: shot.line) <= onHole
    }

    /// Whether `shot`'s dragged waypoint is for a shot already hit (SL-GP-03, #422): `player` is `dragLife` yards or
    /// more from where they dragged it (the tee, if dragged without a position). Without a position now it isn't.
    static func isStale(_ shot: ShotTargets, player: Coordinate?) -> Bool {
        guard !shot.placed.isEmpty, let player, let from = shot.placedFrom else { return false }
        return YardageCalculator.yards(from: from, to: player) >= dragLife
    }

    /// The calculated waypoint for a shot from `from` (SL-GP-03, #422): nil when the green is within `reach` along
    /// the hole's `line`; otherwise on the line, `reach` yards on from `from`'s place on it, but never closer than
    /// `approachLeave` to the green.
    static func calculatedWaypoint(from: Coordinate, line: [Coordinate]) -> Coordinate? {
        let along = HoleLine.progress(of: from, along: line)
        let remaining = HoleLine.length(of: line) - along
        guard remaining > reach else { return nil }
        return HoleLine.point(along: line, at: along + min(reach, remaining - approachLeave))
    }

    /// A par 5's layup after `first` (SL-GP-07, #422): on the hole's `line`, `reach` yards on from `first`'s place on
    /// it but never closer than `approachLeave` to the green; nil when that would be a shot of `layupMinimum` yards
    /// or less.
    static func layup(after first: Coordinate, line: [Coordinate]) -> Coordinate? {
        let along = HoleLine.progress(of: first, along: line)
        let remaining = HoleLine.length(of: line) - along
        guard remaining - approachLeave > layupMinimum else { return nil }
        return HoleLine.point(along: line, at: along + min(reach, remaining - approachLeave))
    }

    /// The shortest distance in yards from `point` to the polyline `line`, on a flat map around `point` (fine over
    /// a golf hole).
    static func distance(from point: Coordinate, toLine line: [Coordinate]) -> Double {
        let metresPerDegree = YardageCalculator.earthRadius * .pi / 180
        let scale = cos(point.latitude * .pi / 180)
        func flat(_ c: Coordinate) -> CGPoint {
            CGPoint(x: (c.longitude - point.longitude) * scale * metresPerDegree, y: (c.latitude - point.latitude) * metresPerDegree)
        }
        let flats = line.map(flat)
        // The line always has a tee and a pin, so at least one leg; a lone point would count as off the hole.
        let metres = zip(flats, flats.dropFirst()).map { a, b in
            let dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
            let t = length == 0 ? 0 : min(max(-(a.x * dx + a.y * dy) / length, 0), 1)
            return hypot(a.x + t * dx, a.y + t * dy)
        }.min() ?? .infinity
        return metres / YardageCalculator.metresPerYard
    }
}

/// Distances along a hole's line (tee → approach shots → green, #422), on a flat map around its first point (fine
/// over a golf hole). Places the calculated waypoint (SL-GP-03). Pure, 100 % unit coverage.
enum HoleLine {
    private static let metresPerDegree = YardageCalculator.earthRadius * .pi / 180

    /// `c` in yards east and north of `origin`.
    private static func flat(_ c: Coordinate, origin: Coordinate) -> CGPoint {
        let scale = cos(origin.latitude * .pi / 180)
        return CGPoint(x: (c.longitude - origin.longitude) * scale * metresPerDegree / YardageCalculator.metresPerYard,
                       y: (c.latitude - origin.latitude) * metresPerDegree / YardageCalculator.metresPerYard)
    }

    /// The coordinate `p` yards east and north of `origin`.
    private static func coordinate(_ p: CGPoint, origin: Coordinate) -> Coordinate {
        let scale = cos(origin.latitude * .pi / 180)
        return Coordinate(latitude: origin.latitude + p.y * YardageCalculator.metresPerYard / metresPerDegree,
                          longitude: origin.longitude + p.x * YardageCalculator.metresPerYard / (metresPerDegree * scale))
    }

    /// The line's legs in yards from its first point, with each leg's start distance along the line.
    private static func legs(of line: [Coordinate]) -> [(a: CGPoint, b: CGPoint, length: Double, from: Double)] {
        guard let origin = line.first else { return [] }
        let flats = line.map { flat($0, origin: origin) }
        var from = 0.0
        return zip(flats, flats.dropFirst()).map { a, b in
            let length = hypot(b.x - a.x, b.y - a.y)
            defer { from += length }
            return (a, b, length, from)
        }
    }

    /// The line's length in yards.
    static func length(of line: [Coordinate]) -> Double {
        legs(of: line).reduce(0) { $0 + $1.length }
    }

    /// How far along `line`, in yards from its start, the point nearest `point` is. A point past either end counts
    /// as that end.
    static func progress(of point: Coordinate, along line: [Coordinate]) -> Double {
        guard let origin = line.first else { return 0 }
        let p = flat(point, origin: origin)
        var best = (distance: Double.infinity, along: 0.0)
        for leg in legs(of: line) {
            let dx = leg.b.x - leg.a.x, dy = leg.b.y - leg.a.y
            let t = leg.length == 0 ? 0 : min(max(((p.x - leg.a.x) * dx + (p.y - leg.a.y) * dy) / (leg.length * leg.length), 0), 1)
            let distance = hypot(leg.a.x + t * dx - p.x, leg.a.y + t * dy - p.y)
            if distance < best.distance { best = (distance, leg.from + t * leg.length) }
        }
        return best.along
    }

    /// The point `yards` along `line` from its start, held to its ends.
    static func point(along line: [Coordinate], at yards: Double) -> Coordinate {
        guard let origin = line.first, let last = line.last else { return Coordinate(latitude: 0, longitude: 0) }
        for leg in legs(of: line) where yards < leg.from + leg.length && leg.length > 0 {
            let t = max(yards - leg.from, 0) / leg.length
            return coordinate(CGPoint(x: leg.a.x + t * (leg.b.x - leg.a.x), y: leg.a.y + t * (leg.b.y - leg.a.y)), origin: origin)
        }
        return last
    }
}


/// The zoom on the green while the pin is placed (SL-TG-10): tapping the green zooms the map in `scale` times on it
/// and brings it to `focus`, the middle of the playable area, so the whole green is in frame. The green then stays
/// still while a touch places the pin under the finger (its yardage panel goes above it). Lifting the finger
/// zooms back out; the points are kept after, so the zoom out retraces the zoom in. Pure, 100 % unit coverage.
struct GreenZoom: Equatable, Sendable {
    /// How far the map zooms in.
    static let scale: CGFloat = 3

    /// The green's center on screen, unzoomed.
    private(set) var anchor: CGPoint = .zero
    /// Where the green's center sits once zoomed in.
    private(set) var focus: CGPoint = .zero
    /// The pin is being placed.
    private(set) var isOn = false

    /// The scale now: `GreenZoom.scale` while the pin is placed, 1 otherwise.
    var scale: CGFloat { isOn ? Self.scale : 1 }

    /// The green is tapped: zoom in on the green at `green` (on screen), bringing it to `focus`.
    mutating func begin(green: CGPoint, focus: CGPoint) {
        anchor = green
        self.focus = focus
        isOn = true
    }

    /// The finger placing the pin lifted, or its touch was cancelled.
    mutating func end() { isOn = false }

    /// The screen transform at `zoom` (1 … `scale`, animated): scaled around the green, which slides toward
    /// `focus` in step, reaching it fully zoomed in. Identity at 1.
    func transform(at zoom: CGFloat) -> CGAffineTransform {
        let share = (zoom - 1) / (Self.scale - 1)
        return CGAffineTransform(translationX: -anchor.x, y: -anchor.y)
            .concatenating(CGAffineTransform(scaleX: zoom, y: zoom))
            .concatenating(CGAffineTransform(translationX: anchor.x + (focus.x - anchor.x) * share,
                                             y: anchor.y + (focus.y - anchor.y) * share))
    }


    /// The transform the zoom is heading to: fully zoomed in while the pin is placed, identity otherwise. Touches
    /// convert through it, so the pin lands under the finger even while the zoom is still animating.
    var settled: CGAffineTransform { transform(at: scale) }
}

/// Where overlays may sit on screen (SL-TG-04, SL-YD-01). Pure, 100 % unit coverage.
enum ShotLayout {
    /// A target keeps this far from the side edges (SL-TG-04).
    static let sideInset: CGFloat = 24
    /// The panel's center sits this far below the target, plus half its height (SL-YD-01).
    static let panelGap: CGFloat = 30
    /// The panel keeps this far inside the screen edges (SL-YD-01).
    static let panelInset: CGFloat = 12

    /// The playable area: 24 pt in from the sides, below `top` (the Exit button) and above `bottom` (the
    /// leaderboard). The hole card and map buttons are kept clear by `clamp(_:to:avoiding:)`, not by this
    /// rectangle, so the space beside them stays playable (SL-TG-04). Empty bounds fall back to the whole screen width or height.
    static func playable(screen: CGSize, top: CGFloat, bottom: CGFloat) -> CGRect {
        let minY = min(max(top, 0), screen.height), maxY = max(min(bottom, screen.height), minY)
        return CGRect(x: sideInset, y: minY, width: max(screen.width - 2 * sideInset, 0), height: maxY - minY)
    }

    /// A point held inside `rect`: dragging past a limit stops at it (SL-TG-04). A point inside one of `avoiding`
    /// (the hole card, then the map buttons beneath it, top to bottom) goes to that frame's nearer free edge, left
    /// or below, so a marker never sits under them.
    static func clamp(_ point: CGPoint, to rect: CGRect, avoiding: [CGRect] = []) -> CGPoint {
        func inside(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(max(p.x, rect.minX), rect.maxX), y: min(max(p.y, rect.minY), rect.maxY))
        }
        var held = inside(point)
        for frame in avoiding where frame.contains(held) {
            if held.x - frame.minX < frame.maxY - held.y { held.x = frame.minX } else { held.y = frame.maxY }
            held = inside(held)
        }
        return held
    }

    /// The yardage panel's center: 30 pt below the target's center (to the panel's top edge), or `above` it (to the
    /// panel's bottom edge) while the pin is placed over the zoomed green, where a finger covers what's below
    /// (SL-TG-10). Kept 12 pt inside the screen (SL-YD-01).
    static func panelCenter(target: CGPoint, panel: CGSize, screen: CGSize, above: Bool = false) -> CGPoint {
        let inside = CGRect(origin: .zero, size: screen).insetBy(dx: panelInset + panel.width / 2, dy: panelInset + panel.height / 2)
        let offset = panelGap + panel.height / 2
        let wanted = CGPoint(x: target.x, y: above ? target.y - offset : target.y + offset)
        guard !inside.isNull else { return CGPoint(x: screen.width / 2, y: screen.height / 2) }
        return clamp(wanted, to: inside)
    }

    /// Place pin's cancel button (SL-TG-10), `button` pt across: beside the panel centered at `panel` (`size`),
    /// `cancelGap` to its right, or to its left when the right would leave the screen (less `panelInset`).
    static func cancelCenter(panel: CGPoint, size: CGSize, button: CGFloat, screen: CGSize) -> CGPoint {
        let offset = size.width / 2 + cancelGap + button / 2
        let right = panel.x + offset
        return CGPoint(x: right + button / 2 <= screen.width - panelInset ? right : panel.x - offset, y: panel.y)
    }

    /// Between the panel and Place pin's cancel button.
    static let cancelGap: CGFloat = 8
}

/// What the overlays show (SL-DR-06, SL-MO-04, SL-GP-06, SL-TS-06): with the setting off only the pin; at the
/// green, only the player's dot; during a hole transition or over the course overview, nothing.
struct ShotOverlayVisibility: Equatable, Sendable {
    /// The player's dot (HP-CTL-03).
    let showsDot: Bool
    let showsPin: Bool
    let showsRoute: Bool

    /// `showShotLine` is Settings › "Shot line on map"; `isMoving` is a hole transition or the overview;
    /// `isAtGreen` is the player at the green (`ShotRoute.isAtGreen`).
    init(showShotLine: Bool, isMoving: Bool, isAtGreen: Bool = false) {
        showsDot = !isMoving
        showsPin = !isMoving && !isAtGreen
        showsRoute = showShotLine && showsPin
    }
}
