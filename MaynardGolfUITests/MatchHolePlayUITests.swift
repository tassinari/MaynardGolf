import XCTest

/// Match layout and panel wiring only; tag values and finality are unit-tested (HP-LB-MP, #333).
final class MatchHolePlayUITests: MaynardUITestCase {
    func testBestBallTagsAndGroupedPlayers() {
        launch(Options(seed: .matchBestBallClosedEarly, route: "holePlay"))
        assertExists("hole.leaderboard")
        assertExists("leaderboard.matchTag.0")
        assertMissing("leaderboard.matchTag.1")
        assertMissing("leaderboard.matchTag.shared")
        assertChipClearsNames("leaderboard.matchTag.0")
        capture("Best ball winning side — collapsed")
        let row = elements(prefix: "hole.leaderboard.").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: timeout))
        row.tap()
        assertExists("players.sheet")
        assertExists("players.vs")
        waitForCount("players.enterScore.", 4)
        waitForCount("leaderboard.matchTag.", 1)
        assertExists("leaderboard.matchTag.0")
        capture("Best ball winning side — Players")
    }

    func testBestBallAllSquareHasOneSharedChip() {
        launch(Options(seed: .matchBestBallAllSquare, route: "holePlay"))
        assertExists("leaderboard.matchTag.shared")
        waitForCount("leaderboard.matchTag.", 1)
        assertChipClearsNames("leaderboard.matchTag.shared")
        capture("Best ball all square — collapsed")
        tap("hole.openPlayers")
        assertExists("players.sheet")
        assertExists("players.vs")
        assertExists("leaderboard.matchTag.shared")
        waitForCount("leaderboard.matchTag.", 1)
        waitForCount("players.enterScore.", 4)
        capture("Best ball all square — Players")
    }

    private func assertChipClearsNames(_ identifier: String) {
        waitForCount("hole.leaderboard.", 4)
        let chip = element(identifier).frame
        let players = elements(prefix: "hole.leaderboard.")
        for index in 0..<4 {
            XCTAssertLessThanOrEqual(chip.maxY, players.element(boundBy: index).frame.minY)
        }
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testThreeVsOneScrambleHasTwoSideRows() {
        launch(Options(seed: .matchScrambleThreeVsOne, route: "holePlay"))
        assertExists("leaderboard.side.a")
        assertExists("leaderboard.side.b")
    }
}
