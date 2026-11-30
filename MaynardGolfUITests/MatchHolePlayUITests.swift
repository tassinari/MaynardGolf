import XCTest

/// Match layout and panel wiring only; tag values and finality are unit-tested (HP-LB-MP, #333).
final class MatchHolePlayUITests: MaynardUITestCase {
    func testBestBallTagsAndGroupedPlayers() {
        launch(Options(seed: .matchBestBall, route: "holePlay"))
        assertExists("hole.leaderboard")
        assertExists("leaderboard.matchTag.0")
        assertExists("leaderboard.matchTag.1")
        let row = elements(prefix: "hole.leaderboard.").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: timeout))
        row.tap()
        assertExists("players.sheet")
        assertExists("players.vs")
        waitForCount("players.enterScore.", 4)
    }

    func testThreeVsOneScrambleHasTwoSideRows() {
        launch(Options(seed: .matchScrambleThreeVsOne, route: "holePlay"))
        assertExists("leaderboard.side.a")
        assertExists("leaderboard.side.b")
    }
}
