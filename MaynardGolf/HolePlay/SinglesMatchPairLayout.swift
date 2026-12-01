import MaynardUI
import SwiftUI

/// Lets ViewThatFits choose once for both tiles, allowing inline text to use its existing scale range.
/// Plain HStack ideal sizing would stack even when the scaled result still fits (#373).
struct SinglesMatchPairLayout: Layout {
    static let minimumStatusScale: CGFloat = 0.65

    /// Only the status can shrink; avatar, chip, gaps and padding retain their reference sizes.
    static func minimumWidth(idealCardWidth: CGFloat) -> CGFloat {
        let fixed = ScoreBoardState.AvatarSpot.twoCard.diameter + HoleScoreChip.Size.card.side + 4 * DSSpacing.sm
        let status = max(0, idealCardWidth - fixed)
        return 2 * (fixed + status * minimumStatusScale) + DSSpacing.s
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let idealCardWidth = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let minimum = Self.minimumWidth(idealCardWidth: idealCardWidth)
        let width = proposal.width.flatMap { $0.isFinite ? max($0, minimum) : nil } ?? minimum
        let column = (width - DSSpacing.s) / 2
        let height = subviews.map { $0.sizeThatFits(.init(width: column, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = (bounds.width - DSSpacing.s) / 2
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (column + DSSpacing.s), y: bounds.minY),
                          anchor: .topLeading, proposal: .init(width: column, height: bounds.height))
        }
    }
}
