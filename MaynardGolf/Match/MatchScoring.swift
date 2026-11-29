import Foundation

/// Derived match state, never persisted (MP-SC-01…10, #322). Supply one card per player for best ball,
/// or one team card per side for scramble. Cards use frozen effective strokes from tee off (#320/#321).
/// The reference side is also frozen at tee off; never read a player's current marquee flag here.
struct MatchScoring: Equatable, Sendable {
    /// Stable side identity, independent of its display name or the winner (MP-FMT-07).
    enum Side: Int, CaseIterable, Sendable {
        case a = 0, b = 1
        var opponent: Self { self == .a ? .b : .a }
    }

    /// Gross scores and already-zeroed/allowance-adjusted strokes; nil handicap means gross scoring.
    struct Card: Equatable, Sendable {
        let grossScores: [Int?]
        var handicapStrokes: Int? = nil
    }

    /// A missing partner score makes the hole undecided even if another partner appears to win (MP-SC-02).
    enum Result: Equatable, Sendable { case won(Side), halved, undecided }

    /// The closing hole retains its margin; undecided holes and holes after close-out have none (MP-SC-05).
    struct Hole: Equatable, Sendable, Identifiable {
        let number: Int
        let result: Result
        let margin: Int?
        var id: Int { number }
    }

    /// Positive result magnitudes belong to the named winner/leader, not necessarily the reference side.
    enum State: Equatable, Sendable {
        case allSquare
        case up(Side, Int)
        case closed(winner: Side, lead: Int, left: Int)
        case wonOnLast(winner: Side, Int)
        case halved
    }

    let referenceSide: Side
    let holes: [Hole]
    let state: State
    /// All decided holes, including scores entered after close-out (MP-SC-09).
    let thru: Int
    /// The margin at the evaluated result; after close-out later scores cannot change it.
    let margin: Int
    let isFinal: Bool

    init(sideA: [Card], sideB: [Card], holes roundHoles: [RoundHole], referenceSide: Side = .a) {
        self.referenceSide = referenceSide
        let a = sideA.map { StrokeAllocation(grossScores: $0.grossScores, holes: roundHoles, handicapStrokes: $0.handicapStrokes).netScores }
        let b = sideB.map { StrokeAllocation(grossScores: $0.grossScores, holes: roundHoles, handicapStrokes: $0.handicapStrokes).netScores }
        var rows: [Hole] = [], state = State.allSquare, thru = 0, evaluated = 0, margin = 0, final = false
        for index in roundHoles.indices.sorted(by: { roundHoles[$0].number < roundHoles[$1].number }) {
            let result: Result
            if !a.isEmpty, !b.isEmpty, a.allSatisfy({ $0[index] != nil }), b.allSatisfy({ $0[index] != nil }),
               let scoreA = a.compactMap({ $0[index] }).min(), let scoreB = b.compactMap({ $0[index] }).min() {
                result = scoreA == scoreB ? .halved : .won(scoreA < scoreB ? .a : .b)
            } else {
                result = .undecided
            }
            var runningMargin: Int?
            if result != .undecided {
                thru += 1
                if !final {
                    evaluated += 1
                    if case let .won(side) = result { margin += side == referenceSide ? 1 : -1 }
                    runningMargin = margin
                    let left = roundHoles.count - evaluated
                    let lead = abs(margin), leader = margin > 0 ? referenceSide : referenceSide.opponent
                    if left == 0 {
                        state = lead == 0 ? .halved : .wonOnLast(winner: leader, lead)
                        final = true
                    } else if lead > left {
                        state = .closed(winner: leader, lead: lead, left: left)
                        final = true
                    } else {
                        state = lead == 0 ? .allSquare : .up(leader, lead)
                    }
                }
            }
            rows.append(Hole(number: roundHoles[index].number, result: result, margin: runningMargin))
        }
        self.holes = rows
        self.state = state
        self.thru = thru
        self.margin = margin
        isFinal = final
    }
}
