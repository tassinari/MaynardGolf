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
        assertExists("scorecard.match.row")
        assertExists("scorecard.hcp.1")
        let landscape = XCTAttachment(screenshot: app.screenshot())
        landscape.name = "Best ball landscape"
        landscape.lifetime = .keepAlways
        add(landscape)
    }
}
