import Foundation
import SwiftData
import Testing
@testable import MaynardGolf

/// Side tags and score ownership are frozen-data projections (HP-LB-MP-01…06).
@MainActor
struct MatchLeaderboardTests {
    private func make(in context: ModelContext, count: Int = 2, team: TeamFormat? = nil,
                      referenceB: Bool = false) throws -> Round {
        let players = (0..<count).map { ModelFixtures.player("P\($0)", in: context) }
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        let setup = try RoundSetup(players: players.enumerated().map { i, player in
            .init(id: player.id, tee: .white, side: i < (count + 1) / 2 ? 0 : 1)
        }, course: course, format: .match, teamFormat: team,
           marqueePlayerID: referenceB ? players.last?.id : players.first?.id)
        return try Round.start(in: context, setup: setup)
    }

    private func score(_ round: Round, hole: Int, winner: Int?) throws {
        if round.usesTeamCards {
            for team in round.sortedTeams { try team.setStrokes(winner == nil || team.side == winner ? 4 : 5, forHole: hole) }
        } else {
            for entry in round.sortedEntries { try entry.setStrokes(winner == nil || entry.side == winner ? 4 : 5, forHole: hole) }
        }
    }

    private func board(_ round: Round) throws -> MatchLeaderboard {
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        return try #require(MatchLeaderboard(round: RoundSnapshot(round), holes: RoundHoleBuilder.holes(course: course, holeCount: .nine)))
    }

    @Test(arguments: [false, true])
    func singlesLeaderOnlyAndReferenceSide(referenceB: Bool) throws {
        let context = try makeInMemoryContext()
        let round = try make(in: context, referenceB: referenceB)
        #expect(try board(round).tag(for: 0) == "All square" && board(round).tag(for: 1) == "All square")
        try score(round, hole: 1, winner: 0)
        #expect(try board(round).tag(for: 0) == "1UP" && board(round).tag(for: 1) == nil)
        try score(round, hole: 2, winner: 1)
        #expect(try board(round).tag(for: 0) == "All square")
        try score(round, hole: 3, winner: 1)
        #expect(try board(round).tag(for: 1) == "1UP" && board(round).tag(for: 0) == nil)
    }

    @Test(arguments: [TeamFormat.bestBall, .scramble])
    func teamTagsCloseAndStayClosed(team: TeamFormat) throws {
        let context = try makeInMemoryContext()
        let round = try make(in: context, count: 4, team: team, referenceB: true)
        try score(round, hole: 1, winner: 0)
        #expect(try board(round).tag(for: 0) == "1UP" && board(round).tag(for: 1) == "1DN")
        for (i, winner) in [1, 0, 1, 0, 0, 0].enumerated() { try score(round, hole: i + 2, winner: winner) }
        #expect(try board(round).tag(for: 0) == "3&2" && board(round).tag(for: 1) == nil)
        try score(round, hole: 8, winner: 1)
        try score(round, hole: 9, winner: 1)
        #expect(try board(round).tag(for: 0) == "3&2" && board(round).tag(for: 1) == nil)
    }

    @Test(arguments: [3, 4], [false, true])
    func groupedTeamsHaveOneWinningOrSharedChip(count: Int, referenceB: Bool) throws {
        let context = try makeInMemoryContext()
        let round = try make(in: context, count: count, team: .bestBall, referenceB: referenceB)
        #expect(try board(round).teamTag(for: 99) == nil)
        #expect(try board(round).sharedTeamTag == "All square")
        #expect(try board(round).teamTag(for: 0) == nil && board(round).teamTag(for: 1) == nil)
        try score(round, hole: 1, winner: 1)
        #expect(try board(round).teamTag(for: 1) == "1UP" && board(round).teamTag(for: 0) == nil)
        #expect(try board(round).sharedTeamTag == nil)
        try score(round, hole: 2, winner: 0)
        #expect(try board(round).sharedTeamTag == "All square")
        for hole in 3...7 { try score(round, hole: hole, winner: 0) }
        #expect(try board(round).teamTag(for: 0) == "4&3" && board(round).teamTag(for: 1) == nil)
        #expect(try board(round).sharedTeamTag == nil)
        for hole in 1...8 { try score(round, hole: hole, winner: nil) }
        try score(round, hole: 9, winner: 1)
        #expect(try board(round).teamTag(for: 1) == "1UP" && board(round).teamTag(for: 0) == nil)
        #expect(try board(round).sharedTeamTag == nil)
        try score(round, hole: 9, winner: nil)
        #expect(try board(round).teamTag(for: 0) == nil && board(round).teamTag(for: 1) == nil)
        #expect(try board(round).sharedTeamTag == "Halfed")
    }

    @Test func halvedLastHoleAndStrokeFallback() throws {
        let context = try makeInMemoryContext()
        let round = try make(in: context)
        for hole in 1...8 { try score(round, hole: hole, winner: nil) }
        try score(round, hole: 9, winner: 1)
        #expect(try board(round).tag(for: 1) == "1UP" && board(round).tag(for: 0) == nil)
        try score(round, hole: 9, winner: nil)
        #expect(try board(round).tag(for: 0) == "Halfed" && board(round).tag(for: 1) == "Halfed")
        round.referenceSide = nil
        #expect(try board(round).match.referenceSide == .a)
        round.referenceSide = 99
        #expect(try board(round).match.referenceSide == .a)
        try ModelDeletion.apply(try #require(round.sortedEntries.last?.player), in: context, at: TestDates.teeOff)
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        #expect(MatchLeaderboard(round: RoundSnapshot(round), holes: RoundHoleBuilder.holes(course: course, holeCount: .nine)) == nil)
    }
}
