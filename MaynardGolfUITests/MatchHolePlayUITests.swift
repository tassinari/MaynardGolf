import XCTest

/// Match layout and panel wiring only; tag values and finality are unit-tested (HP-LB-MP, #333).
final class MatchHolePlayUITests: MaynardUITestCase {
    /// #371: singles keep the compact two-player silhouette, and each tile opens its own entry.
    func testSinglesUseCompactCardsAndOpenTheirOwnEntry() {
        launch(Options(seed: .matchSingles, route: "holePlay"))
        waitForCount("hole.leaderboard.", 2)
        let cards = elements(prefix: "hole.leaderboard.")
        let first = cards.element(boundBy: 0)
        let second = cards.element(boundBy: 1)
        XCTAssertLessThanOrEqual(first.frame.height, 90, "Singles tile should match the compact reference")
        XCTAssertEqual(first.frame.minY, second.frame.minY, accuracy: 1)
        XCTAssertEqual(first.frame.width, second.frame.width, accuracy: 1)
        XCTAssertLessThan(first.frame.maxX, second.frame.minX)
        capture("Singles match — compact cards")
        for index in 0..<2 {
            let card = elements(prefix: "hole.leaderboard.").element(boundBy: index)
            let name = card.label.replacingOccurrences(of: "Enter score for ", with: "")
            card.tap()
            assertExists("score.save")
            XCTAssertTrue(element("score.playerName").label.contains(name))
            tap("score.close")
            waitForCount("hole.leaderboard.", 2)
        }
    }

    func testSinglesTagsStayInlineForLiveAndFinalMatches() {
        for seed in [Seed.matchSingles, .matchClosedEarly, .matchHalved] {
            launch(Options(seed: seed, route: "holePlay"))
            waitForCount("hole.leaderboard.", 2)
            XCTAssertGreaterThan(elements(prefix: "leaderboard.matchTag.").count, 0)
            let cards = elements(prefix: "hole.leaderboard.")
            for index in 0..<2 {
                let card = cards.element(boundBy: index)
                XCTAssertLessThanOrEqual(card.frame.height, 90)
                let id = card.identifier.replacingOccurrences(of: "hole.leaderboard.", with: "")
                let score = element("leaderboard.holeScore.\(id)")
                XCTAssertTrue(score.exists)
                let tag = element("leaderboard.matchTag.\(index)")
                if tag.exists {
                    XCTAssertEqual(tag.frame.midY, score.frame.midY, accuracy: 1)
                    XCTAssertLessThanOrEqual(tag.frame.maxX, score.frame.minX)
                }
            }
            capture("Singles match — \(seed.rawValue)")
        }
    }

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
