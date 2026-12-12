#if DEBUG
import SwiftUI

/// A failing read boundary for the picker preview; all writes still use the isolated fixture store.
@MainActor
private final class PreviewPickerPlayers: PlayerRepository {
    private let base: PlayerRepository
    init(_ base: PlayerRepository) { self.base = base }
    func allPlayers() throws -> [Player] { try base.allPlayers() }
    func player(id: UUID) throws -> Player? { try allPlayers().first { $0.id == id } }
    func recentPlayers(limit: Int?) throws -> [Player] { throw PreviewFailure() }
    func search(_ text: String) throws -> [Player] { try base.search(text) }
    func create(firstName: String, lastName: String, color: PlayerColor, photoData: Data?, startingIndex: Double?) throws -> Player {
        try base.create(firstName: firstName, lastName: lastName, color: color, photoData: photoData, startingIndex: startingIndex)
    }
    func update(_ player: Player, _ change: (Player) throws -> Void) throws { try base.update(player, change) }
    func delete(_ player: Player) throws { try base.delete(player) }
    func setMarquee(_ id: UUID?) throws { try base.setMarquee(id) }
    func normalizeMarquee() throws { try base.normalizeMarquee() }
    func changes() -> AsyncStream<ModelChanges> { base.changes() }
    /// A deterministic read error for AP-PP-05.
    private struct PreviewFailure: Error {}
}

@MainActor
private func previewPicker(_ fixture: Fixture = .fullHistory, query: String = "", error: Bool = false,
                           dark: Bool = false) -> some View {
    let d = AppDependencies.preview(fixture)
    let m = PickPlayerViewModel(players: error ? PreviewPickerPlayers(d.players) : d.players, handicaps: d.handicaps)
    m.load()
    m.query = query
    let selected = Set(m.all.prefix(1).map(\.id))
    return NavigationStack {
        PickPlayerView(model: m, dependencies: d, selectedIDs: selected)
    }
    .environment(d.router).environment(\.dependencies, d).preferredColorScheme(dark ? .dark : .light)
}
#Preview("Pick player — one in round") { previewPicker() }
#Preview("Pick player — search") { previewPicker(query: "Mark") }
#Preview("Pick player — no match") { previewPicker(query: "zzzz") }
#Preview("Pick player — empty") { previewPicker(.freshInstall) }
#Preview("Pick player — read error") { previewPicker(error: true) }
#Preview("Pick player — Dark") { previewPicker(dark: true) }
#endif
