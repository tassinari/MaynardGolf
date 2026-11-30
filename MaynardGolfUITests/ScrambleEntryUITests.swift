import XCTest

/// Side entry and auto-advance wiring; ownership/progress/editing are unit-tested (HP-ES-TM, #335).
final class ScrambleEntryUITests: MaynardUITestCase {
    func testBothSidesScoreBeforeAutoAdvance() {
        launch(Options(seed: .matchScramble, route: "holePlay", flags: ["-uiTestAutoAdvance"]))
        assertExists("leaderboard.side.a")
        XCTAssertTrue(element("hole.infoCard").label.hasPrefix("Hole 4"))
        tap("leaderboard.side.a")
        assertExists("score.sheet")
        XCTAssertTrue(element("score.playerName").label.contains("Mark"))
        tap("score.quick.4")
        tap("score.save")
        assertExists("leaderboard.side.b")
        XCTAssertTrue(element("hole.infoCard").label.hasPrefix("Hole 4"))
        tap("leaderboard.side.b")
        tap("score.quick.5")
        tap("score.save")
        let moved = NSPredicate(format: "label BEGINSWITH %@", "Hole 5")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: moved, object: element("hole.infoCard"))], timeout: 10), .completed)
        assertExists("leaderboard.side.a")
        assertExists("leaderboard.side.b")
    }
}
