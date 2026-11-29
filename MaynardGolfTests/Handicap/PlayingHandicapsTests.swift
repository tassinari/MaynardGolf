//
//  PlayingHandicapsTests.swift
//  MaynardGolfTests
//

import Foundation
import Testing
@testable import MaynardGolf

/// MP-HC-01…14 (#320): independent worked tables, signed rounding, side zeroing and override lifetime.
struct PlayingHandicapsTests {
    private let course: Course
    private let blue: TeeInfo
    /// With slope 113 and rating = par, an integer index is an exact 18-hole CH for the share/zeroing tables.
    private let neutral = TeeInfo(id: .blue, name: "tee.name.blue", colorToken: "teeBlue", rating: 70, slope: 113)

    init() throws {
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        self.course = course
        blue = try #require(course.tee(.blue))
    }

    private func player(_ index: Double?, side: PlayingHandicaps.Side = .a, tee: TeeInfo? = nil) -> PlayingHandicaps.Player {
        .init(id: UUID(), handicap: .init(index: index, source: index == nil ? .none : .starting, roundsUsed: 0),
              tee: tee ?? blue, side: side)
    }

    private func calculate(_ players: [PlayingHandicaps.Player], holes: HoleCount = .eighteen,
                           format: PlayingHandicaps.Format = .stroke, team: PlayingHandicaps.TeamFormat = .bestBall,
                           allowance: Int = 85, enabled: Bool = true,
                           overrides: PlayingHandicaps.Overrides = .init()) -> PlayingHandicaps {
        .init(players: players, course: course, holeCount: holes, format: format, teamFormat: team,
              allowance: allowance, handicapsEnabled: enabled, overrides: overrides)
    }

    /// Normative Blue-tee outputs from 21-match-play §6.1, including CH-first rounding at index 8.6.
    @Test(arguments: [
        (HoleCount.eighteen, 8.4, 7, 6), (.eighteen, 6.1, 5, 4), (.eighteen, 1.2, 0, 0),
        (.eighteen, 10.3, 9, 8), (.nine, 8.4, 4, 3), (.nine, 6.1, 2, 2),
        (.eighteen, -2.1, -4, -3), (.eighteen, 0.0, -2, -2), (.eighteen, 8.6, 8, 7),
    ])
    func courseAndPlayingWorkedExamples(holes: HoleCount, index: Double, ch: Int, strokes: Int) {
        let input = player(index)
        let result = calculate([input], holes: holes)
        #expect(result.players[0].indexUsed == index)
        #expect(result.players[0].courseHandicap == ch)
        #expect(result.players[0].strokes == strokes && result.players[0].handicapStrokes == strokes)
        #expect(result.players[0].zeroed == nil && !result.players[0].hasNoIndex)
        #expect(result.players[0].source == .starting && result.players[0].override == nil)
        #expect(result.teams.isEmpty)
    }

    /// Every tee and round length at 0%, the 85% default and 100%; shares the index calculator's CH.
    @Test(arguments: [
        (Tee.blue, HoleCount.eighteen, 7, 6), (.white, .eighteen, 7, 6),
        (.yellow, .eighteen, 11, 9), (.red, .eighteen, 11, 9),
        (.blue, .nine, 4, 3), (.white, .nine, 4, 3), (.yellow, .nine, 5, 4), (.red, .nine, 5, 4),
    ])
    func allTeesAndAllowances(tee: Tee, holes: HoleCount, ch: Int, at85: Int) throws {
        let tee = try #require(course.tee(tee))
        let input = player(8.4, tee: tee)
        for (allowance, expected) in [(0, 0), (85, at85), (100, ch)] {
            let output = calculate([input], holes: holes, allowance: allowance).players[0]
            #expect(output.courseHandicap == ch && output.strokes == expected)
            #expect(output.courseHandicap == HandicapCalculator(course: course).courseHandicap(index: 8.4, tee: tee, holeCount: holes))
        }
    }

    @Test(arguments: [(3.0, 2), (-3.0, -2)])
    func allowanceHalvesRoundAwayFromZero(index: Double, expected: Int) {
        #expect(calculate([player(index, tee: neutral)], allowance: 50).players[0].strokes == expected)
    }

    /// Nine holes halves the unrounded course expression, never a rounded CH (MP-HC-03).
    @Test(arguments: [(2.5, 3, 1), (-2.5, -3, -1)])
    func courseHalvesRoundOnce(index: Double, full: Int, nine: Int) {
        let input = player(index, tee: neutral)
        #expect(calculate([input], allowance: 100).players[0].courseHandicap == full)
        #expect(calculate([input], holes: .nine, allowance: 100).players[0].courseHandicap == nine)
    }

    @Test func noIndexIsNotAnIndexOfZero() {
        let input = player(nil)
        let missing = calculate([input]).players[0]
        #expect(missing.indexUsed == nil && missing.courseHandicap == nil && missing.hasNoIndex)
        #expect(missing.strokes == 0 && missing.handicapStrokes == 0)
        let zero = calculate([player(0)]).players[0]
        #expect(zero.courseHandicap == -2 && zero.strokes == -2 && !zero.hasNoIndex)
        let match = calculate([input, player(-3, side: .b, tee: neutral)], format: .match, allowance: 100)
        #expect(match.players.map(\.zeroed) == [3, 0])
        #expect(match.players[0].hasNoIndex)
    }

    private static let individualMatches: [([Double], [PlayingHandicaps.Side], [Int])] = [
        ([-3, 4], [.a, .b], [0, 7]),
        ([6, 4, 0], [.a, .a, .b], [6, 4, 0]),
        ([6, 4, 0, 8], [.a, .a, .b, .b], [6, 4, 0, 8]),
        ([6, 4, 8, -3], [.a, .a, .a, .b], [9, 7, 11, 0]),
        ([4, 4], [.a, .b], [0, 0]),
    ]

    /// One global minimum across both sides; reversed orientations have the same individual result.
    @Test(arguments: individualMatches)
    func bestBallZeroing(indexes: [Double], sides: [PlayingHandicaps.Side], expected: [Int]) {
        for reverse in [false, true] {
            let inputs = zip(indexes, sides).map { index, side in
                player(index, side: reverse ? (side == .a ? .b : .a) : side, tee: neutral)
            }
            let result = calculate(inputs, format: .match, allowance: 100)
            #expect(result.players.map(\.zeroed) == expected)
            #expect(result.players.map(\.handicapStrokes) == expected.map(Optional.some))
            #expect(result.players.map(\.strokes) == indexes.map(Int.init))
            #expect(result.players.map(\.id) == inputs.map(\.id))
            #expect(result.teams.isEmpty)
        }
    }

    @Test(arguments: [HoleCount.nine, .eighteen])
    func oneVersusOneIgnoresRememberedScramble(holes: HoleCount) {
        let inputs = [player(8.4), player(6.1, side: .b)]
        let output = calculate(inputs, holes: holes, format: .match, team: .scramble)
        #expect(output.teams.isEmpty)
        #expect(output.players.map(\.zeroed) == (holes == .nine ? [1, 0] : [2, 0]))
    }

    /// Stroke keeps individual signed handicaps and ignores a remembered team format or side.
    @Test func strokeDoesNotZeroOrScramble() {
        let output = calculate([player(-3, tee: neutral), player(4, side: .b, tee: neutral)],
                               team: .scramble, allowance: 100)
        #expect(output.players.map(\.strokes) == [-3, 4])
        #expect(output.players.map(\.zeroed) == [nil, nil])
        #expect(output.players.map(\.handicapStrokes) == [-3, 4])
        #expect(output.teams.isEmpty)
    }

    /// MP-HC-07/08: order by CH, round each share, sum, then zero. Never round the fractional team sum.
    @Test(arguments: [0, 85, 100])
    func scrambleWorkedExampleIgnoresAllowance(allowance: Int) {
        let inputs = [player(6.1), player(1.2), player(10.3, side: .b), player(8.4, side: .b)]
        let output = calculate(inputs, format: .match, team: .scramble, allowance: allowance)
        #expect(output.players.map(\.courseHandicap) == [5, 0, 9, 7])
        #expect(output.players.map(\.strokes) == [1, 0, 1, 2])
        #expect(output.players.allSatisfy { $0.zeroed == nil && $0.handicapStrokes == nil })
        #expect(output.teams.map(\.side) == [.a, .b])
        #expect(output.teams.map(\.strokes) == [1, 3])
        #expect(output.teams.map(\.zeroed) == [0, 2])
        #expect(output.teams.map(\.handicapStrokes) == [0, 2])
    }

    private static let scrambleMatches: [([Double?], [PlayingHandicaps.Side], [Int], [Int], [Int])] = [
        ([5, 7, 9, 0], [.a, .a, .a, .b], [1, 1, 1, 0], [3, 0], [3, 0]),
        ([0, 5, 7], [.a, .a, .b], [0, 1, 7], [1, 7], [0, 6]),
        ([-4, 6, -2], [.a, .a, .b], [-1, 1, -2], [0, -2], [2, 0]),
        ([nil, 10, 0], [.a, .a, .b], [0, 2, 0], [2, 0], [2, 0]),
        ([10, nil, 0], [.a, .a, .b], [2, 0, 0], [2, 0], [2, 0]),
        ([-8, nil, 10, 0], [.a, .a, .a, .b], [-2, 0, 1, 0], [-1, 0], [0, 1]),
        ([10, 10, 0], [.a, .a, .b], [4, 2, 0], [6, 0], [6, 0]),
        ([10, 10, 10, 0], [.a, .a, .a, .b], [2, 2, 1, 0], [5, 0], [5, 0]),
    ]

    @Test(arguments: scrambleMatches)
    func scrambleSizesPlusAndMissingIndexes(indexes: [Double?], sides: [PlayingHandicaps.Side],
                                           shares: [Int], totals: [Int], zeroed: [Int]) {
        for reverse in [false, true] {
            let inputs = zip(indexes, sides).map { index, side in
                player(index, side: reverse ? (side == .a ? .b : .a) : side, tee: neutral)
            }
            let output = calculate(inputs, format: .match, team: .scramble)
            #expect(output.players.map(\.strokes) == shares)
            #expect(output.teams.map(\.strokes) == (reverse ? Array(totals.reversed()) : totals))
            #expect(output.teams.map(\.zeroed) == (reverse ? Array(zeroed.reversed()) : zeroed))
            #expect(output.players.map(\.hasNoIndex) == indexes.map { $0 == nil })
        }
    }

    /// Equal indexes on mixed tees rank by course handicap, preserving original output order.
    @Test func scrambleRanksCourseHandicapsRatherThanIndexes() throws {
        let yellow = try #require(course.tee(.yellow))
        let inputs = [player(8.4, tee: yellow), player(8.4), player(0, side: .b, tee: neutral)]
        let output = calculate(inputs, format: .match, team: .scramble)
        #expect(output.players.map(\.courseHandicap) == [11, 7, 0])
        #expect(output.players.map(\.strokes) == [2, 2, 0]) // 15% of 11, 35% of 7
        #expect(output.teams.map(\.strokes) == [4, 0])
    }

    @Test func overridesReplaceValuesBeforeZeroing() {
        let inputs = [player(8.4), player(6.1, side: .b)]
        var overrides = PlayingHandicaps.Overrides()
        let acceptedStrokes = overrides.set(.strokes(10), for: inputs[0].id)
        #expect(acceptedStrokes)
        let strokeOverride = calculate(inputs, format: .match, overrides: overrides)
        #expect(strokeOverride.players.map(\.courseHandicap) == [7, 5])
        #expect(strokeOverride.players.map(\.strokes) == [10, 4])
        #expect(strokeOverride.players.map(\.zeroed) == [6, 0])
        #expect(strokeOverride.players[0].override == .strokes(10))
        let removed = overrides.set(nil, for: inputs[0].id)
        #expect(removed)
        let acceptedIndex = overrides.set(.index(8.4), for: inputs[1].id)
        #expect(acceptedIndex)
        let indexOverride = calculate(inputs, format: .match, overrides: overrides)
        #expect(indexOverride.players.map(\.indexUsed) == [8.4, 8.4])
        #expect(indexOverride.players.map(\.courseHandicap) == [7, 7])
        #expect(indexOverride.players.map(\.strokes) == [6, 6])
        #expect(indexOverride.players.map(\.zeroed) == [0, 0])
        #expect(inputs[1].handicap.index == 6.1)
    }

    @Test func calculatedAndZeroedValuesAreNotClampedToOverrideBounds() throws {
        let red = try #require(course.tee(.red))
        #expect(calculate([player(54, tee: red)], allowance: 100).players[0].strokes == 61)
        let inputs = [player(0), player(0, side: .b)]
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(-10), for: inputs[0].id)
        overrides.set(.strokes(54), for: inputs[1].id)
        #expect(calculate(inputs, format: .match, overrides: overrides).players.map(\.zeroed) == [0, 64])
    }

    @Test func overridesWithNoIndex() {
        let input = player(nil)
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(5), for: input.id)
        let strokes = calculate([input], overrides: overrides).players[0]
        #expect(strokes.courseHandicap == nil && strokes.hasNoIndex && strokes.strokes == 5)
        overrides.set(.index(8.4), for: input.id)
        let index = calculate([input], overrides: overrides).players[0]
        #expect(index.indexUsed == 8.4 && index.courseHandicap == 7 && index.strokes == 6 && !index.hasNoIndex)
        overrides.set(.strokes(-2), for: input.id)
        let replaced = calculate([input], overrides: overrides).players[0]
        #expect(replaced.indexUsed == nil && replaced.courseHandicap == nil && replaced.hasNoIndex)
        #expect(replaced.strokes == -2 && replaced.override == .strokes(-2))
    }

    @Test func noIndexScrambleShareCanBeOverridden() {
        let inputs = [player(nil, tee: neutral), player(10, tee: neutral), player(0, side: .b, tee: neutral)]
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(-2), for: inputs[0].id)
        let output = calculate(inputs, format: .match, team: .scramble, overrides: overrides)
        #expect(output.players[0].hasNoIndex && output.players[0].courseHandicap == nil)
        #expect(output.players.map(\.strokes) == [-2, 2, 0])
        #expect(output.teams.map(\.strokes) == [0, 0])
        #expect(output.teams.map(\.zeroed) == [0, 0])
    }

    @Test func overridesPreserveManagerProvenance() {
        let input = PlayingHandicaps.Player(id: UUID(),
                                           handicap: .init(index: 6.1, source: .calculated, roundsUsed: 12), tee: blue)
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.index(8.4), for: input.id)
        let output = calculate([input], overrides: overrides).players[0]
        #expect(output.source == .calculated && output.override == .index(8.4) && output.indexUsed == 8.4)
        #expect(input.handicap.index == 6.1 && input.handicap.roundsUsed == 12)
    }

    @Test func scrambleOverridesAffectSharesRankAndTeamZeroing() {
        let inputs = [player(0, tee: neutral), player(5, tee: neutral), player(3, side: .b, tee: neutral)]
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(4), for: inputs[1].id)
        let strokes = calculate(inputs, format: .match, team: .scramble, overrides: overrides)
        #expect(strokes.players.map(\.strokes) == [0, 4, 3])
        #expect(strokes.teams.map(\.strokes) == [4, 3] && strokes.teams.map(\.zeroed) == [1, 0])
        overrides.set(.index(-10), for: inputs[1].id) // now lowest CH; the old strokes override is gone
        let index = calculate(inputs, format: .match, team: .scramble, overrides: overrides)
        #expect(index.players.map(\.courseHandicap) == [0, -10, 3])
        #expect(index.players.map(\.strokes) == [0, -4, 3])
        #expect(index.teams.map(\.zeroed) == [0, 7])
        #expect(index.players[1].override == .index(-10))
    }

    @Test func overridesSurviveSetupChangesUntilRemovalOrReset() throws {
        var inputs = [player(8.4), player(6.1, side: .b), player(1.2)]
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(10), for: inputs[0].id)
        overrides.set(.index(8.4), for: inputs[1].id)
        inputs[1] = .init(id: inputs[1].id, handicap: inputs[1].handicap, tee: try #require(course.tee(.red)), side: .a)
        inputs[0].side = .b
        let changed = calculate(inputs, holes: .nine, format: .match, team: .scramble, allowance: 0, overrides: overrides)
        #expect(changed.players[0].strokes == 10)
        #expect(changed.players[1].indexUsed == 8.4 && changed.players[1].courseHandicap == 5)
        #expect(changed.players[1].strokes == 1)
        overrides.retainPlayers([inputs[0].id, inputs[2].id])
        #expect(overrides[inputs[0].id] == .strokes(10) && overrides[inputs[1].id] == nil)
        let rejoined = calculate(inputs, overrides: overrides)
        #expect(rejoined.players[1].indexUsed == 6.1)
        overrides.set(.index(-2.1), for: inputs[1].id) // Reset must clear both override kinds together.
        overrides.reset()
        let reset = calculate(inputs, holes: .nine, allowance: 100, overrides: overrides)
        #expect(reset == calculate(inputs, holes: .nine, allowance: 100))
        #expect(reset.players[0].strokes == 4 && reset.players[1].indexUsed == 6.1)
    }

    @Test(arguments: [PlayingHandicaps.Format.stroke, .match], [PlayingHandicaps.TeamFormat.bestBall, .scramble])
    func handicapsOffRetainOverridesButNeverAllocate(format: PlayingHandicaps.Format, team: PlayingHandicaps.TeamFormat) {
        let inputs = [player(8.4), player(nil), player(6.1, side: .b)]
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(54), for: inputs[0].id)
        overrides.set(.index(-10), for: inputs[1].id)
        let off = calculate(inputs, format: format, team: team, enabled: false, overrides: overrides)
        #expect(off.players.allSatisfy { $0.strokes == 0 && $0.handicapStrokes == nil })
        #expect(off.teams.allSatisfy { $0.strokes == 0 && $0.zeroed == 0 && $0.handicapStrokes == nil })
        #expect(overrides[inputs[0].id] == .strokes(54) && overrides[inputs[1].id] == .index(-10))
        let on = calculate(inputs, format: format, team: team, overrides: overrides)
        #expect(on.players[0].strokes == 54 && on.players[1].indexUsed == -10)
    }

    @Test(arguments: [
        (PlayingHandicaps.Override.strokes(-10), true), (.strokes(54), true), (.strokes(-11), false), (.strokes(55), false),
        (.index(-10), true), (.index(54), true), (.index(8.4), true), (.index(8.44), false),
        (.index(-10.1), false), (.index(54.1), false), (.index(.nan), false), (.index(.infinity), false),
    ])
    func overrideBoundsAndPrecision(value: PlayingHandicaps.Override, valid: Bool) {
        let id = UUID()
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(3), for: id)
        let accepted = overrides.set(value, for: id)
        #expect(accepted == valid)
        if valid { #expect(overrides[id] == value) }
        else { #expect(overrides[id] == .strokes(3)) }
    }

    @Test func emptyAndOneSideSetupCanBePreviewed() {
        let empty = calculate([], format: .match, team: .scramble)
        #expect(empty.players.isEmpty && empty.teams.isEmpty)
        let oneSide = calculate([player(10, side: .b, tee: neutral), player(10, side: .b, tee: neutral)],
                                format: .match, team: .scramble)
        #expect(oneSide.teams.map(\.side) == [.b])
        #expect(oneSide.teams.map(\.strokes) == [6] && oneSide.teams.map(\.zeroed) == [0])
    }

    /// MP-FMT-02: moving every player across the divider is an editable preview, not a reason to trap.
    @Test(arguments: [PlayingHandicaps.Side.a, .b])
    func oversizedScrambleSideCanBePreviewed(side: PlayingHandicaps.Side) {
        let inputs = [5.0, 7, 9, 11].map { player($0, side: side, tee: neutral) }
        let preview = calculate(inputs, format: .match, team: .scramble)
        #expect(preview.players.map(\.id) == inputs.map(\.id))
        #expect(preview.players.map(\.courseHandicap) == [5, 7, 9, 11])
        #expect(preview.players.map(\.strokes) == [0, 0, 0, 0])
        #expect(preview.players.allSatisfy { $0.handicapStrokes == nil && $0.zeroed == nil })
        #expect(preview.teams.isEmpty)

        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(4), for: inputs[0].id)
        let overridden = calculate(inputs, format: .match, team: .scramble, overrides: overrides)
        #expect(overridden.players.map(\.strokes) == [4, 0, 0, 0])
        #expect(overridden.players[0].override == .strokes(4) && overridden.teams.isEmpty)

        var repaired = inputs
        repaired[3].side = side == .a ? .b : .a
        let valid = calculate(repaired, format: .match, team: .scramble, overrides: overrides)
        #expect(valid.players.map(\.strokes) == [4, 1, 1, 11])
        #expect(valid.teams.map(\.strokes) == (side == .a ? [6, 11] : [11, 6]))
        #expect(valid.teams.map(\.zeroed) == (side == .a ? [0, 5] : [5, 0]))
    }

    /// Freeze only the final effective output: it feeds #321 without recalculating an allowance or zeroing.
    @Test func effectiveOutputsFeedStrokeAllocation() {
        let holes = RoundHoleBuilder.holes(course: course, holeCount: .nine)
        let match = calculate([player(8.4), player(6.1, side: .b)], holes: .nine, format: .match)
        let allocation = StrokeAllocation(grossScores: [5], holes: holes, handicapStrokes: match.players[0].handicapStrokes)
        #expect(allocation.strokes.reduce(0, +) == 1 && allocation.netScores[0] == 4)
        let scramble = calculate([player(1.2), player(6.1), player(8.4, side: .b), player(10.3, side: .b)],
                                 format: .match, team: .scramble)
        let fullRound = RoundHoleBuilder.holes(course: course, holeCount: .eighteen)
        let team = StrokeAllocation(grossScores: [5], holes: fullRound, handicapStrokes: scramble.teams[1].handicapStrokes)
        #expect(team.strokes.reduce(0, +) == 2 && team.netScores[0] == 4)
    }
}
