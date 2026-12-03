import Foundation
import MaynardUI
import SwiftData
import Testing
@testable import MaynardGolf

/// Shared scorecard content for every match split and frozen handicap rule (SC-PT/LS-HC/MP, #337).
@MainActor
struct ScorecardMatchModelTests {
    private var course: Course { get throws { try BundleCourseProvider().course(id: "MaynardGC") } }

    private func make(_ context: ModelContext, sides: [Int] = [], team: TeamFormat? = nil,
                      holes: HoleCount = .nine, enabled: Bool = true) throws -> (Round, [Player]) {
        let count = sides.isEmpty ? 2 : sides.count
        let players = (0..<count).map { ModelFixtures.player("P\($0)", in: context) }
        let setup = try RoundSetup(players: players.enumerated().map { i, p in
            .init(id: p.id, tee: .blue, side: sides.isEmpty ? nil : sides[i],
                  handicap: .init(index: [8.4, 6.1, 1.2, 10.3][i], source: .starting, roundsUsed: 0))
        }, course: course, holeCount: holes, format: sides.isEmpty ? .stroke : .match, teamFormat: team, usesHandicaps: enabled)
        return (try Round.start(in: context, setup: setup), players)
    }

    private func model(_ round: Round, _ players: [Player]) throws -> ScorecardModel {
        ScorecardModel(round: RoundSnapshot(round), players: players.map(PlayerSnapshot.init), course: try course)
    }

    private func score(_ round: Round, hole: Int, winner: Int? = nil) throws {
        if round.usesTeamCards {
            for team in round.sortedTeams { try team.setStrokes(winner == nil || team.side == winner ? 4 : 5, forHole: hole) }
        } else {
            for entry in round.sortedEntries { try entry.setStrokes(winner == nil || entry.side == winner ? 4 : 5, forHole: hole) }
        }
    }

    @Test(arguments: [HoleCount.nine, .eighteen])
    func everySplitKeepsRealArraysAndFourDisplayPositions(holes: HoleCount) throws {
        let cases: [([Int], TeamFormat?)] = [([], nil), ([0, 1], nil), ([0, 0, 1], .bestBall), ([0, 0, 1, 1], .bestBall), ([0, 0, 0, 1], .bestBall), ([0, 0, 1, 1], .scramble), ([0, 0, 0, 1], .scramble)]
        for (sides, team) in cases {
            let context = try makeInMemoryContext()
            let (round, players) = try make(context, sides: sides, team: team, holes: holes)
            try score(round, hole: 1)
            let card = try model(round, players)
            #expect(card.columns.count == players.count && card.playerSlots.count == 4)
            #expect(card.scoreColumns.count == (team == .scramble ? 2 : players.count))
            #expect(card.thru == 1 && card.handicap(for: 1) == (holes == .nine ? 1 : 2))
            #expect(card.handicap(for: 99) == nil)
            #expect(card.displayRows.last == .total(.net, par: 0, sums: card.scoreColumns.map(\.netTotals.total)))
            let positions = card.portraitSlots.filter { $0 != .match }
            #expect(positions.map(\.span).reduce(0, +) == 4)
            #expect(card.portraitSlots.contains(.match) == !sides.isEmpty)
            #expect(Set(card.portraitSlots.map(\.id)).count == card.portraitSlots.count)
            #expect(card.scoreColumns.flatMap(\.members).map(\.id).count == players.count)
            for column in card.scoreColumns {
                #expect(card.cell(column: column.id, hole: 1)?.gross == column.scores[0])
                #expect(card.cell(column: column.id, hole: 99) == nil)
            }
            #expect(card.cell(column: UUID(), hole: 1) == nil)
            #expect(card.scoreColumns.allSatisfy { $0.displayID == ($0.isTeam ? "side.\($0.side == 1 ? "b" : "a")" : $0.playerID.uuidString) })
            _ = card.referenceName
            for row in card.displayRows { _ = card.matchText(for: row); _ = card.matchMargin(for: row) }
        }
    }

    @Test func grossTotalsStayGrossAndNetWinsTheHole() throws {
        let context = try makeInMemoryContext()
        let (round, players) = try make(context, sides: [0, 1])
        round.sortedEntries[0].handicapStrokes = 18
        round.sortedEntries[1].handicapStrokes = 0
        try round.sortedEntries[0].setStrokes(5, forHole: 1)
        try round.sortedEntries[1].setStrokes(4, forHole: 1)
        let card = try model(round, players)
        let a = card.scoreColumns[0], b = card.scoreColumns[1]
        #expect(a.totals.total == 5 && a.toPar == 1 && a.netTotals.total == 3)
        #expect(card.cell(column: a.id, hole: 1) == .init(gross: 5, net: 3, strokes: 2, isWinning: true))
        #expect(card.cell(column: b.id, hole: 1)?.isWinning == false)
        #expect(card.cell(column: a.id, hole: 1)?.dots == 2)
        #expect(card.matchText(for: card.displayRows[0]) == "1UP" && card.matchMargin(for: card.displayRows[0]) == 1)
        #expect(card.referenceName == "P0")
    }

    @Test func plusHandicapAndOffDoNotInventScores() throws {
        let context = try makeInMemoryContext()
        let (round, players) = try make(context)
        round.sortedEntries[0].handicapStrokes = -9
        try round.sortedEntries[0].setStrokes(4, forHole: 1)
        let card = try model(round, players)
        let staticCard = ScorecardModel(round: RoundSnapshot(round), players: players.map(PlayerSnapshot.init), course: try course, highlightsCurrentHole: false)
        #expect(staticCard.currentHole == nil)
        let first = card.scoreColumns[0]
        #expect(card.cell(column: first.id, hole: 1)?.net == 5 && card.cell(column: first.id, hole: 1)?.dots == 0)
        #expect(card.cell(column: first.id, hole: 2)?.gross == nil && card.cell(column: first.id, hole: 2)?.net == nil)
        #expect(card.matchText(for: card.displayRows[0]) == nil && card.matchMargin(for: card.displayRows[0]) == nil && card.referenceName.isEmpty)
        let (off, other) = try make(context, enabled: false)
        let grossOnly = try model(off, other)
        #expect(!grossOnly.usesHandicaps && grossOnly.displayRows == grossOnly.rows)
        #expect(grossOnly.scoreColumns.allSatisfy { $0.holeStrokes.allSatisfy { $0 == 0 } })
    }

    @Test(arguments: [HoleCount.nine, .eighteen])
    func matchMarginsAndCloseOut(holes: HoleCount) throws {
        let context = try makeInMemoryContext()
        let (round, players) = try make(context, sides: [0, 1], holes: holes, enabled: false)
        round.referenceSide = nil
        let initial = try model(round, players)
        round.referenceSide = 99
        #expect(initial.matchText(for: .total(.out, par: 0, sums: [])) == "·")
        #expect(initial.matchText(for: .total(.tot, par: 0, sums: [])) == "AS")
        #expect(initial.matchText(for: .total(.in, par: 0, sums: [])) == "·")
        #expect(initial.matchMargin(for: .total(.in, par: 0, sums: [])) == nil)
        #expect(initial.matchText(for: .hole(number: 99, par: 4, scores: [], isCurrent: false)) == nil)
        #expect(initial.matchMargin(for: .hole(number: 99, par: 4, scores: [], isCurrent: false)) == nil)
        let winners = holes == .nine ? [0, 1, 0, 1, 0, 0, 0] : Array(repeating: 0, count: 10)
        for (i, winner) in winners.enumerated() { try score(round, hole: i + 1, winner: winner) }
        let card = try model(round, players)
        #expect(card.matchText(for: .total(.tot, par: 0, sums: [])) == (holes == .nine ? "3&2" : "10&8"))
        #expect(card.matchText(for: card.displayRows.first { $0.id == "hole.\(winners.count + 1)" }!) == "")
        #expect(card.matchText(for: .total(.net, par: 0, sums: [])) == "")
        #expect(card.matchMargin(for: .total(.net, par: 0, sums: [])) == nil)
        #expect(card.matchMargin(for: .total(.tot, par: 0, sums: [])) == (holes == .nine ? 3 : 10))
        if holes == .eighteen {
            #expect(card.matchText(for: .total(.out, par: 0, sums: [])) == "9UP")
            #expect(card.matchText(for: .total(.in, par: 0, sums: [])) == "10UP")
            #expect(card.matchMargin(for: .total(.out, par: 0, sums: [])) == 9)
        }
    }

    @Test(arguments: [HoleCount.nine, .eighteen], [0, 1])
    func lastHoleTotalKeepsReferencePerspective(holes: HoleCount, reference: Int) throws {
        let context = try makeInMemoryContext()
        let (round, players) = try make(context, sides: [0, 1], holes: holes, enabled: false)
        round.referenceSide = reference
        for hole in 1..<holes.rawValue { try score(round, hole: hole) }
        for winner in [0, 1] {
            try score(round, hole: holes.rawValue, winner: winner)
            let card = try model(round, players)
            let total = ScorecardModel.Row.total(.tot, par: 0, sums: [])
            let expected = winner == reference ? "1UP" : "1DN"
            #expect(card.matchText(for: total) == expected)
            #expect(card.matchText(for: .hole(number: holes.rawValue, par: 4, scores: [], isCurrent: false)) == expected)
            #expect(card.matchMargin(for: total) == (winner == reference ? 1 : -1))
            // Winner-labelled result surfaces continue to describe the winner positively.
            #expect(MatchFormatter.result(try #require(card.match).state) == "1UP")
        }
    }

    @Test func halvedAndSurvivingScrambleSide() throws {
        let context = try makeInMemoryContext()
        let (round, players) = try make(context, sides: [0, 0, 0, 1], team: .scramble, enabled: false)
        for hole in 1...9 { try score(round, hole: hole) }
        let tied = try model(round, players)
        #expect(tied.matchText(for: .hole(number: 1, par: 4, scores: [], isCurrent: false)) == "AS")
        #expect(tied.matchText(for: .total(.out, par: 0, sums: [])) == "AS")
        #expect(tied.matchText(for: .total(.tot, par: 0, sums: [])) == "Halfed")
        try ModelDeletion.apply(players[3], in: context, at: TestDates.teeOff)
        let card = try model(round, Array(players.prefix(3)))
        #expect(card.usesTeamCards && card.match == nil && card.thru == 9)
        #expect(card.scoreColumns.count == 1 && card.scoreColumns[0].span == 3 && card.scoreColumns[0].totals.total == 36)
        #expect(card.columns.count == 3 && card.columns.allSatisfy { $0.scores.allSatisfy { $0 == nil } })
        let unknown = try model(round, [])
        #expect(unknown.columns.isEmpty && unknown.scoreColumns.isEmpty)
    }
}
