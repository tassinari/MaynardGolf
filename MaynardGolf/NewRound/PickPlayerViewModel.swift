import Foundation
import Observation
import OSLog
import UIKit

/// Repository/handicap boundary for the pushed all-players picker (AP-PP-01…07, #327).
/// Search preserves New round's recency order; picking never changes membership until the parent accepts it.
@MainActor
@Observable
final class PickPlayerViewModel {
    var query = ""
    private(set) var all: [PlayerSnapshot] = []
    private(set) var loadError: String?
    var rows: [PlayerSnapshot] { Self.filter(all, query: query) }
    var hasNoPlayers: Bool { all.isEmpty && loadError == nil }

    @ObservationIgnored private let repository: PlayerRepository
    @ObservationIgnored private let handicaps: HandicapManager
    @ObservationIgnored private let avatars = AvatarCache()
    @ObservationIgnored private let log = Logger(subsystem: "MaynardGolf", category: "PickPlayer")

    init(players: PlayerRepository, handicaps: HandicapManager) {
        repository = players
        self.handicaps = handicaps
    }

    /// Name search ignores case/accents and surrounding whitespace, without changing recency/card order
    /// (AP-PP-02, NR-PLY-05). It includes full names so a first+last query matches naturally.
    static func filter(_ players: [PlayerSnapshot], query: String) -> [PlayerSnapshot] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? players : players.filter { $0.fullName.localizedStandardContains(text) }
    }

    func load() {
        do {
            let players = try repository.recentPlayers(limit: nil)
            var seen = Set<UUID>()
            all = NewRoundViewModel.ordered(players.filter { seen.insert($0.id).inserted }).map(PlayerSnapshot.init)
            loadError = nil
        } catch {
            log.error("Picker couldn't read players: \(String(describing: error), privacy: .public)")
            loadError = String(localized: "The players couldn't be loaded.")
        }
    }

    func observe() async {
        load()
        for await _ in repository.changes() { load() }
    }

    func avatar(_ player: PlayerSnapshot) -> UIImage? { avatars.image(for: player.id, photo: player.photoData) }
    func handicap(_ player: PlayerSnapshot) -> PlayerHandicap { handicaps.handicap(for: player.id) }
    func caption(_ player: PlayerSnapshot) -> String {
        String(localized: "HCP \(handicap(player).displayText())")
    }
}
