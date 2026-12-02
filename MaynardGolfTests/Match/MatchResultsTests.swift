import Foundation
import MaynardUI
import SwiftData
import Testing
import UIKit
@testable import MaynardGolf

/// #340–342: authoritative scores, final/live text and consistent result projection across summaries.
@MainActor
struct MatchResultsTests {
    private func values(_ fixture: Fixture) throws -> (AppDependencies, Round, Course, [PlayerSnapshot]) {
        let d = AppDependencies.preview(fixture)
        let round = try #require(d.rounds.allRounds(offset: 0, limit: 1).first)
        return (d, round, try d.course(), round.sortedEntries.compactMap(\.player).map(PlayerSnapshot.init))
    }

    @Test(arguments: [
        (Fixture.matchBestBallFinished, "Match: Mark & Scottie 3&2", "Mark & Scottie won 3&2"),
        (.matchScrambleFinished, "Match: Mark & Scottie 3&2", "Mark & Scottie won 3&2"),
        (.matchHalved, "Match: Halfed", "Match halved"),
        (.matchClosedEarly, "Match: Mark 5&4", "Mark won 5&4"),
        (.matchBestBallAllSquare, "Match: All square thru 3", "All square thru 3"),
        (.matchSingles, "Match: Mark 1UP thru 3", "Mark 1UP thru 3"),
    ])
    func resultsTravelAcrossSurfaces(fixture: Fixture, rowLine: String, liveLine: String) throws {
        let (d, round, course, players) = try values(fixture)
        defer { withExtendedLifetime(d) {} }
        let snapshot = RoundSnapshot(round)
        let summary = RoundSummaryBuilder.summary(of: snapshot, players: players, course: course)
        #expect(summary.matchLine == rowLine)
        #expect(summary.liveMatchLine == liveLine)
        #expect(summary.accessibilityLabel(courseName: course.name).contains(rowLine))
        let complete = RoundCompleteContent.make(round: snapshot, players: players, course: course)
        let detail = RoundDetailContent.make(round: snapshot, players: players, course: course)
        #expect(complete.sides == summary.sides)
        if fixture == .matchBestBallAllSquare {
            #expect(detail.formatLine == "Match · Best ball · AS thru 3")
            #expect(detail.sharedMatchTag == "AS")
        } else {
            #expect(detail.formatLine == summary.formatLine)
            #expect(detail.formatLine?.contains(liveLine) == true)
        }
        #expect(complete.factsLine.hasPrefix("Mixed tees") == (round.sharedTee == nil))
        let model = HomeViewModel(dependencies: d)
        model.refresh()
        if !round.isComplete, case .inProgress(let cards) = model.roundState {
            #expect(cards.first?.liveMatchLine == liveLine)
        }
    }

    /// HOME-RR-04, #376: sides keep membership and order; only best ball is outlined; a live match with no leader
    /// shows one shared "All square" instead of no status.
    @Test(arguments: [
        (Fixture.matchBestBallFinished, true, false), (.matchScrambleFinished, false, false), (.matchHalved, false, false),
        (.matchClosedEarly, false, false), (.matchBestBallAllSquare, true, true), (.strokeNetFinished, false, false),
    ])
    func rowGroupsPreserveSidesAndResults(fixture: Fixture, outlined: Bool, liveLevel: Bool) throws {
        let (d, round, course, players) = try values(fixture)
        defer { withExtendedLifetime(d) {} }
        let summary = RoundSummaryBuilder.summary(of: RoundSnapshot(round), players: players, course: course)
        let groups = summary.rowMatchSides { _, _ in nil }
        if fixture == .strokeNetFinished {
            #expect(groups.isEmpty)
            return
        }
        #expect(groups.map(\.id) == summary.sides.map(\.id))
        #expect(groups.allSatisfy { $0.isOutlined == outlined })
        if liveLevel {
            #expect(summary.sides.allSatisfy { $0.result == nil })
            #expect(groups.map(\.result) == ["All square", "All square"])
        } else {
            #expect(groups.map(\.result) == summary.sides.map(\.result))
        }
        for (group, side) in zip(groups, summary.sides) {
            #expect(group.scores.map(\.id) == (summary.usesTeamCards ? [try #require(side.cardID)] : side.members.map(\.playerID)))
        }
    }

    @Test func strokeNetUsesFrozenStrokesWithoutAWinner() throws {
        let (d, round, course, players) = try values(.strokeNetFinished)
        defer { withExtendedLifetime(d) {} }
        let snapshot = RoundSnapshot(round)
        let summary = RoundSummaryBuilder.summary(of: snapshot, players: players, course: course)
        #expect(summary.players.map(\.gross) == [36, 36])
        #expect(summary.players.map(\.net) == [36, 27])
        #expect(summary.sides.isEmpty && summary.matchLine == nil && summary.liveMatchLine == nil)
        #expect(summary.formatLine == "Stroke · Net · 85 %")
        let complete = RoundCompleteContent.make(round: snapshot, players: players, course: course)
        #expect(complete.rows.map(\.net) == [36, 27] && complete.sides.isEmpty)
        #expect(complete.factsLine.hasPrefix("Mixed tees · 9 holes"))
        let detail = RoundDetailContent.make(round: snapshot, players: players, course: course)
        #expect(detail.players.map(\.net) == [36, 27])
        #expect(detail.teams.isEmpty && detail.sharedMatchTag == nil)
        try round.sortedEntries[1].player?.setHandicapIndex(0)
        #expect(RoundSummaryBuilder.summary(of: RoundSnapshot(round), players: round.sortedEntries.compactMap(\.player).map(PlayerSnapshot.init), course: course).players.map(\.net) == [36, 27])
    }

    @Test(arguments: [Fixture.matchBestBallFinished, .matchScrambleFinished])
    func winningSideAndAuthoritativeGross(fixture: Fixture) throws {
        let (d, round, course, players) = try values(fixture)
        defer { withExtendedLifetime(d) {} }
        let summary = RoundSummaryBuilder.summary(of: RoundSnapshot(round), players: players, course: course)
        #expect(summary.sides.map(\.name) == ["Mark & Scottie", "Tiger & Phil"])
        #expect(summary.sides.map(\.suffix) == ["a", "b"])
        #expect(summary.sides.map(\.isWinner) == [true, false])
        #expect(summary.sides.map(\.result) == ["3&2", nil])
        if fixture == .matchScrambleFinished {
            #expect(summary.players.allSatisfy { $0.gross == 0 })
            #expect(summary.sides.map(\.gross) == [38, 41])
            var avatars: [UUID] = []
            let chips = summary.rowScores { id, _ in avatars.append(id); return nil }
            #expect(chips.map(\.score) == [38, 41])
            #expect(chips.map(\.id) == round.sortedTeams.map(\.id))
            #expect(chips.map(\.name) == ["Mark & Scottie", "Tiger & Phil"])
            #expect(chips.map { $0.avatars.count } == [2, 2])
            #expect(avatars == players.map(\.id))
            #expect(summary.accessibilityLabel(courseName: course.name).contains("Mark & Scottie 38"))
        } else {
            #expect(summary.sides.allSatisfy { $0.gross == nil && $0.net == nil })
            #expect(summary.rowScores { _, _ in nil }.map(\.score) == [38, 38, 41, 41])
        }
        // The reference side cannot change which side won; later scores cannot change the close-out.
        round.referenceSide = 1
        for entry in round.sortedEntries where !round.usesTeamCards {
            try entry.setStrokes(entry.side == 0 ? 12 : 1, forHole: 9)
        }
        #expect(RoundSummaryBuilder.summary(of: RoundSnapshot(round), players: players, course: course).matchLine == "Match: Mark & Scottie 3&2")
    }

    @Test func halfHasNoWinnerOrChecks() throws {
        let (d, round, course, players) = try values(.matchHalved)
        defer { withExtendedLifetime(d) {} }
        let complete = RoundCompleteContent.make(round: RoundSnapshot(round), players: players, course: course)
        #expect(complete.sides.map(\.result) == ["Halfed", "Halfed"])
        #expect(complete.sides.allSatisfy { !$0.isWinner })
    }

    @Test func scrambleProgressAndDeletionKeepTeamScores() throws {
        let (d, round, course, players) = try values(.matchScramble)
        defer { withExtendedLifetime(d) {} }
        let summary = RoundSummaryBuilder.summary(of: RoundSnapshot(round), players: players, course: course)
        #expect(summary.currentHole == 4) // individual entries are intentionally empty
        #expect(summary.sides.map(\.gross) == [12, 15])
        let detail = RoundDetailContent.make(round: RoundSnapshot(round), players: players, course: course)
        #expect(detail.teams.map(\.sharedNet) == [11, 15])
        let (finishedDependencies, finished, finishedCourse, _) = try values(.matchScrambleFinished)
        let doomed = finished.sortedEntries.filter { $0.side == 1 }.compactMap(\.player)
        for player in doomed { try finishedDependencies.players.delete(player) }
        defer { withExtendedLifetime(finishedDependencies) {} }
        let survivors = finished.sortedEntries.compactMap(\.player).map(PlayerSnapshot.init)
        let fallback = RoundSummaryBuilder.summary(of: RoundSnapshot(finished), players: survivors, course: finishedCourse)
        #expect(fallback.usesTeamCards && fallback.sides.map(\.gross) == [38])
        #expect(fallback.matchLine == nil && fallback.liveMatchLine == nil)
        #expect(fallback.formatLine == "Scramble")
        #expect(fallback.sides.allSatisfy { !$0.isWinner && $0.result == nil })
        #expect(fallback.rowScores { _, _ in nil }.map(\.score) == [38])
        let ownerID = try #require(fallback.sides.first?.cardID)
        try finishedDependencies.players.delete(try #require(finished.sortedEntries.first?.player))
        let retained = RoundSummaryBuilder.summary(of: RoundSnapshot(finished),
            players: finished.sortedEntries.compactMap(\.player).map(PlayerSnapshot.init), course: finishedCourse)
        #expect(retained.rowScores { _, _ in nil }.first?.id == ownerID)
        #expect(retained.sides.first?.gross == 38)
    }

    @Test func emptyScrambleAndMissingMembers() throws {
        let (d, original, course, _) = try values(.matchScramble)
        defer { withExtendedLifetime(d) {} }
        let setup = try RoundSetup(players: original.sortedEntries.compactMap { entry in
            entry.player.map { RoundSetup.Player(id: $0.id, tee: .white, side: entry.side) }
        }, course: course, format: .match, teamFormat: .scramble)
        let round = try d.rounds.create(setup: setup, weather: nil)
        let players = round.sortedEntries.compactMap(\.player).map(PlayerSnapshot.init)
        let empty = RoundSummaryBuilder.summary(of: RoundSnapshot(round), players: players, course: course)
        #expect(empty.sides.map(\.gross) == [0, 0] && empty.currentHole == 1)
        #expect(empty.liveMatchLine == "All square thru 0")
        let missing = RoundSummaryBuilder.summary(of: RoundSnapshot(round), players: [], course: course)
        #expect(missing.sides.isEmpty && missing.rowScores { _, _ in nil }.isEmpty)
        var stale = empty
        stale.sides.append(.init(id: 2, members: [], cardID: nil, gross: 0, net: nil, result: nil, isWinner: false))
        stale.sides.append(.init(id: 3, members: empty.players, cardID: nil, gross: nil, net: nil, result: nil, isWinner: false))
        #expect(stale.rowScores { _, _ in nil }.count == 2) // omit sides missing members or an authoritative score
        #expect(stale.accessibilityLabel(courseName: course.name) == empty.accessibilityLabel(courseName: course.name))

    }

    @Test(arguments: [HoleCount.nine, .eighteen])
    func signedNetTotals(count: HoleCount) throws {
        let (d, original, course, _) = try values(.strokeNetFinished)
        defer { withExtendedLifetime(d) {} }
        let players = original.sortedEntries.compactMap(\.player)
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(-9), for: players[0].id)
        overrides.set(.strokes(count.rawValue), for: players[1].id)
        let setup = try RoundSetup(players: players.map { .init(id: $0.id, tee: .white) }, course: course,
                                  holeCount: count, usesHandicaps: true, overrides: overrides)
        let round = try d.rounds.create(setup: setup, weather: nil)
        for hole in 1...count.rawValue {
            for entry in round.sortedEntries { try d.rounds.saveScore(4, hole: hole, for: entry) }
        }
        let people = players.map(PlayerSnapshot.init)
        let complete = RoundCompleteContent.make(round: RoundSnapshot(round), players: people, course: course)
        #expect(complete.rows.map(\.net) == [4 * count.rawValue + 9, 3 * count.rawValue])
        #expect(complete.sides.isEmpty)
    }

    @Test func editedEarlyHoleRecomputesResult() throws {
        let (d, round, course, players) = try values(.matchBestBallFinished)
        defer { withExtendedLifetime(d) {} }
        for hole in 1...9 {
            for entry in round.sortedEntries { try entry.setStrokes(entry.side == 0 ? 5 : 4, forHole: hole) }
        }
        let summary = RoundSummaryBuilder.summary(of: RoundSnapshot(round), players: players, course: course)
        #expect(summary.matchLine == "Match: Tiger & Phil 5&4")
        #expect(summary.sides.map(\.isWinner) == [false, true])
    }
}
