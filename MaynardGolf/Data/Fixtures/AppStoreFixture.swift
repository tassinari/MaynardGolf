//
//  AppStoreFixture.swift
//  MaynardGolf
//

#if DEBUG
import Foundation
import SwiftData

/// `Fixture.appStore`: the data the App Store screenshots show (#400, #402). Six made-up golfers (no real
/// people's names on the listing), half a year of stroke rounds so Player card, Handicap History and Latest
/// Scores have something to draw, a finished best-ball match for Round detail and the Scorecard, and a
/// best-ball match in progress on hole 4 for Hole play and Enter score. Built around
/// `ModelFixtures.referenceDate`, so screenshots take `-uiTestFixedDate 2026-06-01T15:00:00Z`.
@MainActor
enum AppStoreFixture {
    /// The players, in creation order; the first is the marquee golfer.
    static let players: [(first: String, last: String, color: PlayerColor, index: Double)] = [
        ("Ellen", "Carver", .lake, 9.8), ("Sam", "Ortiz", .sand, 14.2), ("Priya", "Nair", .flag, 6.4),
        ("Dan", "Whitaker", .fairway, 18.5), ("Grace", "Liu", .moss, 11.0), ("Tom", "Brennan", .sand, 22.3),
    ]
    /// How many finished stroke rounds the history has (one every five days, newest first).
    nonisolated static let historyRounds = 36

    /// Strokes over par, by skill: a low, a middle and a high handicap pattern, read round-robin.
    private static let patterns: [[Int]] = [
        [0, 0, 1, 0, -1, 1, 0, 1, 0, 0],
        [1, 0, 1, 2, 0, 1, 1, 0, 2, 1],
        [1, 2, 1, 2, 0, 2, 1, 3, 1, 2],
    ]
    /// Each player's pattern (Priya is the best golfer, Tom the highest handicap).
    private static let skill = [0, 1, 0, 2, 1, 2]

    /// A deterministic score for `player` on `hole` of round `seed`. Ellen's older rounds carry an extra
    /// stroke every third hole, so her Handicap History trends down.
    static func strokes(player: Int, hole: Int, seed: Int, daysAgo: Int) -> Int {
        let pattern = patterns[skill[player]]
        var over = pattern[(seed * 7 + hole * 3 + player * 5) % pattern.count]
        if player == 0, daysAgo > 90, hole % 3 == 0 { over += 1 }
        return min(max(ModelFixtures.pars[(hole - 1) % 9] + over, 1), 12)
    }

    static func populate(_ context: ModelContext) throws {
        typealias F = ModelFixtures
        let course = try BundleCourseProvider().course(id: AppDependencies.courseID)
        let golfers = players.enumerated().map { index, p in
            F.player(p.first, p.last, color: p.color, startingIndex: p.index, in: context,
                     createdAt: F.daysAgo(300 - index), isMarquee: index == 0)
        }
        let kinds: [WeatherKind] = [.sunny, .partlyCloudy, .sunny, .cloudy, .windy, .sunny, .partlyCloudy]

        // Stroke history: Ellen plays most rounds, with one to three others rotating through.
        for index in 0..<historyRounds {
            let days = index * 5 + 4
            let others = (0..<(index % 4)).map { 1 + (index + $0) % (golfers.count - 1) }
            let group = (index % 5 == 4 ? [] : [0]) + others
            let members = group.isEmpty ? [1, 2] : group
            let holeCount: HoleCount = index % 3 == 1 ? .eighteen : .nine
            let setup = try RoundSetup(players: members.map { .init(id: golfers[$0].id, tee: .white) }, course: course,
                                       holeCount: holeCount)
            let startedAt = F.daysAgo(days, hour: index % 2 == 0 ? -6 : -1)
            let round = try Round.start(in: context, setup: setup, startedAt: startedAt,
                                        weather: F.weather(kinds[index % kinds.count], temperatureF: 58 + (index * 7) % 26, at: startedAt))
            for (position, entry) in round.sortedEntries.enumerated() {
                for hole in 1...holeCount.rawValue {
                    try entry.setStrokes(strokes(player: members[position], hole: hole, seed: index, daysAgo: days),
                                         forHole: hole, at: startedAt.addingTimeInterval(Double(hole) * 900))
                }
            }
            round.currentHole = holeCount.rawValue
        }

        // A finished best-ball match: Ellen and Sam against Priya and Dan, with handicaps.
        let finishedAt = F.daysAgo(2, hour: -5)
        let finished = try match([0, 1, 2, 3], golfers: golfers, course: course, startedAt: finishedAt, weather: .sunny, in: context)
        let finalScores = [
            [4, 5, 3, 4, 4, 3, 5, 4, 4], [5, 6, 3, 5, 4, 4, 4, 5, 5],
            [4, 5, 4, 4, 5, 3, 4, 4, 5], [5, 6, 4, 5, 5, 4, 5, 5, 4],
        ]
        try fill(finished, with: finalScores, thru: 9, from: finishedAt)
        finished.currentHole = 9

        // Today's match, three holes in and standing on hole 4: Ellen and Grace against Priya and Sam.
        let todayAt = F.daysAgo(0, hour: -1)
        let today = try match([0, 4, 2, 1], golfers: golfers, course: course, startedAt: todayAt, weather: .sunny, in: context)
        try fill(today, with: [[4, 5, 3], [5, 5, 4], [4, 6, 3], [5, 5, 3]], thru: 3, from: todayAt)
        today.currentHole = 4
        try context.save()
    }

    /// A 9-hole best-ball match with handicaps; `order` is card order, the first two on side 0.
    private static func match(_ order: [Int], golfers: [Player], course: Course, startedAt: Date, weather: WeatherKind,
                              in context: ModelContext) throws -> Round {
        let inputs = order.enumerated().map { position, index in
            RoundSetup.Player(id: golfers[index].id, tee: .white, side: position < 2 ? 0 : 1,
                              handicap: .init(index: players[index].index, source: .starting, roundsUsed: 0))
        }
        let setup = try RoundSetup(players: inputs, course: course, format: .match, teamFormat: .bestBall,
                                   usesHandicaps: true, marqueePlayerID: golfers[0].id)
        return try Round.start(in: context, setup: setup, startedAt: startedAt,
                               weather: ModelFixtures.weather(weather, temperatureF: 72, at: startedAt))
    }

    /// Scores holes 1…`thru` by card position.
    private static func fill(_ round: Round, with scores: [[Int]], thru: Int, from start: Date) throws {
        for entry in round.sortedEntries {
            for hole in 1...thru {
                try entry.setStrokes(scores[entry.cardPosition][hole - 1], forHole: hole,
                                     at: start.addingTimeInterval(Double(hole) * 900))
            }
        }
    }
}
#endif
