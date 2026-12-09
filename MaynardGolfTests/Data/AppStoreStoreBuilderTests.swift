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

    /// Each golfer's handicap breakdown, worked out as `HandicapManager` does from the stored rounds and outside scores.
    private func breakdowns(_ container: ModelContainer, _ players: [Player]) throws -> [HandicapBreakdown] {
        let course = try BundleCourseProvider().course(id: AppDependencies.courseID)
        let context = ModelContext(container)
        let snapshots = try context.fetch(FetchDescriptor<Round>()).map(RoundSnapshot.init)
        let outside = try context.fetch(FetchDescriptor<OutsideScore>()).map(OutsideScoreSnapshot.init)
        return players.map { player in
            let rounds = (HandicapRound.rounds(for: player.id, in: snapshots).filter(\.isComplete)
                + HandicapRound.outside(for: player.id, in: outside)).sorted { $0.date < $1.date }
            return HandicapCalculator(course: course).breakdown(rounds: rounds)
        }
    }

    /// The index each golfer's card shows.
    @Test func theIndexesLandOnTheirTargets() throws {
        let (container, players, _) = try built()
        let course = try BundleCourseProvider().course(id: AppDependencies.courseID)
        for (breakdown, golfer) in zip(try breakdowns(container, players), AppStoreStoreBuilder.golfers) {
            let handicap = HandicapCalculator(course: course).handicap(startingIndex: nil, breakdown: breakdown)
            let index = try #require(handicap.index)
            #expect(handicap.source == .calculated)
            #expect(abs(index - golfer.targetIndex) <= AppStoreStoreBuilder.tolerance, "\(golfer.first): \(index)")
        }
    }

    /// Mark's one outside score, at Stow Acres, is listed on his Handicap screen and counts toward his index.
    @Test func marksStowAcresRoundCounts() throws {
        let (container, players, _) = try built()
        let scores = try ModelContext(container).fetch(FetchDescriptor<OutsideScore>())
        let score = try #require(scores.only)
        #expect(score.player?.firstName == "Mark" && score.courseName == "Stow Acres (North)" && score.teeName == "White")
        #expect(score.courseRating == 70.7 && score.slope == 127 && score.gross == 88 && score.holeCount == .eighteen)
        let rows = try breakdowns(container, players)
        let stow = try #require(rows[0].rows.filter(\.isOutside).only)
        #expect(stow.courseName == "Stow Acres (North)" && stow.differential == 15.4 && stow.counts)
        // It's his lowest differential, and nobody else has an outside score.
        #expect(rows[0].rows.allSatisfy { $0.differential >= stow.differential })
        #expect(rows.dropFirst().allSatisfy { $0.rows.allSatisfy { !$0.isOutside } })
    }

    /// The match Round detail and the Scorecard show: Mark and Tiger come from 2 down to beat Scottie and Phil 1 UP
    /// on the last hole, worked out as the app does, net best ball with the strokes frozen at tee off.
    @Test func marksSideComesFromBehindToWinOneUp() throws {
        let (_, _, rounds) = try built()
        let match = try #require(rounds.filter(\.isComplete).last)
        let snapshot = RoundSnapshot(match)
        let course = try BundleCourseProvider().course(id: AppDependencies.courseID)
        let holes = RoundHoleBuilder.holes(course: course, holeCount: snapshot.holeCount)
        let sides = Dictionary(grouping: match.sortedEntries) { $0.side ?? -1 }.mapValues { Set($0.compactMap { $0.player?.firstName }) }
        #expect(sides == [0: ["Mark", "Tiger"], 1: ["Scottie", "Phil"]])
        let scoring = try #require(MatchLeaderboard(round: snapshot, holes: holes)).match
        #expect(scoring.referenceSide == .a)
        #expect(scoring.state == .wonOnLast(winner: .a, 1))
        #expect(scoring.holes.map(\.margin) == [0, -1, -2, -2, -1, -1, 0, 0, 1])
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
