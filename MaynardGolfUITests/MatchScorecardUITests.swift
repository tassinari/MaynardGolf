import XCTest

/// SC-PT/LS-HC/MP: the best-ball Card keeps handicap and match content through rotation (#338).
final class MatchScorecardUITests: MaynardUITestCase {
    func testBestBallCardThroughRotation() {
        defer { XCUIDevice.shared.orientation = .portrait }
        launch(Options(seed: .matchBestBall, route: "scorecard"))
        assertExists("scorecard.hcp.1")
        assertExists("scorecard.match.1")
        let portrait = XCTAttachment(screenshot: app.screenshot())
        portrait.name = "Best ball portrait"
        portrait.lifetime = .keepAlways
        add(portrait)
        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = NSPredicate { _, _ in
            self.app.windows.firstMatch.frame.width > self.app.windows.firstMatch.frame.height
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: rotated, object: nil)],
                                      timeout: timeout), .completed)
        assertExists("scorecard.match.row")
        assertExists("scorecard.hcp.1")
        let landscape = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        landscape.name = "Best ball landscape"
        landscape.lifetime = .keepAlways
        add(landscape)
    }
}
