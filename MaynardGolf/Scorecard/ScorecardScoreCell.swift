import MaynardUI
import SwiftUI

/// Gross mark stays central; allocated dots and net annotate the bottom corners (SC-PT-HC-02).
struct ScorecardScoreCell: View {
    let column: ScorecardModel.Column
    let hole: Int
    let par: Int
    let cell: ScorecardModel.Cell
    let markSize: CGFloat

    var body: some View {
        ZStack {
            ScoreMark(score: cell.gross, par: par, size: markSize)
            VStack {
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 1) {
                    if cell.dots > 0 {
                        HStack(spacing: 1) { ForEach(0..<cell.dots, id: \.self) { _ in Circle().frame(width: 2, height: 2) } }
                    }
                    Spacer(minLength: 0)
                    if let net = cell.net { Text(verbatim: net.formatted()).font(.system(size: 9, weight: .semibold)).monospacedDigit() }
                }.padding(.horizontal, 2).padding(.bottom, 1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.ds.textSecondary)
        .overlay { if cell.isWinning { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.ds.success, lineWidth: 1) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ScorecardViewModel.cellLabel(player: column.firstName, hole: hole, cell: cell, par: par)))
        .accessibilityIdentifier("scorecard.cell.\(hole).\(column.displayID)")
    }
}
