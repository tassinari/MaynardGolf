import SwiftUI

/// One history side is one gray box, without a joining outline or team avatars (DS-CN-04, HOME-RR-04, #385).
/// Best ball retains individual gross scores; scramble shows member names above its authoritative team score.
struct RoundMatchSideChips: View {
    let side: RoundRow.MatchSide
    let usesTiles: Bool
    let showsResult: Bool
    let resultIdentifier: String
    var body: some View {
        VStack(spacing: DSSpacing.xxs) {
            chips
            if showsResult, let result = side.result {
                RoundMatchResultChip(text: result, identifier: resultIdentifier)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var chips: some View {
        if usesTiles {
            HStack(alignment: .top, spacing: DSSpacing.xxs) {
                ForEach(side.scores) { score in
                    VStack(spacing: 1) {
                        if score.avatars.isEmpty {
                            Text(verbatim: score.name).dsFont(.caption).fontWeight(.semibold)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        } else {
                            HStack(spacing: DSSpacing.xxs) {
                                ForEach(score.avatars) { member in
                                    Text(verbatim: member.name).dsFont(.caption).fontWeight(.semibold)
                                        .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                                }
                            }
                        }
                        Text(verbatim: "\(score.score)").dsFont(score.avatars.isEmpty ? .chipScore : .chipScoreWide)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(Color.ds.textPrimary)
            .padding(.vertical, DSSpacing.xs)
            .padding(.horizontal, DSSpacing.xxs)
            .background(RoundedRectangle(cornerRadius: DSRadius.chipTile, style: .continuous).fill(Color.ds.chipFill))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(resultIdentifier.isEmpty ? "" : "box.\(resultIdentifier)")
        } else {
            HStack(spacing: DSSpacing.xxs) {
                ForEach(side.scores) { score in
                    PlayerScoreChip(name: score.name, score: score.score, style: .wide,
                                    color: score.color, photo: score.photo, avatars: score.avatars)
                }
            }
            .accessibilityIdentifier(resultIdentifier.isEmpty ? "" : "box.\(resultIdentifier)")
        }
    }
}

/// Solid green history result, separated from its gray score box (#389).
struct RoundMatchResultChip: View {
    let text: String
    let identifier: String

    var body: some View {
        Text(verbatim: text).dsFont(.historyMatchResult)
            .foregroundStyle(Color.ds.historyMatchResultText)
            .padding(.horizontal, 10)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.ds.historyMatchResultBackground))
            .accessibilityIdentifier(identifier)
    }
}
