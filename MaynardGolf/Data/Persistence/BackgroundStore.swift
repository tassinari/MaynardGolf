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
}

extension BackgroundStore {
    /// Repairs inserted or updated imported identities before the history token advances. Parents are merged first so
    /// children point to surviving owners before their own duplicate rows are removed (IC-DM-06).
    /// `failSave` exercises rollback/retry in tests, like the repositories’ injected save failures.
    func resolveDuplicates(in changes: ModelChanges, failSave: Bool = false) throws -> ModelChanges {
        prepare()
        var repaired = ModelChanges()
        var mergedRounds: [Round] = []
        do {
            try merge(Player.self, changes: changes.only(Player.self), repaired: &repaired) { loser, winner in
                for entry in loser.entries ?? [] { entry.player = winner }
                for score in loser.outsideScores ?? [] { score.player = winner }
                loser.entries = []
                loser.outsideScores = []
            }
            try merge(Round.self, changes: changes.only(Round.self), repaired: &repaired) { loser, winner in
                mergedRounds.append(winner)
                for entry in loser.entries ?? [] { entry.round = winner }
                for team in loser.teams ?? [] { team.round = winner }
                loser.entries = []
                loser.teams = []
            }
            try merge(OutsideCourse.self, changes: changes.only(OutsideCourse.self), repaired: &repaired) { loser, winner in
                for score in loser.scores ?? [] { score.course = winner }
                loser.scores = []
            }
            try merge(RoundEntry.self, changes: changes.only(RoundEntry.self), repaired: &repaired) { loser, winner in
                winner.player = winner.player ?? loser.player
                winner.round = winner.round ?? loser.round
                loser.player = nil
                loser.round = nil
            }
            try merge(RoundTeam.self, changes: changes.only(RoundTeam.self), repaired: &repaired) { loser, winner in
                winner.round = winner.round ?? loser.round
                loser.round = nil
            }
            try merge(OutsideScore.self, changes: changes.only(OutsideScore.self), repaired: &repaired) { loser, winner in
                winner.player = winner.player ?? loser.player
                // Course may be intentionally cleared after deletion; keep the newest value.
                loser.player = nil
                loser.course = nil
            }
            // Incomplete imports must not commit a merged round with conflicting cards.
            for round in mergedRounds { try round.validateInvariants() }
            if modelContext.hasChanges {
                repaired.updated.formUnion(modelContext.changedModelsArray.map(\.persistentModelID))
                if failSave { throw PersistenceError(underlying: "Injected duplicate repair save failure") }
                try modelContext.save()
            }
        } catch {
            modelContext.discardChanges()
            throw error
        }
        return repaired
    }

    /// Snapshot metadata is passed into the pure selector; model instances remain on this actor.
    private func merge<Model: SyncRecord>(_ type: Model.Type, changes: ModelChanges,
                                          repaired: inout ModelChanges, transfer: (Model, Model) -> Void) throws {
        let affected = changes.inserted.union(changes.updated)
        guard !affected.isEmpty else { return }
        let touched = Set(affected.compactMap { (modelContext.model(for: $0) as? Model)?.id })
        let touchedIDs = Array(touched)
        let records = try modelContext.fetch(FetchDescriptor<Model>(predicate: #Predicate { touchedIDs.contains($0.id) }))
        let byKey = Dictionary(uniqueKeysWithValues: records.enumerated().map { (String($0.offset), $0.element) })
        let plan = DuplicateResolver.merges(records.enumerated().map { index, record in
            .init(key: String(index), id: record.id, modifiedAt: record.modifiedAt, stableKey: record.syncRecordID?.uuidString)
        }, touched: touched)
        for merge in plan {
            guard let winner = byKey[merge.winner] else { continue }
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
