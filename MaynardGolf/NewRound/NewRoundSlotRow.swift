import MaynardUI
import SwiftUI

/// Player content only; the native table owns reordering and removal (NR-PLY-02, NR-TEE-02…05).
struct NewRoundSlotRow: View {
    let model: NewRoundViewModel
    let card: PlayerSlots.Player
    let index: Int

    var body: some View {
        if let player = model.players.first(where: { $0.id == card.id }) {
            HStack(spacing: DSSpacing.m) {
                PlayerAvatar(name: player.firstName, color: player.color.palette, photo: model.avatar(for: player))
                    .overlay { if player.id == model.marqueePlayerID { Circle().strokeBorder(Color.ds.primaryAction, lineWidth: 3) } }
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(verbatim: player.firstName).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                    Text(verbatim: model.handicapCaption(for: player.id)).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Menu {
                    ForEach(model.tees) { tee in
                        Button { model.setTee(tee.id, for: card.id) } label: {
                            if tee.id == card.tee { Label(tee.name, systemImage: "checkmark") }
                            else { Text(verbatim: tee.name) }
                        }
                        .accessibilityIdentifier("newRound.slot.\(index).tee.\(tee.id.rawValue)")
                    }
                } label: {
                    HStack(spacing: DSSpacing.xs) {
                        if let tee = TeeDot.Tee(rawValue: card.tee.rawValue) { TeeDot(tee) }
                        Text(verbatim: card.tee.localizedName).dsFont(.caption)
                        Image(systemName: "chevron.up.chevron.down").dsFont(.caption)
                    }
                    .foregroundStyle(Color.ds.textPrimary)
                    .padding(.horizontal, DSSpacing.sm).padding(.vertical, DSSpacing.s)
                    .background(Capsule().fill(Color.ds.segmentTrack))
                }
                .accessibilityLabel(Text("Tees for \(player.firstName): \(card.tee.localizedName). Tap to change"))
                .accessibilityIdentifier("newRound.slot.\(index).tee")
            }
            .padding(.vertical, DSSpacing.m)
            .accessibilityElement(children: .contain)
        }
    }
}
