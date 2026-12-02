import XCTest

/// Only entry wiring: the arithmetic and gross persistence are unit-tested (HP-ES-HC, #334).
final class NetEntryUITests: MaynardUITestCase {
    func testStrokeHoleShowsDotsAndNetLabel() {
        launch(Options(seed: .strokeNet, route: "holePlay"))
        let row = elements(prefix: "hole.leaderboard.").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: timeout))
        capture("Bottom card — dots beside names")
        row.tap()
        assertExists("score.sheet")
        assertExists("enterScore.strokeDots")
        assertExists("enterScore.netLabel")
        assertDotsBesideName("enterScore.strokeDots", name: "score.playerName")
        XCTAssertLessThan(element("enterScore.strokeDots").frame.maxY, element("score.holeSubtitle").frame.minY)
        capture("Score entry — dots beside name")
    }
    func testPlayersDotsFollowTheNameIntoEntry() {
        launch(Options(seed: .matchBestBall, route: "holePlay"))
        capture("Best ball bottom card — dots beside names")
        tap("hole.openPlayers")
        assertExists("players.sheet")
        let dots = elements(prefix: "players.strokeDots.").firstMatch
        XCTAssertTrue(dots.waitForExistence(timeout: timeout))
        let id = String(dots.identifier.dropFirst("players.strokeDots.".count))
        assertDotsBesideName(dots.identifier, name: "players.name.\(id)")
        capture("Players — dots beside name")
        tap("players.enterScore.\(id)")
        assertExists("score.sheet")
        assertDotsBesideName("enterScore.strokeDots", name: "score.playerName")
        capture("Best ball entry — dots beside name")
    }

    private func assertDotsBesideName(_ dots: String, name: String) {
        assertExists(dots)
        assertExists(name)
        XCTAssertGreaterThanOrEqual(element(dots).frame.minX, element(name).frame.maxX)
        XCTAssertEqual(element(dots).frame.midY, element(name).frame.midY, accuracy: 1)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
