import SwiftUI

/// One match side's chips, with its result beneath them (DS-CN-04, #376). Best-ball sides are outlined, as in the
/// All rounds artboard's Oct 18 and Oct 4 rows; singles and scramble sides are plain wide chips, as in its Oct 11 row,
/// so two of them still fit side by side.
struct RoundMatchSideChips: View {
    let side: RoundRow.MatchSide
    let usesTiles: Bool
    let showsResult: Bool
    /// The result chip's identifier, "" for none.
    let resultIdentifier: String

    var body: some View {
        VStack(spacing: 0) {
            chips
            if showsResult, let result = side.result {
                RoundMatchResultChip(text: result, identifier: resultIdentifier)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var chips: some View {
        let row = HStack(spacing: DSSpacing.xxs) {
            ForEach(side.scores) { score in
                PlayerScoreChip(name: score.name, score: score.score,
                                style: usesTiles ? .tile : .wide,
                                color: score.color, photo: score.photo, avatars: score.avatars)
            }
        }
        if side.isOutlined {
            row.padding(3)
                .overlay {
                    RoundedRectangle(cornerRadius: DSRadius.chipTile)
                        .strokeBorder(Color.ds.tableHeaderBorder, lineWidth: 1)
                }
        } else {
            row
        }
    }
}

/// The green result capsule ("1UP", "3&2", "All square", "Halfed") that overlaps the bottom of the chips above it.
struct RoundMatchResultChip: View {
    let text: String
    let identifier: String

    var body: some View {
        Text(verbatim: text).dsFont(.caption).fontWeight(.semibold)
            .foregroundStyle(Color.ds.matchStatusText)
            .padding(.horizontal, DSSpacing.s)
            .background(Capsule().fill(Color.ds.matchStatusBackground))
            .padding(.top, -2)
            .accessibilityIdentifier(identifier)
    }
}
