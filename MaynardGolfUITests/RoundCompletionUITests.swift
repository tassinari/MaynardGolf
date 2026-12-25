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

    /// RD-TOP-06: the longer completion title must fit between the X and the trailing actions.
    func testCompletionTitleClearsActions() {
        launch(Options(seed: .strokeNetFinished, route: "completedRound"))
        assertExists("roundDetail.done")
        assertExists("navigation.title")
        assertExists("roundDetail.edit")
        assertExists("roundDetail.share")
        let title = element("navigation.title").frame
        XCTAssertLessThanOrEqual(element("roundDetail.done").frame.maxX, title.minX,
                                 "The completion title must clear the X button")
        XCTAssertLessThanOrEqual(title.maxX, element("roundDetail.edit").frame.minX,
                                 "The completion title must clear Edit and Share")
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
