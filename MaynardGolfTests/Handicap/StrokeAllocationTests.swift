//
//  StrokeAllocationTests.swift
//  MaynardGolfTests
//

import MaynardUI
import Testing
@testable import MaynardGolf

/// MP-ST-01…06 (#321): exact rank distributions, real front/back ranks, net cards with gaps and net names.
struct StrokeAllocationTests {
    private let course: Course

    init() throws { course = try BundleCourseProvider().course(id: "MaynardGC") }

    /// A simple par-4 card with handicap ranks in numerical order; course-rank tests below use the real holes.
    private func rankedHoles(_ count: HoleCount, source: Hole? = nil) -> [RoundHole] {
        (1...count.rawValue).map { RoundHole(number: $0, source: source ?? course.holes[0], handicap: $0) }
    }

    /// Expected allocations are written by rank, independently of the quotient/remainder implementation.
    private static let distributions: [(Int, [Int], [Int])] = [
        (0, [Int](repeating: 0, count: 18), [Int](repeating: 0, count: 9)),
        (1, [1] + Array(repeating: 0, count: 17), [1] + Array(repeating: 0, count: 8)),
        (9, Array(repeating: 1, count: 9) + Array(repeating: 0, count: 9), Array(repeating: 1, count: 9)),
        (17, Array(repeating: 1, count: 17) + [0], Array(repeating: 2, count: 8) + [1]),
        (18, Array(repeating: 1, count: 18), Array(repeating: 2, count: 9)),
        (19, [2] + Array(repeating: 1, count: 17), [3] + Array(repeating: 2, count: 8)),
        (20, [2, 2] + Array(repeating: 1, count: 16), [3, 3] + Array(repeating: 2, count: 7)),
        (36, Array(repeating: 2, count: 18), Array(repeating: 4, count: 9)),
        (-1, Array(repeating: 0, count: 17) + [-1], Array(repeating: 0, count: 8) + [-1]),
        (-2, Array(repeating: 0, count: 16) + [-1, -1], Array(repeating: 0, count: 7) + [-1, -1]),
        (-3, Array(repeating: 0, count: 15) + [-1, -1, -1], Array(repeating: 0, count: 6) + [-1, -1, -1]),
        (-19, Array(repeating: -1, count: 17) + [-2], Array(repeating: -2, count: 8) + [-3]),
    ]

    @Test(arguments: distributions)
    func rankDistributions(strokes: Int, eighteen: [Int], nine: [Int]) {
        for (count, expected) in [(HoleCount.eighteen, eighteen), (.nine, nine)] {
            let allocation = StrokeAllocation(grossScores: [], holes: rankedHoles(count), handicapStrokes: strokes)
            #expect(allocation.strokes == expected)
            #expect(allocation.strokes.reduce(0, +) == strokes)
            #expect(allocation.netScores == Array<Int?>(repeating: nil, count: count.rawValue))
        }
    }

    /// MP-ST-01: rank 1 is physical hole 10 over eighteen, but physical hole 1 over nine.
    @Test func theCourseRanksFollowTheRoundLength() {
        let eighteen = RoundHoleBuilder.holes(course: course, holeCount: .eighteen)
        let nine = RoundHoleBuilder.holes(course: course, holeCount: .nine)
        let long = StrokeAllocation(grossScores: [], holes: eighteen, handicapStrokes: 1)
        let short = StrokeAllocation(grossScores: [], holes: nine, handicapStrokes: 1)
        #expect(zip(eighteen, long.strokes).filter { $0.1 == 1 }.map { $0.0.number } == [10])
        #expect(zip(nine, short.strokes).filter { $0.1 == 1 }.map { $0.0.number } == [1])
        let twenty = StrokeAllocation(grossScores: [], holes: eighteen, handicapStrokes: 20)
        #expect(zip(eighteen, twenty.strokes).filter { $0.1 == 2 }.map { $0.0.number } == [1, 10])
        let plusLong = StrokeAllocation(grossScores: [], holes: eighteen, handicapStrokes: -2)
        let plusShort = StrokeAllocation(grossScores: [], holes: nine, handicapStrokes: -2)
        #expect(zip(eighteen, plusLong.strokes).filter { $0.1 == -1 }.map { $0.0.number } == [6, 15])
        #expect(zip(nine, plusShort.strokes).filter { $0.1 == -1 }.map { $0.0.number } == [6, 9])
    }

    /// Nil is the future entry/team snapshot's handicaps-off value; it preserves gross values and score gaps.
    @Test(arguments: [HoleCount.nine, .eighteen])
    func handicapsOffKeepGrossScores(count: HoleCount) {
        let holes = rankedHoles(count)
        let scores: [Int?] = [5, nil, 4] + Array(repeating: nil, count: count.rawValue - 3)
        let allocation = StrokeAllocation(grossScores: scores, holes: holes, handicapStrokes: nil)
        #expect(allocation.strokes == Array(repeating: 0, count: count.rawValue))
        #expect(allocation.netScores == scores)
        #expect(allocation.totals.total == 9 && allocation.netToPar == 1)
        #expect(!allocation.isComplete)
    }

    /// MP-ST-04: gaps stay nil; unplayed-hole par never enters net-to-par or partial totals.
    @Test func partialTotalsKeepTheirGaps() {
        let allocation = StrokeAllocation(grossScores: [5, nil, 4], holes: rankedHoles(.nine), handicapStrokes: 1)
        #expect(allocation.netScores == [4, nil, 4, nil, nil, nil, nil, nil, nil])
        #expect(allocation.totals == .init(out: nil, in: nil, total: 8))
        #expect(allocation.netToPar == 0 && !allocation.isComplete)
        #expect(allocation.netScoreName(forHole: 1) == .par)
        #expect(allocation.netScoreName(forHole: 2) == nil)
        #expect(allocation.netScoreName(forHole: 0) == nil)
        #expect(allocation.netScoreName(forHole: 10) == nil)
    }

    @Test func emptyCardsHaveNoTotalsOrNames() {
        let allocation = StrokeAllocation(grossScores: [], holes: rankedHoles(.eighteen), handicapStrokes: 36)
        #expect(allocation.netToPar == nil && !allocation.isComplete)
        #expect(allocation.totals == .init(out: nil, in: nil, total: nil))
        #expect(allocation.netScoreName(forHole: 1) == nil)
        let noHoles = StrokeAllocation(grossScores: [4], holes: [], handicapStrokes: 1)
        #expect(noHoles.strokes.isEmpty && noHoles.netScores.isEmpty)
        #expect(noHoles.netToPar == nil && !noHoles.isComplete)
        #expect(noHoles.totals == .init(out: nil, in: nil, total: nil))
    }

    /// MP-ST-04/05: one side or player's complete net card uses the same segment sums as gross cards.
    @Test func completeCardsHaveNetTotalsAndToPar() {
        let holes = RoundHoleBuilder.holes(course: course, holeCount: .eighteen)
        let scores = holes.map { Optional($0.par) }
        let allocation = StrokeAllocation(grossScores: scores, holes: holes, handicapStrokes: 20)
        #expect(allocation.totals == .init(out: 25, in: 25, total: 50))
        #expect(allocation.netToPar == -20 && allocation.isComplete)
        let plus = StrokeAllocation(grossScores: scores, holes: holes, handicapStrokes: -2)
        #expect(plus.totals == .init(out: 36, in: 36, total: 72))
        #expect(plus.netToPar == 2 && plus.isComplete)
    }

    /// Array order and the round hole's number are distinct; a back-nine slice still names physical hole 10.
    @Test func namesUseRoundHoleNumbersAndExtraScoresAreIgnored() {
        let holes = Array(RoundHoleBuilder.holes(course: course, holeCount: .eighteen).suffix(9))
        let allocation = StrokeAllocation(grossScores: Array(repeating: 4, count: 10), holes: holes, handicapStrokes: nil)
        #expect(allocation.netScores.count == 9)
        #expect(allocation.totals.total == 36)
        #expect(allocation.netScoreName(forHole: 1) == nil)
        #expect(allocation.netScoreName(forHole: 10) == .par)
    }

    /// Invalid helper inputs don't divide by zero or apply a stroke to a nonexistent hole.
    @Test(arguments: [(0, 18), (19, 18), (1, 0), (1, -1)])
    func invalidRanksReceiveNothing(rank: Int, holes: Int) {
        #expect(StrokeAllocation.strokes(onHoleRanked: rank, handicapStrokes: 20, holes: holes) == 0)
    }

    /// Handicap adjustment and round net scoring must distribute the same signed value identically.
    @Test(arguments: [HoleCount.nine, .eighteen])
    func handicapCalculatorUsesTheSharedDistribution(count: HoleCount) {
        for strokes in [-19, -3, -1, 0, 1, 19, 36, 64] {
            let actual = (1...count.rawValue).map {
                HandicapCalculator.strokes(onHoleRanked: $0, courseHandicap: strokes, holes: count.rawValue)
            }
            let allocation = StrokeAllocation(grossScores: [], holes: rankedHoles(count), handicapStrokes: strokes)
            #expect(actual == allocation.strokes)
        }
    }

    /// MP-ST-06's example: two strokes on a par five, gross seven, is NET PAR.
    @Test func twoStrokesOnAParFiveGiveNetPar() {
        let holes = rankedHoles(.nine, source: course.holes[1])
        #expect(holes[0].par == 5)
        let allocation = StrokeAllocation(grossScores: [7], holes: holes, handicapStrokes: 10)
        #expect(allocation.strokes[0] == 2 && allocation.netScores[0] == 5)
        #expect(allocation.netToPar == 0)
        #expect(allocation.netScoreName(forHole: 1) == .par)
        #expect(allocation.netScoreName(forHole: 1)?.title == "Par")
    }

    /// Reuse the formatter's score names, without treating a virtual net 1 as a physical hole in one.
    @Test(arguments: [
        (-1, ScoreFormatter.ScoreName.under), (1, .albatross), (2, .eagle), (3, .birdie), (4, .par),
        (5, .bogey), (6, .double), (7, .triple), (8, .over),
    ])
    func netNamesAreRelativeToPar(net: Int, name: ScoreFormatter.ScoreName) {
        let allocation = StrokeAllocation(grossScores: [net + 2], holes: rankedHoles(.nine), handicapStrokes: 10)
        #expect(allocation.netScoreName(forHole: 1) == name)
        #expect(ScoreFormatter.scoreName(score: 1, par: 4) == .ace) // gross exception stays intact
    }
}
