import SwiftUI

/// Equal-height side outlines with 3:2 widths for three-versus-one, otherwise equal widths (RD-PL-07).
/// Grid spanning sizes depend on member text widths; explicit shares keep the artboard proportions.
struct RoundResultTeamsLayout: Layout {
    let weights: [CGFloat]
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.reduce(CGFloat.zero) { $0 + $1.sizeThatFits(.unspecified).width }
            + spacing * CGFloat(max(0, subviews.count - 1))
        let widths = widths(available: width, count: subviews.count)
        let height = zip(subviews, widths).map { view, width in
            view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (view, width) in zip(subviews, widths(available: bounds.width, count: subviews.count)) {
            view.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                       proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }

    private func widths(available: CGFloat, count: Int) -> [CGFloat] {
        let shares = (0..<count).map { weights.indices.contains($0) ? max(1, weights[$0]) : 1 }
        let total = max(1, shares.reduce(0, +))
        let usable = max(0, available - spacing * CGFloat(max(0, count - 1)))
        return shares.map { usable * $0 / total }
    }
}
