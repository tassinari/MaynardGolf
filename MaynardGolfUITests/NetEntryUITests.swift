import XCTest

/// Only entry wiring: the arithmetic and gross persistence are unit-tested (HP-ES-HC, #334).
final class NetEntryUITests: MaynardUITestCase {
    func testStrokeHoleShowsDotsAndNetLabel() {
        launch(Options(seed: .strokeNet, route: "holePlay"))
        let row = elements(prefix: "hole.leaderboard.").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: timeout))
        row.tap()
        assertExists("score.sheet")
        assertExists("enterScore.strokeDots")
        assertExists("enterScore.netLabel")
    }
}
