import MaynardUI
import SwiftUI

/// A shared compact match state on the collapsed board or Players panel (HP-LB-MP-01/05).
struct MatchTag: View {
    let text: String
    let side: Int?
    let isShown: Bool
    var highlighted = false

    var body: some View {
        Text(verbatim: text).dsFont(.caption).fontWeight(.semibold).foregroundStyle(highlighted ? Color.ds.matchStatusText : Color.ds.onImagery)
            .padding(.horizontal, DSSpacing.s).padding(.vertical, DSSpacing.xxs)
            .background(Capsule().fill(highlighted ? Color.ds.matchStatusBackground : Color.ds.onImagery.opacity(0.12)))
            .accessibilityIdentifier(isShown ? (side.map { "leaderboard.matchTag.\($0)" } ?? "leaderboard.matchTag.shared") : "")
    }
}
