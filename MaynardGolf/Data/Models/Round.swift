//
//  Round.swift
//  MaynardGolf
//

import Foundation
import SwiftData

extension MaynardSchemaV1 {
    /// One round at the course, with 1–4 cards while active; Trash may retain an empty orphan (#224).
    ///
    /// `finishedAt` is the only completion fact: there's no stored flag that could disagree with it.
    /// CloudKit-compatible (DM-SC-08): every stored property has a default, no unique constraints.
    @Model
    final class Round: SyncRecord {
        #Index<Round>([\.startedAt], [\.finishedAt], [\.deletedAt])

        /// App-level identity (DM-RD-01); not unique-constrained, for CloudKit.
        var id: UUID = UUID()
        /// Last local write, from the repository clock; nil for pre-sync records (IC-DM-06/07).
        var modifiedAt: Date?
        /// Persisted tie-breaker shared across devices; nil on older development records (IC-DM-06).
        var syncRecordID: UUID?
        /// The course, resolved through `CourseProvider` (DM-RD-02).
        var courseID: String = "MaynardGC"
        /// `HoleCount` raw value, set at tee off and never changed (DM-RD-03). Use `holeCount`.
        private(set) var holeCountRaw: Int = HoleCount.nine.rawValue
        /// Frozen format, handicap policy and reference side (DM-RD-14…19, MP-FMT-06/07).
        var formatRaw: String = RoundFormat.stroke.rawValue
        var teamFormatRaw: String?
        var usesHandicaps: Bool = false
        var allowancePercent: Int = 85
        var referenceSide: Int?
        @Relationship(deleteRule: .cascade, inverse: \RoundTeam.round)
        var teams: [RoundTeam]? = []
        /// The tee time (DM-RD-05). Indexed.
        var startedAt: Date = Date.now
        /// Set once, when the last missing score is saved (DM-RD-06); nil = in progress. Indexed.
        private(set) var finishedAt: Date?
        /// Nil while active; moving to Deleted rounds sets the injected clock's date (#224, DM-RD-12).
        /// Scores and completion facts remain intact until permanent deletion from Trash.
        var deletedAt: Date? = nil
        /// Whether this round is accessible only from Deleted rounds.
        var isTrashed: Bool { deletedAt != nil }
        /// The hole to resume on, 1 … `holeCount` (DM-RD-07).
        var currentHole: Int = 1
        /// The weather's stored fields (DM-RD-08), all nil without weather. Use `weather`.
        ///
        /// Why not one `WeatherSnapshot?` attribute: before iOS 27.2, SwiftData can't read a change to a stored struct
        /// back from history ("Failed to materialize a keypath for weather.condition.condition from Round"). It traps,
        /// and traps again on every launch, because the change stays in history (DM-SC-10).
        var weatherConditionRaw: String?
        var weatherTemperatureF: Int?
        var weatherCapturedAt: Date?
        /// Requested at tee off and added when it arrives; nil until then or if WeatherKit failed (DM-RD-08).
        var weather: WeatherSnapshot? {
            get {
                guard let weatherConditionRaw, let weatherTemperatureF, let weatherCapturedAt else { return nil }
                return WeatherSnapshot(condition: WeatherKind(storedValue: weatherConditionRaw),
                                       temperatureF: weatherTemperatureF, capturedAt: weatherCapturedAt)
            }
            set {
                weatherConditionRaw = newValue?.condition.rawValue
                weatherTemperatureF = newValue?.temperatureF
                weatherCapturedAt = newValue?.capturedAt
            }
        }
        /// The players’ cards, 1–4 while active. Only permanent deletion purges them (DM-RD-09, #224).
        @Relationship(deleteRule: .cascade, inverse: \RoundEntry.round)
        var entries: [RoundEntry]? = []

        init(id: UUID = UUID(), courseID: String = "MaynardGC", holeCount: HoleCount = .nine,
             startedAt: Date = .now, weather: WeatherSnapshot? = nil) {
            self.id = id
            self.syncRecordID = UUID()
            self.courseID = courseID
            self.holeCountRaw = holeCount.rawValue
            self.startedAt = startedAt
            self.weather = weather
        }

        /// Persists an already validated setup (DM-RD-13, MP-FMT-06). Resolve every player before inserting
        /// anything, so a deleted player cannot leave a partially inserted round.
        @discardableResult
        static func start(in context: ModelContext, setup: RoundSetup, startedAt: Date = .now,
                          weather: WeatherSnapshot? = nil) throws -> Round {
            let all = try context.fetch(FetchDescriptor<Player>(sortBy: [SortDescriptor(\.createdAt)]))
            let players = try setup.entries.map { input in
                guard let player = all.first(where: { $0.id == input.playerID }) else { throw RoundError.missingPlayer(input.playerID) }
                return player
            }
            let round = Round(courseID: setup.courseID, holeCount: setup.holeCount, startedAt: startedAt, weather: weather)
            round.formatRaw = setup.format.rawValue
            round.teamFormatRaw = setup.teamFormat?.rawValue
            round.usesHandicaps = setup.usesHandicaps
            round.allowancePercent = setup.allowancePercent
            round.referenceSide = setup.referenceSide
            context.insert(round)
            for (position, input) in setup.entries.enumerated() {
                let entry = RoundEntry(cardPosition: position, holeCount: setup.holeCount)
                entry.tee = input.tee
                entry.side = input.side
                entry.handicapIndexUsed = input.index
                entry.handicapSourceRaw = input.source.rawValue
                entry.courseHandicap = input.courseHandicap
                entry.handicapStrokes = input.handicapStrokes
                entry.strokesOverridden = input.strokesOverridden
                entry.indexOverridden = input.indexOverridden
                context.insert(entry)
                entry.player = players[position]
                entry.round = round
            }
            for input in setup.teams {
                let team = RoundTeam(side: input.side, holeCount: setup.holeCount, handicapStrokes: input.handicapStrokes)
                context.insert(team)
                team.round = round
            }
            return round
        }

        var holeCount: HoleCount { HoleCount(storedValue: holeCountRaw) }
        var format: RoundFormat { RoundFormat(storedValue: formatRaw) }
        var teamFormat: TeamFormat? { teamFormatRaw.flatMap(TeamFormat.init(rawValue:)) }
        /// Losing a side degrades match display/scoring to stroke; ownership stays frozen (DM-RD-19).
        var effectiveFormat: RoundFormat {
            format == .match && !(entries ?? []).contains(where: { $0.side == 0 && $0.player != nil }) ? .stroke :
            format == .match && !(entries ?? []).contains(where: { $0.side == 1 && $0.player != nil }) ? .stroke : format
        }
        /// Fixed at tee off: scramble gross scores belong to teams forever (DM-RE-14, DM-TM).
        var usesTeamCards: Bool { format == .match && teamFormat == .scramble }
        /// Match scoring uses scramble rules only while both sides survive (DM-RD-19).
        var isScramble: Bool { usesTeamCards && effectiveFormat == .match }
        var sortedTeams: [RoundTeam] { (teams ?? []).sorted { $0.side < $1.side } }
        var sharedTee: Tee? {
            let tees = Set((entries ?? []).map(\.tee))
            return tees.count == 1 ? tees.first : nil
        }

        /// Complete once `finishedAt` is set (DM-RD-10).
        var isComplete: Bool { finishedAt != nil }

        /// The opposite of `isComplete` (DM-RD-10).
        var isInProgress: Bool { finishedAt == nil }

        /// Holes scored on every surviving score row, retaining team ownership after fallback (DM-RD-10/19).
        var thru: Int {
            let scores = RoundSnapshot(self).scoreRows.map(\.strokes)
            guard !scores.isEmpty else { return 0 }
            return (0..<holeCount.rawValue).filter { hole in scores.allSatisfy { $0.indices.contains(hole) && $0[hole] != nil } }.count
        }

        /// From tee off to the last score, or nil while in progress (DM-RD-10).
        var duration: TimeInterval? { finishedAt.map { $0.timeIntervalSince(startedAt) } }

        /// The cards in column order (DM-RD-10).
        var sortedEntries: [RoundEntry] { (entries ?? []).sorted { $0.cardPosition < $1.cardPosition } }

        /// Sets `finishedAt` the first time every card has every score (DM-RD-06, DM-TS-14).
        /// Later edits never move it.
        func completeIfFinished(at date: Date) {
            guard finishedAt == nil else { return }
            guard thru == holeCount.rawValue else { return }
            finishedAt = date
        }

        /// Checks DM-RD-13: 1–4 cards, distinct players, card positions 0 … n−1, and one stroke slot per hole.
        func validateInvariants() throws {
            let cards = entries ?? []
            if usesTeamCards {
                guard sortedTeams.map(\.side) == [0, 1] else { throw RoundError.teams }
                guard sortedTeams.allSatisfy({ $0.strokes.count == holeCount.rawValue }) else { throw RoundError.strokesLength }
                guard cards.allSatisfy({ $0.strokes.allSatisfy { $0 == nil } }) else { throw RoundError.individualScoreInScramble }
            }
            if isTrashed && cards.isEmpty { return }
            guard (1...4).contains(cards.count) else { throw RoundError.playerCount(cards.count) }
            let players = cards.compactMap { $0.player?.persistentModelID }
            guard players.count == cards.count, Set(players).count == cards.count else { throw RoundError.duplicatePlayer }
            guard cards.map(\.cardPosition).sorted() == Array(0..<cards.count) else { throw RoundError.cardPositions }
            guard cards.allSatisfy({ $0.strokes.count == holeCount.rawValue }) else { throw RoundError.strokesLength }
            if effectiveFormat == .match {
                guard cards.allSatisfy({ $0.side == 0 || $0.side == 1 }),
                      (1...3).contains(cards.filter { $0.side == 0 }.count),
                      (1...3).contains(cards.filter { $0.side == 1 }.count) else { throw RoundError.sides }
                // A team format remains frozen after deletion even when only 1v1 survives.
                guard teamFormat != nil || cards.count == 2 else { throw RoundError.teamFormat }
            }
        }

        /// Renumbers the remaining cards 0 … n−1, keeping their order (DM-RL-03).
        func repackCardPositions() {
            for (position, entry) in sortedEntries.enumerated() where entry.cardPosition != position {
                entry.cardPosition = position
            }
        }

        /// Active rounds still being played, newest first (DM-RD-11).
        static var inProgressDescriptor: FetchDescriptor<Round> {
            FetchDescriptor(predicate: #Predicate { $0.finishedAt == nil && $0.deletedAt == nil },
                            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        }

        /// Active finished rounds, newest first (DM-RD-11).
        static var completedDescriptor: FetchDescriptor<Round> {
            FetchDescriptor(predicate: #Predicate { $0.finishedAt != nil && $0.deletedAt == nil },
                            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        }
    }
}
