//
//  ScreenshotLaunchTests.swift
//  MaynardGolfTests
//

import Foundation
import SwiftData
import Testing
@testable import MaynardGolf

/// #400, #401: the screenshot launch options, route selectors and the injected store (DM-TS-80…73).
struct ScreenshotLaunchArgumentsTests {
    @Test func screenshotOptionsParse() {
        let id = UUID()
        let args = LaunchArguments(["app", "-screenshotStore", "appstore.store", "-uiTestRoute", "holePlay",
                                    "-uiTestRoutePlayer", "marquee", "-uiTestRouteRound", id.uuidString, "-uiTestHole", "4"])
        #expect(args.screenshotStore == "appstore.store")
        #expect(args.routePlayer == .marquee && args.routeRound == .id(id) && args.hole == 4)
    }

    @Test func aScreenshotStoreAloneIsAUITestLaunch() {
        let args = LaunchArguments(["app", "-screenshotStore", "/tmp/a.store"])
        #expect(args.isUITest)
        #expect(!LaunchArguments(["app", "-screenshotStore"]).isUITest) // no value
    }

    @Test func badSelectorsAndHolesAreIgnored() {
        let args = LaunchArguments(["app", "-uiTestRoutePlayer", "nobody", "-uiTestRouteRound", "", "-uiTestHole", "four"])
        #expect(args.routePlayer == nil && args.routeRound == nil && args.hole == nil)
    }

    @Test(arguments: [
        ("first", RouteSelector.first), ("marquee", .marquee), ("latest", .latest), ("inProgress", .inProgress),
        ("latestComplete", .latestComplete), ("latestMatch", .latestMatch),
    ])
    func selectorNamesParse(name: String, selector: RouteSelector) {
        #expect(RouteSelector(name) == selector)
    }

    @Test func theStoreWinsOverASeedAndIsACopyWithoutCloudKit() {
        let args = LaunchArguments(["app", "-uiTestSeed", "onePlayer", "-screenshotStore", "/Users/me/appstore.store"])
        guard case .file(let url) = AppDependencies.configuration(for: args) else {
            Issue.record("expected a store file"); return
        }
        #expect(url == ScreenshotStore.workingURL(for: URL(filePath: "/Users/me/appstore.store")))
        #expect(url.path(percentEncoded: false).contains("/ScreenshotStore/"))
        #expect(url != (try? PersistenceController.liveStoreURL()))
    }

    @Test func pathsResolveAgainstDocumentsUnlessAbsolute() {
        let documents = URL(filePath: "/container/Documents", directoryHint: .isDirectory)
        #expect(ScreenshotStore.sourceURL("/abs/a.store", documents: documents).path(percentEncoded: false) == "/abs/a.store")
        #expect(ScreenshotStore.sourceURL("a.store", documents: documents).path(percentEncoded: false) == "/container/Documents/a.store")
    }
}

/// Serialized: every `AppModel.live` launch copies into the same `{tmp}/ScreenshotStore/` folder.
@MainActor @Suite(.serialized)
struct ScreenshotStoreTests {
    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "ScreenshotStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func theCopyTakesTheWALAndSHMAndLeavesTheSourceAlone() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "src/appstore.store")
        try FileManager.default.createDirectory(at: source.deletingLastPathComponent(), withIntermediateDirectories: true)
        for (suffix, text) in [("", "db"), ("-wal", "wal"), ("-shm", "shm")] {
            try Data(text.utf8).write(to: URL(filePath: source.path(percentEncoded: false) + suffix))
        }
        let temporary = root.appending(path: "tmp")
        let copy = try ScreenshotStore.prepareCopy(of: source, temporary: temporary)
        #expect(copy == ScreenshotStore.workingURL(for: source, temporary: temporary))
        for (suffix, text) in [("", "db"), ("-wal", "wal"), ("-shm", "shm")] {
            #expect(try String(contentsOfFile: copy.path(percentEncoded: false) + suffix, encoding: .utf8) == text)
            #expect(try String(contentsOfFile: source.path(percentEncoded: false) + suffix, encoding: .utf8) == text)
        }
        // A second launch replaces the earlier copy instead of failing on it.
        try Data("changed".utf8).write(to: copy)
        try ScreenshotStore.prepareCopy(of: source, temporary: temporary)
        #expect(try String(contentsOf: copy, encoding: .utf8) == "db")
    }

    @Test func aMissingStoreIsAPersistenceError() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(throws: PersistenceError.self) {
            try ScreenshotStore.prepareCopy(of: root.appending(path: "nope.store"), temporary: root)
        }
    }

    @Test func aFileThatIsntAStoreShowsTheErrorScreen() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let junk = root.appending(path: "junk.store")
        try Data("not a database".utf8).write(to: junk)
        let model = AppModel.live(arguments: LaunchArguments(["app", "-screenshotStore", junk.path(percentEncoded: false)]))
        model.load()
        guard case .failed = model.state else { Issue.record("expected the error state"); return }
    }

    @Test func aMissingStoreShowsTheErrorScreen() {
        let model = AppModel.live(arguments: LaunchArguments(["app", "-screenshotStore", "/nonexistent/appstore.store"]))
        model.load()
        guard case .failed(let failure) = model.state else { Issue.record("expected the error state"); return }
        #expect(failure.underlying.contains("-screenshotStore"))
    }

    /// A store written by the app opens through `-screenshotStore` with its data, and the source is unchanged.
    @Test func aRealStoreOpensWithItsData() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "seeded.store")
        do {
            let container = try PersistenceController.makeContainer(.file(source))
            try Fixture.onePlayer.populate(container.mainContext)
        }
        let before = try Data(contentsOf: source)
        let model = AppModel.live(arguments: LaunchArguments(["app", "-screenshotStore", source.path(percentEncoded: false)]))
        model.load()
        guard case .ready(let dependencies) = model.state else { Issue.record("expected ready"); return }
        #expect(try dependencies.players.allPlayers().map(\.firstName) == ["Mark"])
        #expect(try Data(contentsOf: source) == before)
    }

    /// A large photo is an `.externalStorage` blob kept beside the store in `.<name>_SUPPORT`, not in the SQLite
    /// file, so the copy takes that folder too or the player shows without a photo (DM-TS-81).
    @Test func aLargePhotoComesAlongWithTheStore() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "photos.store")
        // Deterministic, incompressible bytes, well past Core Data's in-row limit for external storage.
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        let photo = Data((0..<500_000).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return UInt8(truncatingIfNeeded: state >> 33)
        })
        do {
            let container = try PersistenceController.makeContainer(.file(source))
            container.mainContext.insert(Player(firstName: "Ellen", photoData: photo))
            try container.mainContext.save()
        }
        let support = root.appending(path: ScreenshotStore.supportFolderName(for: source))
        #expect(ScreenshotStore.supportFolderName(for: source) == ".photos_SUPPORT")
        #expect(FileManager.default.fileExists(atPath: support.path(percentEncoded: false)))
        let model = AppModel.live(arguments: LaunchArguments(["app", "-screenshotStore", source.path(percentEncoded: false)]))
        model.load()
        guard case .ready(let dependencies) = model.state else { Issue.record("expected ready"); return }
        #expect(try dependencies.players.allPlayers().first?.photoData == photo)
    }
}

@MainActor
struct RouteSelectorTests {
    private func dependencies(_ fixture: Fixture, _ arguments: [String] = []) throws -> AppDependencies {
        let container = try PersistenceController.makeContainer(.seeded(fixture))
        return AppDependencies.make(container: container, arguments: LaunchArguments(["app", "-uiTestSeed", fixture.rawValue] + arguments))
    }

    @Test func selectorsFindTheirPlayerAndRound() throws {
        let deps = try dependencies(.appStore)
        let marquee = try #require(try RouteSelector.marquee.player(in: deps.players))
        #expect(try deps.players.allPlayers().first { $0.id == marquee }?.firstName == "Ellen")
        #expect(try RouteSelector.first.player(in: deps.players) == deps.players.allPlayers().first?.id)
        let playing = try #require(try RouteSelector.inProgress.round(in: deps.rounds))
        #expect(try deps.rounds.round(id: playing)?.isComplete == false)
        let match = try #require(try RouteSelector.latestMatch.round(in: deps.rounds))
        let matchRound = try #require(try deps.rounds.round(id: match))
        #expect(matchRound.isComplete && matchRound.format == .match)
        let complete = try #require(try RouteSelector.latestComplete.round(in: deps.rounds))
        #expect(try deps.rounds.round(id: complete)?.isComplete == true)
        #expect(try RouteSelector.latest.round(in: deps.rounds) == deps.rounds.allRounds(offset: 0, limit: 1).first?.id)
    }

    @Test func aSelectorOfTheWrongKindFindsNothing() throws {
        let deps = try dependencies(.appStore)
        #expect(try RouteSelector.latest.player(in: deps.players) == nil)
        #expect(try RouteSelector.marquee.round(in: deps.rounds) == nil)
        // Kept in a local: a repository's ModelContext doesn't keep its container alive (CLAUDE.md).
        let onePlayer = try dependencies(.onePlayer)
        #expect(try RouteSelector.marquee.player(in: onePlayer.players) == nil) // nobody featured
        #expect(try RouteSelector.latestMatch.round(in: onePlayer.rounds) == nil)
        let id = UUID()
        #expect(try RouteSelector.id(id).player(in: deps.players) == id)
        #expect(try RouteSelector.id(id).round(in: deps.rounds) == id)
    }

    @Test func theRouteOpensTheSelectedRoundOnTheGivenHole() throws {
        let deps = try dependencies(.appStore, ["-uiTestRoute", "holePlay", "-uiTestRouteRound", "latestMatch", "-uiTestHole", "6"])
        let match = try #require(try RouteSelector.latestMatch.round(in: deps.rounds))
        #expect(deps.router.path == [.holePlay(match)])
        #expect(try deps.rounds.round(id: match)?.currentHole == 6)
    }

    @Test func theRouteOpensTheSelectedPlayer() throws {
        let deps = try dependencies(.appStore, ["-uiTestRoute", "playerCard", "-uiTestRoutePlayer", "marquee"])
        let marquee = try #require(try RouteSelector.marquee.player(in: deps.players))
        #expect(deps.router.path == [.playerCard(marquee)])
    }

    @Test func aHoleOutOfRangeLeavesTheRoundAlone() throws {
        let deps = try dependencies(.appStore, ["-uiTestRoute", "holePlay", "-uiTestRouteRound", "inProgress", "-uiTestHole", "12"])
        let playing = try #require(try RouteSelector.inProgress.round(in: deps.rounds))
        #expect(deps.router.path == [.holePlay(playing)])
        #expect(try deps.rounds.round(id: playing)?.currentHole == 4)
    }
}
