import MaynardUI
import SwiftUI

/// A shared compact match state on the collapsed board or Players panel (HP-LB-MP-01/05).
struct MatchTag: View {
    let text: String
    let side: Int?
    let isShown: Bool

    var body: some View {
        Text(verbatim: text).dsFont(.caption).fontWeight(.semibold).foregroundStyle(Color.ds.onImagery)
            .padding(.horizontal, DSSpacing.s).padding(.vertical, DSSpacing.xxs)
            .background(Capsule().fill(Color.ds.onImagery.opacity(0.12)))
            .accessibilityIdentifier(isShown ? "leaderboard.matchTag.\(side ?? 0)" : "")
    }
}
