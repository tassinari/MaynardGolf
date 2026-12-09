//
//  PersistenceController.swift
//  MaynardGolf
//

import CoreData
import Foundation
import Observation
import SwiftData
import os

/// Builds the app's one `ModelContainer` (DM-SC-03, DM-SC-04).
enum PersistenceController {
    /// Where the store lives and what it starts with.
    enum Configuration: Sendable {
        /// `MaynardGolf.store` in Application Support, synced to the user's private CloudKit database
        /// explicitly (IC-DM-01).
        case live
        /// The same live store with mirroring disabled; keep history so sync can resume later.
        case liveLocal
        /// In memory, empty. Unit tests.
        case inMemory
        /// A store file at a given URL, without CloudKit. Tests that need persistent history or reopening.
        case file(URL)
        #if DEBUG
        /// In memory, filled with a named data set. UI tests (`-uiTestSeed`, DM-TS-01).
        case seeded(Fixture)
        /// In memory, filled with a named data set. SwiftUI previews (TS-VS-05).
        case preview(Fixture)
        #endif

        /// How long `HistoryProcessor` keeps processed history for this store (DM-SC-09). Nil for the
        /// CloudKit-synced live store, whose mirroring reads history to find unexported changes. No
        /// `default`: a new configuration doesn't compile until someone decides whether it may prune.
        var historyRetention: TimeInterval? {
            switch self {
            case .live, .liveLocal:
                return nil
            case .inMemory, .file:
                return HistoryProcessor.localRetention
            #if DEBUG
            case .seeded, .preview:
                return HistoryProcessor.localRetention
            #endif
            }
        }
    }

    /// The store file name (DM-SC-03). Never the old `default.store`, so an earlier development store is never opened.
    static let storeFileName = "MaynardGolf.store"

    /// Explicit private database shared by the entitlement and development schema (IC-DM-01).
    static let cloudContainerID = "iCloud.org.tassinari.MaynardGolf"

    /// `MaynardGolf.store` in the app's Application Support folder.
    static func liveStoreURL(fileManager: FileManager = .default) throws -> URL {
        let support = try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                          appropriateFor: nil, create: true)
        return support.appending(path: storeFileName)
    }

    /// Makes a container for `configuration` with `MaynardSchemaV1` and the stage-less migration plan.
    /// Throws instead of crashing; the caller shows the error state (DM-SC-05).
    @MainActor
    static func makeContainer(_ configuration: Configuration, initializeCloudKitSchema: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: MaynardSchemaV1.self)
        let modelConfiguration = try modelConfiguration(configuration)
        #if DEBUG
        if case .live = configuration, initializeCloudKitSchema {
            try initializeDevelopmentSchema(at: modelConfiguration.url)
        }
        #endif
        let container = try ModelContainer(for: schema, migrationPlan: MaynardMigrationPlan.self,
                                           configurations: [modelConfiguration])
        #if DEBUG
        switch configuration {
        case .seeded(let fixture), .preview(let fixture):
            try fixture.populate(container.mainContext)
        default:
            break
        }
        #endif
        return container
    }

    /// Inspectable factory without opening a store or contacting iCloud (IC-TS-05).
    static func modelConfiguration(_ configuration: Configuration) throws -> ModelConfiguration {
        let schema = Schema(versionedSchema: MaynardSchemaV1.self)
        let modelConfiguration: ModelConfiguration
        switch configuration {
        case .live:
            modelConfiguration = ModelConfiguration(schema: schema, url: try liveStoreURL(), cloudKitDatabase: .private(cloudContainerID))
        case .liveLocal:
            modelConfiguration = ModelConfiguration(schema: schema, url: try liveStoreURL(), cloudKitDatabase: .none)
        case .file(let url):
            modelConfiguration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        case .inMemory:
            modelConfiguration = inMemoryConfiguration(schema)
        #if DEBUG
        case .seeded, .preview:
            modelConfiguration = inMemoryConfiguration(schema)
        #endif
        }
        return modelConfiguration
    }

    #if DEBUG
    /// Explicit developer-only launch step, before SwiftData opens the store (IC-DM-08).
    /// Uses Apple's Core Data bridge; never enabled by a UI-test configuration or a release build.
    private static func initializeDevelopmentSchema(at url: URL) throws {
        try autoreleasepool {
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: MaynardSchemaV1.models) else {
                throw PersistenceError(underlying: "Could not build the CloudKit development schema")
            }
            let container = NSPersistentCloudKitContainer(name: "MaynardGolf", managedObjectModel: model)
            let description = NSPersistentStoreDescription(url: url)
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: cloudContainerID)
            description.shouldAddStoreAsynchronously = false
            container.persistentStoreDescriptions = [description]
            var loadError: Error?
            container.loadPersistentStores { _, error in loadError = error }
            if let loadError { throw loadError }
            do {
                try container.initializeCloudKitSchema()
            } catch {
                for store in container.persistentStoreCoordinator.persistentStores {
                    try container.persistentStoreCoordinator.remove(store)
                }
                throw error
            }
            for store in container.persistentStoreCoordinator.persistentStores {
                try container.persistentStoreCoordinator.remove(store)
            }
        }
    }
    #endif

    /// A uniquely named in-memory store, so two containers never share data (DM-TS-60).
    private static func inMemoryConfiguration(_ schema: Schema) -> ModelConfiguration {
        ModelConfiguration(UUID().uuidString, schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    }
}

/// Why the store couldn't be opened, kept as text so it can cross actors and be logged.
struct PersistenceError: Error, Equatable, Sendable {
    let underlying: String
}

/// Opens the store and owns the result, so the app can show "Your data couldn't be opened" with
/// Retry instead of crashing (DM-SC-05, DM-TS-61). The error screen itself is part of the app shell (#14).
@Observable
@MainActor
final class PersistenceLoader {
    enum State {
        case loading
        case ready(ModelContainer)
        case failed(PersistenceError)
    }

    private(set) var state: State = .loading
    @ObservationIgnored private let factory: @MainActor () throws -> ModelContainer
    @ObservationIgnored private let log = Logger(subsystem: "MaynardGolf", category: "Persistence")

    /// `factory` builds the container; the live app passes `PersistenceController.makeContainer(.live)`,
    /// tests pass one that fails.
    init(factory: @escaping @MainActor () throws -> ModelContainer) {
        self.factory = factory
    }

    /// Tries to open the store. Also what Retry calls.
    func load() {
        do {
            state = .ready(try factory())
        } catch {
            let nsError = error as NSError
            log.error("Couldn't open the store: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public) \(String(describing: error), privacy: .private)")
            state = .failed(error as? PersistenceError ?? PersistenceError(underlying: String(describing: error)))
        }
    }
}
