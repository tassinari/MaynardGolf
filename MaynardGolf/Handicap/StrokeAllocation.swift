//
//  StrokeAllocation.swift
//  MaynardGolf
//

import MaynardUI

/// The strokes and net scores for one player or scramble side (21-match-play MP-ST, #321). Pure: pass the
/// round's holes, gross scores and frozen effective handicap, never an index or an allowance. The handicap is
/// playing strokes in stroke play, zeroed strokes in match play, or nil with handicaps off (MP-ST-01).
struct StrokeAllocation: Equatable, Sendable {
    /// Signed strokes received per hole, in the supplied holes' order; negatives give strokes back.
    let strokes: [Int]
    /// One net per hole; missing gross scores stay missing (MP-ST-04).
    let netScores: [Int?]
    private let holes: [RoundHole]

    /// Missing positions in a partial gross array are unplayed; positions beyond the round's holes are ignored.
    /// `holes` comes from `RoundHoleBuilder`, so nine-hole and front/back eighteen-hole ranks stay authoritative.
    init(grossScores: [Int?], holes: [RoundHole], handicapStrokes: Int?) {
        self.holes = holes
        let strokes = holes.map {
            Self.strokes(onHoleRanked: $0.handicap, handicapStrokes: handicapStrokes, holes: holes.count)
        }
        self.strokes = strokes
        netScores = holes.indices.map { index in
            let gross = index < grossScores.count ? grossScores[index] : nil
            return Self.netScore(gross: gross, strokes: strokes[index])
        }
    }

    /// Partial OUT/IN/TOT sums, absent while the segment has no score, like the gross card (MP-ST-04/05).
    var totals: ScoreFormatter.Totals { ScoreFormatter.totals(netScores) }

    /// Net against par on exactly the scored holes, or nil before any score (MP-ST-04).
    var netToPar: Int? {
        guard netScores.contains(where: { $0 != nil }) else { return nil }
        return zip(netScores, holes).reduce(0) { total, pair in
            total + (pair.0.map { $0 - pair.1.par } ?? 0)
        }
    }

    /// Whether this player's/side's entire card is scored, rather than merely having a partial total.
    var isComplete: Bool { !netScores.isEmpty && netScores.allSatisfy { $0 != nil } }

    /// A net score name for entry's NET label (MP-ST-06). Hole numbers are the round's numbers, not array indices.
    /// A net 1 is named relative to par, never a physical ace; an absent hole/score has no name.
    func netScoreName(forHole number: Int) -> ScoreFormatter.ScoreName? {
        guard let index = holes.firstIndex(where: { $0.number == number }), let net = netScores[index] else { return nil }
        return ScoreFormatter.scoreName(toPar: net - holes[index].par)
    }

    /// Spread `handicapStrokes` over `holes` by rank (1 = hardest; MP-ST-02/03). A nil handicap, invalid rank or
    /// empty hole set receives zero. Signed division avoids taking the absolute value of a negative handicap.
    static func strokes(onHoleRanked rank: Int, handicapStrokes: Int?, holes: Int) -> Int {
        guard let handicapStrokes, holes > 0, rank >= 1, rank <= holes else { return 0 }
        let whole = handicapStrokes / holes
        let remainder = handicapStrokes % holes
        if handicapStrokes >= 0 { return whole + (rank <= remainder ? 1 : 0) }
        return whole - (rank > holes + remainder ? 1 : 0)
    }

    /// Gross minus signed strokes, including giving strokes back; nil never becomes a score (MP-ST-04).
    static func netScore(gross: Int?, strokes: Int) -> Int? { gross.map { $0 - strokes } }
}
