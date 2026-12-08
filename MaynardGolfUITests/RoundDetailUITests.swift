//
//  RoundDetailUITests.swift
//  MaynardGolfUITests
//

import XCTest

/// 10-round-detail (#75): opened from Home's Recent rounds.
final class RoundDetailUITests: MaynardUITestCase {
    /// RD-HDR, RD-PL-01…03, RD-SC-01, RD-TOP-01: header, a result per player with no winner, the scorecard
    /// and its totals; Back returns Home.
    func testFromHome() {
        launch(seed: .twoPlayers)
        waitForCount("home.rounds.row.", 3)
        tap(elements(prefix: "home.rounds.row.").firstMatch.identifier)
        assertExists("roundDetail.scorecard")
        waitForCount("roundDetail.player.", 2)
        XCTAssertGreaterThan(elements(prefix: "scorecard.total.tot.").count, 0)
        let banned = NSPredicate(format: "label MATCHES %@", ".*\\b([Ww]on|WIN)\\b.*")
        XCTAssertEqual(app.descendants(matching: .any).matching(banned).count, 0)
        tap("roundDetail.back")
        assertExists("home.settings")
    }

    /// #395: solo gross sits at the trailing edge; two result cells fill the strip equally.
    func testCompactPlayerHeaders() {
        for seed in [Seed.onePlayer, .twoPlayers] {
            launch(Options(seed: seed, route: "roundDetail"))
            let count = seed == .onePlayer ? 1 : 2
            waitForCount("roundDetail.player.", count)
            let players = elements(prefix: "roundDetail.player.")
            let first = players.element(boundBy: 0).frame
            if count == 1 {
                XCTAssertGreaterThan(first.width, 280)
                XCTAssertLessThan(first.height, 100)
            } else {
                let second = players.element(boundBy: 1).frame
                XCTAssertEqual(first.width, second.width, accuracy: 2)
                XCTAssertGreaterThan(first.width, 140)
                XCTAssertEqual(first.midY, second.midY, accuracy: 2)
            }
            captureHeader("Compact header — \(seed.rawValue)")
        }
    }

    /// #395: singles keep equal compact result cells inside their match sides, with a winning-side chip.
    func testCompactSinglesMatchHeader() {
        launch(Options(seed: .matchClosedEarly, route: "roundDetail"))
        waitForCount("roundDetail.player.", 2)
        assertExists("roundDetail.team.0")
        assertExists("roundDetail.team.1")
        assertExists("roundDetail.matchTag.0")
        assertMissing("roundDetail.matchTag.1")
        let players = elements(prefix: "roundDetail.player.")
        XCTAssertEqual(players.element(boundBy: 0).frame.width, players.element(boundBy: 1).frame.width, accuracy: 2)
        captureHeader("Compact singles match header")
        tap(players.firstMatch.identifier)
        assertExists("screen.playerCard")
    }

    /// The compact tied status is wired to the detail header and its embedded scorecard.
    func testAllSquareUsesAS() {
        launch(Options(seed: .matchBestBallAllSquare, route: "roundDetail"))
        assertExists("roundDetail.matchTag.shared")
        XCTAssertEqual(element("roundDetail.matchTag.shared").label, "AS")
        XCTAssertTrue(element("roundDetail.match").label.contains("AS thru 3"))
        XCTAssertFalse(element("roundDetail.match").label.contains("All square"))
        captureHeader("AS match detail")
    }

    /// RD-PL-04: a player opens their Player card.
    func testAPlayerOpensTheirCard() {
        launch(Options(seed: .onePlayer, route: "roundDetail"))
        tap(elements(prefix: "roundDetail.player.").firstMatch.identifier)
        assertExists("screen.playerCard")
    }

    /// RD-PL-05/06/08: the winning best-ball side is outlined, its chip is attached, and members still navigate.
    func testBestBallHeaderGroupsAndPlayerNavigation() {
        launch(Options(seed: .matchBestBallClosedEarly, route: "roundDetail"))
        assertExists("roundDetail.team.0")
        assertExists("roundDetail.team.1")
        waitForCount("roundDetail.player.", 4)
        assertExists("roundDetail.matchTag.0")
        assertMissing("roundDetail.matchTag.1")
        assertMissing("roundDetail.teamTotal.0")
        let group = element("roundDetail.team.0").frame
        let tag = element("roundDetail.matchTag.0").frame
        XCTAssertEqual(tag.midX, group.midX, accuracy: 2)
        let member = element("roundDetail.team.0").descendants(matching: .button).firstMatch
        XCTAssertLessThan(tag.maxY, member.frame.minY)
        captureHeader("Best ball header")
        tap(elements(prefix: "roundDetail.player.").firstMatch.identifier)
        assertExists("screen.playerCard")
    }

    /// RD-PL-07: scramble has one shared score per side, with all four members independently tappable.
    func testScrambleHeader() {
        launch(Options(seed: .matchScramble, route: "roundDetail"))
        assertExists("roundDetail.team.0")
        assertExists("roundDetail.team.1")
        waitForCount("roundDetail.player.", 4)
        assertExists("roundDetail.teamTotal.0")
        assertExists("roundDetail.teamTotal.1")
        waitForCount("roundDetail.teamNet.", 0)
        let members = element("roundDetail.team.0").descendants(matching: .button).matching(NSPredicate(format: "identifier BEGINSWITH %@", "roundDetail.player."))
        XCTAssertEqual(members.count, 2)
        let total = element("roundDetail.teamTotal.0").frame
        XCTAssertGreaterThan(total.midX, members.element(boundBy: 0).frame.midX)
        XCTAssertLessThan(total.midX, members.element(boundBy: 1).frame.midX)
        captureHeader("Scramble header")
    }

    /// Solo scramble members and both totals stay centered in a valid 2v1 setup.
    func testTwoVersusOneScrambleHeader() {
        launch(Options(seed: .matchScrambleTwoVsOne, route: "roundDetail"))
        waitForCount("roundDetail.player.", 3)
        for side in 0...1 {
            let group = element("roundDetail.team.\(side)")
            let members = group.descendants(matching: .button)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "roundDetail.player."))
            XCTAssertEqual(members.count, side == 0 ? 2 : 1)
            let total = element("roundDetail.teamTotal.\(side)")
            XCTAssertEqual(total.frame.midX, group.frame.midX, accuracy: 2)
            for index in 0..<members.count {
                XCTAssertGreaterThan(total.frame.minY, members.element(boundBy: index).frame.maxY)
            }
            if side == 1 { XCTAssertEqual(members.firstMatch.frame.midX, group.frame.midX, accuracy: 2) }
        }
        XCTAssertEqual(element("roundDetail.teamTotal.0").frame.midY,
                       element("roundDetail.teamTotal.1").frame.midY, accuracy: 2)
        captureHeader("Two versus one scramble header")
        tap(element("roundDetail.team.1").descendants(matching: .button).firstMatch.identifier)
        assertExists("screen.playerCard")
    }

    /// RD-PL-07: the three-member side gets more width and totals sit below avatars in both groups.
    func testThreeVersusOneHeaderInDark() {
        launch(Options(seed: .matchScrambleThreeVsOne, appearance: .dark, route: "roundDetail"))
        waitForCount("roundDetail.player.", 4)
        let a = element("roundDetail.team.0"), b = element("roundDetail.team.1")
        XCTAssertEqual(a.frame.width / b.frame.width, 1.5, accuracy: 0.05)
        XCTAssertEqual(element("roundDetail.teamTotal.0").frame.midY,
                       element("roundDetail.teamTotal.1").frame.midY, accuracy: 2)
        for side in 0...1 {
            let group = element("roundDetail.team.\(side)")
            let member = group.descendants(matching: .button).firstMatch
            let total = element("roundDetail.teamTotal.\(side)")
            XCTAssertGreaterThan(total.frame.minY, member.frame.maxY)
        }
        captureHeader("Three versus one header Dark")
    }

    /// RD-PL-08: ties have one shared chip, with no chip attributed to either side.
    func testHalvedHeaderHasOneSharedChip() {
        launch(Options(seed: .matchHalved, route: "roundDetail"))
        assertExists("roundDetail.matchTag.shared")
        assertMissing("roundDetail.matchTag.0")
        assertMissing("roundDetail.matchTag.1")
        waitForCount("roundDetail.player.", 2)
        captureHeader("Halved singles header")
    }

    private func captureHeader(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The system share sheet (`ActivityListView`), however iOS nests it.
    private var shareSheet: XCUIElement { app.otherElements["ActivityListView"].firstMatch }

    /// RD-SH-01…02, RP-TS-08, RP-EX-03: Share opens the system share sheet with the PDF, and Share works
    /// again after the sheet is closed (each share makes a fresh file). Both layouts reach the sheet.
    func testShareOpensTheShareSheet() {
        for seed in [Seed.twoPlayers, .fullHistory] { // 9-hole rounds, then a mix with 18 holes
            launch(Options(seed: seed, route: "roundDetail"))
            assertExists("roundDetail.scorecard")
            tap("roundDetail.share")
            XCTAssertTrue(shareSheet.waitForExistence(timeout: timeout), "the share sheet didn't open (\(seed))")
            XCTAssertEqual(app.alerts.count, 0)
            // The sheet opens at the medium detent; a tap on the dimmed screen above it closes it.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
            XCTAssertTrue(shareSheet.waitForNonExistence(timeout: timeout), "the share sheet didn't close (\(seed))")
            XCTAssertTrue(element("roundDetail.share").waitForExistence(timeout: timeout))
            tap("roundDetail.share")
            XCTAssertTrue(shareSheet.waitForExistence(timeout: timeout), "Share didn't work a second time (\(seed))")
        }
    }

    /// RD-SH-01, #228: after the share sheet closes, Back returns to a working Home. With the system sheet
    /// wrapped in a SwiftUI sheet, this pop often crashed SwiftUI's glass rendering (2 of 3 runs) and otherwise
    /// left Home's glass buttons undrawn; no pauses, since the crash came on a quick Back.
    func testBackAfterSharingReturnsHome() {
        launch(seed: .twoPlayers)
        waitForCount("home.rounds.row.", 3)
        tap(elements(prefix: "home.rounds.row.").firstMatch.identifier)
        assertExists("roundDetail.scorecard")
        tap("roundDetail.share")
        XCTAssertTrue(shareSheet.waitForExistence(timeout: timeout), "the share sheet didn't open")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: timeout), "the share sheet didn't close")
        tap("roundDetail.back")
        assertExists("home.settings")
        tap("home.settings")
        assertExists("screen.settings")
    }

    /// RP-EX-07, RP-TS-08: when the PDF can't be made, the alert shows and nothing is shared.
    func testShareFailureShowsTheAlert() {
        launch(Options(seed: .twoPlayers, route: "roundDetail", flags: ["-uiTestMockPDF", "fail"]))
        tap("roundDetail.share")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: timeout), "the error alert didn't show")
        XCTAssertFalse(shareSheet.exists)
        tap("roundPDF.errorAlert.ok")
        XCTAssertTrue(element("roundDetail.share").waitForExistence(timeout: timeout))
    }

    /// RD-SH-05, RP-EX-02, RP-TS-08: a slow PDF shows progress in place of the button until the sheet appears.
    func testSlowShareShowsProgress() {
        launch(Options(seed: .twoPlayers, route: "roundDetail", flags: ["-uiTestMockPDF", "slow"]))
        tap("roundDetail.share")
        assertExists("roundDetail.shareProgress")
        XCTAssertTrue(shareSheet.waitForExistence(timeout: timeout))
        XCTAssertFalse(element("roundDetail.shareProgress").exists)
    }

    /// RD-ED-01…03, HP-ED-01, 02 (#87): Edit opens Hole play on hole 1 with Done instead of Exit; a changed
    /// score shows on Round detail after Done.
    func testEditChangesTheRound() {
        launch(Options(seed: .onePlayer, route: "roundDetail"))
        let player = elements(prefix: "roundDetail.player.").firstMatch
        XCTAssertTrue(player.waitForExistence(timeout: timeout))
        let before = player.label
        tap("roundDetail.edit")
        assertExists("hole.done")
        assertMissing("hole.exit")
        let holeCard = element("hole.infoCard")
        XCTAssertTrue(holeCard.waitForExistence(timeout: timeout))
        XCTAssertTrue(holeCard.label.hasPrefix("Hole 1,"), holeCard.label)
        tap("hole.leaderboard") // one player: straight to Enter score, from the saved score (HP-ED-01)
        tap("score.increase")
        tap("score.save")
        assertMissing("hole.panel")
        XCTAssertTrue(holeCard.label.hasPrefix("Hole 1,"), holeCard.label) // no auto-advance (HP-ED-03)
        tap("hole.done")
        XCTAssertTrue(player.waitForExistence(timeout: timeout))
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", before), object: player)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: timeout), .completed, "Round detail still reads \(before)")
    }
}
