import SwiftUI

/// One outlined side, with a result beneath it; the parent stacks sides when wide chips do not fit.
struct RoundMatchSideChips: View {
    let side: RoundRow.MatchSide
    let usesTiles: Bool
    let showsResult: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DSSpacing.xxs) {
                ForEach(side.scores) { score in
                    PlayerScoreChip(name: score.name, score: score.score,
                                    style: usesTiles ? .tile : .wide,
                                    color: score.color, photo: score.photo, avatars: score.avatars)
                }
            }
            .padding(3)
            .overlay {
                RoundedRectangle(cornerRadius: DSRadius.chipTile)
                    .strokeBorder(Color.ds.tableHeaderBorder, lineWidth: 1)
            }
            if showsResult, let result = side.result {
                Text(verbatim: result).dsFont(.caption).fontWeight(.semibold)
                    .foregroundStyle(Color.ds.matchStatusText)
                    .padding(.horizontal, DSSpacing.s)
                    .background(Capsule().fill(Color.ds.matchStatusBackground))
                    .padding(.top, -2)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
