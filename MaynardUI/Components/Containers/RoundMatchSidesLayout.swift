import SwiftUI

/// Divides history-row width by member count, so a 3v1 match has a three-column box and a solo box (DS-CN-04, #385).
/// Native Layout proposals preserve each box's intrinsic height without measuring it through view state.
struct RoundMatchSidesLayout: Layout {
    let memberCounts: [Int]
    private let spacing = DSSpacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let gaps = spacing * CGFloat(subviews.count - 1)
        let weights = memberCounts.map { max(1, $0) }
        let total = max(1, weights.reduce(0, +))
        let perMember = subviews.enumerated().map { index, view in
            view.sizeThatFits(.unspecified).width / CGFloat(weights.indices.contains(index) ? weights[index] : 1)
        }.max() ?? 0
        // Report insufficient width to ViewThatFits, which can stack the sides instead of truncating names.
        let minimum = perMember * CGFloat(total) + gaps
        let width = max(proposal.width ?? minimum, minimum)
        let widths = columnWidths(width: width, count: subviews.count)
        let height = subviews.enumerated().map { index, view in
            view.sizeThatFits(ProposedViewSize(width: widths[index], height: nil)).height
        }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = columnWidths(width: bounds.width, count: subviews.count)
        var x = bounds.minX
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                       proposal: ProposedViewSize(width: widths[index], height: nil))
            x += widths[index] + spacing
        }
    }

    /// Every member gets the same share of the row after the inter-side gaps.
    private func columnWidths(width: CGFloat, count: Int) -> [CGFloat] {
        let weights = (0..<count).map { memberCounts.indices.contains($0) ? max(1, memberCounts[$0]) : 1 }
        let total = max(1, weights.reduce(0, +))
        let available = max(0, width - spacing * CGFloat(max(0, count - 1)))
        return weights.map { available * CGFloat($0) / CGFloat(total) }
    }
}
