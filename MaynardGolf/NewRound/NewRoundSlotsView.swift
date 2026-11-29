import MaynardUI
import SwiftUI

/// Slot cards and VS divider; all membership and move decisions belong to PlayerSlots (NR-PLY/TM).
struct NewRoundSlotsView: View {
    @Bindable var model: NewRoundViewModel
    let pick: (PlayerSlots.Destination) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.m) {
            SectionHeader(Text("Players"), count: (model.selection.count, 4))
            if model.format == .stroke {
                CardContainer {
                    ForEach(0..<4) { index in
                        if index > 0 { DSDivider() }
                        if let player = model.slots.positions[index] { row(player) }
                        else { add(.slot(index), identifier: "newRound.slot.\(index)") }
                    }
                }
            } else {
                side(0)
                HStack {
                    DSDivider()
                    Text("VS").dsFont(.caption).foregroundStyle(Color.ds.playerOnDark)
                        .padding(.horizontal, DSSpacing.m).padding(.vertical, DSSpacing.xs)
                        .background(Capsule().fill(Color.ds.textPrimary))
                    DSDivider()
                }
                .accessibilityIdentifier("newRound.vs")
                side(1)
            }
        }
    }

    private func side(_ side: Int) -> some View {
        let players = model.slots.players.filter { $0.side == side }
        return CardContainer {
            ForEach(players) { player in
                if player.id != players.first?.id { DSDivider() }
                row(player)
            }
            if !model.isFull && players.count < 3 {
                if !players.isEmpty { DSDivider() }
                add(.side(side), identifier: "newRound.side.\(side == 0 ? "a" : "b").add")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("newRound.side.\(side == 0 ? "a" : "b")")
        .dropDestination(for: String.self) { items, _ in
            guard let value = items.first, let id = UUID(uuidString: value) else { return }
            let last = players.filter { $0.id != id }.count
            withAnimation { _ = model.move(id, to: last, side: side) }
        }
    }

    private func row(_ card: PlayerSlots.Player) -> some View {
        let index = model.slots.positions.firstIndex { $0?.id == card.id } ?? 0
        return NewRoundSlotRow(model: model, card: card, index: index)
            .dropDestination(for: String.self) { items, _ in
                guard let value = items.first, let id = UUID(uuidString: value) else { return }
                let sidePlayers = model.slots.players.filter { $0.side == card.side && $0.id != id }
                let offset = sidePlayers.firstIndex { $0.id == card.id } ?? sidePlayers.count
                withAnimation { _ = model.move(id, to: offset, side: card.side) }
            }
    }

    private func add(_ destination: PlayerSlots.Destination, identifier: String) -> some View {
        Button { pick(destination) } label: {
            HStack(spacing: DSSpacing.m) {
                Image(systemName: "plus").frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4])))
                Text("Add player").dsFont(.bodyEmphasized)
                Spacer()
            }
            .foregroundStyle(Color.ds.primaryAction).padding(.vertical, DSSpacing.m).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier(identifier)
    }
}
