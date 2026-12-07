import Foundation
import SwiftData

extension MaynardSchemaV1 {
    /// One scramble side's gross card, including a solo side (DM-TM, MP-FMT-03/10, #319).
    /// All stored fields are defaulted or optional for CloudKit; never persist a derived match result.
    @Model
    final class RoundTeam: SyncRecord {
        var id: UUID = UUID()
        /// Last local write, from the repository clock; nil for pre-sync records (IC-DM-06/07).
        var modifiedAt: Date?
        /// Persisted tie-breaker shared across devices; nil on older development records (IC-DM-06).
        var syncRecordID: UUID?
        var side: Int = 0
        private(set) var strokes: [Int?] = []
        var handicapStrokes: Int?
        var round: Round?

        init(id: UUID = UUID(), side: Int, holeCount: HoleCount, handicapStrokes: Int? = nil) {
            self.id = id
            self.syncRecordID = UUID()
            self.side = side
            self.strokes = Array(repeating: nil, count: holeCount.rawValue)
            self.handicapStrokes = handicapStrokes
        }

        /// Same score bounds and one-time round completion as individual cards (DM-RE-06, DM-TM-03).
        func setStrokes(_ value: Int, forHole hole: Int, at date: Date = .now) throws {
            guard (1...12).contains(value) else { throw ScoreError.strokesOutOfRange(value) }
            guard strokes.indices.contains(hole - 1) else { throw ScoreError.holeOutOfRange(hole) }
            var updated = strokes
            updated[hole - 1] = value
            strokes = updated
            round?.completeIfFinished(at: date)
        }

        func strokes(forHole hole: Int) -> Int? { strokes.indices.contains(hole - 1) ? strokes[hole - 1] : nil }
        var isComplete: Bool { !strokes.isEmpty && strokes.allSatisfy { $0 != nil } }
    }
}
