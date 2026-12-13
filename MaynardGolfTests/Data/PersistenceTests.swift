//
//  PersistenceTests.swift
//  MaynardGolfTests
//

import CloudKit
import CoreData
import Foundation
import SwiftData
import Testing
@testable import MaynardGolf

/// DM-TS-50, 60, 61 and the CloudKit compatibility check (DM-TS-16, IC-TS-01).
@MainActor
struct PersistenceTests {
    @Test func schemaIsTheBaselineWithNoStages() {
        #expect(MaynardSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(MaynardSchemaV1.models.map { String(describing: $0) } == ["Player", "Round", "RoundEntry", "RoundTeam", "OutsideCourse", "OutsideScore"])
        #expect(MaynardMigrationPlan.schemas.count == 1)
        #expect(MaynardMigrationPlan.stages.isEmpty)
        #expect(PersistenceController.storeFileName == "MaynardGolf.store")
    }

    /// DM-SC-09: the CloudKit-synced live store never prunes history; the others keep a week.
    @Test func historyRetentionComesFromTheConfiguration() throws {
        #expect(PersistenceController.Configuration.live.historyRetention == nil)
        #expect(PersistenceController.Configuration.liveLocal.historyRetention == nil)
        #expect(PersistenceController.Configuration.inMemory.historyRetention == HistoryProcessor.localRetention)
        #expect(PersistenceController.Configuration.file(URL(filePath: "/tmp/x.store")).historyRetention == HistoryProcessor.localRetention)
        #expect(PersistenceController.Configuration.seeded(.onePlayer).historyRetention == HistoryProcessor.localRetention)
        #expect(PersistenceController.Configuration.preview(.onePlayer).historyRetention == HistoryProcessor.localRetention)
    }

    @Test func hostedUnitTestsUseAnOfflineLaunch() {
        let arguments = LaunchArguments.forAppLaunch(environment: ["XCTestConfigurationFilePath": "/test.xctestconfiguration"])
        #expect(!LaunchArguments([]).initializeCloudKitSchema)
        #expect(LaunchArguments(["-initializeCloudKitSchema"]).initializeCloudKitSchema)
        #expect(arguments.isUITest)
        #expect(arguments.seed == .freshInstall)
        #expect(!LaunchArguments.forAppLaunch(environment: [:]).isUITest)
    }

    /// IC-TS-05: configuration inspection never opens the live store or calls iCloud.
    @Test func cloudKitIsExplicitAndOnlyLive() throws {
        let local = try PersistenceController.modelConfiguration(.liveLocal)
        #expect(local.cloudKitContainerIdentifier == nil)
        #expect(local.url == (try PersistenceController.liveStoreURL()))
        let live = try PersistenceController.modelConfiguration(.live)
        #expect(live.cloudKitContainerIdentifier == "iCloud.org.tassinari.MaynardGolf")
        for configuration: PersistenceController.Configuration in [.inMemory, .file(URL(filePath: "/tmp/test.store")), .seeded(.freshInstall), .preview(.onePlayer)] {
            #expect(try PersistenceController.modelConfiguration(configuration).cloudKitContainerIdentifier == nil)
        }
    }

    @Test func theLiveStoreIsInApplicationSupport() throws {
        let url = try PersistenceController.liveStoreURL()
        #expect(url.lastPathComponent == "MaynardGolf.store")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Application Support")
    }

    /// DM-TS-50: a new store starts empty and keeps what's written when reopened.
    @Test func aNewStoreStartsEmptyAndReopens() throws {
        let store = try TemporaryStore()
        defer { store.remove() }
        do {
            let context = try makeContext(.file(store.url))
            #expect(try context.fetchCount(FetchDescriptor<Player>()) == 0)
            #expect(try context.fetchCount(FetchDescriptor<Round>()) == 0)
            try ModelFixtures.completedRound(players: [ModelFixtures.player("Mark", in: context)], in: context)
            try context.save()
        }
        let reopened = try makeContext(.file(store.url))
        #expect(try reopened.fetch(FetchDescriptor<Player>()).map(\.firstName) == ["Mark"])
        #expect(try reopened.fetchCount(FetchDescriptor<RoundEntry>()) == 1)
    }

    /// DM-TS-60: containers are isolated from each other.
    @Test func containersDontShareData() throws {
        let a = try makeContext(.inMemory)
        let b = try makeContext(.inMemory)
        a.insert(Player(firstName: "OnlyInA"))
        try a.save()
        #expect(try b.fetchCount(FetchDescriptor<Player>()) == 0)

        let seeded = try makeContext(.seeded(.twoPlayers))
        let preview = try makeContext(.preview(.twoPlayers))
        seeded.insert(Player(firstName: "Extra"))
        try seeded.save()
        #expect(try seeded.fetchCount(FetchDescriptor<Player>()) == 3)
        #expect(try preview.fetchCount(FetchDescriptor<Player>()) == 2)
    }

    /// DM-TS-61: a container failure becomes the error state, and Retry calls the factory again.
    @Test func aFailureIsAStateAndRetryTriesAgain() throws {
        let factory = FlakyFactory()
        let loader = PersistenceLoader { try factory.make() }
        guard case .loading = loader.state else { Issue.record("starts loading"); return }
        loader.load()
        guard case .failed(let failure) = loader.state else { Issue.record("expected failure"); return }
        #expect(failure.underlying.contains("Broken"))
        factory.shouldFail = false
        loader.load()
        guard case .ready = loader.state else { Issue.record("expected ready after retry"); return }
        #expect(factory.attempts == 2)
    }

    /// IC-TS-01: every model can sync through CloudKit (DM-SC-08).
    @Test func everyModelIsCloudKitCompatible() {
        let schema = Schema(versionedSchema: MaynardSchemaV1.self)
        #expect(schema.entities.count == 6)
        for entity in schema.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name) has a unique constraint")
            for attribute in entity.attributes {
                #expect(!attribute.isUnique, "\(entity.name).\(attribute.name) is unique")
                #expect(attribute.isOptional || attribute.defaultValue != nil,
                        "\(entity.name).\(attribute.name) needs a default or must be optional")
            }
            for relationship in entity.relationships {
                #expect(relationship.isOptional, "\(entity.name).\(relationship.name) must be optional")
                #expect(relationship.inverseName != nil, "\(entity.name).\(relationship.name) needs an inverse")
            }
        }
    }

    /// DM-SC-10: no model stores a struct. Before iOS 27.2 SwiftData traps reading a change to one from history, so
    /// this checks the schema: the tests run on a newer iOS, where the crash itself can't be seen.
    @Test func noModelStoresAStruct() {
        for entity in Schema(versionedSchema: MaynardSchemaV1.self).entities {
            for attribute in entity.attributes {
                #expect(!(attribute is Schema.CompositeAttribute),
                        "\(entity.name).\(attribute.name) is a stored struct; store its fields instead")
            }
        }
    }

    @Test func photosUseExternalStorage() throws {
        let schema = Schema(versionedSchema: MaynardSchemaV1.self)
        let player = try #require(schema.entities.first { $0.name == "Player" })
        let photo = try #require(player.attributes.first { $0.name == "photoData" })
        #expect(photo.options.contains(.externalStorage))
    }
}

/// Fails until told not to, counting attempts.
@MainActor
private final class FlakyFactory {
    struct Broken: Error {}
    var attempts = 0
    var shouldFail = true

    func make() throws -> ModelContainer {
        attempts += 1
        if shouldFail { throw Broken() }
        return try PersistenceController.makeContainer(.inMemory)
    }
}

/// DM-TS-51, 52: removing development leftovers.
struct DevelopmentLeftoverCleanupTests {
    private final class FailingFileSystem: LeftoverFileSystem, @unchecked Sendable {
        struct Denied: Error {}
        var removed: [String] = []
        func fileExists(at url: URL) -> Bool { true }
        func removeItem(at url: URL) throws {
            if url.lastPathComponent == "default.store" { throw Denied() }
            removed.append(url.lastPathComponent)
        }
    }

    private func sandbox() throws -> (URL, URL, UserDefaults, String) {
        let root = FileManager.default.temporaryDirectory.appending(path: "Leftovers-\(UUID().uuidString)")
        let support = root.appending(path: "Application Support")
        let documents = root.appending(path: "Documents")
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: documents.appending(path: "pics"), withIntermediateDirectories: true)
        let suite = "MaynardGolfTests.cleanup.\(UUID().uuidString)"
        return (support, documents, UserDefaults(suiteName: suite)!, suite)
    }

    /// DM-TS-51: leftovers go once; the new store and other files stay.
    @Test func removesLeftoversOnceAndKeepsTheNewStore() throws {
        let (support, documents, defaults, suite) = try sandbox()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: support.deletingLastPathComponent()) }
        for name in ["default.store", "default.store-wal", "default.store-shm", "MaynardGolf.store"] {
            FileManager.default.createFile(atPath: support.appending(path: name).path, contents: Data([1]))
        }
        FileManager.default.createFile(atPath: documents.appending(path: "pics/old.jpg").path, contents: Data([1]))
        let cleanup = DevelopmentLeftoverCleanup(applicationSupport: support, documents: documents, defaults: defaults)

        let removed = cleanup.runOnce()
        #expect(removed.map(\.lastPathComponent).sorted() == ["default.store", "default.store-shm", "default.store-wal", "pics"])
        #expect(FileManager.default.fileExists(atPath: support.appending(path: "MaynardGolf.store").path))
        #expect(!FileManager.default.fileExists(atPath: documents.appending(path: "pics").path))

        // A leftover appearing later isn't touched: the cleanup only runs once.
        FileManager.default.createFile(atPath: support.appending(path: "default.store").path, contents: Data([1]))
        #expect(cleanup.runOnce().isEmpty)
        #expect(FileManager.default.fileExists(atPath: support.appending(path: "default.store").path))
    }

    @Test func nothingToRemoveIsFine() throws {
        let (support, documents, defaults, suite) = try sandbox()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: support.deletingLastPathComponent()) }
        try FileManager.default.removeItem(at: documents.appending(path: "pics"))
        #expect(DevelopmentLeftoverCleanup(applicationSupport: support, documents: documents, defaults: defaults).runOnce().isEmpty)
        #expect(defaults.bool(forKey: DevelopmentLeftoverCleanup.didRunKey))
    }

    /// DM-TS-52: a file that can't be deleted is skipped; the rest still go and the run is recorded.
    @Test func aFailureIsSkipped() throws {
        let (support, documents, defaults, suite) = try sandbox()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: support.deletingLastPathComponent()) }
        let fs = FailingFileSystem()
        let removed = DevelopmentLeftoverCleanup(applicationSupport: support, documents: documents, fileSystem: fs, defaults: defaults).runOnce()
        #expect(!removed.map(\.lastPathComponent).contains("default.store"))
        #expect(fs.removed == ["default.store-wal", "default.store-shm", "pics"])
        #expect(defaults.bool(forKey: DevelopmentLeftoverCleanup.didRunKey))
    }

    @Test func theLiveCleanupUsesTheAppFolders() throws {
        let cleanup = try DevelopmentLeftoverCleanup.live()
        #expect(cleanup.applicationSupport.lastPathComponent == "Application Support")
        #expect(cleanup.documents.lastPathComponent == "Documents")
        #expect(cleanup.leftovers.count == 4)
        #expect(SystemLeftoverFileSystem().fileExists(at: cleanup.documents))
    }
}

/// Pure import conflict selection (IC-TS-02).
struct DuplicateResolverTests {
    @Test func onlyTouchedDuplicatesAreMergedAndNewestWins() {
        let id = UUID(), other = UUID()
        let records: [DuplicateResolver.Record] = [
            .init(key: "old", id: id, modifiedAt: nil),
            .init(key: "new", id: id, modifiedAt: Date(timeIntervalSince1970: 10)),
            .init(key: "unrelated", id: other, modifiedAt: nil)]
        #expect(DuplicateResolver.merges(records, touched: [id]) == [.init(winner: "new", losers: ["old"])])
        #expect(DuplicateResolver.merges(records, touched: []).isEmpty)
        #expect(DuplicateResolver.merges(records, touched: [other]).isEmpty)
        #expect(DuplicateResolver.merges([], touched: [id]).isEmpty)
    }

    @Test func ambiguousLegacyTiesWaitRatherThanDeletingOppositeRowsOnTwoDevices() {
        let id = UUID()
        let tied: [DuplicateResolver.Record] = [.init(key: "local1", id: id, modifiedAt: nil), .init(key: "local2", id: id, modifiedAt: nil)]
        #expect(DuplicateResolver.merges(tied, touched: [id]).isEmpty)
        let sameKey: [DuplicateResolver.Record] = [.init(key: "local1", id: id, modifiedAt: nil, stableKey: "shared"), .init(key: "local2", id: id, modifiedAt: nil, stableKey: "shared")]
        #expect(DuplicateResolver.merges(sameKey, touched: [id]).isEmpty)
        let stable: [DuplicateResolver.Record] = [.init(key: "local1", id: id, modifiedAt: nil), .init(key: "local2", id: id, modifiedAt: nil, stableKey: "shared")]
        #expect(DuplicateResolver.merges(stable, touched: [id]) == [.init(winner: "local2", losers: ["local1"])])
        #expect(DuplicateResolver.merges(stable.reversed(), touched: [id]) == [.init(winner: "local2", losers: ["local1"])])
    }

    @Test func equalDatesAndMissingDatesHaveStableOrder() {
        let a = UUID(), b = UUID()
        let date = Date(timeIntervalSince1970: 10)
        let records: [DuplicateResolver.Record] = [
            .init(key: "b", id: a, modifiedAt: nil, stableKey: "b"), .init(key: "a", id: a, modifiedAt: nil, stableKey: "a"),
            .init(key: "d", id: b, modifiedAt: date, stableKey: "d"), .init(key: "c", id: b, modifiedAt: date, stableKey: "c")]
        let expected: [DuplicateResolver.Merge] = [.init(winner: "a", losers: ["b"]), .init(winner: "c", losers: ["d"])]
        #expect(DuplicateResolver.merges(records, touched: [a, b]) == expected)
        #expect(DuplicateResolver.merges(records.reversed(), touched: [a, b]) == expected)
        let survivors = records.filter { ["a", "c"].contains($0.key) }
        #expect(DuplicateResolver.merges(survivors, touched: [a, b]).isEmpty)
    }
}

/// Imported duplicate parents and cards retain their newest values and all surviving links (IC-TS-02).
@MainActor
struct DuplicateImportTests {
    @Test(arguments: [false, true])
    func playersRoundsAndCardsMergeWithoutCascadingAwayScores(failFirstSave: Bool) async throws {
        let container = try PersistenceController.makeContainer(.inMemory)
        let context = container.mainContext
        let playerID = UUID(), roundID = UUID(), entryID = UUID()
        let old = Player(id: playerID, firstName: "Old")
        let latest = Player(id: playerID, firstName: "Latest", photoData: Data([1, 2]))
        latest.modifiedAt = Date(timeIntervalSince1970: 20)
        let oldRound = Round(id: roundID)
        let latestRound = Round(id: roundID)
        latestRound.modifiedAt = Date(timeIntervalSince1970: 20)
        latestRound.currentHole = 3
        let oldEntry = RoundEntry(id: entryID, cardPosition: 0, holeCount: .nine)
        let latestEntry = RoundEntry(id: entryID, cardPosition: 0, holeCount: .nine)
        latestEntry.modifiedAt = Date(timeIntervalSince1970: 20)
        for record in [old, latest] { context.insert(record) }
        for record in [oldRound, latestRound] { context.insert(record) }
        for record in [oldEntry, latestEntry] { context.insert(record) }
        oldEntry.player = old
        oldEntry.round = oldRound
        latestEntry.player = latest
        latestEntry.round = latestRound
        try oldEntry.setStrokes(4, forHole: 1)
        try latestEntry.setStrokes(6, forHole: 1)
        try context.save()
        let changes = ModelChanges(inserted: [latest.persistentModelID, latestRound.persistentModelID, latestEntry.persistentModelID])
        let store = BackgroundStore(modelContainer: container)
        await store.prepare()
        if failFirstSave {
            await #expect(throws: PersistenceError.self) {
                _ = try await store.resolveDuplicates(in: changes, failSave: true)
            }
            #expect(try await store.playerSnapshots().count == 2)
            #expect(try await store.roundSnapshots().count == 2)
        }
        let repaired = try await store.resolveDuplicates(in: changes)
        #expect(repaired.deleted.count == 3)
        let read = ModelContext(container)
        let player = try #require(read.fetch(FetchDescriptor<Player>()).first)
        let round = try #require(read.fetch(FetchDescriptor<Round>()).first)
        #expect(try read.fetchCount(FetchDescriptor<Player>()) == 1)
        #expect(try read.fetchCount(FetchDescriptor<Round>()) == 1)
        #expect(try read.fetchCount(FetchDescriptor<RoundEntry>()) == 1)
        #expect(player.firstName == "Latest" && player.photoData == Data([1, 2]))
        #expect(round.currentHole == 3)
        #expect(round.entries?.first?.strokes(forHole: 1) == 6)
        #expect(round.entries?.first?.player?.persistentModelID == player.persistentModelID)
        try round.validateInvariants()
        #expect(try await store.resolveDuplicates(in: changes).isEmpty)
        #expect(try await store.resolveDuplicates(in: ModelChanges()).isEmpty)
    }
}

extension DuplicateImportTests {
    @Test func outsideScoresCoursesAndTeamCardsAlsoMerge() async throws {
        let container = try PersistenceController.makeContainer(.inMemory)
        let context = container.mainContext
        let player = Player(firstName: "Survivor")
        let round = Round()
        let courseID = UUID(), scoreID = UUID(), teamID = UUID()
        let oldCourse = OutsideCourse(id: courseID, name: "Old", courseRating: 70, slope: 113)
        let newCourse = OutsideCourse(id: courseID, name: "Latest", courseRating: 72, slope: 120)
        let oldScore = OutsideScore(id: scoreID, gross: 90, holeCount: .eighteen, playedOn: TestDates.teeOff, course: oldCourse)
        let newScore = OutsideScore(id: scoreID, gross: 85, holeCount: .eighteen, playedOn: TestDates.teeOff, course: newCourse)
        let oldTeam = RoundTeam(id: teamID, side: 0, holeCount: .nine)
        let newTeam = RoundTeam(id: teamID, side: 0, holeCount: .nine)
        context.insert(player); context.insert(round)
        for value in [oldCourse, newCourse] { context.insert(value) }
        for value in [oldScore, newScore] { context.insert(value) }
        for value in [oldTeam, newTeam] { context.insert(value) }
        newCourse.modifiedAt = TestDates.teeOff
        newScore.modifiedAt = TestDates.teeOff
        newTeam.modifiedAt = TestDates.teeOff
        oldScore.player = player
        oldScore.course = oldCourse
        newScore.player = nil // parent has not arrived with this child yet
        newScore.course = newCourse
        oldTeam.round = round
        newTeam.round = nil // late child import must inherit the required parent
        try oldTeam.setStrokes(4, forHole: 1)
        try newTeam.setStrokes(5, forHole: 1)
        try context.save()
        let imported = ModelChanges(inserted: [newCourse.persistentModelID, newScore.persistentModelID, newTeam.persistentModelID])
        let store = BackgroundStore(modelContainer: container)
        let repaired = try await store.resolveDuplicates(in: imported)
        #expect(repaired.deleted.count == 3)
        let read = ModelContext(container)
        #expect(try read.fetchCount(FetchDescriptor<OutsideCourse>()) == 1)
        #expect(try read.fetchCount(FetchDescriptor<OutsideScore>()) == 1)
        #expect(try read.fetchCount(FetchDescriptor<RoundTeam>()) == 1)
        let savedScore = try #require(read.fetch(FetchDescriptor<OutsideScore>()).first)
        #expect(savedScore.gross == 85)
        #expect(savedScore.player?.id == player.id)
        #expect(savedScore.course?.name == "Latest")
        let savedTeam = try #require(read.fetch(FetchDescriptor<RoundTeam>()).first)
        #expect(savedTeam.strokes(forHole: 1) == 5)
        #expect(savedTeam.round?.id == round.id)
    }

    @Test func newestClearedCourseLinkStaysCleared() async throws {
        let container = try PersistenceController.makeContainer(.inMemory)
        let context = container.mainContext
        let player = Player(firstName: "Player")
        let course = OutsideCourse(name: "Course", courseRating: 72, slope: 113)
        let id = UUID()
        let old = OutsideScore(id: id, gross: 90, holeCount: .eighteen, playedOn: TestDates.teeOff, course: course)
        let latest = OutsideScore(id: id, gross: 85, holeCount: .eighteen, playedOn: TestDates.teeOff, course: course)
        context.insert(player); context.insert(course); context.insert(old); context.insert(latest)
        old.player = player; old.course = course
        latest.player = player
        latest.course = nil // the newer record explicitly cleared this optional relationship
        latest.modifiedAt = TestDates.teeOff
        try context.save()
        let store = BackgroundStore(modelContainer: container)
        _ = try await store.resolveDuplicates(in: ModelChanges(inserted: [latest.persistentModelID]))
        let read = ModelContext(container)
        let score = try #require(read.fetch(FetchDescriptor<OutsideScore>()).first)
        #expect(try read.fetchCount(FetchDescriptor<OutsideScore>()) == 1)
        #expect(score.gross == 85 && score.course == nil)
        #expect(score.player?.id == player.id)
    }

    @Test func lateChildRetainsParentsAfterRoundWasAlreadyMerged() async throws {
        let container = try PersistenceController.makeContainer(.inMemory)
        let context = container.mainContext
        let player = Player(firstName: "Player")
        let old = Round(), latest = Round()
        latest.id = old.id
        latest.modifiedAt = TestDates.teeOff
        let entry = RoundEntry(cardPosition: 0, holeCount: .nine)
        context.insert(player); context.insert(old); context.insert(latest); context.insert(entry)
        entry.player = player; entry.round = old
        try context.save()
        let store = BackgroundStore(modelContainer: container)
        _ = try await store.resolveDuplicates(in: ModelChanges(inserted: [latest.persistentModelID]))
        let importer = ModelContext(container)
        let late = RoundEntry(id: entry.id, cardPosition: 0, holeCount: .nine)
        late.modifiedAt = TestDates.teeOff
        importer.insert(late) // its required parent references have not resolved yet
        try late.setStrokes(5, forHole: 1)
        try importer.save()
        _ = try await store.resolveDuplicates(in: ModelChanges(inserted: [late.persistentModelID]))
        let read = ModelContext(container)
        let round = try #require(read.fetch(FetchDescriptor<Round>()).first)
        try round.validateInvariants()
        #expect(round.entries?.count == 1)
        #expect(round.entries?.first?.player?.id == player.id)
        #expect(round.entries?.first?.strokes(forHole: 1) == 5)
    }

    @Test(arguments: [false, true])
    func conflictingImportedCardsDeferParentMerge(restart: Bool) async throws {
        let container = try PersistenceController.makeContainer(.inMemory)
        let context = container.mainContext
        let old = Round(), latest = Round()
        latest.id = old.id
        latest.modifiedAt = TestDates.teeOff
        context.insert(old); context.insert(latest)
        let sharedPlayer = Player(firstName: "Shared")
        context.insert(sharedPlayer)
        let sharedID = UUID()
        var cards: [RoundEntry] = []
        for round in [old, latest] {
            let player = Player(firstName: "Player")
            let entry = RoundEntry(cardPosition: 0, holeCount: .nine)
            let shared = RoundEntry(id: sharedID, cardPosition: 1, holeCount: .nine)
            context.insert(player); context.insert(entry); context.insert(shared)
            entry.round = round; entry.player = player
            shared.round = round; shared.player = sharedPlayer
            cards.append(entry)
        }
        let duplicateID = UUID()
        let first = Player(id: duplicateID, firstName: "Old")
        let second = Player(id: duplicateID, firstName: "New")
        context.insert(first); context.insert(second)
        try context.save()
        let store = BackgroundStore(modelContainer: container)
        let allCards = try context.fetch(FetchDescriptor<RoundEntry>()).map(\.persistentModelID)
        let repair = try await store.resolveDuplicates(in: ModelChanges(inserted: Set(allCards + [latest.persistentModelID, second.persistentModelID])))
        #expect(repair.deleted.count == 1) // unrelated player repair still commits
        let read = ModelContext(container)
        #expect(try read.fetchCount(FetchDescriptor<Round>()) == 2)
        #expect(try read.fetchCount(FetchDescriptor<RoundEntry>()) == 4) // deferred parents keep both card sets
        for round in try read.fetch(FetchDescriptor<Round>()) { try round.validateInvariants() }
        // Later import makes the cards consistent. Retry must merge their twins even with no changed IDs.
        let edit = ModelContext(container)
        let firstCard = try #require(edit.fetch(FetchDescriptor<RoundEntry>()).first { $0.persistentModelID == cards[0].persistentModelID })
        let secondCard = try #require(edit.fetch(FetchDescriptor<RoundEntry>()).first { $0.persistentModelID == cards[1].persistentModelID })
        secondCard.id = firstCard.id
        secondCard.player = firstCard.player
        try edit.save()
        let retry = restart ? BackgroundStore(modelContainer: container) : store
        await #expect(throws: PersistenceError.self) {
            _ = try await retry.resolveDuplicates(in: ModelChanges(), failSave: true)
        }
        _ = try await retry.resolveDuplicates(in: ModelChanges())
        let final = ModelContext(container)
        #expect(try final.fetchCount(FetchDescriptor<Round>()) == 1)
        #expect(try final.fetchCount(FetchDescriptor<RoundEntry>()) == 2)
        try #require(final.fetch(FetchDescriptor<Round>()).first).validateInvariants()
    }

    @Test func repositoryWritesStampNewAndChangedRecords() throws {
        let container = try PersistenceController.makeContainer(.inMemory)
        let context = container.mainContext
        let tracker = ModelChangeTracker(context: context)
        let clock = FixedClock(now: TestDates.teeOff)
        let players = SwiftDataPlayerRepository(context: context, tracker: tracker, clock: clock)
        let player = try players.create(firstName: "Stamped", lastName: "", color: .lake, photoData: nil, startingIndex: nil)
        #expect(player.modifiedAt == clock.now)
        player.modifiedAt = nil
        player.syncRecordID = nil // an older development record receives a shared tie-breaker on its next edit
        try players.update(player) { $0.firstName = "Changed" }
        #expect(player.modifiedAt == clock.now)
        #expect(player.syncRecordID != nil)
        let rounds = SwiftDataRoundRepository(context: context, tracker: tracker, clock: clock)
        let setup = try RoundSetup(players: [.init(id: player.id, tee: .white)], course: BundleCourseProvider().course(id: "MaynardGC"))
        let round = try rounds.create(setup: setup, weather: nil)
        #expect(round.modifiedAt == clock.now)
        #expect(round.entries?.first?.modifiedAt == clock.now)
        try rounds.saveScore(4, hole: 1, for: try #require(round.entries?.first))
        #expect(round.entries?.first?.modifiedAt == clock.now)
        let outside = SwiftDataOutsideScoreRepository(context: context, tracker: tracker, clock: clock)
        let course = try outside.addCourse(name: "Course", teeName: "", courseRating: 72, slope: 113)
        let score = try outside.addScore(for: player, course: course, gross: 85, holeCount: .eighteen, playedOn: clock.now)
        #expect(course.modifiedAt == clock.now && score.modifiedAt == clock.now)
        #expect(course.syncRecordID != nil && score.syncRecordID != nil)
    }
}

/// Account/event mapping is tested without a container, account or network (IC-TS-03).
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct CloudAccountTests {
    @Test func disabledSyncNeverQueriesTheAccount() async {
        var queried = false
        let provider = LiveCloudAccountProvider(isEnabled: false, notifications: nil, accountStatus: {
            queried = true
            return .available
        })
        await provider.start()
        await provider.refresh()
        #expect(!queried)
        #expect(provider.status == .off)
        #expect(!provider.isImporting)
        guard case .liveLocal = AppDependencies.configuration(for: LaunchArguments([]), iCloudSyncEnabled: false) else {
            Issue.record("Disabled sync must open the local live store")
            return
        }
        guard case .seeded = AppDependencies.configuration(for: LaunchArguments(["-uiTestSeed", "freshInstall"]), iCloudSyncEnabled: false) else {
            Issue.record("UI tests must stay isolated")
            return
        }
    }

    @Test(arguments: CloudBackupStatus.allCases)
    func everyStatusHasTextAndTapBehavior(status: CloudBackupStatus) {
        #expect(!status.title.isEmpty)
        #expect(!status.explanation.isEmpty)
        #expect(status.opensExplanation == (status != .on))
    }

    @Test(arguments: [(CKAccountStatus.available, CloudBackupStatus.on), (.noAccount, .signedOut),
                      (.restricted, .syncError), (.couldNotDetermine, .syncError), (.temporarilyUnavailable, .syncError)])
    func mapsEveryAccountStatus(account: CKAccountStatus, expected: CloudBackupStatus) async {
        let provider = LiveCloudAccountProvider(notifications: nil, accountStatus: { account })
        await provider.start()
        #expect(provider.status == expected)
        #expect(!provider.isImporting)
    }

    @Test func concurrentImportsAndExportsAndErrors() async {
        let provider = LiveCloudAccountProvider(notifications: nil, accountStatus: { .available })
        await provider.refresh()
        let first = UUID(), second = UUID(), export = UUID()
        provider.receive(id: first, importing: true, ended: false, succeeded: false, failure: nil)
        provider.receive(id: second, importing: true, ended: false, succeeded: false, failure: nil)
        provider.receive(id: export, importing: false, ended: false, succeeded: false, failure: nil)
        #expect(provider.status == .syncing && provider.isImporting)
        provider.receive(id: first, importing: true, ended: true, succeeded: true, failure: nil)
        #expect(provider.isImporting)
        provider.receive(id: second, importing: true, ended: true, succeeded: false, failure: .storageFull)
        #expect(!provider.isImporting && provider.status == .storageFull)
        provider.receive(id: export, importing: false, ended: true, succeeded: false, failure: .syncError)
        #expect(provider.status == .syncError)
        provider.receive(id: UUID(), importing: false, ended: true, succeeded: false, failure: nil)
        #expect(provider.status == .syncError)
        provider.receive(id: export, importing: false, ended: true, succeeded: true, failure: nil)
        #expect(provider.status == .on)
        provider.receive(id: UUID(), importing: false, ended: true, succeeded: false, failure: .storageFull)
        await provider.accountChanged()
        #expect(provider.status == .on && !provider.isImporting)
    }

    @Test func accountReadFailureRecoversAndSignedOutClearsImports() async {
        var answer: CKAccountStatus? = nil
        let provider = LiveCloudAccountProvider(notifications: nil, accountStatus: {
            guard let answer else { throw NSError(domain: "test", code: 1) }
            return answer
        })
        await provider.refresh()
        #expect(provider.status == .syncError)
        answer = .available
        await provider.refresh()
        #expect(provider.status == .on)
        provider.receive(id: UUID(), importing: true, ended: false, succeeded: false, failure: nil)
        answer = .noAccount
        await provider.refresh()
        #expect(provider.status == .signedOut && !provider.isImporting)
        answer = .available
        await provider.refresh()
        #expect(provider.status == .on)
    }

    @Test func quotaErrorsCanBeWrapped() {
        let quota = NSError(domain: CKErrorDomain, code: CKError.quotaExceeded.rawValue)
        #expect(LiveCloudAccountProvider.isQuotaError(quota))
        #expect(LiveCloudAccountProvider.isQuotaError(NSError(domain: "CoreData", code: 1, userInfo: [NSUnderlyingErrorKey: quota])))
        #expect(LiveCloudAccountProvider.isQuotaError(NSError(domain: CKErrorDomain, code: CKError.partialFailure.rawValue, userInfo: [CKPartialErrorsByItemIDKey: ["record": quota]])))
        #expect(!LiveCloudAccountProvider.isQuotaError(NSError(domain: "test", code: 1)))
        #expect(!LiveCloudAccountProvider.isQuotaError(NSError(domain: CKErrorDomain, code: CKError.partialFailure.rawValue, userInfo: [CKPartialErrorsByItemIDKey: ["record": NSError(domain: "test", code: 1)]])))
    }

    @Test func uiLaunchAlwaysUsesAFake() {
        for status in CloudBackupStatus.allCases {
            let arguments = LaunchArguments(["-uiTestCloud", status.rawValue])
            #expect(arguments.isUITest)
            #expect(AppDependencies.cloudProvider(for: arguments)?.status == status)
        }
        let importing = AppDependencies.cloudProvider(for: LaunchArguments(["-uiTestCloud", "importing"]))
        #expect(importing?.isImporting == true && importing?.status == .syncing)
        #expect(AppDependencies.cloudProvider(for: LaunchArguments(["-uiTestSeed", "freshInstall"]))?.status == .on)
        #expect(AppDependencies.cloudProvider(for: LaunchArguments([])) == nil)
        let firstSync = AppDependencies.cloudProvider(for: LaunchArguments(["-uiTestCloud", "firstSync"]))
        #expect(firstSync?.isAwaitingFirstSync == true && firstSync?.isImporting == true && firstSync?.status == .syncing)
        #expect(importing?.isAwaitingFirstSync == false)
    }

    @Test func restoringStopsWhenDataArrivesOrImportEnds() throws {
        let dependencies = AppDependencies.preview(.freshInstall)
        let provider = MockCloudAccountProvider(status: .syncing, isImporting: true)
        let home = HomeViewModel(players: dependencies.players, rounds: dependencies.rounds, settings: dependencies.settings,
                                 handicaps: dependencies.handicaps, courses: dependencies.courses, cloud: provider, cloudStore: dependencies.cloudStore)
        #expect(!home.showsRestoring) // loading isn't an empty store yet
        home.refresh()
        #expect(home.showsRestoring)
        let outside = try dependencies.outsideScores.addCourse(name: "Outside", teeName: "", courseRating: 72, slope: 113)
        home.refresh()
        #expect(!home.showsRestoring)
        try dependencies.outsideScores.deleteCourse(outside)
        home.refresh()
        #expect(home.showsRestoring)
        provider.isImporting = false
        #expect(!home.showsRestoring)
        provider.isImporting = true
        try dependencies.players.create(firstName: "Restored", lastName: "", color: .lake, photoData: nil, startingIndex: nil)
        home.refresh()
        #expect(!home.showsRestoring)
    }
}

extension CloudAccountTests {
    @Test func accountNotificationRefreshesWithoutKeepingTheProviderAlive() async throws {
        let center = NotificationCenter()
        var account = CKAccountStatus.available
        var provider: LiveCloudAccountProvider? = LiveCloudAccountProvider(notifications: center, accountStatus: { account })
        weak var weakProvider = provider
        await provider?.start()
        // Starting twice must not install duplicate observers.
        await provider?.start()
        account = .noAccount
        center.post(name: .CKAccountChanged, object: nil)
        for _ in 0..<100 where provider?.status != .signedOut { await Task.yield() }
        #expect(provider?.status == .signedOut)
        center.post(name: NSPersistentCloudKitContainer.eventChangedNotification, object: nil)
        #expect(provider?.isImporting == false) // an invalid/missing event is ignored
        provider = nil
        #expect(weakProvider == nil)
        center.post(name: .CKAccountChanged, object: nil)
        await Task.yield()
    }

    @Test func anOlderAccountAnswerCannotOverwriteTheLatestOne() async {
        let answers = CloudAccountAnswers()
        let provider = LiveCloudAccountProvider(notifications: nil, accountStatus: { try await answers.read() })
        let first = Task { await provider.refresh() }
        while answers.pending.count < 1 { await Task.yield() }
        let second = Task { await provider.refresh() }
        while answers.pending.count < 2 { await Task.yield() }
        answers.pending[1].resume(returning: .noAccount)
        await second.value
        answers.pending[0].resume(returning: .available)
        await first.value
        #expect(provider.status == .signedOut)
    }
}

/// IC-BH-03, HOME-PLY-E3 (#447): the first launch's "Syncing iCloud…" wait.
extension CloudAccountTests {
    @Test func firstSyncWaitsForTheFirstImportAndRemembersASuccess() async {
        let settings = SettingsStore.inMemory()
        let provider = LiveCloudAccountProvider(notifications: nil, accountStatus: { .available }, settings: settings,
                                                sleep: { _ in try await Task.sleep(for: .seconds(3600)) })
        #expect(provider.isAwaitingFirstSync) // the account isn't known yet
        await provider.start()
        #expect(provider.isAwaitingFirstSync)
        let id = UUID()
        provider.receive(id: UUID(), importing: false, ended: true, succeeded: true, failure: nil) // an export
        #expect(provider.isAwaitingFirstSync)
        provider.receive(id: id, importing: true, ended: false, succeeded: false, failure: nil)
        #expect(provider.isAwaitingFirstSync)
        provider.receive(id: id, importing: true, ended: true, succeeded: true, failure: nil)
        #expect(!provider.isAwaitingFirstSync)
        #expect(settings.hasCompletedInitialICloudImport)
        let relaunched = LiveCloudAccountProvider(notifications: nil, accountStatus: { .available }, settings: settings)
        #expect(!relaunched.isAwaitingFirstSync)
    }

    @Test func aFailedFirstImportEndsTheWaitButIsNotRemembered() async {
        let settings = SettingsStore.inMemory()
        let provider = LiveCloudAccountProvider(notifications: nil, accountStatus: { .available }, settings: settings,
                                                sleep: { _ in try await Task.sleep(for: .seconds(3600)) })
        await provider.start()
        let id = UUID()
        provider.receive(id: id, importing: true, ended: false, succeeded: false, failure: nil)
        provider.receive(id: id, importing: true, ended: true, succeeded: false, failure: .syncError)
        #expect(!provider.isAwaitingFirstSync)
        #expect(!settings.hasCompletedInitialICloudImport)
        #expect(LiveCloudAccountProvider(notifications: nil, accountStatus: { .available }, settings: settings).isAwaitingFirstSync)
    }

    @Test(arguments: [CKAccountStatus.noAccount, .restricted, .temporarilyUnavailable])
    func noFirstSyncWaitWithoutAUsableAccount(account: CKAccountStatus) async {
        let provider = LiveCloudAccountProvider(notifications: nil, accountStatus: { account }, settings: .inMemory(),
                                                sleep: { _ in try await Task.sleep(for: .seconds(3600)) })
        await provider.start()
        #expect(!provider.isAwaitingFirstSync)
    }

    @Test func noFirstSyncWaitWhenSyncIsOff() async {
        let provider = LiveCloudAccountProvider(isEnabled: false, notifications: nil, settings: .inMemory())
        await provider.start()
        #expect(!provider.isAwaitingFirstSync)
    }

    /// A provider whose first-sync timeout has passed only once `timeout` has been awaited.
    private func providerWithManualTimeout(account: @escaping @MainActor () -> CKAccountStatus = { .available })
        -> (provider: LiveCloudAccountProvider, timeout: @MainActor () async -> Void) {
        let (fired, fire) = AsyncStream<Void>.makeStream()
        let provider = LiveCloudAccountProvider(notifications: nil, accountStatus: { account() }, settings: .inMemory(),
                                                sleep: { _ in for await _ in fired { return } })
        return (provider, {
            fire.yield()
            await provider.timeoutTask?.value
        })
    }

    @Test func aRunningImportOutlastsTheTimeout() async {
        let (provider, timeout) = providerWithManualTimeout()
        await provider.start()
        let id = UUID()
        provider.receive(id: id, importing: true, ended: false, succeeded: false, failure: nil)
        await timeout()
        #expect(provider.isAwaitingFirstSync)
        provider.receive(id: UUID(), importing: false, ended: true, succeeded: false, failure: nil) // an unrelated end
        #expect(provider.isAwaitingFirstSync)
        provider.receive(id: id, importing: true, ended: true, succeeded: true, failure: nil)
        #expect(!provider.isAwaitingFirstSync)
    }

    @Test func aLateImportDoesNotBringTheWaitBack() async {
        let (provider, timeout) = providerWithManualTimeout()
        await provider.start()
        #expect(provider.isAwaitingFirstSync)
        await timeout()
        #expect(!provider.isAwaitingFirstSync)
        provider.receive(id: UUID(), importing: true, ended: false, succeeded: false, failure: nil)
        #expect(!provider.isAwaitingFirstSync)
        #expect(provider.isImporting) // Home's "Restoring from iCloud…" line
        #expect(LiveCloudAccountProvider.firstSyncTimeout == .seconds(15))
    }

    @Test func signingInAfterLaunchDoesNotStartTheWait() async {
        var account = CKAccountStatus.noAccount
        let (provider, _) = providerWithManualTimeout { account }
        await provider.start()
        #expect(!provider.isAwaitingFirstSync)
        account = .available
        await provider.accountChanged()
        #expect(provider.status == .on)
        #expect(!provider.isAwaitingFirstSync)
        provider.receive(id: UUID(), importing: true, ended: false, succeeded: false, failure: nil)
        #expect(!provider.isAwaitingFirstSync && provider.isImporting)
    }

    /// An account change forgets the running import, whose end may never be reported: the wait goes back to the timeout.
    @Test func anAccountChangeNeverLeavesTheWaitStuck() async {
        let (provider, timeout) = providerWithManualTimeout()
        await provider.start()
        provider.receive(id: UUID(), importing: true, ended: false, succeeded: false, failure: nil)
        await provider.accountChanged()
        #expect(provider.isAwaitingFirstSync) // still inside the timeout
        provider.receive(id: UUID(), importing: true, ended: false, succeeded: false, failure: nil)
        await timeout()
        #expect(provider.isAwaitingFirstSync)
        await provider.accountChanged()
        #expect(!provider.isAwaitingFirstSync)
    }

    @Test func homeWithoutACloudProviderNeverWaits() {
        let dependencies = AppDependencies.preview(.freshInstall)
        let home = HomeViewModel(players: dependencies.players, rounds: dependencies.rounds, settings: dependencies.settings,
                                 handicaps: dependencies.handicaps, courses: dependencies.courses)
        home.refresh()
        #expect(home.roundState == .freshInstall && !home.showsInitialSync)
    }

    @Test func homeSwapsTheSyncCardForTheDataWhenTheImportEnds() async throws {
        let dependencies = AppDependencies.preview(.freshInstall)
        let provider = MockCloudAccountProvider(status: .syncing, isImporting: true, isAwaitingFirstSync: true)
        let home = HomeViewModel(players: dependencies.players, rounds: dependencies.rounds, settings: dependencies.settings,
                                 handicaps: dependencies.handicaps, courses: dependencies.courses, cloud: provider, cloudStore: dependencies.cloudStore)
        #expect(!home.showsInitialSync) // loading isn't an empty store yet
        home.refresh()
        #expect(home.showsInitialSync)
        // The import has written a player, but the change stream hasn't reached Home yet.
        try dependencies.players.create(firstName: "Restored", lastName: "", color: .lake, photoData: nil, startingIndex: nil)
        #expect(home.showsInitialSync && home.playerCount == 0)
        let waiting = Task { await home.refreshWhenFirstSyncEnds() }
        for _ in 0..<20 { await Task.yield() }
        provider.isAwaitingFirstSync = false
        provider.isImporting = false
        await waiting.value
        #expect(home.playerCount == 1)
        #expect(!home.showsInitialSync)
        await home.refreshWhenFirstSyncEnds() // nothing to wait for: returns at once
    }

    /// Leaving Home during the wait cancels `observe()`: the wait beside the change stream must end with it.
    @Test func closingHomeDuringTheWaitEndsObservation() async {
        let dependencies = AppDependencies.preview(.freshInstall)
        let provider = MockCloudAccountProvider(isAwaitingFirstSync: true)
        let home = HomeViewModel(players: dependencies.players, rounds: dependencies.rounds, settings: dependencies.settings,
                                 handicaps: dependencies.handicaps, courses: dependencies.courses, cloud: provider, cloudStore: dependencies.cloudStore)
        let observing = Task { await home.observe() }
        for _ in 0..<20 { await Task.yield() }
        observing.cancel()
        await observing.value // hangs if the wait ignores cancellation
        #expect(home.showsInitialSync)
    }

    @Test func theSyncCardNeedsAnEmptyStore() throws {
        let dependencies = AppDependencies.preview(.freshInstall)
        let provider = MockCloudAccountProvider(isAwaitingFirstSync: true)
        let home = HomeViewModel(players: dependencies.players, rounds: dependencies.rounds, settings: dependencies.settings,
                                 handicaps: dependencies.handicaps, courses: dependencies.courses, cloud: provider, cloudStore: dependencies.cloudStore)
        home.refresh()
        #expect(home.showsInitialSync)
        let outside = try dependencies.outsideScores.addCourse(name: "Outside", teeName: "", courseRating: 72, slope: 113)
        home.refresh()
        #expect(!home.showsInitialSync) // hidden data counts: not a fresh store
        try dependencies.outsideScores.deleteCourse(outside)
        home.refresh()
        #expect(home.showsInitialSync)
        provider.isAwaitingFirstSync = false
        #expect(!home.showsInitialSync)
        let full = HomeViewModel(dependencies: AppDependencies.preview(.onePlayer))
        full.refresh()
        #expect(!full.showsInitialSync)
    }
}

/// Controlled async account answers, to exercise interleaved refreshes without the network.
@MainActor
private final class CloudAccountAnswers {
    var pending: [CheckedContinuation<CKAccountStatus, any Error>] = []
    func read() async throws -> CKAccountStatus {
        try await withCheckedThrowingContinuation { pending.append($0) }
    }
}
