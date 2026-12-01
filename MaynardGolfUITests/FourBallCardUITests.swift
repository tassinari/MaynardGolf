import XCTest

/// #358, HP-LB-MP-02/04: compact best-ball sides open the full individual player panel.
final class FourBallCardUITests: MaynardUITestCase {
    func testCompactSidesOpenFullPlayersAndScoreEntry() {
        launch(Options(seed: .matchBestBall, route: "holePlay"))
        assertExists("leaderboard.side.a")
        assertExists("leaderboard.side.b")
        waitForCount("leaderboard.matchTag.", 1)
        let a = element("leaderboard.side.a").frame
        let b = element("leaderboard.side.b").frame
        XCTAssertEqual(a.minY, b.minY, accuracy: 2)
        XCTAssertGreaterThanOrEqual(b.minX, a.maxX)
        XCTAssertEqual(a.width, b.width, accuracy: 2)
        XCTAssertLessThan(element("hole.openPlayers").frame.height, 180)
        waitForCount("hole.leaderboard.", 4)
        capture("Four-ball compact team card")
        tap("hole.openPlayers")
        assertExists("players.sheet")
        assertExists("players.vs")
        waitForCount("players.enterScore.", 4)
        assertMissing("leaderboard.side.a")
        capture("Four-ball full player panel")
        elements(prefix: "players.enterScore.").firstMatch.tap()
        assertExists("score.sheet")
        tap("score.back")
        assertExists("players.sheet")
        tap("players.close")
        assertExists("leaderboard.side.a")
    }

    /// #362/#364: the winning chip straddles its outline while both teams keep their player rows aligned.
    func testClosedMatchKeepsSideCardsAligned() {
        launch(Options(seed: .matchBestBallClosedEarly, route: "holePlay"))
        assertExists("leaderboard.side.a")
        assertExists("leaderboard.side.b")
        assertExists("leaderboard.matchTag.0")
        assertMissing("leaderboard.matchTag.1")
        let a = element("leaderboard.side.a").frame
        let b = element("leaderboard.side.b").frame
        // The leading group's accessibility bounds include its chip above the outline.
        // Compare the actual member rows below, whose positions must remain aligned.
        XCTAssertEqual(a.width, b.width, accuracy: 2)
        waitForCount("hole.leaderboard.", 4)
        let players = elements(prefix: "hole.leaderboard.")
        XCTAssertEqual(players.element(boundBy: 0).frame.midY, players.element(boundBy: 2).frame.midY, accuracy: 2)
        XCTAssertEqual(players.element(boundBy: 1).frame.midY, players.element(boundBy: 3).frame.midY, accuracy: 2)
        capture("Closed best-ball aligned side cards")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
