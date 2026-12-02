import SwiftUI

/// Side outlines and winning/leading result chips from the All rounds artboard (#376).
struct RoundMatchChips: View {
    let sides: [RoundRow.MatchSide]
    let usesTiles: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Tied sides share a single chip instead of repeating the same result under each outline.
    private var sharedResult: String? {
        guard sides.count > 1, let result = sides.first?.result,
              sides.allSatisfy({ $0.result == result }) else { return nil }
        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: DSSpacing.s) { groups }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: DSSpacing.xs) { groups }
                    VStack(spacing: DSSpacing.s) { groups }
                }
            }
            if let sharedResult {
                Text(verbatim: sharedResult).dsFont(.caption).fontWeight(.semibold)
                    .foregroundStyle(Color.ds.matchStatusText)
                    .padding(.horizontal, DSSpacing.s)
                    .background(Capsule().fill(Color.ds.matchStatusBackground))
                    .padding(.top, -2)
            }
        }
    }

    private var groups: some View {
        ForEach(sides) { side in
            RoundMatchSideChips(side: side, usesTiles: usesTiles, showsResult: sharedResult == nil)
        }
    }
}
