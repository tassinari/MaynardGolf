import Foundation
import MaynardUI

/// Entry's signed hole allocation and virtual net score name (HP-ES-HC-01…04, #334).
/// Gross entry bounds/saving remain separate; a virtual net 1 is never a physical ace.
struct ScoreEntryHandicap: Equatable, Sendable {
    let strokes: Int
    let netScore: Int
    let name: ScoreFormatter.ScoreName
    var dotCount: Int { max(0, strokes) }
    /// Gross-entry guidance is shown only when strokes are received on this hole (HP-ES-HC-04; #384).
    var grossScoreHint: String? {
        guard dotCount > 0 else { return nil }
        return String(localized: "Enter gross score, net is calculated.",
                      comment: "Enter score guidance above the gross numeral, only on a hole receiving handicap strokes.")
    }

    var netLabel: String {
        String(localized: "NET \(name.title)", comment: "Enter score: net score name below the gross score name.").localizedUppercase
    }
    var dotLabel: String { Self.dotLabel(for: dotCount) }

    /// Shared spoken label for received strokes next to any score-board name.
    static func dotLabel(for count: Int) -> String {
        String(localized: "\(count) handicap strokes on this hole", comment: "Enter score: number of handicap strokes received on this hole.")
    }

    init?(gross: Int, hole: Int, holes: [RoundHole], handicapStrokes: Int?) {
        guard let index = holes.firstIndex(where: { $0.number == hole }) else { return nil }
        let allocation = StrokeAllocation(grossScores: holes.map { $0.number == hole ? gross : nil }, holes: holes, handicapStrokes: handicapStrokes)
        let strokes = allocation.strokes[index]
        guard strokes != 0, let net = allocation.netScores[index], let name = allocation.netScoreName(forHole: hole) else { return nil }
        self.strokes = strokes
        netScore = net
        self.name = name
    }
}
