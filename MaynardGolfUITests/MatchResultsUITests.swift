import XCTest

/// #340–342: completion and result wiring on the screens that own the new summaries.
final class MatchResultsUITests: MaynardUITestCase {
    func testLastBestBallScoreShowsResultAndTravelsToHistory() {
        launch(Options(seed: .matchBestBallFinishing, route: "holePlay"))
        tap("hole.openPlayers")
        waitForCount("players.enterScore.", 4)
        elements(prefix: "players.enterScore.").element(boundBy: 3).tap()
        tap("score.save")
        assertExists("roundDetail.done")
        assertExists("roundDetail.scorecard")
        assertExists("roundDetail.match")
        assertExists("roundDetail.matchTag.0")
        assertMissing("roundDetail.matchTag.1")
        capture("Best ball final result")
        tap("roundDetail.done")
        waitForCount("roundRow.match.", 1)
        capture("Home completed match row")
        elements(prefix: "home.rounds.row.").firstMatch.tap()
        assertExists("roundDetail.match")
    }

    func testHalvedMatchHasSharedResultAndNoWinner() {
        launch(Options(seed: .matchHalved, route: "completedRound"))
        assertExists("roundDetail.matchTag.shared")
        assertMissing("roundDetail.matchTag.0")
        assertMissing("roundDetail.matchTag.1")
        capture("Halved match result")
    }

    func testStrokeNetOnCompletion() {
        launch(Options(seed: .strokeNetFinished, route: "completedRound"))
        assertExists("roundDetail.done")
        assertExists("roundDetail.scorecard")
        assertExists("roundDetail.match")
        waitForCount("roundDetail.net.", 0)
        waitForCount("roundDetail.teamNet.", 0)
        capture("Round Complete gross header, net in scorecard")
    }

    func testScrambleUsesTeamRowsAndGrossTotals() {
        launch(Options(seed: .matchScrambleFinished, appearance: .dark, route: "completedRound"))
        assertExists("roundDetail.teamTotal.0")
        assertExists("roundDetail.teamTotal.1")
        assertExists("roundDetail.matchTag.0")
        waitForCount("roundDetail.team.", 2)
        capture("Scramble completion Dark")
    }

    func testHomeShowsLiveAndClosedMatchStates() {
        for seed in [Seed.matchBestBallAllSquare, .matchClosedEarly, .matchScramble] {
            launch(seed: seed)
            assertExists("home.inProgress.match")
            capture("Home match state — \(seed.rawValue)")
        }
    }

    func testAllRoundsShowMatchResultAndScrambleChips() {
        launch(Options(seed: .matchScrambleFinished, route: "allRounds"))
        waitForCount("roundRow.match.", 1)
        capture("All rounds scramble row")
        elements(prefix: "allRounds.row.").firstMatch.tap()
        assertExists("roundDetail.match")
    }

    /// HOME-RR-04, #376: the result chip sits under the winning side; a tie or a level live match shows one
    /// shared chip instead.
    func testRoundRowsDrawTheirResultChips() {
        for (seed, side, shared) in [(Seed.matchBestBallFinished, 1, 0), (.matchHalved, 0, 1), (.matchBestBallAllSquare, 0, 1)] {
            launch(Options(seed: seed, route: "allRounds"))
            waitForCount("roundRow.match.", 1)
            waitForCount("roundRow.result.shared.", shared)
            XCTAssertEqual(elements(prefix: "roundRow.result.a.").count + elements(prefix: "roundRow.result.b.").count, side,
                           "\(seed.rawValue): side result chips")
            capture("All rounds result chips — \(seed.rawValue)")
        }
    }

    /// #389: one box per side, proportional team widths, and the result centered 4 pt below it.
    func testTeamHistoryBoxesAndResultBelow() {
        for seed in [Seed.matchBestBallFinished, .matchScrambleFinished, .matchScrambleThreeVsOne] {
            launch(Options(seed: seed, route: "allRounds"))
            waitForCount("roundRow.match.", 1)
            waitForCount("box.roundRow.result.", 2)
            let boxes = elements(prefix: "box.roundRow.result.")
            let first = boxes.element(boundBy: 0), second = boxes.element(boundBy: 1)
            XCTAssertEqual(first.frame.minY, second.frame.minY, accuracy: 1)
            XCTAssertLessThanOrEqual(first.frame.height, 56, "Team rows have names/scores, without avatars")
            if seed == .matchScrambleThreeVsOne {
                XCTAssertEqual(first.frame.width / second.frame.width, 3, accuracy: 0.1)
            } else {
                XCTAssertEqual(first.frame.width, second.frame.width, accuracy: 1)
            }
            let result = elements(prefix: "roundRow.result.a.").firstMatch
            XCTAssertTrue(result.exists)
            XCTAssertEqual(result.frame.midX, first.frame.midX, accuracy: 1)
            XCTAssertEqual(result.frame.minY, first.frame.maxY + 4, accuracy: 1)
            capture("Single team boxes — \(seed.rawValue)")
        }
    }

    func testPlayerHistoryIncludesScrambleAndBestBallResult() {
        for seed in [Seed.matchScrambleFinished, .matchBestBallFinished] {
            launch(Options(seed: seed, route: "playerCard"))
            assertExists("screen.playerCard")
            let result = elements(prefix: "roundRow.match.").firstMatch
            for _ in 0..<5 {
                if result.exists && result.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(result.exists)
            capture("Player history — \(seed.rawValue)")
        }
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
