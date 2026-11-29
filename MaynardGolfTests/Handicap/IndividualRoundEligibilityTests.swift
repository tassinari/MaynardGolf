import Foundation
import SwiftData
import Testing
@testable import MaynardGolf

/// Immutable snapshot source for incremental manager assertions (HC-MG-02, #323).
private actor EligibilitySource: HandicapDataSource {
    let players: [PlayerSnapshot]
    var rounds: [RoundSnapshot]
    init(players: [PlayerSnapshot], rounds: [RoundSnapshot]) { self.players = players; self.rounds = rounds }
    func set(_ rounds: [RoundSnapshot]) { self.rounds = rounds }
    func handicapSnapshots() async throws -> (players: [PlayerSnapshot], rounds: [RoundSnapshot]) { (players, rounds) }
    func outsideScoreSnapshots() async throws -> [OutsideScoreSnapshot] { [] }
}

/// MP-FMT-09, HC-CA-02/15, PC-ST/LS/SH and HOME-PC (#323): only individual-ball gross cards feed performance.
@MainActor
struct IndividualRoundEligibilityTests {
    private enum Kind { case stroke, bestBall, scramble }
    private let context: ModelContext
    private let course: Course
    private let players: [Player]
    private let calculator: HandicapCalculator

    init() throws {
        let context = try makeInMemoryContext()
        self.context = context
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        self.course = course
        calculator = HandicapCalculator(course: course)
        players = ["Mark", "Scottie", "Phil", "Tiger"].map { ModelFixtures.player($0, startingIndex: 8.4, in: context) }
    }

    private func round(_ kind: Kind, score: Int, daysAgo: Int, holes: HoleCount = .nine, complete: Bool = true,
                       soloMark: Bool = false, overrides: PlayingHandicaps.Overrides = .init()) throws -> Round {
        let chosen = Array(players.prefix(kind == .bestBall ? 4 : kind == .scramble ? 3 : 2))
        let inputs = chosen.enumerated().map { index, player in
            RoundSetup.Player(id: player.id, tee: index == 0 ? .blue : .red,
                              side: kind == .stroke ? nil : (kind == .scramble && soloMark ? (index == 0 ? 1 : 0) : (index < 2 ? 0 : 1)),
                              handicap: .init(index: player.handicapIndex, source: .starting, roundsUsed: 0))
        }
        let setup = try RoundSetup(players: inputs, course: course, holeCount: holes,
                                  format: kind == .stroke ? .stroke : .match,
                                  teamFormat: kind == .stroke ? nil : kind == .scramble ? .scramble : .bestBall,
                                  usesHandicaps: true, allowancePercent: 0, overrides: overrides)
        let date = ModelFixtures.daysAgo(daysAgo)
        let round = try Round.start(in: context, setup: setup, startedAt: date)
        if complete {
            for hole in 1...holes.rawValue {
                if kind == .scramble {
                    for team in round.sortedTeams { try team.setStrokes(score, forHole: hole, at: date.addingTimeInterval(100)) }
                } else {
                    for entry in round.sortedEntries { try entry.setStrokes(score, forHole: hole, at: date.addingTimeInterval(100)) }
                }
            }
        }
        return round
    }

    @Test func mixedFormatsOnlySupplyIndividualPerformance() throws {
        let a = try round(.stroke, score: 4, daysAgo: 120)
        let b = try round(.bestBall, score: 5, daysAgo: 90)
        let c = try round(.stroke, score: 4, daysAgo: 60)
        let scramble = try round(.scramble, score: 1, daysAgo: 30)
        let snapshots = [a, b, c, scramble].map(RoundSnapshot.init), id = players[0].id
        let eligible = HandicapRound.rounds(for: id, in: snapshots)
        #expect(eligible.map(\.id) == [a.id, b.id, c.id])
        let handicap = calculator.handicap(startingIndex: 8.4, rounds: eligible)
        #expect(handicap.source == .calculated && handicap.roundsUsed == 3)
        #expect(Set(calculator.breakdown(startingIndex: 8.4, rounds: eligible).rows.map(\.id)) == [a.id, b.id, c.id])
        let scores = PlayerCardStats.scores(for: id, in: snapshots)
        #expect(scores.map(\.gross) == [36, 45, 36] && scores.map(\.id) == [c.id, b.id, a.id])
        let stats = PlayerCardStats.stats(scores, holeCount: .nine)
        #expect(stats.average == 39 && stats.best == 36)
        #expect(LatestScores.make(scores, holeCount: .nine)?.points.map(\.id) == [a.id, b.id, c.id])
        let byHole = try #require(ScoresByHole.make(for: id, rounds: snapshots, pars: ModelFixtures.pars))
        #expect(byHole.holes.allSatisfy { $0.average == 4.3 && $0.bins.reduce(0) { $0 + $1.count } == 3 })
        let home = PlayerSummaryBuilder.stats(for: PlayerSnapshot(players[0]), rounds: snapshots)
        #expect(home.average == 39 && home.best == 36 && home.lastRound == 36 && home.lastPlayed == c.startedAt)
        // History visibility is separate from performance eligibility.
        #expect(RoundSummaryBuilder.summary(of: RoundSnapshot(scramble), players: players.map(PlayerSnapshot.init), course: course).id == scramble.id)
        #expect(RoundMonthGrouping.sections(snapshots.map { RoundSummaryBuilder.summary(of: $0, players: players.map(PlayerSnapshot.init), course: course) }).flatMap(\.rounds).count == 4)
    }

    @Test(arguments: [false, true])
    func everyScramblePlayerIncludingTheSoloSideIsExcluded(soloMark: Bool) throws {
        let scramble = try round(.scramble, score: 4, daysAgo: 1, soloMark: soloMark)
        let snapshot = RoundSnapshot(scramble)
        for player in players.prefix(3) {
            #expect(HandicapRound.rounds(for: player.id, in: [snapshot]).isEmpty)
            let scores = PlayerCardStats.scores(for: player.id, in: [snapshot])
            #expect(scores.isEmpty && LatestScores.make(scores, holeCount: .nine) == nil)
            #expect(ScoresByHole.make(for: player.id, rounds: [snapshot], pars: ModelFixtures.pars) == nil)
            let home = PlayerSummaryBuilder.stats(for: PlayerSnapshot(player), rounds: [snapshot])
            #expect(home.average == nil && home.best == nil && home.lastPlayed == nil && home.lastRound == nil)
        }
        // Losing a side changes effective display, not the original round's statistical eligibility.
        let deletedSide = 1
        for entry in scramble.sortedEntries where entry.side == deletedSide {
            try ModelDeletion.apply(try #require(entry.player), in: context, at: TestDates.teeOff)
        }
        let degraded = RoundSnapshot(scramble)
        #expect(degraded.effectiveFormat == .stroke && degraded.usesTeamCards && !degraded.isIndividualScoreEligible)
        #expect(PlayerCardStats.scores(for: players[1].id, in: [degraded]).isEmpty)
    }

    @Test func eachPlayerUsesTheirOwnTeeRatingAndSlope() throws {
        let mixed = try round(.stroke, score: 4, daysAgo: 1, holes: .eighteen)
        let snapshot = RoundSnapshot(mixed)
        let blue = try #require(HandicapRound.rounds(for: players[0].id, in: [snapshot]).first)
        let red = try #require(HandicapRound.rounds(for: players[1].id, in: [snapshot]).first)
        #expect(blue.tee == .blue && red.tee == .red && blue.gross == 72 && red.gross == 72)
        #expect(calculator.differential(blue, indexBefore: nil) == 3.5)
        #expect(calculator.differential(red, indexBefore: nil) == 0.5)
    }

    @Test func duplicateFormatConflictsUseTheCanonicalOldestCopy() throws {
        let original = try round(.scramble, score: 4, daysAgo: 2)
        let conflicting = try round(.stroke, score: 4, daysAgo: 1)
        conflicting.id = original.id
        for rounds in [[original, conflicting], [conflicting, original]] {
            let snapshots = rounds.map(RoundSnapshot.init)
            #expect(HandicapRound.rounds(for: players[0].id, in: snapshots).isEmpty)
            #expect(PlayerCardStats.scores(for: players[0].id, in: snapshots).isEmpty)
            #expect(ScoresByHole.make(for: players[0].id, rounds: snapshots, pars: ModelFixtures.pars) == nil)
        }
    }

    @Test func handicapCapIgnoresFrozenMatchStrokesAndAllowance() throws {
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(54), for: players[0].id)
        let bestBall = try round(.bestBall, score: 12, daysAgo: 1, overrides: overrides)
        let frozen = RoundSnapshot(bestBall)
        #expect(frozen.entries[0].handicapStrokes == 54 && frozen.allowancePercent == 0)
        let gross = try #require(HandicapRound.rounds(for: players[0].id, in: [frozen]).first)
        #expect(calculator.differential(gross, indexBefore: 8.4) == 26.6)
        try players[0].setHandicapIndex(54)
        #expect(RoundSnapshot(bestBall) == frozen)
    }

    @Test func managerIgnoresScrambleCompletionButRecalculatesAnEditedPlayer() async throws {
        let a = try round(.stroke, score: 4, daysAgo: 120)
        let b = try round(.bestBall, score: 5, daysAgo: 90)
        let c = try round(.stroke, score: 4, daysAgo: 60)
        let scramble = try round(.scramble, score: 1, daysAgo: 30, complete: false)
        let source = EligibilitySource(players: players.map(PlayerSnapshot.init), rounds: [a, b, c, scramble].map(RoundSnapshot.init))
        let manager = HandicapManager(source: source, calculator: calculator, clock: FixedClock(now: TestDates.teeOff))
        await manager.refresh()
        #expect(!HandicapManager.affectsHandicaps(ModelChanges(updated: [scramble.sortedTeams[0].persistentModelID])))
        let revision = manager.revision, id = players[0].id
        let handicap = manager.handicap(for: id), details = manager.breakdown(for: id)
        let series = manager.series(for: id, months: 12), history = manager.history(for: id, months: 12)
        for team in scramble.sortedTeams { for hole in 1...9 { try team.setStrokes(1, forHole: hole, at: TestDates.teeOff) } }
        await source.set([a, b, c, scramble].map(RoundSnapshot.init))
        await manager.refresh()
        #expect(manager.lastRecalculated.isEmpty && manager.revision == revision)
        #expect(manager.handicap(for: id) == handicap && manager.breakdown(for: id) == details)
        #expect(manager.series(for: id, months: 12) == series && manager.history(for: id, months: 12) == history)
        try b.sortedEntries[0].setStrokes(6, forHole: 1, at: TestDates.teeOff)
        await source.set([a, b, c, scramble].map(RoundSnapshot.init))
        await manager.refresh()
        #expect(manager.lastRecalculated == [id] && manager.revision == revision + 1)
    }
}
