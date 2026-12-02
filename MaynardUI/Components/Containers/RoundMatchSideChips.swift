import SwiftUI

/// One history side is one gray box, without a joining outline or team avatars (DS-CN-04, HOME-RR-04, #385).
/// Best ball retains individual gross scores; scramble shows member names above its authoritative team score.
struct RoundMatchSideChips: View {
    let side: RoundRow.MatchSide
    let usesTiles: Bool
    let showsResult: Bool
    let resultIdentifier: String
    @ScaledMetric(relativeTo: .caption) private var resultSpace: CGFloat = 8

    var body: some View {
        Group {
            if showsResult, let result = side.result {
                chips
                    .overlay(alignment: .bottom) {
                        RoundMatchResultChip(text: result, identifier: resultIdentifier)
                            .alignmentGuide(.bottom) { $0[VerticalAlignment.center] }
                    }
                    .padding(.bottom, resultSpace)
            } else {
                chips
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

/// The green result capsule; its caller aligns the capsule's center with the gray box's bottom edge (#385).
struct RoundMatchResultChip: View {
    let text: String
    let identifier: String

    var body: some View {
        Text(verbatim: text).dsFont(.caption).fontWeight(.semibold)
            .foregroundStyle(Color.ds.matchStatusText)
            .padding(.horizontal, DSSpacing.s)
            .background(Capsule().fill(Color.ds.matchStatusBackground))
            .accessibilityIdentifier(identifier)
    }
}
