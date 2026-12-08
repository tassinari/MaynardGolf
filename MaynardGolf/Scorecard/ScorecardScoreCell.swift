import MaynardUI
import SwiftUI

/// A square gross mark stays central; readable 5 pt dots and a 13 pt net score annotate the corners (SC-PT-HC-02, #365).
struct ScorecardScoreCell: View {
    let column: ScorecardModel.Column
    let hole: Int
    let par: Int
    let cell: ScorecardModel.Cell
    let markSize: CGFloat
    var showsNetScore = true

    var body: some View {
        ZStack {
            ScoreMark(score: cell.gross, par: par, size: markSize)
            VStack {
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 1) {
                    if cell.dots > 0 {
                        HStack(spacing: 1) { ForEach(0..<cell.dots, id: \.self) { _ in Circle().frame(width: 5, height: 5) } }
                    }
                    Spacer(minLength: 0)
                    if showsNetScore, let net = cell.net { Text(verbatim: net.formatted()).font(.system(size: 13, weight: .semibold)).monospacedDigit() }
                }.padding(.horizontal, 4).padding(.bottom, 3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.ds.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ScorecardViewModel.cellLabel(player: column.firstName, hole: hole, cell: cell, par: par, showsNetScore: showsNetScore)))
        .accessibilityIdentifier("scorecard.cell.\(hole).\(column.displayID)")
    }
}
