import MaynardUI
import SwiftUI

/// The two-player match artboard: avatar over name, inline match status, then the hole score (#371).
struct SinglesMatchCard: View {
    let model: HolePlayViewModel
    let card: HolePlayViewModel.Card
    let isShown: Bool

    var body: some View {
        Button { model.tap(card: card.id) } label: {
            HStack(spacing: DSSpacing.sm) {
                VStack(spacing: DSSpacing.xxs) {
                    BoardAvatar(model: model, card: card, spot: .twoCard)
                    Text(verbatim: card.firstName)
                        .dsFont(.caption).fontWeight(.semibold)
                        .lineLimit(1).truncationMode(.tail)
                        .frame(maxWidth: ScoreBoardState.AvatarSpot.twoCard.diameter)
                }
                .foregroundStyle(Color.ds.onImagery)
                HStack(spacing: 0) {
                    if let tag = model.matchTag(for: card) {
                        Text(verbatim: tag)
                            .dsFont(.bodyEmphasized).dsNumeric()
                            .foregroundStyle(Color.ds.onImageryMatchStatus)
                            .fixedSize()
                            .accessibilityIdentifier(isShown ? "leaderboard.matchTag.\(card.side ?? 0)" : "")
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HoleScoreChip(score: model.score(card))
                    .accessibilityIdentifier(isShown ? "leaderboard.holeScore.\(card.id)" : "")
            }
            .padding(DSSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.ds.onImagery.opacity(0.08)))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Enter score for \(card.firstName)"))
        .accessibilityValue(Text(verbatim: model.matchAccessibilityValue(for: card)))
        .accessibilityIdentifier(isShown ? "hole.leaderboard.\(card.id)" : "")
        .accessibilityHidden(!isShown)
    }
}
