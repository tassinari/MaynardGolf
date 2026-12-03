import Foundation
import Testing
@testable import MaynardGolf

/// MP-SC/MP-TX (#322): independent hole sequences, gaps, both reference sides and every text state.
struct MatchScoringTests {
    private let course: Course
    private let en = Locale(identifier: "en_US")
    init() throws { course = try BundleCourseProvider().course(id: "MaynardGC") }

    private func holes(_ count: HoleCount) -> [RoundHole] { RoundHoleBuilder.holes(course: course, holeCount: count) }

    private func match(_ sequence: String, count: HoleCount = .nine,
                       reference: MatchScoring.Side = .a) -> MatchScoring {
        let a: [Int?] = sequence.map { $0 == "?" ? nil : $0 == "W" ? 3 : $0 == "L" ? 5 : 4 }
        let b: [Int?] = sequence.map { $0 == "?" ? nil : 4 }
        return MatchScoring(sideA: [.init(grossScores: a)], sideB: [.init(grossScores: b)], holes: holes(count), referenceSide: reference)
    }

    @Test(arguments: [
        (MatchScoring.State.allSquare, "All square" as String?, "All square" as String?),
        (.up(.a, 2), "2 UP", nil), (.up(.b, 1), nil, "1 UP"),
        (.wonOnLast(winner: .a, 1), "1 UP", nil), (.wonOnLast(winner: .b, 2), nil, "2 UP"),
        (.closed(winner: .a, lead: 3, left: 2), "3&2", nil),
        (.closed(winner: .b, lead: 4, left: 3), nil, "4&3"),
        (.halved, "Half", "Half"),
    ])
    func historyBadgeText(state: MatchScoring.State, a: String?, b: String?) {
        let locale = Locale(identifier: "en_US")
        #expect(MatchFormatter.historyTag(state, for: .a, locale: locale) == a)
        #expect(MatchFormatter.historyTag(state, for: .b, locale: locale) == b)
    }

    @Test(arguments: [
        ([4], [4], MatchScoring.Result.halved), ([4, 6], [5], .won(.a)),
        ([4, 6], [5, 7], .won(.a)), ([6, 4, 5], [5], .won(.a)), ([5], [6, 4, 5], .won(.b)),
    ])
    func bestBallSideSizes(a: [Int], b: [Int], expected: MatchScoring.Result) {
        let value = MatchScoring(sideA: a.map { .init(grossScores: [$0]) }, sideB: b.map { .init(grossScores: [$0]) }, holes: holes(.nine))
        #expect(value.holes[0].result == expected && value.thru == 1)
    }

    @Test func missingPartnersCannotDecideAHole() {
        let value = MatchScoring(sideA: [.init(grossScores: [4]), .init(grossScores: [nil])],
                                 sideB: [.init(grossScores: [5])], holes: holes(.nine))
        #expect(value.state == .allSquare && value.thru == 0 && !value.isFinal)
        #expect(value.holes.allSatisfy { $0.result == .undecided && $0.margin == nil })
        let emptyInputs: [([MatchScoring.Card], [MatchScoring.Card])] = [([], [.init(grossScores: [4])]), ([.init(grossScores: [4])], [])]
        for (a, b) in emptyInputs {
            let emptySide = MatchScoring(sideA: a, sideB: b, holes: holes(.nine))
            #expect(emptySide.thru == 0 && emptySide.state == .allSquare)
        }
        let noHoles = MatchScoring(sideA: [], sideB: [], holes: [])
        #expect(noHoles.holes.isEmpty && noHoles.thru == 0 && !noHoles.isFinal)
    }

    @Test func frozenStrokesApplyToIndividualAndScrambleCards() {
        let individual = MatchScoring(sideA: [.init(grossScores: [5], handicapStrokes: 9), .init(grossScores: [6])],
                                      sideB: [.init(grossScores: [4])], holes: holes(.nine))
        #expect(individual.holes[0].result == .halved)
        let scramble = MatchScoring(sideA: [.init(grossScores: [5], handicapStrokes: 0)],
                                    sideB: [.init(grossScores: [5], handicapStrokes: 1)], holes: holes(.nine))
        #expect(scramble.holes[0].result == .won(.b))
        let off = MatchScoring(sideA: [.init(grossScores: [5])], sideB: [.init(grossScores: [5])], holes: holes(.nine))
        #expect(off.holes[0].result == .halved)
    }

    @Test(arguments: [
        ("WHL", MatchScoring.State.allSquare, 0, false),
        ("WLWLWWW", .closed(winner: .a, lead: 3, left: 2), 3, true),
        ("LWLWLLL", .closed(winner: .b, lead: 3, left: 2), -3, true),
        ("WHHHHHW", .up(.a, 2), 2, false),
        ("WLWLWLWHH", .wonOnLast(winner: .a, 1), 1, true),
        ("WLWLWLWHW", .wonOnLast(winner: .a, 2), 2, true),
        ("LWLWLWLHL", .wonOnLast(winner: .b, 2), -2, true),
        ("HHHHHHHHH", .halved, 0, true),
    ])
    func normativeSequences(sequence: String, state: MatchScoring.State, margin: Int, final: Bool) {
        let value = match(sequence)
        #expect(value.state == state && value.margin == margin && value.isFinal == final)
        #expect(value.thru == sequence.count)
        #expect(value.holes.map(\.id) == Array(1...9))
    }

    /// Close at every possible decided-count point, in either round length and for either winner.
    @Test(arguments: [HoleCount.nine, .eighteen], [MatchScoring.Side.a, .b])
    func everyPossibleCloseOutPoint(count: HoleCount, winner: MatchScoring.Side) {
        for decided in ((count.rawValue / 2) + 1)..<count.rawValue {
            let left = count.rawValue - decided, lead = left + 1
            let sequence = String(repeating: winner == .a ? "W" : "L", count: lead - 1)
                + String(repeating: "H", count: decided - lead) + (winner == .a ? "W" : "L")
            let value = match(sequence, count: count)
            #expect(value.state == .closed(winner: winner, lead: lead, left: left))
            #expect(value.thru == decided && value.isFinal)
            #expect(value.holes[decided - 1].margin == (winner == .a ? lead : -lead))
        }
    }

    @Test func laterScoresCannotChangeTheFirstCloseOut() {
        let value = match(String(repeating: "W", count: 11) + String(repeating: "L", count: 5), count: .eighteen)
        #expect(value.state == .closed(winner: .a, lead: 10, left: 8) && value.margin == 10)
        #expect(value.thru == 16)
        #expect(value.holes[9].margin == 10)
        #expect(value.holes.dropFirst(10).allSatisfy { $0.margin == nil })
        #expect(value.holes[15].result == .won(.b))
    }

    @Test func gapsCountDecisionsAndPrefixEditsRecomputeClosure() {
        let sparse = match("?W??H???L")
        #expect(sparse.state == .allSquare && sparse.thru == 3)
        #expect(sparse.holes[0].margin == nil && sparse.holes[8].margin == 0)
        #expect(match("WLWLWWWLL").state == .closed(winner: .a, lead: 3, left: 2))
        let reopened = match("WLWLWWL")
        #expect(reopened.state == .up(.a, 1) && !reopened.isFinal)
        #expect(match("??WLWLWWW").state == .closed(winner: .a, lead: 3, left: 2))
        #expect(match("L?WLWLWWW").state == .closed(winner: .a, lead: 2, left: 1))
    }

    @Test func numericalOrderAndFrozenReferenceDetermineMargins() {
        let h = holes(.nine)
        let reversed = MatchScoring(sideA: [.init(grossScores: [Int?](repeating: 3, count: 9))],
                                    sideB: [.init(grossScores: [Int?](repeating: 4, count: 9))], holes: Array(h.reversed()), referenceSide: .b)
        #expect(reversed.holes.map(\.number) == Array(1...9))
        #expect(reversed.state == .closed(winner: .a, lead: 5, left: 4) && reversed.margin == -5)
        let value = match("W", reference: .b)
        #expect(value.referenceSide == .b && value.state == .up(.a, 1) && value.margin == -1)
        #expect(MatchScoring.Side.a.opponent == .b && MatchScoring.Side.b.opponent == .a)
    }

    @Test(arguments: [(-2, "2DN", "2DN"), (0, "All square", "AS"), (2, "2UP", "2UP")])
    func tagsAndScorecard(margin: Int, tag: String, scorecard: String) {
        #expect(MatchFormatter.tag(margin: margin, locale: en) == tag)
        #expect(MatchFormatter.scorecard(margin: margin, locale: en) == scorecard)
    }

    @Test(arguments: [
        (MatchScoring.State.closed(winner: .b, lead: 3, left: 2), "3&2"),
        (.wonOnLast(winner: .a, 1), "1UP"), (.wonOnLast(winner: .b, 2), "2UP"), (.halved, "Halfed"),
    ])
    func resultText(state: MatchScoring.State, text: String) {
        #expect(MatchFormatter.result(state, locale: en) == text)
    }

    @Test(arguments: [
        (MatchScoring.State.allSquare, nil, nil, "All square"),
        (.up(.a, 2), "2UP", nil, nil), (.up(.b, 1), nil, "1UP", nil),
        (.closed(winner: .a, lead: 3, left: 2), "3&2", nil, nil),
        (.closed(winner: .b, lead: 5, left: 4), nil, "5&4", nil),
        (.wonOnLast(winner: .a, 2), "2UP", nil, nil),
        (.wonOnLast(winner: .b, 1), nil, "1UP", nil),
        (.halved, nil, nil, "Halfed"),
    ] as [(MatchScoring.State, String?, String?, String?)])
    func sharedChipRules(state: MatchScoring.State, sideA: String?, sideB: String?, shared: String?) {
        #expect(MatchFormatter.sideTag(state, for: .a, locale: en) == sideA)
        #expect(MatchFormatter.sideTag(state, for: .b, locale: en) == sideB)
        #expect(MatchFormatter.sharedTag(state, locale: en) == shared)
        #expect(MatchFormatter.sharedTag(state, abbreviatesAllSquare: true, locale: en) == (state == .allSquare ? "AS" : shared))
    }

    @Test(arguments: [
        ("W", "Match: Mark & Scottie 1UP thru 1"), ("L", "Match: Phil 1UP thru 1"),
        ("WHL", "Match: All square thru 3"), ("WLWLWWW", "Match: Mark & Scottie 3&2"),
        ("LWLWLLL", "Match: Phil 3&2"), ("WLWLWLWHH", "Match: Mark & Scottie 1UP"),
        ("LHHHHHHHH", "Match: Phil 1UP"), ("HHHHHHHHH", "Match: Halfed"),
    ])
    func rowLines(sequence: String, expected: String) {
        #expect(MatchFormatter.rowLine(match(sequence), sideA: ["Mark", "Scottie"], sideB: ["Phil"], locale: en) == expected)
    }

    @Test func openResultsAndSideNames() {
        #expect(MatchFormatter.result(.allSquare, locale: en) == nil)
        #expect(MatchFormatter.result(.up(.a, 1), locale: en) == nil)
        #expect(MatchFormatter.sideName([], locale: en).isEmpty)
        #expect(MatchFormatter.sideName(["Mark"], locale: en) == "Mark")
        #expect(MatchFormatter.sideName(["Mark", "Scottie"], locale: en) == "Mark & Scottie")
        #expect(MatchFormatter.sideName(["Mark", "Scottie", "Tiger"], locale: en) == "Mark, Scottie, & Tiger")
    }

    @Test(arguments: [
        ("WHL", "All square thru 3"), ("W", "Mark & Scottie 1UP thru 1"), ("L", "Phil 1UP thru 1"),
        ("WLWLWWW", "Mark & Scottie won 3&2"), ("LWLWLLL", "Phil won 3&2"),
        ("WLWLWLWHH", "Mark & Scottie won 1UP"), ("HHHHHHHHH", "Match halved"),
    ])
    func liveLines(sequence: String, text: String) {
        #expect(MatchFormatter.liveLine(match(sequence), sideA: ["Mark", "Scottie"], sideB: ["Phil"], locale: en) == text)
        let compact = sequence == "WHL" ? "AS thru 3" : text
        #expect(MatchFormatter.liveLine(match(sequence), sideA: ["Mark", "Scottie"], sideB: ["Phil"], abbreviatesAllSquare: true, locale: en) == compact)
    }
}
