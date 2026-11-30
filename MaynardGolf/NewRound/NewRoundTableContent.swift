import Foundation

/// A snapshot keeps UIKit index paths tied to the rows displayed when a drag began.
struct NewRoundTableContent: Equatable {
    enum Row: Equatable {
        case player(PlayerSlots.Player)
        case add(PlayerSlots.Destination)
    }

    struct Move: Equatable {
        let id: UUID
        let index: Int
        let side: Int?
    }

    let slots: PlayerSlots
    private(set) var sections: [[Row]]

    init(slots: PlayerSlots) {
        self.slots = slots
        if slots.format == .stroke {
            sections = [slots.positions.enumerated().map { index, player in
                player.map(Row.player) ?? .add(.slot(index))
            }]
        } else {
            sections = (0...1).map { side in
                let players = slots.players.filter { $0.side == side }
                var rows = players.map(Row.player)
                if slots.players.count < 4 && players.count < 3 { rows.append(.add(.side(side))) }
                return rows
            }
        }
    }

    /// Keep UIKit's just-moved row counts consistent until the deferred authoritative reload.
    mutating func relocate(fromRow: Int, section: Int, toRow: Int, destinationSection: Int) {
        let row = sections[section].remove(at: fromRow)
        sections[destinationSection].insert(row, at: min(toRow, sections[destinationSection].count))
    }

    func row(section: Int, row: Int) -> Row? {
        guard sections.indices.contains(section), sections[section].indices.contains(row) else { return nil }
        return sections[section][row]
    }

    /// UITableView supplies a final row index, unlike SwiftUI onMove's pre-removal offset.
    /// Ignore Add rows when translating that index to PlayerSlots' compact player order.
    func move(fromRow: Int, section: Int, toRow: Int, destinationSection: Int) -> Move? {
        guard case .player(let player) = row(section: section, row: fromRow),
              sections.indices.contains(destinationSection), toRow >= 0 else { return nil }
        var destination = sections[destinationSection]
        if section == destinationSection { destination.remove(at: fromRow) }
        let insertion = min(toRow, destination.count)
        let index = destination.prefix(insertion).count { if case .player = $0 { true } else { false } }
        let side: Int? = slots.format == .match ? destinationSection : nil
        var proposed = slots
        guard proposed.move(player.id, to: index, side: side) else { return nil }
        return Move(id: player.id, index: index, side: side)
    }
}
