import XCTest

/// Setup screen wiring only; slot rules are unit-tested (NR-FMT/PLY/TM/TEE, #326).
final class NewRoundUITests: MaynardUITestCase {
    private func open(_ seed: Seed = .fullHistory, flags: [String] = []) {
        launch(seed: seed, flags: flags)
        tap("home.newRound")
        assertExists("newRound.teeOff")
    }

    private func fill(_ slot: Int) {
        tap("newRound.slot.\(slot)")
        let choice = elements(prefix: "pickPlayer.row.").matching(NSPredicate(format: "enabled == YES")).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: timeout))
        choice.tap()
        assertExists("newRound.slot.\(slot).tee")
    }

    private func handles(on side: String) -> Int {
        element("newRound.side.\(side)").descendants(matching: .any)
            .matching(NSPredicate(format: "identifier ENDSWITH %@", ".handle")).count
    }

    /// A lower-half drop can move the first player directly into the final stroke position (#350).
    func testStrokeDragFromFirstToLastSlot() {
        open()
        for slot in 0..<4 { fill(slot) }
        let firstTeeLabel = element("newRound.slot.0.tee").label
        let target = element("newRound.slot.3").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        element("newRound.slot.0.handle").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.8, thenDragTo: target)
        XCTAssertEqual(element("newRound.slot.3.tee").label, firstTeeLabel)
    }

    func testMatchDragAndRefusedEmptySide() {
        open()
        for slot in 0..<4 { fill(slot) }
        tap("newRound.format.match")
        assertExists("newRound.vs")
        assertExists("newRound.teamFormat.scramble")
        XCTAssertEqual(handles(on: "a"), 2)
        XCTAssertEqual(handles(on: "b"), 2)
        element("newRound.slot.0.handle").press(forDuration: 0.8, thenDragTo: element("newRound.slot.3.handle"))
        XCTAssertEqual(handles(on: "a"), 1)
        XCTAssertEqual(handles(on: "b"), 3)
        element("newRound.slot.0.handle").press(forDuration: 0.8, thenDragTo: element("newRound.slot.2.handle"))
        XCTAssertEqual(handles(on: "a"), 1)
        XCTAssertEqual(handles(on: "b"), 3)
    }

    func testMatchOwnTeeAndTeeOff() {
        open()
        for slot in 0..<4 { fill(slot) }
        tap("newRound.slot.0.tee")
        tap("newRound.slot.0.tee.blue")
        XCTAssertTrue(element("newRound.slot.0.tee").label.contains("Blue"))
        tap("newRound.format.match")
        tap("newRound.teamFormat.scramble")
        tap("newRound.teeOff")
        assertExists("hole.leaderboard")
    }

    func testMarqueeDefaultAndSinglesTeamVisibility() {
        open(.twoPlayersMarquee)
        assertExists("newRound.slot.0.tee")
        fill(1)
        tap("newRound.format.match")
        assertExists("newRound.vs")
        assertMissing("newRound.teamFormat.scramble")
        XCTAssertTrue(element("newRound.teeOff").isEnabled)
    }

    func testNoMarqueeStartsEmptyAndCancelStartsNothing() {
        open(.noRound)
        XCTAssertFalse(element("newRound.teeOff").isEnabled)
        assertMissing("newRound.slot.0.tee")
        tap("newRound.cancel")
        assertExists("home.settings")
        waitForCount("home.inProgressCard", 0, exact: true)
    }

    func testFailedSaveKeepsSlots() {
        open(.noRound, flags: ["-uiTestFailPersistence"])
        fill(0)
        tap("newRound.teeOff")
        tap("newRound.saveError.ok")
        assertExists("newRound.slot.0.tee")
    }
}

/// The Handicap section and Override strokes sheet's wiring (NR-HC, NR-OV, #330, #331). The numbers are
/// unit-tested in NewRoundHandicapTests and OverrideStrokesTests.
final class NewRoundHandicapUITests: MaynardUITestCase {
    /// New round with the marquee and one more player, opened directly.
    private func openWithTwoPlayers() {
        launch(Options(seed: .twoPlayersMarquee, route: "newRound"))
        assertExists("newRound.slot.0.tee")
        tap("newRound.slot.1")
        let choice = elements(prefix: "pickPlayer.row.").matching(NSPredicate(format: "enabled == YES")).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: timeout))
        choice.tap()
        assertExists("newRound.slot.1.tee")
    }

    private func setHandicaps(on: Bool) {
        let toggle = reveal("newRound.handicap.toggle")
        guard (toggle.value as? String == "1") != on else { return }
        // Clear the sticky Tee off button, which can cover a switch that's only just on screen.
        app.swipeUp(velocity: .slow)
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, on ? "1" : "0", "the Handicap switch didn't change")
    }

    private var firstStrokes: XCUIElement {
        elements(prefix: "newRound.handicap.row.").matching(NSPredicate(format: "identifier ENDSWITH %@", ".strokes")).firstMatch
    }

    func testTheSwitchShowsAndHidesTheTable() {
        openWithTwoPlayers()
        setHandicaps(on: true)
        assertExists("newRound.handicap.allowance")
        XCTAssertTrue(firstStrokes.waitForExistence(timeout: timeout))
        setHandicaps(on: false)
        assertMissing("newRound.handicap.allowance")
        assertMissing("newRound.handicap.override")
        XCTAssertFalse(firstStrokes.exists)
    }

    func testScrambleSwapsTheSliderForSideTables() {
        launch(Options(seed: .fullHistory, route: "newRound"))
        for slot in 0..<4 {
            tap("newRound.slot.\(slot)")
            let choice = elements(prefix: "pickPlayer.row.").matching(NSPredicate(format: "enabled == YES")).firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: timeout))
            choice.tap()
            assertExists("newRound.slot.\(slot).tee")
        }
        tap("newRound.format.match")
        tap("newRound.teamFormat.bestBall")
        setHandicaps(on: true)
        reveal("newRound.handicap.allowance")
        tap("newRound.teamFormat.scramble")
        reveal("newRound.handicap.side.b.team")
        assertExists("newRound.handicap.side.a.team")
        assertMissing("newRound.handicap.allowance")
    }

    func testOverridePlusOneThenReset() {
        openWithTwoPlayers()
        setHandicaps(on: true)
        XCTAssertTrue(reveal("newRound.handicap.override").exists)
        let strokes = firstStrokes
        XCTAssertTrue(strokes.waitForExistence(timeout: timeout))
        let identifier = strokes.identifier
        let before = Int(strokes.label) ?? .min
        tap("newRound.handicap.override")
        assertExists("overrideStrokes.done")
        let playerID = identifier.dropFirst("newRound.handicap.row.".count).dropLast(".strokes".count)
        tap("overrideStrokes.row.\(playerID).increment")
        tap("overrideStrokes.done")
        assertMissing("overrideStrokes.done")
        waitForText(identifier, "\(before + 1)")
        tap("newRound.handicap.override")
        tap("overrideStrokes.reset")
        tap("overrideStrokes.done")
        waitForText(identifier, "\(before)")
    }
}
