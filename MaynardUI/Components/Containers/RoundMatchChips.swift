import SwiftUI

/// Match sides and their result chips from the All rounds artboard (DS-CN-04, #376): a chip under the
/// leading/winning side, or one shared chip centered under both when every side has the same result (a live
/// "All square" or a final tie). With a single surviving side its own chip shows the result.
struct RoundMatchChips: View {
    let sides: [RoundRow.MatchSide]
    let usesTiles: Bool
    /// The identifier for a side's result chip (`"a"`, `"b"`) or the shared one (`"shared"`).
    let resultIdentifier: (String) -> String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The result every side shares, when there are two or more sides and they agree.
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
                RoundMatchResultChip(text: sharedResult, identifier: resultIdentifier("shared"))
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
