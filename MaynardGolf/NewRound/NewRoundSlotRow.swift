import MaynardUI
import SwiftUI

/// Player content only; the native table owns reordering and removal (NR-PLY-02, NR-TEE-02…05).
struct NewRoundSlotRow: View {
    let model: NewRoundViewModel
    let card: PlayerSlots.Player
    let index: Int
    /// The table's edit mode, from the cell's configuration state (NR-TEE-03).
    let isReordering: Bool
    @Binding var isDragging: Bool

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
                if !isReordering && !isDragging {
                    HStack(spacing: 0) {
                        ForEach(model.courseTees.reversed()) { option in
                            if let tee = TeeDot.Tee(rawValue: option.id.rawValue) {
                                Button { model.setTee(option.id, for: card.id) } label: {
                                    Circle().fill(Color(tee.fill))
                                        .overlay {
                                            if let ring = tee.ring { Circle().strokeBorder(Color(ring), lineWidth: 1) }
                                        }
                                        .frame(width: 20, height: 20)
                                        .padding(5)
                                        .overlay {
                                            if option.id == card.tee {
                                                Circle().strokeBorder(tee == .white ? Color.ds.textPrimary : Color(tee.fill), lineWidth: 1.5)
                                            }
                                        }
                                        .frame(width: 36, height: DSTouchTarget.minimum)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(verbatim: option.localizedName))
                                .accessibilityAddTraits(option.id == card.tee ? .isSelected : [])
                                .accessibilityIdentifier("newRound.slot.\(index).tee.\(option.id.rawValue)")
                            }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text("Tees for \(player.firstName): \(card.tee.localizedName). Tap to change"))
                    .accessibilityIdentifier("newRound.slot.\(index).tee")
                }
            }
            // Hiding tees must not resize a row while UIKit is moving it.
            .frame(minHeight: DSTouchTarget.minimum)
            .padding(.vertical, DSSpacing.m)
            .accessibilityElement(children: .contain)
        }
    }
}

#if DEBUG
@MainActor
private func previewSlot(reordering: Bool = false, dragging: Bool = false, dark: Bool = false) -> some View {
    let dependencies = AppDependencies.preview(.marquee)
    let model = NewRoundViewModel(dependencies: dependencies)
    model.load()
    return CardContainer {
        if let card = model.slots.players.first {
            NewRoundSlotRow(model: model, card: card, index: 0,
                            isReordering: reordering, isDragging: .constant(dragging))
        }
    }
    .padding(DSSpacing.gutter)
    .background(Color.ds.background)
    .preferredColorScheme(dark ? .dark : .light)
}
#Preview("Inline tee selection") { previewSlot() }
#Preview("Reorder hides tees") { previewSlot(reordering: true) }
#Preview("Native drag hides tees") { previewSlot(dragging: true) }
#Preview("Inline tees / Dark") { previewSlot(dark: true) }
#endif
