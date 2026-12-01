import Foundation

/// Match presentation derives only from frozen setup and authoritative score rows (HP-LB-MP-01…05).
/// MatchScoring owns close-out; later gross scores can never change a final tag.
struct MatchLeaderboard: Equatable, Sendable {
    let match: MatchScoring
    let isSingles: Bool

    init?(round: RoundSnapshot, holes: [RoundHole]) {
        guard round.effectiveFormat == .match else { return nil }
        func cards(_ side: Int) -> [MatchScoring.Card] {
            round.scoreRows.filter { $0.side == side }.map { .init(grossScores: $0.strokes, handicapStrokes: $0.handicapStrokes) }
        }
        match = MatchScoring(sideA: cards(0), sideB: cards(1), holes: holes,
                             referenceSide: MatchScoring.Side(rawValue: round.referenceSide ?? 0) ?? .a)
        isSingles = !round.usesTeamCards && round.entries.count == 2
    }

    /// Grouped best-ball cards show a chip only for the leading/winning side (#364).
    func teamTag(for side: Int) -> String? {
        switch match.state {
        case .up(let leader, let lead):
            return side == leader.rawValue ? MatchFormatter.tag(margin: lead) : nil
        case .closed(let winner, _, _), .wonOnLast(let winner, _):
            return side == winner.rawValue ? MatchFormatter.result(match.state) : nil
        case .allSquare, .halved: return nil
        }
    }

    /// Ties belong above both teams rather than implying that either side is ahead (#364).
    var sharedTeamTag: String? {
        switch match.state {
        case .allSquare: String(localized: "All square", comment: "Best-ball match chip when neither team leads.")
        case .halved: MatchFormatter.result(match.state)
        case .up, .closed, .wonOnLast: nil
        }
    }

    /// Singles show only the leader's live tag; larger matches show UP/DN on every side member.
    func tag(for side: Int) -> String? {
        switch match.state {
        case .closed(let winner, _, _), .wonOnLast(let winner, _):
            return side == winner.rawValue ? MatchFormatter.result(match.state) : nil
        case .halved: return MatchFormatter.result(match.state)
        case .allSquare: return MatchFormatter.tag(margin: 0)
        case .up:
            let margin = side == match.referenceSide.rawValue ? match.margin : -match.margin
            return isSingles && margin < 0 ? nil : MatchFormatter.tag(margin: margin)
        }
    }
}
