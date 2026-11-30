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
                HStack(spacing: DSSpacing.s) {
                    ForEach(model.cards) { card in row(card, compact: true) }
                }
            } else {
                VStack(spacing: DSSpacing.s) {
                    ForEach(model.cards) { card in row(card, compact: false) }
                }
            }
        }
    }

    private func row(_ card: HolePlayViewModel.Card, compact: Bool) -> some View {
        Button { model.tap(card: card.id) } label: {
            Group {
                if compact {
                    VStack(alignment: .leading, spacing: DSSpacing.s) {
                        HStack {
                            BoardAvatar(model: model, card: card, spot: .twoCard)
                            Spacer(minLength: 0)
                            if let tag = model.matchTag(for: card) { MatchTag(text: tag, side: card.side, isShown: isShown) }
                        }
                        Text(verbatim: card.firstName).dsFont(.bodyEmphasized).lineLimit(1)
                        HStack {
                            LeaderboardTotalText(total: model.leaderboardTotal(card), style: .bodyEmphasized)
                            Spacer(minLength: DSSpacing.s)
                            HoleScoreChip(score: model.score(card))
                        }
                    }
                } else {
                    HStack(spacing: DSSpacing.m) {
                        if !model.usesTeamCards { BoardAvatar(model: model, card: card, spot: .row) }
                        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                            if model.usesTeamCards {
                                ForEach(card.members) { member in Text(verbatim: member.firstName).dsFont(.bodyEmphasized).lineLimit(1) }
                            } else { Text(verbatim: card.firstName).dsFont(.bodyEmphasized).lineLimit(1) }
                            LeaderboardTotalText(total: model.leaderboardTotal(card), style: .bodyEmphasized)
                        }
                        Spacer(minLength: DSSpacing.s)
                        if let tag = model.matchTag(for: card) { MatchTag(text: tag, side: card.side, isShown: isShown) }
                        HoleScoreChip(score: model.score(card))
                    }
                }
            }
            .foregroundStyle(Color.ds.onImagery).padding(DSSpacing.sm).frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: DSRadius.card).fill(Color.ds.onImagery.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Enter score for \(card.firstName)"))
        .accessibilityValue(Text(verbatim: model.matchAccessibilityValue(for: card)))
        .accessibilityIdentifier(isShown ? (model.usesTeamCards ? "leaderboard.side.\(card.side == 1 ? "b" : "a")" : "hole.leaderboard.\(card.id)") : "")
        .accessibilityHidden(!isShown)
    }
}
