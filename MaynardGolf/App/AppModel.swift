//
//  AppModel.swift
//  MaynardGolf
//

import Foundation
import Observation
import SwiftData
import os

/// Launches the app (#18): removes development leftovers once (live store only), opens the store through
/// `PersistenceLoader` (the error boundary, DM-SC-05), then builds the dependencies.
@Observable
@MainActor
final class AppModel {
    enum State {
        case loading
        case ready(AppDependencies)
        case failed(PersistenceError)
    }

    private(set) var state: State = .loading
    @ObservationIgnored private let arguments: LaunchArguments
    @ObservationIgnored private let loader: PersistenceLoader
    @ObservationIgnored private let prepare: @MainActor () -> Void

    /// `factory` opens the store and `prepare` runs first (the leftover cleanup); both are injected for tests.
    init(arguments: LaunchArguments, factory: @escaping @MainActor () throws -> ModelContainer,
         prepare: @escaping @MainActor () -> Void = {}) {
        self.arguments = arguments
        self.loader = PersistenceLoader(factory: factory)
        self.prepare = prepare
    }

    /// The real launch for these arguments.
    static func live(arguments: LaunchArguments = LaunchArguments()) -> AppModel {
        let configuration = AppDependencies.configuration(for: arguments, iCloudSyncEnabled: AppDependencies.settings(for: arguments).iCloudSyncEnabled)
        return AppModel(arguments: arguments, factory: {
            if arguments.corruptStore { throw PersistenceError(underlying: "Injected corrupt store (-uiTestCorruptStore)") }
            #if DEBUG
            if let store = arguments.screenshotStore {
                // A fresh copy on every open (Try again too), so the file given is never written (DM-TS-71).
                if arguments.seed != nil {
                    Logger(subsystem: "MaynardGolf", category: "Persistence")
                        .warning("-screenshotStore wins over -uiTestSeed; the seed is ignored")
                }
                try ScreenshotStore.prepareCopy(of: ScreenshotStore.sourceURL(store))
            }
            #endif
            return try PersistenceController.makeContainer(configuration, initializeCloudKitSchema: arguments.initializeCloudKitSchema)
        }, prepare: {
            switch configuration {
            case .live, .liveLocal: break
            default:
                #if DEBUG
                if arguments.leftoverStore { Self.plantAndRemoveLeftovers() }
                #endif
                return
            }
            do {
                try DevelopmentLeftoverCleanup.live().runOnce()
            } catch {
                Logger(subsystem: "MaynardGolf", category: "Persistence")
                    .error("Couldn't prepare the leftover cleanup: \(error.localizedDescription, privacy: .private)")
            }
        })
    }

    /// Opens the store; also what Try again calls.
    func load() {
        prepare()
        loader.load()
        switch loader.state {
        case .ready(let container): state = .ready(AppDependencies.make(container: container, arguments: arguments))
        case .failed(let error): state = .failed(error)
        case .loading: state = .loading
        }
    }

    #if DEBUG
    /// `-uiTestLeftoverStore`: plants an old development store and photo folder in the app's sandbox,
    /// then runs the cleanup, as a first launch after an earlier build would (DM-MG-02).
    private static func plantAndRemoveLeftovers() {
        guard let cleanup = try? DevelopmentLeftoverCleanup.live() else { return }
        let fm = FileManager.default
        for url in cleanup.leftovers {
            if url.lastPathComponent == "pics" {
                try? fm.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                fm.createFile(atPath: url.path(percentEncoded: false), contents: Data("old".utf8))
            }
        }
        UserDefaults.standard.removeObject(forKey: DevelopmentLeftoverCleanup.didRunKey)
        cleanup.runOnce()
    }
    #endif
}
