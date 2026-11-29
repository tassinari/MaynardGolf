import MaynardUI
import SwiftUI

/// A whole-row pick target with a manager index and explicit already-in-round status (AP-PP-03).
struct PickPlayerRow: View {
    let player: PlayerSnapshot
    let model: PickPlayerViewModel
    let inRound: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: DSSpacing.m) {
                PlayerAvatar(name: player.firstName, color: player.color.palette, photo: model.avatar(player))
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(verbatim: player.firstName).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                    Text(verbatim: model.caption(player)).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                }
                Spacer()
                if inRound { Text("In round").dsFont(.body).foregroundStyle(Color.ds.textSecondary) }
                else { Text("Add").dsFont(.bodyEmphasized).foregroundStyle(Color.ds.link) }
            }
            .padding(.vertical, DSSpacing.m).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(inRound)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: model.handicap(player).accessibilityNote ?? ""))
        .accessibilityIdentifier("pickPlayer.row.\(player.id)")
    }
}
