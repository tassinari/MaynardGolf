//
//  ModelFixtures.swift
//  MaynardGolf
//

#if DEBUG
import Foundation
import SwiftData

/// Builders for test, UI-test and preview data (DM-TS-01). Every value is fixed: no `random`, no real
/// dates, so a data set looks the same in a unit test, a UI test seed and a preview (TS-VS-05).
@MainActor
enum ModelFixtures {
    /// The fixed "now" every data set is built around: 1 June 2026, 15:00 UTC.
    nonisolated static let referenceDate = Date(timeIntervalSince1970: 1_780_326_000)

    /// Pars of holes 1–9 (course-maynard-gc.md §1); holes 10–18 replay them.
    nonisolated static let pars = [4, 5, 3, 4, 4, 3, 4, 4, 4]

    /// Par for every hole of a round.
    nonisolated static func pars(for holeCount: HoleCount) -> [Int] {
        holeCount == .nine ? pars : pars + pars
    }

    /// A deterministic, believable score: par plus 0, 1 or 2 depending on the seed and hole.
    nonisolated static func strokes(seed: Int, hole: Int) -> Int {
        pars[(hole - 1) % 9] + (seed * 7 + hole * 3) % 3
    }

    /// Inserts a player.
    @discardableResult
    static func player(_ first: String, _ last: String = "", color: PlayerColor = .lake, startingIndex: Double? = nil,
                       in context: ModelContext, createdAt: Date = referenceDate, isMarquee: Bool = false) -> Player {
        let player = Player(firstName: first, lastName: last, color: color, createdAt: createdAt)
        player.isMarquee = isMarquee
        try? player.setHandicapIndex(startingIndex)
        context.insert(player)
        return player
    }

    /// Inserts an outside course (DM-OC, #252). Values aren't validated: fixtures pass valid ones.
    @discardableResult
    static func outsideCourse(_ name: String, tee: String = "White", rating: Double = 71.2, slope: Int = 128, in context: ModelContext,
                              createdAt: Date = referenceDate) -> OutsideCourse {
        let course = OutsideCourse(name: name, teeName: tee, courseRating: rating, slope: slope, createdAt: createdAt)
        context.insert(course)
        return course
    }

    /// Inserts a score `player` posted from `course` on the UTC date of `playedOn` (DM-OS, #252), stored the way
    /// the repository stores a day (DM-OS-04), so the day is the same in every time zone a test runs in.
    @discardableResult
    static func outsideScore(_ gross: Int, holeCount: HoleCount = .eighteen, for player: Player, at course: OutsideCourse,
                             playedOn: Date, in context: ModelContext) -> OutsideScore {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let score = OutsideScore(gross: gross, holeCount: holeCount, playedOn: OutsideScoreRules.storedDay(playedOn, calendar: utc),
                                 course: course, createdAt: playedOn)
        context.insert(score)
        score.player = player
        score.course = course
        return score
    }

    /// Legacy fixture shorthand builds the same validated, per-entry setup as production (DM-TS-01).
    static func setup(players: [Player], holeCount: HoleCount, tee: Tee) throws -> RoundSetup {
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        return try RoundSetup(players: players.map { .init(id: $0.id, tee: tee,
                               handicap: .init(index: $0.handicapIndex, source: $0.handicapIndex == nil ? .none : .starting, roundsUsed: 0)) },
                              course: course, holeCount: holeCount)
    }

    @discardableResult
    static func start(in context: ModelContext, players: [Player], holeCount: HoleCount, tee: Tee,
                      startedAt: Date = referenceDate, weather: WeatherSnapshot? = nil) throws -> Round {
        try Round.start(in: context, setup: setup(players: players, holeCount: holeCount, tee: tee),
                        startedAt: startedAt, weather: weather)
    }

    /// Inserts a round and fills each card's first `thru` holes (all holes when nil). Scores come from
    /// `strokes(seed:hole:)` unless `scores` gives them per player (by card position).
    @discardableResult
    static func round(players: [Player], holeCount: HoleCount = .nine, tee: Tee = .white, startedAt: Date = referenceDate,
                      weather: WeatherSnapshot? = nil, thru: Int? = nil, scores: [[Int]]? = nil, seed: Int = 0,
                      in context: ModelContext) throws -> Round {
        let round = try ModelFixtures.start(in: context, players: players, holeCount: holeCount, tee: tee,
                                    startedAt: startedAt, weather: weather)
        let holes = thru ?? holeCount.rawValue
        for entry in round.sortedEntries where holes > 0 {
            for hole in 1...holes {
                let value = scores?[entry.cardPosition][hole - 1] ?? strokes(seed: seed + entry.cardPosition, hole: hole)
                // Finish a few hours after tee off, so durations are realistic.
                try entry.setStrokes(value, forHole: hole, at: startedAt.addingTimeInterval(Double(hole) * 900))
            }
        }
        round.currentHole = min(max(holes + 1, 1), holeCount.rawValue)
        return round
    }

    /// A finished round.
    @discardableResult
    static func completedRound(players: [Player], holeCount: HoleCount = .nine, tee: Tee = .white,
                               startedAt: Date = referenceDate, weather: WeatherSnapshot? = nil, seed: Int = 0,
                               in context: ModelContext) throws -> Round {
        try round(players: players, holeCount: holeCount, tee: tee, startedAt: startedAt, weather: weather,
                  seed: seed, in: context)
    }

    /// A round being played, scored through hole `thru` for every player.
    @discardableResult
    static func inProgressRound(players: [Player], thru: Int, holeCount: HoleCount = .nine, tee: Tee = .white,
                                startedAt: Date = referenceDate, in context: ModelContext) throws -> Round {
        precondition(thru < holeCount.rawValue, "an in-progress round has an unplayed hole")
        return try round(players: players, holeCount: holeCount, tee: tee, startedAt: startedAt, thru: thru, in: context)
    }

    /// Weather for a given kind, captured at tee off.
    nonisolated static func weather(_ kind: WeatherKind, temperatureF: Int = 68, at date: Date = referenceDate) -> WeatherSnapshot {
        WeatherSnapshot(condition: kind, temperatureF: temperatureF, capturedAt: date)
    }

    nonisolated static func daysAgo(_ days: Int, hour: Int = 0) -> Date {
        referenceDate.addingTimeInterval(Double(-days * 86_400 + hour * 3_600))
    }
}

/// The named data sets shared by unit tests, UI-test seeds (`-uiTestSeed <name>`) and previews (DM-TS-01).
/// A new case also needs a `MaynardUITestCase.Seed` case and a row in `HarnessUITests`' expected counts.
enum Fixture: String, CaseIterable, Sendable {
    /// Nothing stored.
    case freshInstall
    /// One player with three finished rounds (the one-player Home layout).
    case onePlayer
    /// Two players with three finished rounds together (the two-player Home layout).
    case twoPlayers
    /// Three players and no rounds.
    case noRound
    /// Three players, two finished rounds and one round in progress.
    case inProgress
    /// Three players, one finished round and two rounds in progress.
    case twoInProgress
    /// Three players, one finished round and a 9-hole round in progress on hole 6 with missed scores (HP-OO,
    /// #192): hole 3 has no score for the third player and hole 4 none for anyone; holes 1, 2 and 5 are complete.
    case outOfOrder
    /// Seven players. Six have 20+ finished rounds each (9 and 18 holes, every tee, every weather kind,
    /// 1–4 players); Nina mostly plays 9 holes. Also a tied round and one older round still in progress
    /// (TS-UI-08).
    case fullHistory
    /// Seven players with Nina featured; otherwise fullHistory.
    case marquee
    /// Two players: first-created Mark is featured, with a compact Scottie row.
    case twoPlayersMarquee
    /// onePlayer plus two outside courses and four outside scores for Mark (three 18-hole, one 9-hole),
    /// played between his Maynard rounds (#252, the Handicap screen's UI tests).
    case outsideScores
    case strokeNet, matchSingles, matchTwoVsOne, matchBestBall, matchScramble, matchScrambleThreeVsOne
    case matchClosedEarly, matchHalved, matchBestBallClosedEarly, matchBestBallAllSquare, matchScrambleTwoVsOne
    case matchBestBallFinishing, matchBestBallFinished, matchScrambleFinished, strokeNetFinished
    /// The App Store screenshots' data (`AppStoreFixture`, #400): six made-up golfers, Ellen featured, half a year
    /// of rounds, a finished best-ball match and one in progress on hole 4.
    case appStore

    /// Inserts the data set into `context` and saves.
    /// #340: a fixed 3 & 2 best-ball close-out, final-hole transition, scramble team scores, and stroke net.
    @MainActor
    private func populateResultFixture(_ context: ModelContext) throws {
        let stroke = self == .strokeNetFinished
        let scramble = self == .matchScrambleFinished
        let names = stroke ? ["Mark", "Scottie"] : ["Mark", "Scottie", "Tiger", "Phil"]
        let players = names.enumerated().map { ModelFixtures.player($0.element, color: PlayerColor.allCases[$0.offset], in: context, isMarquee: $0.offset == 0) }
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        var overrides = PlayingHandicaps.Overrides()
        if stroke { overrides.set(.strokes(9), for: players[1].id) }
        let setup = try RoundSetup(players: players.enumerated().map { index, player in
            .init(id: player.id, tee: index == 0 ? .blue : .white, side: stroke ? nil : (index < 2 ? 0 : 1))
        }, course: course, format: stroke ? .stroke : .match,
           teamFormat: stroke ? nil : (scramble ? .scramble : .bestBall), usesHandicaps: stroke,
           overrides: overrides, marqueePlayerID: players[0].id)
        let round = try Round.start(in: context, setup: setup, startedAt: ModelFixtures.referenceDate)
        let winners: [Int?] = [0, 1, 0, 1, 0, 0, 0, nil, nil]
        for hole in 1...9 {
            let winner = winners[hole - 1]
            if scramble {
                for team in round.sortedTeams {
                    try team.setStrokes(winner == nil || team.side == winner ? 4 : 5, forHole: hole,
                                        at: ModelFixtures.referenceDate.addingTimeInterval(Double(hole * 900)))
                }
            } else {
                for (index, entry) in round.sortedEntries.enumerated() {
                    if self == .matchBestBallFinishing && hole == 9 && index == players.count - 1 { continue }
                    try entry.setStrokes(stroke || winner == nil || entry.side == winner ? 4 : 5, forHole: hole,
                                         at: ModelFixtures.referenceDate.addingTimeInterval(Double(hole * 900)))
                }
            }
        }
        round.currentHole = 9
    }

    @MainActor
    func populate(_ context: ModelContext) throws {
        typealias F = ModelFixtures
        switch self {
        case .matchBestBallFinishing, .matchBestBallFinished, .matchScrambleFinished, .strokeNetFinished:
            try populateResultFixture(context)
        case .strokeNet, .matchSingles, .matchTwoVsOne, .matchBestBall, .matchScramble, .matchScrambleThreeVsOne, .matchClosedEarly, .matchHalved, .matchBestBallClosedEarly, .matchBestBallAllSquare, .matchScrambleTwoVsOne:
            let closed = self == .matchClosedEarly || self == .matchBestBallClosedEarly
            let stroke = self == .strokeNet
            let scramble = self == .matchScramble || self == .matchScrambleThreeVsOne || self == .matchScrambleTwoVsOne
            let count = self == .matchTwoVsOne || self == .matchScrambleTwoVsOne ? 3 : (self == .matchBestBall || self == .matchBestBallClosedEarly || self == .matchBestBallAllSquare || scramble ? 4 : 2)
            let course = try BundleCourseProvider().course(id: "MaynardGC")
            let names = ["Mark", "Scottie", "Phil", "Tiger"], indexes = [8.4, 6.1, 1.2, 10.3]
            let players = (0..<count).map { F.player(names[$0], startingIndex: indexes[$0], in: context, isMarquee: $0 == 0) }
            let inputs = players.enumerated().map { index, player in
                RoundSetup.Player(id: player.id, tee: index == 0 ? .blue : .white,
                                  side: stroke ? nil : (self == .matchScrambleThreeVsOne ? (index < 3 ? 0 : 1) : (index < (count + 1) / 2 ? 0 : 1)),
                                  handicap: .init(index: indexes[index], source: .starting, roundsUsed: 0))
            }
            let setup = try RoundSetup(players: inputs, course: course, format: stroke ? .stroke : .match,
                                       teamFormat: count > 2 ? (scramble ? .scramble : .bestBall) : nil,
                                       usesHandicaps: self != .matchHalved && self != .matchBestBallAllSquare && !closed,
                                       marqueePlayerID: players[0].id)
            let round = try Round.start(in: context, setup: setup, startedAt: F.referenceDate)
            let holes = self == .matchHalved ? 9 : closed ? 5 : 3
            for hole in 1...holes {
                if scramble {
                    for team in round.sortedTeams { try team.setStrokes(team.side == 0 ? 4 : 5, forHole: hole, at: F.referenceDate) }
                } else {
                    for entry in round.sortedEntries {
                        try entry.setStrokes(closed && entry.side == 1 ? 5 : 4, forHole: hole, at: F.referenceDate)
                    }
                }
            }
            round.currentHole = min(holes + 1, 9)
        case .freshInstall:
            break
        case .appStore:
            try AppStoreFixture.populate(context)
        case .marquee:
            try Fixture.fullHistory.populate(context)
            let nina = try context.fetch(FetchDescriptor<Player>()).first { $0.firstName == "Nina" }
            nina?.isMarquee = true
        case .twoPlayersMarquee:
            try Fixture.twoPlayers.populate(context)
            let mark = try context.fetch(FetchDescriptor<Player>()).first { $0.firstName == "Mark" }
            mark?.isMarquee = true
        case .outsideScores:
            try Fixture.onePlayer.populate(context)
            let mark = try context.fetch(FetchDescriptor<Player>()).first { $0.firstName == "Mark" }
            let cedar = F.outsideCourse("Cedar Ridge", rating: 71.2, slope: 128, in: context, createdAt: F.daysAgo(40))
            let heron = F.outsideCourse("Heron Bay", tee: "Blue", rating: 69.8, slope: 121, in: context, createdAt: F.daysAgo(30))
            if let mark {
                F.outsideScore(84, for: mark, at: cedar, playedOn: F.daysAgo(26), in: context)
                F.outsideScore(41, holeCount: .nine, for: mark, at: heron, playedOn: F.daysAgo(19), in: context)
                F.outsideScore(81, for: mark, at: heron, playedOn: F.daysAgo(12), in: context)
                F.outsideScore(79, for: mark, at: cedar, playedOn: F.daysAgo(5), in: context)
            }
        case .onePlayer:
            let mark = F.player("Mark", "Tassinari", color: .lake, in: context)
            for day in 0..<3 {
                try F.completedRound(players: [mark], startedAt: F.daysAgo(day * 7 + 2), weather: F.weather(.sunny), seed: day, in: context)
            }
        case .twoPlayers:
            let mark = F.player("Mark", "Tassinari", color: .lake, in: context)
            let scottie = F.player("Scottie", "Scheffler", color: .sand, startingIndex: -2.1, in: context)
            for day in 0..<3 {
                try F.completedRound(players: [mark, scottie], tee: .blue, startedAt: F.daysAgo(day * 7 + 2),
                                     weather: F.weather(.partlyCloudy), seed: day, in: context)
            }
        case .noRound:
            Self.threePlayers(context)
        case .inProgress:
            let p = Self.threePlayers(context)
            try F.completedRound(players: p, startedAt: F.daysAgo(9), weather: F.weather(.cloudy), in: context)
            try F.completedRound(players: [p[0], p[1]], holeCount: .eighteen, startedAt: F.daysAgo(4), in: context)
            try F.inProgressRound(players: p, thru: 4, startedAt: F.daysAgo(0, hour: -2), in: context)
        case .twoInProgress:
            let p = Self.threePlayers(context)
            try F.completedRound(players: p, startedAt: F.daysAgo(6), weather: F.weather(.windy), in: context)
            try F.inProgressRound(players: [p[0], p[1]], thru: 3, startedAt: F.daysAgo(1), in: context)
            try F.inProgressRound(players: [p[2]], thru: 11, holeCount: .eighteen, tee: .red, startedAt: F.daysAgo(0, hour: -1), in: context)
        case .outOfOrder:
            let p = Self.threePlayers(context)
            try F.completedRound(players: p, startedAt: F.daysAgo(6), weather: F.weather(.sunny), in: context)
            let startedAt = F.daysAgo(0, hour: -2)
            let round = try ModelFixtures.start(in: context, players: p, holeCount: .nine, tee: .white, startedAt: startedAt)
            for entry in round.sortedEntries {
                for hole in [1, 2, 3, 5] where !(hole == 3 && entry.cardPosition == 2) {
                    try entry.setStrokes(F.strokes(seed: entry.cardPosition, hole: hole), forHole: hole,
                                         at: startedAt.addingTimeInterval(Double(hole) * 900))
                }
            }
            round.currentHole = 6
        case .fullHistory:
            let names: [(String, String, PlayerColor, Double?)] = [
                ("Mark", "Tassinari", .lake, nil), ("Scottie", "Scheffler", .sand, -2.1), ("Tiger", "Woods", .flag, nil),
                ("Phil", "Mickelson", .fairway, 12.7), ("Chris", "", .moss, nil), ("José", "María", .lake, 18.9),
            ]
            let players = names.enumerated().map { index, n in
                let player = F.player(n.0, n.1, color: n.2, startingIndex: n.3, in: context, createdAt: F.daysAgo(400 - index))
                player.id = UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 1))!
                return player
            }
            let kinds = WeatherKind.allCases
            let tees = Tee.allCases
            // 60 rounds: each has 1–4 consecutive players rotating through the six, so everyone gets 20+.
            for index in 0..<60 {
                let size = index % 4 + 1
                let group = (0..<size).map { players[(index + $0) % players.count] }
                let holeCount: HoleCount = index % 3 == 0 ? .eighteen : .nine
                let weather = index % 11 == 10 ? nil : F.weather(kinds[index % kinds.count], temperatureF: 50 + index % 35,
                                                                at: F.daysAgo(index * 5 + 1))
                let round = try F.completedRound(players: group, holeCount: holeCount, tee: tees[index % tees.count],
                                     startedAt: F.daysAgo(index * 5 + 1), weather: weather, seed: index, in: context)
                // HOME-AR-09: a stable oldest-row target for the lazy-scrolling UI test (#84).
                if index == 59 { round.id = UUID(uuidString: "00000000-0000-0000-0000-000000000084")! }
            }
            // A player who mostly plays 9 holes (four 9-hole rounds, one 18).
            let nina = F.player("Nina", "Park", color: .moss, in: context, createdAt: F.daysAgo(200))
            nina.id = UUID(uuidString: "00000000-0000-0000-0000-000000000007")!
            for index in 0..<5 {
                try F.completedRound(players: [nina], holeCount: index == 4 ? .eighteen : .nine,
                                     startedAt: F.daysAgo(index * 9 + 3, hour: 2), seed: 100 + index, in: context)
            }
            // A tied round: the same card for Mark and Tiger.
            let tiedScores = Array(repeating: [4, 5, 3, 4, 4, 3, 4, 4, 4], count: 2)
            try F.round(players: [players[0], players[2]], startedAt: F.daysAgo(2, hour: 3), scores: tiedScores, in: context)
            // An older round still in progress.
            try F.inProgressRound(players: [players[1], players[3]], thru: 5, startedAt: F.daysAgo(40), in: context)
        }
        try context.save()
    }

    @MainActor
    @discardableResult
    private static func threePlayers(_ context: ModelContext) -> [Player] {
        [ModelFixtures.player("Mark", "Tassinari", color: .lake, in: context),
         ModelFixtures.player("Scottie", "Scheffler", color: .sand, startingIndex: -2.1, in: context),
         ModelFixtures.player("Tiger", "Woods", color: .flag, in: context)]
    }
}
#endif
