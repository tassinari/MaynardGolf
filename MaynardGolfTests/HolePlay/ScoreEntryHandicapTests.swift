import Foundation
import MaynardUI
import Testing
@testable import MaynardGolf

/// Signed allocations and every shared net name, independently of the gross stepper (HP-ES-HC).
struct ScoreEntryHandicapTests {
    private func holes() throws -> [RoundHole] {
        RoundHoleBuilder.holes(course: try BundleCourseProvider().course(id: "MaynardGC"), holeCount: .nine)
    }

    @Test(arguments: [nil, 0] as [Int?])
    func offOrNoStrokesHaveNoNetPresentation(strokes: Int?) throws {
        #expect(ScoreEntryHandicap(gross: 4, hole: 1, holes: try holes(), handicapStrokes: strokes) == nil)
    }

    @Test func positiveAndGivenBackHoles() throws {
        let holes = try holes()
        let parFive = try #require(holes.first { $0.par == 5 })
        let value = try #require(ScoreEntryHandicap(gross: 7, hole: parFive.number, holes: holes, handicapStrokes: 18))
        #expect(value.dotCount == 2 && value.netScore == 5 && value.netLabel == "NET PAR")
        #expect(value.dotLabel == "2 handicap strokes on this hole")
        #expect(value.grossScoreHint == "Enter gross score, net is calculated.")
        let one = try #require(ScoreEntryHandicap(gross: parFive.par, hole: parFive.number, holes: holes, handicapStrokes: 9))
        #expect(one.dotCount == 1 && one.dotLabel == "1 handicap stroke on this hole")
        #expect(one.grossScoreHint != nil)
        let easy = try #require(holes.first { $0.handicap == 9 })
        let plus = try #require(ScoreEntryHandicap(gross: easy.par, hole: easy.number, holes: holes, handicapStrokes: -1))
        #expect(plus.grossScoreHint == nil)
        #expect(plus.strokes == -1 && plus.dotCount == 0 && plus.netScore == easy.par + 1 && plus.netLabel == "NET BOGEY")
        let hard = try #require(holes.first { $0.handicap == 1 })
        #expect(ScoreEntryHandicap(gross: hard.par, hole: hard.number, holes: holes, handicapStrokes: -1) == nil)
        #expect(ScoreEntryHandicap(gross: 4, hole: 99, holes: holes, handicapStrokes: 9) == nil)
    }

    @Test(arguments: [-4, -3, -2, -1, 0, 1, 2, 3, 4])
    func namesUseNetRelativeToPar(difference: Int) throws {
        let holes = try holes()
        let hole = holes[0]
        let value = try #require(ScoreEntryHandicap(gross: hole.par + difference + 1, hole: hole.number, holes: holes, handicapStrokes: 9))
        #expect(value.name == ScoreFormatter.scoreName(toPar: difference))
        #expect(value.name != .ace)
    }
}
