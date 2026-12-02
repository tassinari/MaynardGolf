import MaynardUI
import SwiftUI

/// The two-player match artboard: avatar over name, inline match status, then the hole score (#371).
struct SinglesMatchCard: View {
    let model: HolePlayViewModel
    let card: HolePlayViewModel.Card
    let isShown: Bool
    var stacksStatus = false

    var body: some View {
        Button { model.tap(card: card.id) } label: {
            HStack(spacing: DSSpacing.sm) {
                VStack(spacing: DSSpacing.xxs) {
                    BoardAvatar(model: model, card: card, spot: .twoCard)
                    HandicapName(strokes: model.handicapDotCount(for: card)) {
                        Text(verbatim: card.firstName)
                            .dsFont(.caption).fontWeight(.semibold).lineLimit(1).truncationMode(.tail)
                            .frame(maxWidth: ScoreBoardState.AvatarSpot.twoCard.diameter)
                    }
                }
                .foregroundStyle(Color.ds.onImagery)
                if stacksStatus {
                    VStack(spacing: DSSpacing.xxs) {
                        status
                        score
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    status
                    score
                }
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

    private var status: some View {
        let tag = model.matchTag(for: card)
        // A blank line keeps the trailing score chips aligned when only one player has a result.
        return Text(verbatim: tag ?? " ")
            .dsFont(.bodyEmphasized).dsNumeric()
            .foregroundStyle(Color.ds.onImageryMatchStatus)
            .lineLimit(1)
            .minimumScaleFactor(SinglesMatchPairLayout.minimumStatusScale)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: stacksStatus ? .center : .leading)
            .accessibilityIdentifier(isShown && tag != nil ? "leaderboard.matchTag.\(card.side ?? 0)" : "")
    }

    private var score: some View {
        HoleScoreChip(score: model.score(card))
            .accessibilityIdentifier(isShown ? "leaderboard.holeScore.\(card.id)" : "")
    }

}
