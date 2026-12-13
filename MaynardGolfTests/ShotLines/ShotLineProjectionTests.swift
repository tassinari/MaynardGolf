//
//  ShotLineProjectionTests.swift
//  MaynardGolfTests
//

import CoreGraphics
import CoreLocation
import Foundation
import Testing
@testable import MaynardGolf

/// The bundled course and map manifest, read once per test.
struct ShotLineFixtures {
    let course: Course
    let imagery: CourseImagery

    init() throws {
        course = try BundleCourseProvider().course(id: "MaynardGC")
        let url = try #require(Bundle.main.url(forResource: "CourseImagery", withExtension: "json")) // the host app's bundle
        imagery = try JSONDecoder().decode(CourseImagery.self, from: Data(contentsOf: url))
    }

    func projection(hole: Int, screen: CGSize = CGSize(width: 402, height: 874)) throws -> ShotProjection {
        ShotProjection(master: imagery.master, hole: try #require(imagery.camera(forHole: hole)), holeImage: imagery.holeImage,
                       screenSize: screen)
    }
}

private func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }

/// 14-shot-lines §5 (#105): GPS ↔ screen through the hole camera.
struct ShotProjectionTests {
    private let data: ShotLineFixtures

    init() throws { data = try ShotLineFixtures() }

    /// SL-TS-01: each hole's tee, approach shots and green center land where the camera math says (within
    /// 1 px), and screen → GPS → screen round-trips within 0.5 px.
    @Test func everyHoleProjectsAndRoundTrips() throws {
        let screen = CGSize(width: 402, height: 874)
        for hole in data.course.holes {
            let projection = try data.projection(hole: hole.number, screen: screen)
            let camera = try #require(data.imagery.camera(forHole: hole.number))
            let transform = ScreenCamera(hole: camera, holeImage: data.imagery.holeImage, screenSize: screen).transform(screenSize: screen)
            for coordinate in [hole.teeBoxes.white] + hole.approachShots + [hole.greenCoordinates.center] {
                let expected = CourseOverview.mapPoint(coordinate, master: data.imagery.master).applying(transform)
                let point = projection.point(for: coordinate)
                #expect(distance(point, expected) <= 1, "hole \(hole.number)")
                #expect(distance(projection.point(for: projection.coordinate(for: point)), point) <= 0.5, "hole \(hole.number)")
            }
        }
    }

    /// SL-TG-10: zoomed in on the green, its center moves to the focus, everything else spreads `scale` times from
    /// it, and screen → GPS → screen still round-trips; the identity changes nothing.
    @Test func theGreenZoom() throws {
        let projection = try data.projection(hole: 3)
        let hole = try #require(data.course.holes.first { $0.number == 3 })
        let pin = projection.point(for: hole.greenCoordinates.center), tee = projection.point(for: hole.teeBoxes.white)
        let focus = CGPoint(x: 201, y: 450)
        var zoom = GreenZoom()
        zoom.begin(green: pin, focus: focus)
        let zoomed = projection.zoomed(zoom.settled)
        #expect(distance(zoomed.point(for: hole.greenCoordinates.center), focus) < 0.01)
        let spread = zoomed.point(for: hole.teeBoxes.white), s = GreenZoom.scale
        #expect(distance(spread, CGPoint(x: focus.x + (tee.x - pin.x) * s, y: focus.y + (tee.y - pin.y) * s)) < 0.01)
        let finger = CGPoint(x: focus.x + 30, y: focus.y - 12)
        #expect(distance(zoomed.point(for: zoomed.coordinate(for: finger)), finger) < 0.01)
        #expect(distance(projection.zoomed(.identity).point(for: hole.teeBoxes.white), tee) < 0.01)
    }

    /// The master's corners map back to the bounds' corners.
    @Test func mapPointsBackToCoordinates() {
        let master = data.imagery.master
        let northWest = ShotProjection.coordinate(forMapPoint: .zero, master: master)
        #expect(abs(northWest.latitude - master.boundsSWNE[2]) < 1e-9 && abs(northWest.longitude - master.boundsSWNE[1]) < 1e-9)
        let southEast = ShotProjection.coordinate(forMapPoint: CGPoint(x: master.width, y: master.height), master: master)
        #expect(abs(southEast.latitude - master.boundsSWNE[0]) < 1e-9 && abs(southEast.longitude - master.boundsSWNE[3]) < 1e-9)
    }

    /// SL-TS-03: Blue and Red tees start the line in different places, so their waypoints differ (#422).
    @Test func theRoundsTeeStartsTheLine() throws {
        let hole = data.course.holes[0]
        let projection = try data.projection(hole: 1)
        #expect(distance(projection.point(for: hole.teeBoxes.blue), projection.point(for: hole.teeBoxes.red)) > 5)
        let course = data.imagery.master.boundsSWNE
        let blue = data.yardages(hole: 1, tee: .blue, course: course), red = data.yardages(hole: 1, tee: .red, course: course)
        let (b, r) = (try #require(blue.waypoints.first), try #require(red.waypoints.first))
        #expect(abs(b.toPin - r.toPin) > 5) // red's waypoint is held 100 yards short of the green, blue's isn't
    }

    /// SL-YD-08 (#185): a par 3 has no waypoint; the pin's number is from the tee.
    @Test func parThreeMeasuresToThePin() throws {
        let hole = data.course.holes[2]
        let yards = data.yardages(hole: 3, course: data.imagery.master.boundsSWNE)
        #expect(yards.waypoints.first == nil)
        #expect(yards.pin == YardageCalculator.yards(from: hole.teeBoxes.white, to: hole.greenCoordinates.center) && yards.pin > 100)
    }
}

extension ShotLineFixtures {
    /// The hole's shot line as it starts.
    func shot(hole number: Int, tee: Tee = .white) -> ShotTargets {
        let hole = RoundHoleBuilder.holes(course: course, holeCount: .nine).first { $0.number == number }!
        return ShotTargets(hole: hole, tee: tee)
    }

    /// The hole's yardages as it starts, with no player.
    func yardages(hole number: Int, tee: Tee = .white, course bounds: [Double]) -> ShotYardages {
        let shot = shot(hole: number, tee: tee)
        return YardageCalculator.yardages(route: shot.route(player: nil), course: bounds)
    }
}

/// 14-shot-lines §4 (#105): yardages (100 %).
struct YardageCalculatorTests {
    private let data: ShotLineFixtures

    init() throws { data = try ShotLineFixtures() }

    /// SL-TS-04: known pairs within a yard: 0.001° of latitude, and every hole's tee to pin against
    /// CoreLocation's ellipsoid distance.
    @Test func knownDistances() {
        let a = Coordinate(latitude: 42.443, longitude: -71.449)
        #expect(abs(YardageCalculator.yards(from: a, to: Coordinate(latitude: 42.444, longitude: -71.449)) - 121.6) < 1)
        #expect(YardageCalculator.yards(from: a, to: a) == 0)
        for hole in data.course.holes {
            let tee = hole.teeBoxes.white, pin = hole.greenCoordinates.center
            let metres = CLLocation(latitude: tee.latitude, longitude: tee.longitude).distance(from: CLLocation(latitude: pin.latitude, longitude: pin.longitude))
            #expect(abs(YardageCalculator.yards(from: tee, to: pin) - metres / 0.9144) < 1, "hole \(hole.number)")
        }
    }

    /// SL-YD-03, 08: on the par 5 each waypoint's TO TARGET is its leg (from the tee, then from waypoint 1) and its
    /// TO PIN is from it; the pin's own number is from the layup.
    @Test func parFiveLegs() throws {
        let hole = try #require(data.course.holes.first { $0.par == 5 })
        let shot = data.shot(hole: hole.number)
        let route = shot.route(player: nil)
        try #require(route.waypoints.count == 2)
        let (first, layup) = (route.waypoints[0], route.waypoints[1])
        let (pin, tee) = (hole.greenCoordinates.center, hole.teeBoxes.white)
        let yards = data.yardages(hole: hole.number, course: data.imagery.master.boundsSWNE)
        #expect(yards.waypoints == [
            TargetYardage(toTarget: YardageCalculator.yards(from: tee, to: first), toPin: YardageCalculator.yards(from: first, to: pin)),
            TargetYardage(toTarget: YardageCalculator.yards(from: first, to: layup), toPin: YardageCalculator.yards(from: layup, to: pin)),
        ])
        #expect(yards.pin == YardageCalculator.yards(from: layup, to: pin))
    }

    /// SL-YD-05: a target at the same spot gives the same yards on the smallest and largest screens.
    @Test func screenSizeDoesntChangeTheYards() throws {
        let hole = data.course.holes[0]
        let yards = try [CGSize(width: 375, height: 667), CGSize(width: 440, height: 956)].map { size in
            let projection = try data.projection(hole: 1, screen: size)
            let target = projection.coordinate(for: projection.point(for: hole.approachShots[0]))
            return YardageCalculator.yards(from: hole.teeBoxes.white, to: target)
        }
        #expect(abs(yards[0] - yards[1]) < 0.01)
    }

    /// SL-YD-04: with a position on the course (here off the hole, so the line starts at the tee), the active
    /// waypoint's TO TARGET is from the player; TO PIN doesn't change, and with the pin active TO TARGET is from the
    /// tee; a position off the course, or bad bounds, is ignored.
    @Test func fromThePlayersPosition() throws {
        let hole = try #require(data.course.holes.first { $0.par == 5 })
        let bounds = data.imagery.master.boundsSWNE
        var shot = data.shot(hole: hole.number)
        let player = Coordinate(latitude: (bounds[0] + bounds[2]) / 2, longitude: (bounds[1] + bounds[3]) / 2)
        let route = shot.route(player: player)
        let waypoint = try #require(route.waypoints.first)
        try #require(!route.startsAtPlayer && route.active == .waypoint(0))
        let base = YardageCalculator.yardages(route: route, course: bounds)
        let mine = YardageCalculator.yardages(route: route, player: player, course: bounds)
        #expect(mine.waypoints.first?.toTarget == YardageCalculator.yards(from: player, to: waypoint))
        #expect(mine.waypoints.first?.toPin == base.waypoints.first?.toPin && mine.pin == base.pin)
        #expect(mine.waypoints.last == base.waypoints.last && mine.waypoints.count == 2) // the layup's leg is fixed
        shot.activate(.waypoint(1))
        #expect(YardageCalculator.yardages(route: shot.route(player: player), player: player, course: bounds) == base)
        let away = Coordinate(latitude: 40.7, longitude: -74.0)
        #expect(YardageCalculator.yardages(route: route, player: away, course: bounds) == base)
        shot.activate(.pin)
        #expect(YardageCalculator.yardages(route: shot.route(player: player), player: player, course: bounds) == base)
        #expect(!YardageCalculator.isInside(player, bounds: [1, 2]))
    }

    /// SL-GP-02, 03, SL-YD-08 (#185, #422): walking the hole, TO TARGET is from the player at the line's start; once
    /// the green is in reach the pin's number is from the player.
    @Test func alongTheRoute() throws {
        let bounds = data.imagery.master.boundsSWNE
        let shot = data.shot(hole: 1)
        let fairway = HoleLine.point(along: shot.line, at: 60)
        let route = shot.route(player: fairway)
        let waypoint = try #require(route.waypoints.first)
        let walking = YardageCalculator.yardages(route: route, player: fairway, course: bounds)
        #expect(walking.waypoints.first?.toTarget == YardageCalculator.yards(from: fairway, to: waypoint))
        let inReach = HoleLine.point(along: shot.line, at: HoleLine.length(of: shot.line) - 150)
        let reached = YardageCalculator.yardages(route: shot.route(player: inReach), player: inReach, course: bounds)
        #expect(reached.waypoints.first == nil && reached.pin == YardageCalculator.yards(from: inReach, to: shot.pin))
    }
}
