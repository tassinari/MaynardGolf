import MaynardUI
import SwiftUI

/// A shared compact match state on the collapsed board or Players panel (HP-LB-MP-01/05).
struct MatchTag: View {
    let text: String
    let side: Int?
    let isShown: Bool
    var highlighted = false
    /// Compact round cards use the deep-green result treatment from the #395 artboards.
    var usesCardColors = false

    var body: some View {
        Text(verbatim: text).dsFont(.caption).fontWeight(usesCardColors ? .bold : .semibold)
            .foregroundStyle(highlighted ? (usesCardColors ? Color.ds.historyMatchResultText : Color.ds.matchStatusText) : Color.ds.onImagery)
            .padding(.horizontal, DSSpacing.s).padding(.vertical, DSSpacing.xxs)
            .background(Capsule().fill(highlighted ? (usesCardColors ? Color.ds.historyMatchResultBackground : Color.ds.matchStatusBackground) : Color.ds.onImagery.opacity(0.12)))
            .accessibilityIdentifier(isShown ? (side.map { "leaderboard.matchTag.\($0)" } ?? "leaderboard.matchTag.shared") : "")
    }
}
