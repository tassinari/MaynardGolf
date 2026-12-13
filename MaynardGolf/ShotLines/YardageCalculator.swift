//
//  YardageCalculator.swift
//  MaynardGolf
//

import Foundation

/// The yardage panel's numbers for one target (SL-YD-02, 03): how far the target is, and how far from it to the
/// pin. In yards, unrounded; the panel rounds them.
struct TargetYardage: Equatable, Sendable {
    let toTarget: Double
    let toPin: Double
}

/// Every number the shot line can show (SL-YD-03, 07, 08): each waypoint's, in order, and the pin's.
struct ShotYardages: Equatable, Sendable {
    /// Each waypoint's numbers, in the route's order; empty while the line has none (SL-GP-03, 07).
    let waypoints: [TargetYardage]
    /// The pin's panel: from the last waypoint, or without one, from the player (on the course) or the tee
    /// (SL-YD-08).
    let pin: Double
}

/// Real ground distances for the shot lines (14-shot-lines §4, SL-YD-03…05): great-circle yards between GPS
/// points, so they don't depend on screen size or zoom. Pure, 100 % unit coverage (SL-TS-04).
enum YardageCalculator {
    /// Metres in a yard.
    static let metresPerYard = 0.9144
    /// The Earth's mean radius in metres (the haversine's sphere).
    static let earthRadius = 6_371_008.8

    /// Great-circle distance in yards (haversine).
    static func yards(from a: Coordinate, to b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLat = lat2 - lat1, dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(h))) / metresPerYard
    }

    /// The numbers along `route` (SL-YD-03, 04, 08): each waypoint's TO TARGET is its leg, from the line's start or
    /// the waypoint before it, and its TO PIN is from the waypoint. With a player position inside `course` (south,
    /// west, north, east), the first waypoint's TO TARGET is from the player while it's active (SL-YD-04); a position
    /// outside the course is ignored.
    static func yardages(route: ShotRoute, player: Coordinate? = nil, course: [Double]) -> ShotYardages {
        let onCourse = player.flatMap { isInside($0, bounds: course) ? $0 : nil }
        let waypoints = route.waypoints.indices.map { index in
            let target = route.waypoints[index]
            let from = index > 0 ? route.waypoints[index - 1]
                : route.active == .waypoint(0) ? onCourse ?? route.start : route.start
            return TargetYardage(toTarget: yards(from: from, to: target), toPin: yards(from: target, to: route.pin))
        }
        let pinFrom = route.waypoints.last ?? onCourse ?? route.start
        return ShotYardages(waypoints: waypoints, pin: yards(from: pinFrom, to: route.pin))
    }

    /// Whether a coordinate is inside south, west, north, east bounds (the course map's, `boundsSWNE`).
    static func isInside(_ point: Coordinate, bounds: [Double]) -> Bool {
        guard bounds.count == 4 else { return false }
        return (bounds[0]...bounds[2]).contains(point.latitude) && (bounds[1]...bounds[3]).contains(point.longitude)
    }
}
