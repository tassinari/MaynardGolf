//
//  PlayingHandicaps.swift
//  MaynardGolf
//

import Foundation

/// Round-local handicap calculations for setup, overrides and tee off (MP-HC-01…14, #320).
/// Pure values only: the caller supplies the manager's inputs and resolved tees in final card order.
/// RoundSetup owns player/side-count validation (#319); empty, one-side and oversized-side setups can be previewed.
struct PlayingHandicaps: Equatable, Sendable {
    /// Stroke or match calculation, independent of future persisted setup enums (MP-FMT-01).
    enum Format: Sendable { case stroke, match }
    /// The remembered match preference; ignored for stroke and 1v1 (MP-FMT-03).
    enum TeamFormat: Sendable { case bestBall, scramble }
    /// Setup side identities; stroke ignores them (MP-FMT-01/02).
    enum Side: CaseIterable, Sendable { case a, b }

    /// One manager-supplied player input. Keep this index unchanged when applying round-local overrides.
    struct Player: Equatable, Sendable {
        let id: UUID
        let handicap: PlayerHandicap
        let tee: TeeInfo
        var side: Side = .a
    }

    /// One override replaces the other kind, never the player's saved index (MP-HC-11/12).
    enum Override: Equatable, Sendable {
        case strokes(Int)
        case index(Double)

        /// Matches AP-HC-02's signed bounds and one-decimal precision. Nonfinite indexes are invalid.
        var isValid: Bool {
            switch self {
            case let .strokes(value): (-10...54).contains(value)
            case let .index(value):
                value.isFinite && (-10...54).contains(value) && abs(value * 10 - (value * 10).rounded()) < 0.0000001
            }
        }
    }

    /// Pending overrides keyed by player identity, independent of tee/holes/sides/allowance (MP-HC-12/13).
    /// Setup calls `retainPlayers` when removing players and `reset` for Reset; calculation never mutates it.
    struct Overrides: Equatable, Sendable {
        private var values: [UUID: Override] = [:]

        subscript(playerID: UUID) -> Override? { values[playerID] }

        /// Reject invalid input without replacing a previous valid override; nil removes one override.
        @discardableResult
        mutating func set(_ override: Override?, for playerID: UUID) -> Bool {
            guard override?.isValid != false else { return false }
            values[playerID] = override
            return true
        }

        mutating func retainPlayers(_ playerIDs: Set<UUID>) { values = values.filter { playerIDs.contains($0.key) } }
        mutating func reset() { values.removeAll() }
    }

    /// Per-player setup row and frozen scoring input (MP-HC-01/10/12/14). Output order matches card order.
    struct PlayerResult: Equatable, Sendable {
        let id: UUID
        let side: Side
        let indexUsed: Double?
        /// Original manager provenance; an Index override is identified separately by `override`.
        let source: PlayerHandicap.Source
        let override: Override?
        let courseHandicap: Int?
        /// Playing handicap, or individually rounded scramble share. Zero while handicaps are off.
        let strokes: Int
        /// Present only for individual match play; stroke and scramble shares are not individually zeroed.
        let zeroed: Int?
        let hasNoIndex: Bool
        /// Pass to StrokeAllocation for an individual card. Nil when off or when a scramble team owns scores.
        let handicapStrokes: Int?
    }

    /// A scramble side's sum of rounded shares and its zeroed effective handicap (MP-HC-08).
    struct TeamResult: Equatable, Sendable {
        let side: Side
        let strokes: Int
        let zeroed: Int
        let handicapStrokes: Int?
    }

    let players: [PlayerResult]
    /// Empty for stroke, best ball and 1v1, including 1v1 with a remembered Scramble preference.
    let teams: [TeamResult]

    /// A current Maynard course supplies rating, slope and par. Allowance is a whole percentage (MP-HC-04);
    /// overrides must enter through Overrides.set. An oversized scramble side has zero calculated shares and
    /// no team result until it returns to 1…3 players (MP-FMT-02); pending overrides are retained for editing.
    init(players inputs: [Player], course: Course, holeCount: HoleCount, format: Format = .stroke,
         teamFormat: TeamFormat = .bestBall, allowance: Int = 85, handicapsEnabled: Bool = true,
         overrides: Overrides = .init()) {
        precondition((0...100).contains(allowance))
        let calculator = HandicapCalculator(course: course)
        let indexes = inputs.map { player -> Double? in
            if case let .index(value) = overrides[player.id] { return value }
            return player.handicap.index
        }
        let handicaps = zip(inputs, indexes).map { player, index in
            index.map { calculator.courseHandicap(index: $0, tee: player.tee, holeCount: holeCount) }
        }
        let sides = Side.allCases.map { side in inputs.indices.filter { inputs[$0].side == side } }
        let eligibleSides = sides.map { (1...3).contains($0.count) }
        let scramble = format == .match && teamFormat == .scramble && sides.contains { $0.count > 1 }
        var percentages = Array(repeating: allowance, count: inputs.count)
        if scramble {
            percentages = Array(repeating: 0, count: inputs.count)
            for (eligible, members) in zip(eligibleSides, sides) where eligible {
                let shares = members.count == 3 ? [20, 15, 10] : members.count == 2 ? [35, 15] : [100]
                // Absent CH ranks as zero; card order breaks ties. Overrides of Strokes don't change rank.
                let ranked = members.sorted { (handicaps[$0] ?? 0, $0) < (handicaps[$1] ?? 0, $1) }
                for (member, share) in zip(ranked, shares) { percentages[member] = share }
            }
        }
        let strokes = inputs.indices.map { index -> Int in
            guard handicapsEnabled else { return 0 }
            if case let .strokes(value) = overrides[inputs[index].id] { return value }
            return handicaps[index].map { Int((Double($0) * Double(percentages[index]) / 100).rounded()) } ?? 0
        }
        let lowest = strokes.min() ?? 0
        players = inputs.indices.map { index in
            let zeroed = format == .match && !scramble ? strokes[index] - lowest : nil
            return PlayerResult(id: inputs[index].id, side: inputs[index].side, indexUsed: indexes[index],
                                source: inputs[index].handicap.source, override: overrides[inputs[index].id],
                                courseHandicap: handicaps[index], strokes: strokes[index], zeroed: zeroed,
                                hasNoIndex: indexes[index] == nil,
                                handicapStrokes: handicapsEnabled && !scramble ? zeroed ?? strokes[index] : nil)
        }
        if scramble {
            let totals = sides.map { $0.reduce(0) { $0 + strokes[$1] } }
            let lowestTeam = zip(eligibleSides, totals).filter { $0.0 }.map(\.1).min()
            teams = Side.allCases.enumerated().compactMap { index, side in
                guard let lowestTeam, eligibleSides[index] else { return nil }
                let zeroed = totals[index] - lowestTeam
                return TeamResult(side: side, strokes: totals[index], zeroed: zeroed,
                                  handicapStrokes: handicapsEnabled ? zeroed : nil)
            }
        } else {
            teams = []
        }
    }
}
