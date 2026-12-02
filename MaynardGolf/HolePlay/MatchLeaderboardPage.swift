import MaynardUI
import SwiftUI

/// Match cards keep side/card order; scramble names stack on their one authoritative side row (HP-LB-MP).
struct MatchLeaderboardPage: View {
    let model: HolePlayViewModel
    let isShown: Bool

    var body: some View {
        Group {
            if model.leaderboardLayout == .matchPlayers {
                BestBallLeaderboard(model: model, isShown: isShown)
            } else if model.leaderboardLayout == .matchSingles {
                ViewThatFits(in: .horizontal) {
                    SinglesMatchPairLayout {
                        ForEach(model.cards) { card in
                            SinglesMatchCard(model: model, card: card, isShown: isShown)
                        }
                    }
                    HStack(spacing: DSSpacing.s) {
                        ForEach(model.cards) { card in
                            SinglesMatchCard(model: model, card: card, isShown: isShown, stacksStatus: true)
                        }
                    }
                }
            } else {
                VStack(spacing: DSSpacing.s) {
                    ForEach(model.cards) { card in row(card) }
                }
            }
        }
    }

    private func row(_ card: HolePlayViewModel.Card) -> some View {
        Button { model.tap(card: card.id) } label: {
            HStack(spacing: DSSpacing.m) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(Array(card.members.enumerated()), id: \.element.id) { index, member in
                        // A scramble receives strokes once per team card, beside its first name.
                        HandicapName(strokes: index == 0 ? model.handicapDotCount(for: card) : 0) {
                            Text(verbatim: member.firstName).dsFont(.bodyEmphasized).lineLimit(1)
                        }
                    }
                    LeaderboardTotalText(total: model.leaderboardTotal(card), style: .bodyEmphasized)
                }
                Spacer(minLength: DSSpacing.s)
                if let tag = model.matchTag(for: card) { MatchTag(text: tag, side: card.side, isShown: isShown) }
                HoleScoreChip(score: model.score(card))
            }
            .foregroundStyle(Color.ds.onImagery).padding(DSSpacing.sm).frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: DSRadius.card).fill(Color.ds.onImagery.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Enter score for \(card.firstName)"))
        .accessibilityValue(Text(verbatim: model.matchAccessibilityValue(for: card)))
        .accessibilityIdentifier(isShown ? "leaderboard.side.\(card.side == 1 ? "b" : "a")" : "")
        .accessibilityHidden(!isShown)
    }
}
