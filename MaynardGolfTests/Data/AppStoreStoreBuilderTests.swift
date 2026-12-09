//
//  AppStoreStoreBuilderTests.swift
//  MaynardGolfTests
//

import Foundation
import SwiftData
import Testing
import UIKit
@testable import MaynardGolf

/// #400: the data in `appstore/appstore.store` (`AppStoreStoreBuilder`).
@MainActor
struct AppStoreStoreBuilderTests {
    /// Builds the data in memory. The container is returned too: a context doesn't keep it alive.
    private func built(photos: [Int: Data] = [:]) throws -> (ModelContainer, [Player], [Round]) {
        let container = try PersistenceController.makeContainer(.inMemory)
        try AppStoreStoreBuilder.populate(container.mainContext, photos: photos)
        let context = ModelContext(container)
        return (container, try context.fetch(FetchDescriptor<Player>(sortBy: [SortDescriptor(\.createdAt)])),
                try context.fetch(FetchDescriptor<Round>(sortBy: [SortDescriptor(\.startedAt)])))
    }

    @Test func fourGolfersWithMarkFeatured() throws {
        let (_, players, _) = try built()
        #expect(players.map(\.firstName) == ["Mark", "Scottie", "Phil", "Tiger"])
        #expect(players.map(\.lastName) == ["Tassinari", "", "", ""])
        #expect(players.filter(\.isMarquee).map(\.firstName) == ["Mark"])
        #expect(players.allSatisfy { $0.handicapIndex == nil && $0.photoData == nil })
    }

    @Test func twentyFiveFinishedRoundsAndOneInProgress() throws {
        let (_, _, rounds) = try built()
        let finished = rounds.filter(\.isComplete)
        #expect(finished.count == 25)
        let playing = try #require(rounds.filter { !$0.isComplete }.only)
        #expect(playing.currentHole == 4 && playing.format == .match && playing.sortedEntries.count == 4)
        #expect(Set(finished.map(\.holeCount)) == [.nine, .eighteen])
        #expect(finished.contains { $0.format == .stroke } && finished.contains { $0.format == .match && $0.sortedEntries.count == 2 }
                && finished.contains { $0.format == .match && $0.sortedEntries.count == 4 })
        // The newest finished round is the best-ball match Round detail and the Scorecard show.
        #expect(finished.last?.format == .match && finished.last?.sortedEntries.count == 4)
        #expect(rounds.allSatisfy { $0.weather != nil })
    }

    @Test func everyGolferPlaysAboutTwentyRounds() throws {
        for golfer in AppStoreStoreBuilder.golfers.indices {
            let count = AppStoreStoreBuilder.plans.filter { $0.members.contains(golfer) }.count
            #expect((18...23).contains(count), "golfer \(golfer) plays \(count)")
        }
    }

    /// The index each golfer's card shows, worked out as `HandicapManager` does from the stored rounds.
    @Test func theIndexesLandOnTheirTargets() throws {
        let (container, players, _) = try built()
        let course = try BundleCourseProvider().course(id: AppDependencies.courseID)
        let snapshots = try ModelContext(container).fetch(FetchDescriptor<Round>()).map(RoundSnapshot.init)
        for (player, golfer) in zip(players, AppStoreStoreBuilder.golfers) {
            let rounds = HandicapRound.rounds(for: player.id, in: snapshots).filter(\.isComplete)
            let handicap = HandicapCalculator(course: course).handicap(startingIndex: nil, rounds: rounds)
            let index = try #require(handicap.index)
            #expect(handicap.source == .calculated)
            #expect(abs(index - golfer.targetIndex) <= AppStoreStoreBuilder.tolerance, "\(golfer.first): \(index)")
        }
    }

    @Test func scoresAreBelievable() throws {
        let (_, _, rounds) = try built()
        let entries = rounds.flatMap(\.sortedEntries)
        let byName = Dictionary(grouping: entries) { $0.player?.firstName ?? "" }
        for entry in entries {
            for (offset, strokes) in entry.strokes.enumerated() {
                guard let strokes else { continue }
                let par = ModelFixtures.pars[offset % 9]
                #expect((max(par - 1, 2)...min(par + 5, 12)).contains(strokes))
            }
        }
        func count(_ name: String, _ test: (Int, Int) -> Bool) -> Int {
            byName[name, default: []].flatMap { $0.strokes.enumerated().compactMap { offset, s in s.map { test($0, ModelFixtures.pars[offset % 9]) } } }
                .filter { $0 }.count
        }
        #expect(count("Scottie") { $0 < $1 } > 5 && count("Phil") { $0 < $1 } > 5) // birdies
        #expect(count("Mark") { $0 >= $1 + 2 } > 10) // doubles
    }

    @Test func theDataIsTheSameEveryTime() throws {
        let course = try BundleCourseProvider().course(id: AppDependencies.courseID)
        #expect(AppStoreStoreBuilder.skillLevels(course: course) == AppStoreStoreBuilder.skillLevels(course: course))
        let (_, _, first) = try built()
        let (_, _, second) = try built()
        #expect(first.map { $0.sortedEntries.map(\.strokes) } == second.map { $0.sortedEntries.map(\.strokes) })
    }

    @Test func photosAreStoredAsSquareJPEGs() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "AppStoreAvatars-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200), format: format).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
        }
        try png.write(to: folder.appending(path: "phil.png"))
        try Data("not an image".utf8).write(to: folder.appending(path: "tiger.jpg"))
        let photos = AppStoreStoreBuilder.photos(in: folder)
        #expect(Set(photos.keys) == [2]) // Phil; Tiger's file isn't an image, the others are missing
        let phil = try #require(photos[2])
        let image = try #require(UIImage(data: phil))
        #expect(image.size.width == 200 && image.size.height == 200)
        let (_, players, _) = try built(photos: photos)
        #expect(players.map { $0.photoData != nil } == [false, false, true, false])
    }
}

/// Writes `appstore/appstore.store` for `scripts/make-appstore-store.sh` (#400). Runs only when the script sets
/// `APPSTORE_STORE_OUT` (`TEST_RUNNER_APPSTORE_STORE_OUT` to xcodebuild); `APPSTORE_AVATARS` is the photo folder.
@MainActor
struct AppStoreStoreWriter {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["APPSTORE_STORE_OUT"]?.isEmpty == false))
    func writeTheAppStoreStore() throws {
        let environment = ProcessInfo.processInfo.environment
        let out = URL(filePath: try #require(environment["APPSTORE_STORE_OUT"]))
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        for suffix in ["", "-wal", "-shm"] { try? fileManager.removeItem(atPath: out.path(percentEncoded: false) + suffix) }
        try? fileManager.removeItem(at: out.deletingLastPathComponent().appending(path: ScreenshotStore.supportFolderName(for: out)))
        let photos = environment["APPSTORE_AVATARS"].map { AppStoreStoreBuilder.photos(in: URL(filePath: $0)) } ?? [:]
        do {
            let container = try PersistenceController.makeContainer(.file(out))
            try AppStoreStoreBuilder.populate(container.mainContext, photos: photos)
        }
        let course = try BundleCourseProvider().course(id: AppDependencies.courseID)
        let levels = AppStoreStoreBuilder.skillLevels(course: course)
        let byGolfer = Dictionary(uniqueKeysWithValues: levels.enumerated().map { ($0.offset, $0.element) })
        for (index, golfer) in AppStoreStoreBuilder.golfers.enumerated() {
            let value = AppStoreStoreBuilder.index(golfer: index, levels: byGolfer, course: course)
            print("APPSTORE \(golfer.first): index \(value.map { String($0) } ?? "none"), photo \(photos[index] != nil ? "yes" : "no")")
        }
    }
}

private extension Array {
    /// The only element, or nil when there are none or several.
    var only: Element? { count == 1 ? first : nil }
}
