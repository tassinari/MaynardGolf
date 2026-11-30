import MaynardUI
import SwiftUI

/// Compact side cards expand to the full individual Players panel (HP-LB-MP-02/04, #358).
/// Best ball keeps separate player scores; grouping never creates a shared team score.
struct BestBallLeaderboard: View {
    let model: HolePlayViewModel
    let isShown: Bool

    var body: some View {
        Button(action: model.openPlayers) {
            HStack(alignment: .top, spacing: DSSpacing.s) {
                ForEach([0, 1], id: \.self) { side in
                    let cards = model.cards(onSide: side)
                    if let first = cards.first {
                        VStack(alignment: .leading, spacing: DSSpacing.s) {
                            HStack {
                                Spacer(minLength: 0)
                                if let tag = model.matchTag(for: first) {
                                    MatchTag(text: tag, side: side, isShown: isShown)
                                } else {
                                    // Keep the first score row aligned when only the winner has a final tag (HP-LB-MP-02).
                                    MatchTag(text: MatchFormatter.tag(margin: 0), side: side, isShown: false)
                                        .hidden().accessibilityHidden(true)
                                }
                            }
                            ForEach(cards) { card in
                                HStack(spacing: DSSpacing.xs) {
                                    Text(verbatim: card.firstName)
                                        .dsFont(.caption).fontWeight(.semibold).lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    LeaderboardTotalText(total: model.leaderboardTotal(card), style: .bodyEmphasized)
                                        .fixedSize()
                                    HoleScoreChip(score: model.score(card), size: .grid)
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(verbatim: card.firstName))
                                .accessibilityValue(Text(verbatim: model.matchAccessibilityValue(for: card)))
                                .accessibilityIdentifier(isShown ? "hole.leaderboard.\(card.id)" : "")
                            }
                        }
                        .foregroundStyle(Color.ds.onImagery)
                        .padding(DSSpacing.sm)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .background(RoundedRectangle(cornerRadius: DSRadius.card).fill(Color.ds.onImagery.opacity(0.08)))
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier(isShown ? "leaderboard.side.\(side == 0 ? "a" : "b")" : "")
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Open players", comment: "Hole play: the leaderboard's accessibility label."))
        .accessibilityIdentifier(isShown ? "hole.openPlayers" : "")
        .accessibilityHidden(!isShown)
    }
}
