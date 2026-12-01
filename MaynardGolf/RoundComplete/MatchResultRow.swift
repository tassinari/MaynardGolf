import MaynardUI
import SwiftUI

/// An ordered singles or team result, without individual scramble scores (RC-MP-01…04, #341).
struct MatchResultRow: View {
    let side: RoundSideSummary
    let avatar: (UUID, Data?) -> UIImage?

    var body: some View {
        HStack(spacing: DSSpacing.m) {
            PlayerAvatarStack(members: side.members.map {
                .init(id: $0.playerID, name: $0.firstName, color: $0.color.palette,
                      photo: avatar($0.playerID, $0.photoData))
            }, size: .l)
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                HStack(spacing: DSSpacing.xs) {
                    Text(verbatim: side.name).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                    if side.isWinner {
                        Image(systemName: "checkmark").font(.body.weight(.semibold))
                            .foregroundStyle(Color.ds.success)
                            .accessibilityLabel(Text("\(side.name), won \(side.result ?? "")", comment: "Match winner check: the side name and final margin."))
                            .accessibilityIdentifier("roundComplete.check.\(side.suffix)")
                    }
                }
                if let gross = side.gross {
                    Text(verbatim: gross.formatted()).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                        .accessibilityIdentifier("roundComplete.teamGross.\(side.suffix)")
                }
                if let net = side.net {
                    Text("Net \(net)", comment: "Player result: the total after frozen handicap strokes.")
                        .dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                        .accessibilityIdentifier("roundComplete.net.side.\(side.suffix)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let result = side.result {
                Text(verbatim: result).dsFont(.bodyEmphasized)
                    .foregroundStyle(side.isWinner ? Color.ds.success : Color.ds.textSecondary)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier("roundComplete.result.\(side.suffix)")
            }
        }
        .frame(minHeight: 72)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("roundComplete.side.\(side.suffix)")
    }
}
