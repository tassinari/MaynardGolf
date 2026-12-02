import SwiftUI

/// Match sides in single boxes, with a result centered on the winning box's bottom edge (DS-CN-04, #385).
/// A tie or level live match shares one result between the sides; a surviving side keeps its own result.
struct RoundMatchChips: View {
    let sides: [RoundRow.MatchSide]
    let usesTiles: Bool
    /// The identifier for a side's result chip (`"a"`, `"b"`) or the shared one (`"shared"`).
    let resultIdentifier: (String) -> String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var resultSpace: CGFloat = 8

    private var sharedResult: String? {
        guard sides.count > 1, let result = sides.first?.result,
              sides.allSatisfy({ $0.result == result }) else { return nil }
        return result
    }

    var body: some View {
        if let sharedResult {
            sideGroups
                .overlay(alignment: .bottom) {
                    RoundMatchResultChip(text: sharedResult, identifier: resultIdentifier("shared"))
                        .alignmentGuide(.bottom) { $0[VerticalAlignment.center] }
                }
                .padding(.bottom, resultSpace)
        } else {
            sideGroups
        }
    }

    private var sideGroups: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: DSSpacing.s) { groups }
            } else {
                ViewThatFits(in: .horizontal) {
                    RoundMatchSidesLayout(memberCounts: sides.map(\.memberCount)) { groups }
                    VStack(spacing: DSSpacing.s) { groups }
                }
            }
        }
    }

    private var groups: some View {
        ForEach(sides) { side in
            RoundMatchSideChips(side: side, usesTiles: usesTiles, showsResult: sharedResult == nil,
                                resultIdentifier: resultIdentifier(side.id == 0 ? "a" : "b"))
        }
    }
}
