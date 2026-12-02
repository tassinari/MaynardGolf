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

    /// The compact tied label stays wired to the shared cell through portrait/landscape switching.
    func testAllSquareCardThroughRotation() {
        defer { XCUIDevice.shared.orientation = .portrait }
        launch(Options(seed: .matchBestBallAllSquare, route: "scorecard"))
        assertExists("scorecard.match.3")
        XCTAssertTrue(element("scorecard.match.3").label.hasSuffix(" AS"))
        captureASCard("AS portrait scorecard")
        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = NSPredicate { _, _ in
            self.app.windows.firstMatch.frame.width > self.app.windows.firstMatch.frame.height
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: rotated, object: nil)],
                                      timeout: timeout), .completed)
        assertExists("scorecard.match.row")
        let labels = elements(prefix: "scorecard.match.row", exact: true).allElementsBoundByIndex.map(\.label)
        XCTAssertEqual(labels.filter { $0.hasSuffix(" AS") }.count, 3)
        captureASCard("AS landscape scorecard")
    }

    private func captureASCard(_ name: String) {
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = name
        capture.lifetime = .keepAlways
        add(capture)
    }

}
