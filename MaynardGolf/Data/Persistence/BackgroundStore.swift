//
//  BackgroundStore.swift
//  MaynardGolf
//

import Foundation
import SwiftData

/// The store's background context (DM-SC-07): history passes (DM-SC-09) and duplicate merging
/// after CloudKit imports (`DuplicateResolver`, #94). Only `PersistentIdentifier`s and `Sendable`
/// snapshots go in or out; `@Model` instances never leave the actor.
@ModelActor
actor BackgroundStore {
    /// The author stamped on this context's transactions, so history passes report them to the main context.
    static let author = "background"
    private var deferredRoundIDs: Set<UUID> = []
    private var scannedRoundDuplicates = false

    /// One history pass: what changed, and the token to save afterwards (nil when there was nothing new).
    struct HistoryPass: Sendable {
        let changes: ModelChanges
        let token: DefaultHistoryToken?
    }

    /// Changes in transactions after `token` (all history when nil), skipping those by `excludedAuthor`.
    /// If the token's transaction was pruned (`historyTokenExpired`), it reads all remaining history:
    /// only processed history older than the retention window is pruned, so nothing new is lost.
    func changes(after token: DefaultHistoryToken?, excludingAuthor excludedAuthor: String) throws -> HistoryPass {
        let transactions: [DefaultHistoryTransaction]
        do {
            transactions = try fetchHistory(after: token)
        } catch let error as SwiftDataError where error == .historyTokenExpired {
            transactions = try fetchHistory(after: nil)
        }
        var changes = ModelChanges()
        for transaction in transactions where transaction.author != excludedAuthor {
            for change in transaction.changes {
                switch change {
                case .insert(let insert): changes.inserted.insert(insert.changedPersistentIdentifier)
                case .update(let update): changes.updated.insert(update.changedPersistentIdentifier)
                case .delete(let delete): changes.deleted.insert(delete.changedPersistentIdentifier)
                @unknown default: break
                }
            }
        }
        // Something deleted after an insert in the same pass is just gone.
        changes.inserted.subtract(changes.deleted)
        changes.updated.subtract(changes.deleted)
        return HistoryPass(changes: changes, token: transactions.last?.token)
    }

    private func fetchHistory(after token: DefaultHistoryToken?) throws -> [DefaultHistoryTransaction] {
        var descriptor = HistoryDescriptor<DefaultHistoryTransaction>()
        if let token {
            descriptor.predicate = #Predicate { $0.token > token }
        }
        return try modelContext.fetchHistory(descriptor)
    }

    /// Deletes history older than `date` (DM-SC-09).
    func deleteHistory(before date: Date) throws {
        try modelContext.deleteHistory(HistoryDescriptor<DefaultHistoryTransaction>(
            predicate: #Predicate { $0.timestamp < date }))
    }

    /// Snapshots of the players with these identifiers (or all players when nil), e.g. for handicap work.
    func playerSnapshots(_ ids: Set<PersistentIdentifier>? = nil) throws -> [PlayerSnapshot] {
        try modelContext.fetch(FetchDescriptor<Player>(sortBy: [SortDescriptor(\.createdAt)]))
            .filter { ids?.contains($0.persistentModelID) ?? true }
            .map(PlayerSnapshot.init)
    }

    /// Snapshots of every round, newest first.
    func roundSnapshots() throws -> [RoundSnapshot] {
        try modelContext.fetch(FetchDescriptor<Round>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))
            .map(RoundSnapshot.init)
    }

    /// Stamps this context's author. Call once after creating the actor.
    func prepare() {
        modelContext.author = Self.author
    }
}

/// Stored metadata shared by all six sync entities (IC-DM-06/07).
protocol SyncRecord: PersistentModel {
    var id: UUID { get }
    var modifiedAt: Date? { get set }
    var syncRecordID: UUID? { get set }

    /// Records whose `id` is in `ids`. Each model writes its own `#Predicate` on the concrete type: a predicate
    /// built on a generic `Model: SyncRecord` reaches `id` through this protocol's witness, and in an optimized
    /// build SwiftData can't map that key path to the stored property ("Couldn't find \Player.<computed …>"),
    /// a fatal error on every CloudKit import (#407). Debug builds resolve it, so only optimized tests catch it.
    static func withIDs(_ ids: [UUID]) -> Predicate<Self>
}

extension Player {
    static func withIDs(_ ids: [UUID]) -> Predicate<Player> { #Predicate { ids.contains($0.id) } }
}

extension Round {
    static func withIDs(_ ids: [UUID]) -> Predicate<Round> { #Predicate { ids.contains($0.id) } }
}

extension RoundEntry {
    static func withIDs(_ ids: [UUID]) -> Predicate<RoundEntry> { #Predicate { ids.contains($0.id) } }
}

extension RoundTeam {
    static func withIDs(_ ids: [UUID]) -> Predicate<RoundTeam> { #Predicate { ids.contains($0.id) } }
}

extension OutsideCourse {
    static func withIDs(_ ids: [UUID]) -> Predicate<OutsideCourse> { #Predicate { ids.contains($0.id) } }
}

extension OutsideScore {
    static func withIDs(_ ids: [UUID]) -> Predicate<OutsideScore> { #Predicate { ids.contains($0.id) } }
}

extension BackgroundStore {
    /// Repairs inserted or updated imported identities before the history token advances. Parents are merged first so
    /// children point to surviving owners before their own duplicate rows are removed (IC-DM-06).
    /// `failSave` exercises rollback/retry in tests, like the repositories’ injected save failures.
    func resolveDuplicates(in changes: ModelChanges, failSave: Bool = false) throws -> ModelChanges {
        prepare()
        var repaired = ModelChanges()
        var childChanges = changes
        let priorDeferred = deferredRoundIDs
        do {
            try merge(Player.self, changes: changes.only(Player.self), repaired: &repaired) { loser, winner in
                for entry in loser.entries ?? [] { entry.player = winner }
                for score in loser.outsideScores ?? [] { score.player = winner }
                loser.entries = []
                loser.outsideScores = []
            }
            try merge(Round.self, changes: changes.only(Round.self), extraIDs: deferredRoundIDs,
                      scanAll: !scannedRoundDuplicates, repaired: &repaired, canMerge: { winner, losers in
                let safe = self.roundMergeIsSafe(winner, losers: losers)
                if safe { self.deferredRoundIDs.remove(winner.id) }
                else { self.deferredRoundIDs.insert(winner.id) }
                return safe
            }) { loser, winner in
                childChanges.updated.formUnion(([winner, loser].flatMap { $0.entries ?? [] }).map(\.persistentModelID))
                childChanges.updated.formUnion(([winner, loser].flatMap { $0.teams ?? [] }).map(\.persistentModelID))
                for entry in loser.entries ?? [] { entry.round = winner }
                for team in loser.teams ?? [] { team.round = winner }
                loser.entries = []
                loser.teams = []
            }
            try merge(OutsideCourse.self, changes: changes.only(OutsideCourse.self), repaired: &repaired) { loser, winner in
                for score in loser.scores ?? [] { score.course = winner }
                loser.scores = []
            }
            try merge(RoundEntry.self, changes: childChanges.only(RoundEntry.self), repaired: &repaired,
                      canMerge: { winner, losers in
                !([winner] + losers).contains { $0.round.map { self.deferredRoundIDs.contains($0.id) } ?? false }
            }) { loser, winner in
                winner.player = winner.player ?? loser.player
                winner.round = winner.round ?? loser.round
                loser.player = nil
                loser.round = nil
            }
            try merge(RoundTeam.self, changes: childChanges.only(RoundTeam.self), repaired: &repaired,
                      canMerge: { winner, losers in
                !([winner] + losers).contains { $0.round.map { self.deferredRoundIDs.contains($0.id) } ?? false }
            }) { loser, winner in
                winner.round = winner.round ?? loser.round
                loser.round = nil
            }
            try merge(OutsideScore.self, changes: changes.only(OutsideScore.self), repaired: &repaired) { loser, winner in
                winner.player = winner.player ?? loser.player
                // Course may be intentionally cleared after deletion; keep the newest value.
                loser.player = nil
                loser.course = nil
            }
            scannedRoundDuplicates = true
            if modelContext.hasChanges {
                repaired.updated.formUnion(modelContext.changedModelsArray.map(\.persistentModelID))
                if failSave { throw PersistenceError(underlying: "Injected duplicate repair save failure") }
                try modelContext.save()
            }
        } catch {
            deferredRoundIDs.formUnion(priorDeferred)
            scannedRoundDuplicates = false // retry the whole round scan after a rolled-back save
            modelContext.discardChanges()
            throw error
        }
        return repaired
    }

    /// Check the eventual logical card set before touching inverses. An incomplete/conflicting round
    /// waits independently; other entities and the history token can still make progress. Deferred
    /// identities retry every pass, and a first-pass scan rediscovers them after an app restart.
    private func roundMergeIsSafe(_ winner: Round, losers: [Round]) -> Bool {
        let rounds = [winner] + losers
        let groups = Dictionary(grouping: rounds.flatMap { $0.entries ?? [] }, by: \.id)
        for group in groups.values where group.count > 1 {
            let metadata = group.enumerated().map { index, entry in
                DuplicateResolver.Record(key: String(index), id: entry.id, modifiedAt: entry.modifiedAt, stableKey: entry.syncRecordID?.uuidString)
            }
            if DuplicateResolver.merges(metadata, touched: [group[0].id]).isEmpty { return false }
        }
        let entries = groups.values.compactMap { group in
            group.sorted {
                let left = $0.modifiedAt ?? .distantPast, right = $1.modifiedAt ?? .distantPast
                if left != right { return left > right }
                return ($0.syncRecordID?.uuidString ?? "~") < ($1.syncRecordID?.uuidString ?? "~")
            }.first
        }
        if winner.isTrashed && entries.isEmpty { return true }
        guard (1...4).contains(entries.count),
              entries.map(\.cardPosition).sorted() == Array(0..<entries.count),
              entries.allSatisfy({ $0.strokes.count == winner.holeCount.rawValue }) else { return false }
        let players = entries.compactMap { $0.player?.id }
        guard players.count == entries.count, Set(players).count == entries.count else { return false }
        if winner.effectiveFormat == .match {
            guard entries.allSatisfy({ $0.side == 0 || $0.side == 1 }),
                  (1...3).contains(entries.filter { $0.side == 0 }.count),
                  (1...3).contains(entries.filter { $0.side == 1 }.count),
                  winner.teamFormat != nil || entries.count == 2 else { return false }
        }
        if winner.usesTeamCards {
            let teamGroups = Dictionary(grouping: rounds.flatMap { $0.teams ?? [] }, by: \.id)
            for group in teamGroups.values where group.count > 1 {
                let metadata = group.enumerated().map { index, team in
                    DuplicateResolver.Record(key: String(index), id: team.id, modifiedAt: team.modifiedAt, stableKey: team.syncRecordID?.uuidString)
                }
                if DuplicateResolver.merges(metadata, touched: [group[0].id]).isEmpty { return false }
            }
            let teams = teamGroups.values.compactMap(\.first)
            guard teams.map(\.side).sorted() == [0, 1],
                  teams.allSatisfy({ $0.strokes.count == winner.holeCount.rawValue }),
                  entries.allSatisfy({ $0.strokes.allSatisfy { $0 == nil } }) else { return false }
        }
        return true
    }

    /// Snapshot metadata is passed into the pure selector; model instances remain on this actor.
    private func merge<Model: SyncRecord>(_ type: Model.Type, changes: ModelChanges,
                                          extraIDs: Set<UUID> = [], scanAll: Bool = false,
                                          repaired: inout ModelChanges,
                                          canMerge: (Model, [Model]) -> Bool = { _, _ in true },
                                          transfer: (Model, Model) -> Void) throws {
        let affected = changes.inserted.union(changes.updated)
        guard scanAll || !affected.isEmpty || !extraIDs.isEmpty else { return }
        // Fetch first: model(for:) can return an invalidated fault for a locally deleted import.
        let affectedIDs = Array(affected)
        let imported = try modelContext.fetch(FetchDescriptor<Model>(predicate: #Predicate { affectedIDs.contains($0.persistentModelID) }))
        var touched = Set(imported.map(\.id)).union(extraIDs)
        let touchedIDs = Array(touched)
        // Never `#Predicate { … $0.id … }` on the generic Model here: it traps in optimized builds (#407).
        let records = try modelContext.fetch(scanAll ? FetchDescriptor<Model>() :
            FetchDescriptor<Model>(predicate: Model.withIDs(touchedIDs)))
        if scanAll { touched.formUnion(records.map(\.id)) }
        let byKey = Dictionary(uniqueKeysWithValues: records.enumerated().map { (String($0.offset), $0.element) })
        let plan = DuplicateResolver.merges(records.enumerated().map { index, record in
            .init(key: String(index), id: record.id, modifiedAt: record.modifiedAt, stableKey: record.syncRecordID?.uuidString)
        }, touched: touched)
        for merge in plan {
            guard let winner = byKey[merge.winner] else { continue }
            let losers = merge.losers.compactMap { byKey[$0] }
            guard canMerge(winner, losers) else { continue }
            repaired.updated.insert(winner.persistentModelID)
            for key in merge.losers {
                guard let loser = byKey[key] else { continue }
                transfer(loser, winner)
                repaired.deleted.insert(loser.persistentModelID)
                modelContext.delete(loser)
            }
        }
    }
}
