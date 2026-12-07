import Foundation

/// Pure last-writer-wins selection for duplicate app identities (IC-DM-06).
/// Missing timestamps precede dated edits; equal dates use a persisted record UUID shared across devices.
enum DuplicateResolver {
    struct Record: Equatable, Sendable {
        let key: String
        let id: UUID
        let modifiedAt: Date?
        var stableKey: String? = nil
    }

    struct Merge: Equatable, Sendable {
        let winner: String
        let losers: [String]
    }

    /// Only identities touched by an import need repair; unrelated records stay untouched.
    static func merges(_ records: [Record], touched: Set<UUID>) -> [Merge] {
        Dictionary(grouping: records.filter { touched.contains($0.id) }, by: \.id)
            .values.compactMap { group in
                let sorted = group.sorted {
                    let left = $0.modifiedAt ?? .distantPast
                    let right = $1.modifiedAt ?? .distantPast
                    if left != right { return left > right }
                    if $0.stableKey != $1.stableKey {
                        return ($0.stableKey ?? "~") < ($1.stableKey ?? "~")
                    }
                    return $0.key < $1.key
                }
                guard sorted.count > 1 else { return nil }
                let first = sorted[0], second = sorted[1]
                // Never let different devices delete opposite rows based on their local SQLite IDs.
                // An indistinguishable legacy tie waits for a dated edit or an imported record UUID.
                guard first.modifiedAt != second.modifiedAt ||
                        (first.stableKey != nil && first.stableKey != second.stableKey) else { return nil }
                return Merge(winner: sorted[0].key, losers: sorted.dropFirst().map(\.key))
            }.sorted { $0.winner < $1.winner }
    }
}
