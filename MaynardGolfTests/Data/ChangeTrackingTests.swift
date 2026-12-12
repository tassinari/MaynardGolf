//
//  ChangeTrackingTests.swift
//  MaynardGolfTests
//

import Foundation
import SwiftData
import Testing
@testable import MaynardGolf

/// Keeps the token in memory.
private final class MemoryTokenStore: HistoryTokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: DefaultHistoryToken?
    private(set) var saves = 0

    func load() -> DefaultHistoryToken? { lock.withLock { token } }
    func save(_ token: DefaultHistoryToken?) { lock.withLock { self.token = token; saves += 1 } }
}

/// DM-TS-36…38: change tracking and the background store. Time-limited: a missing change would
/// otherwise wait forever.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ChangeTrackingTests {
    /// DM-TS-36: a local save is published once, with the changed ids.
    @Test func aLocalSaveIsPublishedOnce() async throws {
        let context = try makeInMemoryContext()
        let tracker = ModelChangeTracker(context: context)
        var changes = tracker.stream().makeAsyncIterator()

        let mark = Player(firstName: "Mark")
        context.insert(mark)
        try context.save()
        let first = try #require(await changes.next())
        #expect(first.inserted == [mark.persistentModelID])
        #expect(first.updated.isEmpty && first.deleted.isEmpty)

        mark.firstName = "Marcus"
        try context.save()
        let second = try #require(await changes.next())
        #expect(second.updated == [mark.persistentModelID]) // the next event is the update, not the insert again
        #expect(second.inserted.isEmpty)

        let id = mark.persistentModelID
        context.delete(mark)
        try context.save()
        #expect(try #require(await changes.next()).deleted == [id])
    }

    @Test func everySubscriberGetsEveryChange() async throws {
        let context = try makeInMemoryContext()
        let tracker = ModelChangeTracker(context: context)
        var a = tracker.stream().makeAsyncIterator()
        var b = tracker.stream().makeAsyncIterator()
        #expect(tracker.subscriberCount == 2)
        let mark = Player(firstName: "Mark")
        context.insert(mark)
        try context.save()
        #expect(await a.next()?.inserted == [mark.persistentModelID])
        #expect(await b.next()?.inserted == [mark.persistentModelID])
        tracker.publish(ModelChanges()) // empty: dropped
    }

    @Test func aStoppedSubscriberIsRemoved() async throws {
        let tracker = ModelChangeTracker(context: try makeInMemoryContext())
        let task = Task { for await _ in tracker.stream() {} }
        while tracker.subscriberCount == 0 { await Task.yield() }
        task.cancel()
        while tracker.subscriberCount > 0 { await Task.yield() }
        #expect(tracker.subscriberCount == 0)
    }

    @Test func changesFilterByModelType() throws {
        let context = try makeInMemoryContext()
        let player = ModelFixtures.player("Mark", in: context)
        let round = try ModelFixtures.completedRound(players: [player], in: context)
        try context.save()
        let all = ModelChanges(inserted: [player.persistentModelID, round.persistentModelID], updated: [round.persistentModelID])
        #expect(all.only(Player.self) == ModelChanges(inserted: [player.persistentModelID]))
        #expect(all.only(Round.self).updated == [round.persistentModelID])
        #expect(all.all.count == 2)
        #expect(ModelChanges().isEmpty && !all.isEmpty)
    }

    @Test func didSaveUserInfoWithoutKeysIsEmpty() {
        #expect(ModelChangeTracker.changes(from: [:]).isEmpty)
    }

    /// DM-TS-37: changes written by another context are found from the saved token once; the main
    /// context's own saves aren't reported twice; the token advances.
    @Test func historyFindsOtherWritersOnce() async throws {
        let store = try TemporaryStore()
        defer { store.remove() }
        let container = try PersistenceController.makeContainer(.file(store.url))
        let tracker = ModelChangeTracker(context: container.mainContext)
        let background = BackgroundStore(modelContainer: container)
        await background.prepare()
        let tokens = MemoryTokenStore()
        let processor = HistoryProcessor(store: background, tracker: tracker, tokens: tokens, retention: nil)

        // The main context's own save: reported by didSave, so the history pass skips it.
        container.mainContext.insert(Player(firstName: "Local"))
        try container.mainContext.save()
        #expect(try await processor.process(now: TestDates.teeOff).isEmpty)

        // A second context standing in for a CloudKit import.
        let importer = ModelContext(container)
        importer.author = "NSCloudKitMirroringDelegate.import"
        let imported = Player(firstName: "Imported")
        importer.insert(imported)
        try importer.save()

        let found = try await processor.process(now: TestDates.teeOff)
        #expect(found.inserted.count == 1)
        #expect(found.inserted.first?.entityName == "Player")
        #expect(tokens.load() != nil)
        #expect(try await processor.process(now: TestDates.teeOff).isEmpty) // processed once

        // An update from the importer is found on the next pass.
        imported.firstName = "Renamed"
        try importer.save()
        #expect(try await processor.process(now: TestDates.teeOff).updated.count == 1)
    }

    /// Weather added after tee off is an update of a saved round (NR-CTA-04). Reading that update back from history
    /// must not trap in SwiftData ("Failed to materialize a keypath for weather.condition.condition from Round"),
    /// whether this phone saved it or CloudKit imported it. The trap only happens before iOS 27.2 (DM-SC-10).
    @Test(arguments: [false, true])
    func historyReadsWeatherAddedAfterTeeOff(imported: Bool) async throws {
        let store = try TemporaryStore()
        defer { store.remove() }
        let container = try PersistenceController.makeContainer(.file(store.url))
        let tracker = ModelChangeTracker(context: container.mainContext)
        let background = BackgroundStore(modelContainer: container)
        await background.prepare()
        let tokens = MemoryTokenStore()
        let processor = HistoryProcessor(store: background, tracker: tracker, tokens: tokens, retention: nil)

        let writer = ModelContext(container)
        writer.author = imported ? "NSCloudKitMirroringDelegate.import" : ModelChangeTracker.localAuthor
        let round = Round(startedAt: TestDates.teeOff)
        writer.insert(round)
        try writer.save()
        try await processor.process(now: TestDates.teeOff)

        let weather = WeatherSnapshot(condition: .rain, temperatureF: 61, capturedAt: TestDates.teeOff)
        round.weather = weather
        try writer.save()
        let found = try await processor.process(now: TestDates.teeOff)
        #expect(found.updated == (imported ? [round.persistentModelID] : []))
        #expect(try await background.roundSnapshots().map(\.weather) == [weather])
    }

    /// IC-DM-06: a history pass repairs imported identities before exposing their changes.
    @Test(arguments: [false, true])
    func historyRepairsDuplicatePlayersBeforePublishing(deferUntilUpdate: Bool) async throws {
        let store = try TemporaryStore()
        defer { store.remove() }
        let container = try PersistenceController.makeContainer(.file(store.url))
        let tracker = ModelChangeTracker(context: container.mainContext)
        let background = BackgroundStore(modelContainer: container)
        await background.prepare()
        let tokens = MemoryTokenStore()
        let processor = HistoryProcessor(store: background, tracker: tracker, tokens: tokens, retention: nil)
        let importer = ModelContext(container)
        importer.author = "import"
        let id = UUID()
        let old = Player(id: id, firstName: "Old")
        let new = Player(id: id, firstName: "New")
        if deferUntilUpdate {
            new.syncRecordID = old.syncRecordID // an indistinguishable imported twin is initially deferred
        } else {
            new.modifiedAt = TestDates.teeOff
        }
        importer.insert(old)
        importer.insert(new)
        try importer.save()
        let oldID = old.persistentModelID
        var changes = try await processor.process(now: TestDates.teeOff)
        if deferUntilUpdate {
            #expect(changes.inserted.count == 2 && changes.deleted.isEmpty)
            new.modifiedAt = TestDates.teeOff
            try importer.save()
            changes = try await processor.process(now: TestDates.teeOff)
            #expect(changes.inserted.isEmpty)
        } else {
            #expect(changes.inserted.count == 1)
        }
        #expect(changes.deleted.contains(oldID))
        #expect(!changes.inserted.contains(oldID))
        #expect(try await background.playerSnapshots().map(\.firstName) == ["New"])
        #expect(tokens.load() != nil)
        // The repair's own transaction is harmless on the next pass, then fully processed.
        try await processor.process(now: TestDates.teeOff)
        #expect(try await processor.process(now: TestDates.teeOff).isEmpty)
    }

    /// DM-TS-37: pruning history doesn't lose the place.
    @Test func pruningKeepsTheToken() async throws {
        let store = try TemporaryStore()
        defer { store.remove() }
        let container = try PersistenceController.makeContainer(.file(store.url))
        let tracker = ModelChangeTracker(context: container.mainContext)
        let background = BackgroundStore(modelContainer: container)
        await background.prepare()
        let tokens = MemoryTokenStore()
        let processor = HistoryProcessor(store: background, tracker: tracker, tokens: tokens,
                                         retention: HistoryProcessor.localRetention)
        let importer = ModelContext(container)
        importer.author = "import"
        importer.insert(Player(firstName: "A"))
        try importer.save()
        // "Now" is far in the future, so everything processed is older than the retention window.
        #expect(try await processor.process(now: .distantFuture).inserted.count == 1)
        #expect(try await processor.process(now: .distantFuture).isEmpty)
    }

    /// Without a retention (a CloudKit-synced store), history is never pruned.
    @Test func noRetentionKeepsHistory() async throws {
        let store = try TemporaryStore()
        defer { store.remove() }
        let container = try PersistenceController.makeContainer(.file(store.url))
        let background = BackgroundStore(modelContainer: container)
        let processor = HistoryProcessor(store: background, tracker: ModelChangeTracker(context: container.mainContext),
                                         tokens: MemoryTokenStore(), retention: nil)
        let importer = ModelContext(container)
        importer.author = "import"
        importer.insert(Player(firstName: "A"))
        try importer.save()
        try await processor.process(now: .distantFuture)
        let all = try await background.changes(after: nil, excludingAuthor: "app")
        #expect(all.changes.inserted.count == 1)
    }

    /// Overlapping passes (a burst of remote-change notifications) publish each change once and never
    /// move the token backwards.
    @Test func overlappingPassesPublishOnce() async throws {
        let store = try TemporaryStore()
        defer { store.remove() }
        let container = try PersistenceController.makeContainer(.file(store.url))
        let tracker = ModelChangeTracker(context: container.mainContext)
        let background = BackgroundStore(modelContainer: container)
        let tokens = MemoryTokenStore()
        let processor = HistoryProcessor(store: background, tracker: tracker, tokens: tokens, retention: nil)
        let importer = ModelContext(container)
        importer.author = "import"
        importer.insert(Player(firstName: "A"))
        try importer.save()

        async let first = processor.process(now: TestDates.teeOff)
        async let second = processor.process(now: TestDates.teeOff)
        async let third = processor.process(now: TestDates.teeOff)
        let results = try await [first, second, third]
        #expect(results.map(\.inserted.count).reduce(0, +) == 1)
        #expect(results.filter { !$0.isEmpty }.count == 1)
    }

    /// DM-TS-38 (part): the background store reads through snapshots; no model leaves the actor.
    @Test func backgroundStoreReturnsSnapshots() async throws {
        let container = try PersistenceController.makeContainer(.inMemory)
        let context = container.mainContext
        let mark = ModelFixtures.player("Mark", in: context, createdAt: ModelFixtures.daysAgo(2))
        let tiger = ModelFixtures.player("Tiger", in: context, createdAt: ModelFixtures.daysAgo(1))
        try ModelFixtures.completedRound(players: [mark, tiger], startedAt: ModelFixtures.daysAgo(3), in: context)
        try ModelFixtures.completedRound(players: [tiger], startedAt: ModelFixtures.daysAgo(1), in: context)
        try context.save()

        let background = BackgroundStore(modelContainer: container)
        #expect(try await background.playerSnapshots().map(\.firstName) == ["Mark", "Tiger"])
        #expect(try await background.playerSnapshots([tiger.persistentModelID]).map(\.firstName) == ["Tiger"])
        let rounds = try await background.roundSnapshots()
        #expect(rounds.map(\.entries.count) == [1, 2]) // newest first
    }

    @Test func userDefaultsTokenStoreRoundTrips() async throws {
        let store = try TemporaryStore()
        defer { store.remove() }
        let container = try PersistenceController.makeContainer(.file(store.url))
        let importer = ModelContext(container)
        importer.author = "import"
        importer.insert(Player(firstName: "A"))
        try importer.save()
        let pass = try await BackgroundStore(modelContainer: container).changes(after: nil, excludingAuthor: "app")
        let token = try #require(pass.token)

        let suite = "MaynardGolfTests.tokens.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tokens = UserDefaultsHistoryTokenStore(defaults: defaults)
        #expect(tokens.load() == nil)
        tokens.save(token)
        #expect(tokens.load() == token)
        tokens.save(nil)
        #expect(tokens.load() == nil)
    }
}


extension ChangeTrackingTests {
    @Test func repairFailureStillPublishesImportsAndKeepsTokenForRetry() async throws {
        let file = try TemporaryStore()
        defer { file.remove() }
        let container = try PersistenceController.makeContainer(.file(file.url))
        let tracker = ModelChangeTracker(context: container.mainContext)
        var stream = tracker.stream().makeAsyncIterator()
        let tokens = MemoryTokenStore()
        var shouldFail = true
        let background = BackgroundStore(modelContainer: container)
        let processor = HistoryProcessor(store: background, tracker: tracker, tokens: tokens, retention: nil, repair: { changes in
            if shouldFail { throw PersistenceError(underlying: "Injected repair failure") }
            return try await background.resolveDuplicates(in: changes)
        })
        let importer = ModelContext(container)
        importer.author = "NSCloudKitMirroringDelegate.import"
        let player = Player(firstName: "Imported")
        importer.insert(player)
        try importer.save()
        for _ in 0..<2 {
            let changes = try await processor.process()
            #expect(changes.inserted.contains(player.persistentModelID))
            #expect(await stream.next() == changes)
            #expect(tokens.load() == nil && tokens.saves == 0)
        }
        shouldFail = false
        let repaired = try await processor.process()
        #expect(await stream.next() == repaired)
        #expect(tokens.load() != nil && tokens.saves == 1)
        #expect(try await processor.process().isEmpty)
    }
}


extension ChangeTrackingTests {
    @Test func locallyDeletedImportDoesNotMaterializeAnInvalidFault() async throws {
        let file = try TemporaryStore()
        defer { file.remove() }
        let container = try PersistenceController.makeContainer(.file(file.url))
        let tracker = ModelChangeTracker(context: container.mainContext)
        let importer = ModelContext(container)
        importer.author = "NSCloudKitMirroringDelegate.import"
        let player = Player(firstName: "Imported then deleted")
        importer.insert(player)
        try importer.save()
        let local = try #require(container.mainContext.fetch(FetchDescriptor<Player>()).first)
        container.mainContext.delete(local)
        try container.mainContext.save()
        let tokens = MemoryTokenStore()
        let processor = HistoryProcessor(store: BackgroundStore(modelContainer: container), tracker: tracker, tokens: tokens, retention: nil)
        _ = try await processor.process()
        #expect(tokens.load() != nil)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Player>()) == 0)
        #expect(try await processor.process().isEmpty)
    }
}
