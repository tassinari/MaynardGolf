//
//  RoundDetailTests.swift
//  MaynardGolfTests
//

import Foundation
import MaynardUI
import SwiftData
import Testing
import UIKit
@testable import MaynardGolf

/// 10-round-detail: the header lines, the players strip, the legend and the model (#75, #76, #77).
@MainActor
struct RoundDetailTests {
    private let context: ModelContext
    private let rounds: SwiftDataRoundRepository
    private let course: Course
    private let utc: Calendar
    private let en = Locale(identifier: "en_US")
    /// Saturday 8 November 2025, 8:40 UTC.
    private let saturday: Date

    init() throws {
        context = try makeInMemoryContext()
        rounds = SwiftDataRoundRepository(context: context, tracker: ModelChangeTracker(context: context),
                                          clock: FixedClock(now: TestDates.teeOff))
        course = try BundleCourseProvider().course(id: "MaynardGC")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        utc = calendar
        saturday = calendar.date(from: DateComponents(year: 2025, month: 11, day: 8, hour: 8, minute: 40))!
    }

    private func content(_ round: Round) -> RoundDetailContent {
        RoundDetailContent.make(round: RoundSnapshot(round), players: round.sortedEntries.compactMap(\.player).map(PlayerSnapshot.init),
                                course: course, locale: en, calendar: utc)
    }

    /// RD-HDR-01…03: the course, the date, tee time and duration, and the tees, par and yards for the round.
    @Test(arguments: [(HoleCount.eighteen, "Blue tees · Par 70 · 6,026 yds", "4h 30m"), (.nine, "Blue tees · Par 35 · 3,013 yds", "2h 15m")])
    func header(holeCount: HoleCount, teeLine: String, duration: String) throws {
        let round = try ModelFixtures.completedRound(players: [ModelFixtures.player("Mark", in: context)], holeCount: holeCount,
                                                     tee: .blue, startedAt: saturday, weather: ModelFixtures.weather(.sunny), in: context)
        let detail = content(round)
        #expect(detail.courseName == "Maynard Golf Club")
        #expect(detail.metaLine == "Sat, Nov 8 · Tee time 8:40\u{202F}AM · \(duration)")
        #expect(detail.teeLine == teeLine)
        #expect(detail.weather?.condition == .sunny)
    }

    /// RD-HDR-02: no duration while a round has no finish.
    @Test func noDuration() throws {
        let playing = try ModelFixtures.inProgressRound(players: [ModelFixtures.player("Mark", in: context)], thru: 2,
                                                        startedAt: saturday, in: context)
        #expect(content(playing).metaLine == "Sat, Nov 8 · Tee time 8:40\u{202F}AM")
        #expect(content(playing).weather == nil)
    }

    /// RD-PL-01…03: every player in round order with gross and to-par, no ranking; the scorecard has no
    /// current-hole highlight (RD-SC-02).
    @Test(arguments: 1...4)
    func playersInRoundOrder(count: Int) throws {
        let names = Array(["Tiger", "Ann", "Mark", "Bob"].prefix(count))
        let round = try ModelFixtures.completedRound(players: names.map { ModelFixtures.player($0, in: context) }, startedAt: saturday, in: context)
        let detail = content(round)
        #expect(detail.players.map(\.firstName) == names)
        #expect(detail.players.map(\.gross) == round.sortedEntries.map(\.grossTotal))
        #expect(detail.scorecard.currentHole == nil)
        #expect(detail.teams.isEmpty && detail.sharedMatchTag == nil && !detail.stacksTeamTotals)
    }

    /// RD-SC-04: Birdie, Bogey, Double+, with Eagle first only when the round has one.
    @Test func legend() throws {
        let mark = ModelFixtures.player("Mark", in: context)
        let plain = try ModelFixtures.round(players: [mark], startedAt: saturday, scores: [[4, 5, 3, 4, 4, 3, 4, 4, 4]], in: context)
        #expect(content(plain).legend == [.birdie, .bogey, .doublePlus])
        let eagle = try ModelFixtures.round(players: [mark], startedAt: saturday, scores: [[2, 5, 3, 4, 4, 3, 4, 4, 4]], in: context)
        #expect(content(eagle).legend == [.eagle, .birdie, .bogey, .doublePlus])
    }

    /// RD-PL-05…08: side membership and shared totals come from frozen score owners, in card order.
    @Test(arguments: [(TeamFormat.bestBall, 1), (.bestBall, 2), (.bestBall, 3), (.scramble, 1), (.scramble, 2), (.scramble, 3)], [false, true])
    func groupedMatchResults(formation: (TeamFormat, Int), referenceB: Bool) throws {
        let (format, sideACount) = formation
        let players = (0..<4).map { ModelFixtures.player("P\($0)", in: context) }
        let setup = try RoundSetup(players: players.enumerated().map { index, player in
            .init(id: player.id, tee: .white, side: index < sideACount ? 0 : 1)
        }, course: course, format: .match, teamFormat: format,
           marqueePlayerID: referenceB ? players.last?.id : players.first?.id)
        let round = try Round.start(in: context, setup: setup)
        func score(_ hole: Int, winner: Int?) throws {
            if format == .scramble {
                for team in round.sortedTeams { try team.setStrokes(winner == nil || team.side == winner ? 4 : 5, forHole: hole) }
            } else {
                for entry in round.sortedEntries { try entry.setStrokes(winner == nil || entry.side == winner ? 4 : 5, forHole: hole) }
            }
        }
        var detail = content(round)
        #expect(detail.teams.map(\.id) == [0, 1])
        #expect(detail.teams.map { $0.players.map(\.firstName) } == [Array(players.prefix(sideACount)).map(\.firstName), Array(players.dropFirst(sideACount)).map(\.firstName)])
        #expect(detail.stacksTeamTotals == (sideACount != 2))
        #expect(detail.sharedMatchTag == "All square")
        #expect(detail.teams.allSatisfy { $0.tag == nil })
        try score(1, winner: 1)
        detail = content(round)
        #expect(detail.teams.map(\.tag) == [nil, "1 UP"])
        #expect(detail.sharedMatchTag == nil)
        #expect(detail.teams.map(\.sharedGross) == (format == .scramble ? [5, 4] : [nil, nil]))
        // Individual entries remain empty in scramble; their totals must never reach the displayed total.
        if format == .scramble { #expect(round.sortedEntries.allSatisfy { $0.grossTotal == 0 }) }
        for hole in 2...5 { try score(hole, winner: 1) }
        #expect(content(round).teams.map(\.tag) == [nil, "5 & 4"])
        for hole in 6...9 { try score(hole, winner: 0) }
        #expect(content(round).teams.map(\.tag) == [nil, "5 & 4"])
        // Editing the closing holes can change the winner; later scores cannot change close-out.
        for hole in 1...8 { try score(hole, winner: nil) }
        #expect(content(round).teams.map(\.tag) == ["1 UP", nil])
        try score(9, winner: nil)
        #expect(content(round).teams.allSatisfy { $0.tag == nil })
        #expect(content(round).sharedMatchTag == "Half")
        // A surviving scramble card still has its own shared score after the other side disappears.
        for entry in Array(round.sortedEntries.filter { $0.side == 1 }) {
            try ModelDeletion.apply(try #require(entry.player), in: context, at: TestDates.teeOff)
        }
        detail = content(round)
        #expect(detail.sharedMatchTag == nil)
        if format == .scramble {
            #expect(detail.teams.count == 1 && detail.teams.first?.sharedGross == 36)
            #expect(detail.teams.first?.tag == nil)
        } else { #expect(detail.teams.isEmpty) }
    }

    /// RD-PL-07: a solo scramble side and its opponent both center totals below their members.
    @Test(arguments: [1, 2])
    func soloScrambleTotals(sideACount: Int) throws {
        let players = (0..<3).map { ModelFixtures.player("P\($0)", in: context) }
        let setup = try RoundSetup(players: players.enumerated().map { index, player in
            .init(id: player.id, tee: .white, side: index < sideACount ? 0 : 1)
        }, course: course, format: .match, teamFormat: .scramble)
        let round = try Round.start(in: context, setup: setup)
        for team in round.sortedTeams { try team.setStrokes(team.side == 0 ? 4 : 5, forHole: 1) }
        let detail = content(round)
        #expect(detail.teams.map { $0.players.count } == [sideACount, 3 - sideACount])
        #expect(detail.stacksTeamTotals)
        #expect(detail.teams.map(\.sharedGross) == [4, 5])
    }

    /// Frozen team scores survive 2v2 → 1v2 → 1v1 → a lone solo side.
    @Test func deletedScrambleMembersKeepCenteredTeamTotals() throws {
        let players = (0..<4).map { ModelFixtures.player("P\($0)", in: context) }
        let setup = try RoundSetup(players: players.enumerated().map { index, player in
            .init(id: player.id, tee: .white, side: index < 2 ? 0 : 1)
        }, course: course, format: .match, teamFormat: .scramble)
        let round = try Round.start(in: context, setup: setup)
        for hole in 1...9 {
            for team in round.sortedTeams { try team.setStrokes(team.side == 0 ? 4 : 5, forHole: hole) }
        }
        #expect(!content(round).stacksTeamTotals)
        for (player, counts) in [(players[1], [1, 2]), (players[3], [1, 1]), (players[2], [1])] {
            try ModelDeletion.apply(player, in: context, at: TestDates.teeOff)
            let detail = content(round)
            #expect(detail.teams.map { $0.players.count } == counts)
            #expect(detail.stacksTeamTotals)
            #expect(detail.teams.map(\.sharedGross) == (counts.count == 2 ? [36, 45] : [36]))
        }
        #expect(content(round).teams.map(\.tag) == [nil])
        #expect(content(round).sharedMatchTag == nil)
    }

    /// RD-PL-08: gross favors side A, but two frozen strokes make side B the net winner.
    @Test(arguments: [false, true])
    func headerWinnerUsesFrozenNetScores(referenceB: Bool) throws {
        let players = [ModelFixtures.player("Mark", in: context), ModelFixtures.player("Scottie", in: context)]
        var overrides = PlayingHandicaps.Overrides()
        overrides.set(.strokes(0), for: players[0].id)
        overrides.set(.strokes(18), for: players[1].id)
        let setup = try RoundSetup(players: players.enumerated().map { index, player in
            .init(id: player.id, tee: .white, side: index)
        }, course: course, format: .match, usesHandicaps: true, overrides: overrides,
           marqueePlayerID: players[referenceB ? 1 : 0].id)
        let round = try Round.start(in: context, setup: setup)
        let entries = round.sortedEntries
        #expect(entries.map(\.handicapStrokes) == [0, 18])
        try entries[0].setStrokes(4, forHole: 1)
        try entries[1].setStrokes(5, forHole: 1)
        #expect(content(round).teams.map(\.tag) == [nil, "1 UP"])
        // Current player handicap changes must not replace the frozen entry strokes.
        try players[1].setHandicapIndex(0)
        #expect(content(round).teams.map(\.tag) == [nil, "1 UP"])
        #expect(content(round).sharedMatchTag == nil)
    }

    /// Singles use the same side projection and frozen net result as larger matches (RD-PL-05/08).
    @Test(arguments: [Fixture.matchSingles, .matchClosedEarly, .matchHalved, .matchTwoVsOne, .matchBestBall, .matchScramble, .matchScrambleThreeVsOne, .matchScrambleTwoVsOne])
    func matchFixtureProjection(fixture: Fixture) throws {
        let dependencies = AppDependencies.preview(fixture)
        let round = try #require(try dependencies.rounds.inProgress().first ?? dependencies.rounds.recentCompleted(limit: 1).first)
        let detail = content(round)
        #expect(detail.teams.count == 2)
        #expect(detail.teams.flatMap(\.players).map(\.playerID) == round.sortedEntries.compactMap { $0.player?.id })
        let match = try #require(detail.scorecard.match)
        if match.isFinal {
            #expect((detail.sharedMatchTag ?? detail.teams.compactMap(\.tag).first) == MatchFormatter.result(match.state))
        }
    }

    /// Waits until `condition` holds, yielding, for up to 2 s.
    private func until(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition(), ContinuousClock.now < deadline { await Task.yield() }
    }

    /// RD-DT-01: the model reads the round; a round that's gone closes the screen; a failed read shows
    /// the error.
    @Test func model() throws {
        let round = try ModelFixtures.completedRound(players: [ModelFixtures.player("Mark", in: context)], in: context)
        let model = RoundDetailViewModel(roundID: round.id, rounds: rounds, courses: BundleCourseProvider(), exporter: exporter())
        model.load()
        let detail = try #require(model.content)
        #expect(model.avatar(detail.players[0]) == nil && model.avatar(detail.scorecard.columns[0]) == nil)
        #expect(!model.isMissing)
        try rounds.delete(round)
        model.load()
        #expect(model.content == nil && model.isMissing && model.loadError == nil)
        struct NoCourse: CourseProvider { func course(id: String) throws -> Course { throw CourseError.missingFile(id) } }
        let other = try ModelFixtures.completedRound(players: [ModelFixtures.player("Phil", in: context)], in: context)
        let unreadable = RoundDetailViewModel(roundID: other.id, rounds: rounds, courses: NoCourse(), exporter: exporter())
        unreadable.load()
        #expect(unreadable.loadError == "This round couldn't be loaded." && !unreadable.isMissing)
    }

    /// RD-ED-02: a saved score reloads the content through the change stream.
    @Test func anEditReloads() async throws {
        let dependencies = AppDependencies.preview(.onePlayer) // held: a context doesn't keep its container
        let finished = try #require(try dependencies.rounds.recentCompleted(limit: 1).first)
        let entry = finished.sortedEntries[0]
        let before = entry.grossTotal, firstHole = try #require(entry.strokes(forHole: 1))
        let newScore = firstHole == 9 ? 8 : 9
        let live = RoundDetailViewModel(roundID: finished.id, dependencies: dependencies)
        let observing = Task { await live.observe() }
        await until { live.content != nil }
        try dependencies.rounds.saveScore(newScore, hole: 1, for: entry)
        await until { live.content?.scorecard.columns.first?.scores.first == newScore }
        observing.cancel()
        #expect(live.content?.scorecard.columns.first?.scores.first == newScore)
        #expect(live.content?.players.first?.gross == before - firstHole + newScore) // against values from before the edit
    }

    // MARK: Share (RD-SH-01…05, RP-EX-01…07)

    private let pdfFiles = FakePDFFileSystem()
    private let pdfRenderer = FakePDFRenderer()

    private func exporter() -> RoundPDFExporter {
        RoundPDFExporter(renderer: pdfRenderer, fileSystem: pdfFiles, appVersion: "1.2", locale: en, calendar: utc)
    }

    /// The progress delay that has always passed, and one that never does: no real time in the tests.
    private static let delayPasses: @Sendable (Duration) async throws -> Void = { _ in }
    private static let delayNeverPasses: @Sendable (Duration) async throws -> Void = { _ in try await Task.sleep(for: .seconds(3600)) }

    private func shareModel(sleep: @escaping @Sendable (Duration) async throws -> Void = delayNeverPasses) throws -> RoundDetailViewModel {
        let round = try ModelFixtures.completedRound(players: [ModelFixtures.player("Mark", in: context)], startedAt: saturday, in: context)
        let model = RoundDetailViewModel(roundID: round.id, rounds: rounds, courses: BundleCourseProvider(), exporter: exporter(),
                                         sleep: sleep)
        model.load()
        return model
    }

    /// RD-SH-02, RP-EX-01, 03, 04: Share makes the PDF from the round as shown, named after it, and the
    /// sheet's closing removes the file.
    @Test func shareMakesThePDFAndCleansUp() async throws {
        let model = try shareModel()
        await model.share()
        let pdf = try #require(model.sharedPDF)
        #expect(model.shareState == .presenting(pdf))
        #expect(pdf.url.lastPathComponent == "Round · Maynard Golf Club · Nov 8.pdf")
        #expect(pdf.id == pdf.url) // one sheet per file
        #expect(pdfFiles.files.keys.contains(pdf.url.standardizedFileURL))
        #expect(pdfRenderer.models.first?.rows.contains { $0.label == "Mark" } == true)
        model.finishSharing()
        #expect(model.shareState == .idle && model.sharedPDF == nil)
        #expect(pdfFiles.files.isEmpty)
    }

    /// RP-EX-07: a failure shows the alert and shares nothing.
    @Test func shareFailureShowsTheAlert() async throws {
        pdfRenderer.error = RoundPDFError.injected
        let model = try shareModel()
        await model.share()
        #expect(model.shareFailed)
        #expect(model.shareState == .idle && model.sharedPDF == nil)
        #expect(pdfFiles.files.isEmpty)
    }

    /// RD-SH-05, RP-EX-02: the progress shows only once making the PDF takes longer than the delay, and a
    /// second tap while it's made is ignored.
    @Test func shareShowsProgressWhenSlow() async throws {
        pdfRenderer.isHeld = true // the PDF isn't done until the progress has been seen
        let model = try shareModel(sleep: Self.delayPasses)
        let sharing = Task { await model.share() }
        await until { model.shareState == .preparing(showsProgress: true) }
        #expect(model.shareState == .preparing(showsProgress: true))
        await model.share() // ignored: already sharing
        pdfRenderer.release()
        await sharing.value
        #expect(model.sharedPDF != nil)
        #expect(pdfRenderer.models.count == 1)
    }

    /// RD-SH-05: a PDF quicker than the delay never shows progress, only the plain preparing state.
    @Test func quickShareShowsNoProgress() async throws {
        pdfRenderer.isHeld = true
        let model = try shareModel(sleep: Self.delayNeverPasses)
        let sharing = Task { await model.share() }
        await until { model.shareState != .idle }
        #expect(model.shareState == .preparing(showsProgress: false))
        pdfRenderer.release()
        await sharing.value
        #expect(model.sharedPDF != nil)
    }

    /// The production delay also advances progress; the held renderer keeps this independent of PDF speed.
    @Test func shareUsesTheProductionProgressDelay() async throws {
        let round = try ModelFixtures.completedRound(players: [ModelFixtures.player("Mark", in: context)], in: context)
        pdfRenderer.isHeld = true
        let model = RoundDetailViewModel(roundID: round.id, rounds: rounds, courses: BundleCourseProvider(),
                                         exporter: exporter(), progressDelay: .zero)
        model.load()
        let sharing = Task { await model.share() }
        await until { model.shareState == .preparing(showsProgress: true) }
        #expect(model.shareState == .preparing(showsProgress: true))
        pdfRenderer.release()
        await sharing.value
        #expect(model.sharedPDF != nil)
        model.finishSharing()
        #expect(model.shareState == .idle && pdfFiles.files.isEmpty)
    }

    /// RP-EX-03: a PDF that finishes after the screen has gone is removed, not presented.
    @Test func shareFinishingOffScreenCleansUp() async throws {
        pdfRenderer.isHeld = true // still rendering when the screen goes
        let model = try shareModel()
        let sharing = Task { await model.share() }
        await until { model.shareState != .idle }
        model.setOnScreen(false)
        pdfRenderer.release()
        await sharing.value
        #expect(model.shareState == .idle && model.sharedPDF == nil)
        #expect(pdfFiles.files.isEmpty)
        model.setOnScreen(true)
        await model.share()
        #expect(model.sharedPDF != nil)
    }

    /// Share does nothing until the round has loaded.
    @Test func shareBeforeLoadDoesNothing() async throws {
        let model = RoundDetailViewModel(roundID: UUID(), rounds: rounds, courses: BundleCourseProvider(), exporter: exporter())
        await model.share()
        #expect(model.shareState == .idle && pdfRenderer.models.isEmpty)
    }

    /// RD-SH-04, #174: Print gets the PDF's bytes, every other activity the file URL; a file that can't be
    /// read prints nothing.
    @Test func shareItemForPrint() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "RoundPDFItemTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Round · Maynard Golf Club · Nov 8.pdf")
        try Data("%PDF-1.7 test".utf8).write(to: url)
        #expect(RoundPDFItem.item(for: .print, url: url) as? Data == Data("%PDF-1.7 test".utf8))
        #expect(RoundPDFItem.item(for: .airDrop, url: url) as? URL == url)
        #expect(RoundPDFItem.item(for: nil, url: url) as? URL == url)
        #expect(RoundPDFItem.item(for: .print, url: folder.appending(path: "missing.pdf")) == nil)
        let item = RoundPDFItem(url: url)
        let controller = UIActivityViewController(activityItems: [], applicationActivities: nil)
        #expect(item.activityViewControllerPlaceholderItem(controller) as? URL == url)
        #expect(item.activityViewController(controller, itemForActivityType: .print) as? Data != nil)
        #expect(item.activityViewController(controller, subjectForActivityType: nil) == "Round · Maynard Golf Club · Nov 8")
    }

    /// RP-EX-03, #79, #228: a share ends when an activity finishes, the sheet closes or the sheet is gone (a
    /// cancelled print); an activity cancelled back to a sheet that's still up doesn't end it.
    @Test(arguments: [
        (UIActivity.ActivityType?.some(.mail), true, true, true),   // sent
        (nil, false, true, true),                                   // sheet closed
        (nil, false, false, true),                                  // sheet closed, already gone
        (.mail, false, true, false),                                // Mail cancelled back to the sheet
        (.print, false, false, true),                               // Print cancelled: the sheet closed for its panel
        (.print, true, false, true),                                // printed
    ])
    func shareSheetCompletion(activity: UIActivity.ActivityType?, completed: Bool, sheetIsShown: Bool, ends: Bool) {
        #expect(ShareSheetCompletion.endsShare(activity: activity, completed: completed, sheetIsShown: sheetIsShown) == ends)
    }

    /// RD-TOP-01: "Home" right on Home, "Rounds" from a list.
    @Test func backTitle() {
        #expect(RoundDetailViewModel.backTitle(path: [.roundDetail(UUID())]) == "Home")
        #expect(RoundDetailViewModel.backTitle(path: [.allRounds, .roundDetail(UUID())]) == "Rounds")
    }
}
