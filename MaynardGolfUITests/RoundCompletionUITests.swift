import XCTest

/// RC-BH, RD-TOP-06 (#459): completion uses Round detail directly.
final class RoundCompletionUITests: MaynardUITestCase {
    private func open() {
        launch(Options(seed: .twoPlayers, route: "completedRound"))
        assertExists("roundDetail.done")
    }

    func testDoneGoesHomeAndHistoryUsesNormalNavigation() {
        open()
        assertExists("roundDetail.scorecard")
        assertExists("roundDetail.edit")
        assertExists("roundDetail.share")
        assertMissing("roundDetail.back")
        XCTAssertEqual(element("navigation.title").label, "Round Complete")
        tap("roundDetail.done")
        assertExists("home.settings")
        assertMissing("roundDetail.done")
        elements(prefix: "home.rounds.row.").firstMatch.tap()
        assertExists("roundDetail.back")
        assertMissing("roundDetail.done")
        XCTAssertEqual(element("navigation.title").label, "Round detail")
        tap("roundDetail.back")
        assertExists("home.settings")
    }

    func testEditingReturnsToCompletionDetail() {
        open()
        tap("roundDetail.edit")
        assertExists("hole.done")
        tap("hole.done")
        assertExists("roundDetail.done")
        assertExists("roundDetail.scorecard")
        XCTAssertEqual(element("navigation.title").label, "Round Complete")
    }
}
