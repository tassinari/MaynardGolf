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
                    MatchTeamGroup(tag: model.teamMatchTag(for: side), side: side, isShown: isShown, compact: true) {
                        HStack(alignment: .top, spacing: DSSpacing.xs) {
                            ForEach(model.cards(onSide: side)) { card in
                                VStack(spacing: DSSpacing.xxs) {
                                    HandicapName(strokes: model.handicapDotCount(for: card)) {
                                        Text(verbatim: card.firstName)
                                            .dsFont(.caption).fontWeight(.semibold).lineLimit(1)
                                    }
                                    HoleScoreChip(score: model.score(card), size: .grid)
                                }
                                .frame(maxWidth: .infinity)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(verbatim: card.firstName))
                                .accessibilityValue(Text(verbatim: model.matchAccessibilityValue(for: card)))
                                .accessibilityIdentifier(isShown ? "hole.leaderboard.\(card.id)" : "")
                            }
                        }
                        .foregroundStyle(Color.ds.onImagery)
                    }
                    .accessibilityIdentifier(isShown ? "leaderboard.side.\(side == 0 ? "a" : "b")" : "")
                }
            }
            .padding(.top, model.sharedTeamMatchTag == nil ? DSSpacing.s : DSSpacing.xl)
            .overlay(alignment: .top) {
                if let tag = model.sharedTeamMatchTag {
                    MatchTag(text: tag, side: nil, isShown: isShown, highlighted: true)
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
