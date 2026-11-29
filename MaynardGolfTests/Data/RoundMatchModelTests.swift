import Foundation
import SwiftData
import Testing
@testable import MaynardGolf

/// DM-RD/RE/TM/SN and MP-FMT (#319): validated setup, frozen values and side-owned scramble cards.
@MainActor
struct RoundMatchModelTests {
    private let course: Course
    init() throws { course = try BundleCourseProvider().course(id: "MaynardGC") }

    private func inputs(_ sides: [Int?], in context: ModelContext) -> [RoundSetup.Player] {
        sides.enumerated().map { index, side in
            let player = ModelFixtures.player("P\(index)", startingIndex: [8.4, 6.1, 1.2, 10.3][index % 4], in: context)
            return .init(id: player.id, tee: index.isMultiple(of: 2) ? .blue : .red, side: side,
                         handicap: .init(index: player.handicapIndex, source: .starting, roundsUsed: 0))
        }
    }

    /// Every player count, side split and team-format combination, including invalid transient setups.
    @Test func setupValidationTable() throws {
        for count in 0...5 {
            for mask in 0..<(1 << count) {
                for format in RoundFormat.allCases {
                    for team in [TeamFormat?.none, .bestBall, .scramble] {
                        let sides: [Int?] = (0..<count).map { format == .stroke ? nil : (mask & (1 << $0) == 0 ? 0 : 1) }
                        let players = sides.map { RoundSetup.Player(id: UUID(), tee: .blue, side: $0) }
                        let a = sides.filter { $0 == 0 }.count, b = sides.filter { $0 == 1 }.count
                        let valid = (1...4).contains(count) && (format == .stroke ? team == nil :
                            (1...3).contains(a) && (1...3).contains(b) && ((count > 2) == (team != nil)))
                        if valid {
                            let setup = try RoundSetup(players: players, course: course, format: format, teamFormat: team)
                            #expect(setup.entries.count == count)
                            #expect(setup.teams.count == (team == .scramble ? 2 : 0))
                        } else {
                            #expect(throws: RoundError.self) { try RoundSetup(players: players, course: course, format: format, teamFormat: team) }
                        }
                    }
                }
            }
        }
    }

    @Test func setupRejectsDuplicatesSidesAllowanceAndUnknownTee() throws {
        let context = try makeInMemoryContext()
        let p = inputs([nil], in: context)
        #expect(throws: RoundError.duplicatePlayer) { try RoundSetup(players: p + p, course: course) }
        #expect(throws: RoundError.allowance) { try RoundSetup(players: p, course: course, allowancePercent: 101) }
        #expect(throws: RoundError.sides) { try RoundSetup(players: inputs([0], in: context), course: course) }
        #expect(throws: RoundError.sides) { try RoundSetup(players: inputs([2, 1], in: context), course: course, format: .match) }
        let missing = Course(id: "empty", name: "Empty", coordinate: course.coordinate, tees: [], holes: course.holes, localRules: [])
        #expect(throws: RoundError.missingTee(.blue)) { try RoundSetup(players: p, course: missing) }
        let gone = try RoundSetup(players: [.init(id: UUID(), tee: .blue)], course: course)
        #expect(throws: RoundError.self) { try Round.start(in: context, setup: gone) }
        #expect(try context.fetchCount(FetchDescriptor<Round>()) == 0)
    }

    @Test(arguments: [TeamFormat.bestBall, .scramble])
    func setupFreezesHandicapsAndReferenceSide(team: TeamFormat) throws {
        let context = try makeInMemoryContext()
        let p = inputs([0, 0, 1], in: context)
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(10), for: p[0].id)
        overrides.set(.index(-2.1), for: p[1].id)
        let setup = try RoundSetup(players: p, course: course, format: .match, teamFormat: team,
                                  usesHandicaps: true, allowancePercent: 100, overrides: overrides, marqueePlayerID: p[2].id)
        let round = try Round.start(in: context, setup: setup, startedAt: TestDates.teeOff)
        try context.save()
        let snapshot = RoundSnapshot(round)
        #expect(snapshot.format == .match && snapshot.effectiveFormat == .match && snapshot.teamFormat == team)
        #expect(snapshot.usesHandicaps && snapshot.allowancePercent == 100 && snapshot.referenceSide == 1)
        #expect(snapshot.isScramble == (team == .scramble))
        #expect(snapshot.usesTeamCards == (team == .scramble))
        #expect(snapshot.scoreRows.map(\.handicapStrokes) == (team == .scramble ? snapshot.teams.map(\.handicapStrokes) : snapshot.entries.map(\.handicapStrokes)))
        #expect(snapshot.scoreRows.flatMap(\.playerIDs).count == p.count)
        #expect(snapshot.entries.map(\.tee) == [.blue, .red, .blue])
        #expect(snapshot.sharedTee == nil && snapshot.teeName == "Mixed tees")
        #expect(snapshot.entries[0].strokesOverridden && snapshot.entries[1].indexOverridden)
        #expect(snapshot.entries[1].handicapIndexUsed == -2.1 && snapshot.entries[1].handicapSource == .starting)
        #expect(snapshot.entries.map(\.handicapStrokes) == setup.entries.map(\.handicapStrokes))
        #expect(snapshot.teams.map(\.handicapStrokes) == setup.teams.map(\.handicapStrokes))
        try round.sortedEntries[0].player?.setHandicapIndex(54)
        #expect(RoundSnapshot(round) == snapshot)
        try round.validateInvariants()
    }

    @Test(arguments: [HoleCount.nine, .eighteen])
    func scrambleCompletionAndScoreBounds(holes: HoleCount) throws {
        let context = try makeInMemoryContext()
        let setup = try RoundSetup(players: inputs([0, 0, 0, 1], in: context), course: course,
                                  holeCount: holes, format: .match, teamFormat: .scramble)
        let round = try Round.start(in: context, setup: setup, startedAt: TestDates.teeOff)
        let a = round.sortedTeams[0], b = round.sortedTeams[1]
        #expect(a.strokes(forHole: 0) == nil && !a.isComplete)
        #expect(round.sortedEntries.allSatisfy { $0.strokes.allSatisfy { $0 == nil } })
        #expect(throws: ScoreError.teamScoreRequired) { try round.sortedEntries[0].setStrokes(4, forHole: 1) }
        #expect(throws: ScoreError.strokesOutOfRange(0)) { try a.setStrokes(0, forHole: 1) }
        #expect(throws: ScoreError.holeOutOfRange(0)) { try a.setStrokes(4, forHole: 0) }
        #expect(throws: ScoreError.holeOutOfRange(holes.rawValue + 1)) { try a.setStrokes(4, forHole: holes.rawValue + 1) }
        for hole in 1...holes.rawValue { try a.setStrokes(4, forHole: hole, at: TestDates.minutes(1)) }
        #expect(round.thru == 0 && !round.isComplete)
        for hole in 1...holes.rawValue { try b.setStrokes(5, forHole: hole, at: TestDates.minutes(2)) }
        #expect(round.thru == holes.rawValue && round.finishedAt == TestDates.minutes(2))
        try a.setStrokes(6, forHole: 1, at: TestDates.minutes(3))
        #expect(round.finishedAt == TestDates.minutes(2))
        try round.validateInvariants()
        round.teams = [a]
        #expect(throws: RoundError.teams) { try round.validateInvariants() }
        round.teams = [a, b]
        a.side = 3
        #expect(throws: RoundError.teams) { try round.validateInvariants() }
    }

    @Test func teamsAreDeletedExplicitlyAndScoresSaveThroughRepository() throws {
        let context = try makeInMemoryContext()
        let tracker = ModelChangeTracker(context: context)
        let repo = SwiftDataRoundRepository(context: context, tracker: tracker, clock: FixedClock(now: TestDates.teeOff))
        let setup = try RoundSetup(players: inputs([0, 0, 1], in: context), course: course, format: .match, teamFormat: .scramble)
        let round = try repo.create(setup: setup, weather: nil)
        try repo.saveScore(4, hole: 1, for: round.sortedTeams[0])
        #expect(round.sortedTeams[0].strokes(forHole: 1) == 4)
        try repo.delete(round)
        #expect(throws: RoundError.inTrash) { try repo.saveScore(5, hole: 2, for: round.sortedTeams[0]) }
        try repo.permanentlyDelete(id: round.id)
        #expect(try context.fetchCount(FetchDescriptor<RoundTeam>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<RoundEntry>()) == 0)
    }

    @Test(arguments: [
        ([0, 0, 1, 1], TeamFormat?.some(.bestBall), 0), ([0, 1], nil, 0),
        ([0, 0, 0, 1], .scramble, 3), ([1, 0, 0, 0], .scramble, 0),
    ])
    func deletingAPlayerFallsBackOnlyWhenASideBecomesEmpty(sides: [Int], teamFormat: TeamFormat?, deletedPosition: Int) throws {
        let context = try makeInMemoryContext()
        let setup = try RoundSetup(players: inputs(sides.map(Optional.some), in: context), course: course,
                                  format: .match, teamFormat: teamFormat)
        let round = try Round.start(in: context, setup: setup, startedAt: TestDates.teeOff)
        if round.usesTeamCards {
            for team in round.sortedTeams { for hole in 1...9 { try team.setStrokes(4 + team.side, forHole: hole, at: TestDates.minutes(100)) } }
        } else {
            for entry in round.sortedEntries { for hole in 1...9 { try entry.setStrokes(4, forHole: hole, at: TestDates.minutes(100)) } }
        }
        let storedTeams = round.sortedTeams.map(TeamSnapshot.init), finishedAt = round.finishedAt
        let player = try #require(round.sortedEntries[deletedPosition].player)
        try ModelDeletion.apply(player, in: context, at: TestDates.teeOff)
        try context.save()
        let snapshot = RoundSnapshot(round)
        #expect(snapshot.effectiveFormat == (teamFormat == .bestBall ? .match : .stroke))
        #expect(round.format == .match && round.sortedEntries.count == sides.count - 1)
        #expect(round.thru == 9)
        try round.validateInvariants()
        round.completeIfFinished(at: TestDates.minutes(200))
        #expect(round.finishedAt == finishedAt)
        if teamFormat == .scramble {
            #expect(round.usesTeamCards && snapshot.usesTeamCards && !round.isScramble && !snapshot.isScramble)
            #expect(round.sortedTeams.map(TeamSnapshot.init) == storedTeams)
            let survivingSide = try #require(round.sortedEntries.first?.side)
            let team = try #require(round.sortedTeams.first { $0.side == survivingSide })
            #expect(snapshot.scoreRows.count == 1)
            let row = try #require(snapshot.scoreRows.first)
            #expect(row.id == team.id && row.side == survivingSide && row.strokes == team.strokes)
            #expect(row.playerIDs == round.sortedEntries.compactMap { $0.player?.id })
            for entry in round.sortedEntries {
                #expect(throws: ScoreError.teamScoreRequired) { try entry.setStrokes(6, forHole: 1) }
                #expect(entry.strokes.allSatisfy { $0 == nil })
            }
            let teams = round.sortedTeams
            round.teams = [team]
            #expect(throws: RoundError.teams) { try round.validateInvariants() }
            round.teams = teams
            // A corrupt/imported individual score is still rejected by storage invariants after fallback.
            let rogue = RoundEntry(cardPosition: 0, holeCount: .nine)
            try rogue.setStrokes(4, forHole: 1)
            context.insert(rogue)
            rogue.player = round.sortedEntries[0].player
            rogue.round = round
            #expect(throws: RoundError.individualScoreInScramble) { try round.validateInvariants() }
        } else {
            #expect(!round.usesTeamCards && !snapshot.usesTeamCards)
            #expect(snapshot.scoreRows.map(\.id) == snapshot.entries.map(\.id))
        }
    }

    @Test func survivingTeamRowsDetermineProgressAndCompletion() throws {
        let context = try makeInMemoryContext()
        let setup = try RoundSetup(players: inputs([0, 0, 0, 1], in: context), course: course, format: .match, teamFormat: .scramble)
        let round = try Round.start(in: context, setup: setup, startedAt: TestDates.teeOff)
        for hole in 1...9 { try round.sortedTeams[0].setStrokes(4, forHole: hole, at: TestDates.minutes(100)) }
        try round.sortedTeams[1].setStrokes(5, forHole: 1, at: TestDates.minutes(100))
        #expect(round.thru == 1 && !round.isComplete)
        // In-progress player deletion is allowed only in Trash; stored empty-side scores remain intact.
        round.deletedAt = TestDates.minutes(110)
        try ModelDeletion.apply(try #require(round.sortedEntries.last?.player), in: context, at: TestDates.minutes(120))
        #expect(round.thru == 9 && round.sortedTeams[1].strokes[1] == nil)
        round.completeIfFinished(at: TestDates.minutes(130))
        #expect(round.finishedAt == TestDates.minutes(130))
        try round.validateInvariants()
    }

    @Test func mixedTeesAreDerivedInEverySharedHeader() throws {
        let context = try makeInMemoryContext()
        let setup = try RoundSetup(players: inputs([nil, nil], in: context), course: course)
        let round = try Round.start(in: context, setup: setup)
        round.sortedEntries[0].handicapSourceRaw = "future"
        let snapshot = RoundSnapshot(round)
        #expect(snapshot.entries[0].handicapSource == .none && !snapshot.isScramble)
        let players = round.sortedEntries.compactMap(\.player).map(PlayerSnapshot.init)
        let detail = RoundDetailContent.make(round: snapshot, players: players, course: course)
        #expect(detail.teeLine == "Mixed tees · Par 35")
        let pdf = RoundPDFModelBuilder.build(round: snapshot, players: players, course: course)
        #expect(pdf.header.teeLine.contains("MIXED TEES") && !pdf.header.teeLine.contains("yds"))
        #expect(pdf.rows.first { $0.id == "yards" }?.cells.allSatisfy { $0 == .empty } == true)
        let orphan = RoundSnapshot(Round())
        #expect(RoundDetailContent.make(round: orphan, players: [], course: course).teeLine == "Mixed tees · Par 35")
        #expect(RoundPDFModelBuilder.build(round: orphan, players: [], course: course).header.teeLine.contains("MIXED TEES"))
    }
}
