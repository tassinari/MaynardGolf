import Foundation

/// Four setup positions and their per-player tees (NR-PLY, NR-TM, NR-TEE). This pure value owns
/// membership/order so drag, picker and Tee off all enforce the same limits without persistence.
struct PlayerSlots: Equatable, Sendable {
    /// A golfer's stable identity and round-local tee/side, retained across moves (NR-PLY-03, NR-TEE-04).
    struct Player: Equatable, Sendable, Identifiable {
        let id: UUID
        var tee: Tee
        var side: Int?
    }

    /// A stroke position or a match side that an empty row's picker must fill (NR-PLY-06).
    enum Destination: Hashable, Sendable { case slot(Int), side(Int) }

    private(set) var positions: [Player?] = Array(repeating: nil, count: 4)
    private(set) var format: RoundFormat
    var players: [Player] { positions.compactMap { $0 } }
    var canStart: Bool { format == .stroke ? !players.isEmpty : [0, 1].allSatisfy { side in players.contains { $0.side == side } } }
    var showsTeamFormat: Bool { format == .match && players.count > 2 }
    var nextDestination: Destination? {
        guard players.count < 4 else { return nil }
        if format == .match { return .side(players.filter { $0.side == 0 }.count <= players.filter { $0.side == 1 }.count ? 0 : 1) }
        return positions.firstIndex(where: { $0 == nil }).map(Destination.slot)
    }

    init(format: RoundFormat = .stroke, marqueeID: UUID? = nil, tee: Tee = .white) {
        self.format = format
        if let marqueeID { positions[0] = Player(id: marqueeID, tee: tee, side: format == .match ? 0 : nil) }
    }

    mutating func setFormat(_ format: RoundFormat) {
        guard self.format != format else { return }
        self.format = format
        let cards = players
        let split = (cards.count + 1) / 2
        replace(cards.enumerated().map { index, player in
            Player(id: player.id, tee: player.tee, side: format == .match ? (index < split ? 0 : 1) : nil)
        })
    }

    @discardableResult
    mutating func add(_ id: UUID, tee: Tee, to destination: Destination) -> Bool {
        guard players.count < 4, !players.contains(where: { $0.id == id }) else { return false }
        switch (format, destination) {
        case (.stroke, .slot(let index)):
            guard positions.indices.contains(index), positions[index] == nil else { return false }
            positions[index] = Player(id: id, tee: tee, side: nil)
        case (.match, .side(let side)):
            guard (0...1).contains(side), players.filter({ $0.side == side }).count < 3 else { return false }
            replace((players + [Player(id: id, tee: tee, side: side)]).sorted { $0.side == 0 && $1.side == 1 })
        default: return false
        }
        return true
    }

    mutating func remove(_ id: UUID) {
        positions = positions.map { $0?.id == id ? nil : $0 }
        if format == .match { replace(players) }
    }

    mutating func setTee(_ tee: Tee, for id: UUID) {
        guard let index = positions.firstIndex(where: { $0?.id == id }) else { return }
        positions[index]?.tee = tee
    }

    /// `index` is the final position within the destination side (or stroke card). Cross-side moves
    /// may never empty the source or create a four-player side; refused moves leave everything intact.
    @discardableResult
    mutating func move(_ id: UUID, to index: Int, side: Int? = nil) -> Bool {
        guard var player = players.first(where: { $0.id == id }), index >= 0 else { return false }
        if format == .match {
            guard let side, (0...1).contains(side) else { return false }
            if player.side != side {
                guard players.filter({ $0.side == player.side }).count > 1,
                      players.filter({ $0.side == side }).count < 3 else { return false }
            }
            player.side = side
        } else if side != nil { return false }
        var destination = players.filter { $0.id != id && $0.side == player.side }
        guard index <= destination.count else { return false }
        destination.insert(player, at: index)
        if format == .stroke { replace(destination) }
        else { replace((player.side == 0 ? destination : players.filter { $0.side == 0 && $0.id != id }) +
                       (player.side == 1 ? destination : players.filter { $0.side == 1 && $0.id != id })) }
        return true
    }

    /// Resolves a row's upper/lower half to a final insertion point, excluding the dragged card first.
    /// A nil target appends to a card/empty-row drop target; move still enforces side limits (NR-PLY/TM).
    @discardableResult
    mutating func drop(_ id: UUID, on target: UUID? = nil, after: Bool = false, side: Int? = nil) -> Bool {
        let remaining = players.filter { $0.id != id && $0.side == side }
        let insertion: Int
        if let target {
            guard let index = remaining.firstIndex(where: { $0.id == target }) else { return false }
            insertion = index + (after ? 1 : 0)
        } else { insertion = remaining.count }
        return move(id, to: insertion, side: side)
    }

    private mutating func replace(_ players: [Player]) {
        positions = players.map(Optional.some) + Array(repeating: nil, count: 4 - players.count)
    }
}
