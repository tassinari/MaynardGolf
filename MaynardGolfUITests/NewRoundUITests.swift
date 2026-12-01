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

    private func players(on side: String) -> Int {
        elements(prefix: "newRound.side.\(side).player.").count
    }

    private func dragHandle(_ source: Int, to destination: Int) {
        let start = element("newRound.slot.\(source)").coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5))
        let end = element("newRound.slot.\(destination)").coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: source > destination ? 0.15 : 0.85))
        start.press(forDuration: 0.3, thenDragTo: end)
    }

    /// DS-NV-04: the table extends under both bars while its insets keep controls reachable.
    func testTableScrollsUnderBarsAndReachesBothEnds() {
        open()
        let table = app.tables["newRound.players.table"]
        let cancel = element("newRound.cancel")
        let teeOff = element("newRound.teeOff")
        XCTAssertLessThan(table.frame.minY, cancel.frame.minY)
        XCTAssertGreaterThan(table.frame.maxY, teeOff.frame.maxY)
        XCTAssertGreaterThanOrEqual(element("newRound.format.stroke").frame.minY, cancel.frame.maxY)
        for slot in 0..<4 { fill(slot) }
        table.swipeUp()
        let toggle = reveal("newRound.handicap.toggle")
        XCTAssertTrue(toggle.isHittable)
        XCTAssertLessThanOrEqual(toggle.frame.maxY, teeOff.frame.minY)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "New round bottom inset and CTA fade"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        table.swipeDown()
        XCTAssertTrue(element("newRound.format.stroke").isHittable)
        XCTAssertTrue(element("newRound.slot.0.tee").isHittable)
    }

    func testStrokeNativeReorderInBothDirections() {
        open()
        for slot in 0..<4 { fill(slot) }
        XCTAssertTrue(app.tables["newRound.players.table"].exists)
        let firstTeeLabel = element("newRound.slot.0.tee").label
        tap("newRound.reorder")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Native player reorder controls"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        dragHandle(0, to: 3)
        XCTAssertEqual(element("newRound.slot.3.tee").label, firstTeeLabel)
        dragHandle(3, to: 0)
        XCTAssertEqual(element("newRound.slot.0.tee").label, firstTeeLabel)
        tap("newRound.reorder")
        tap("newRound.slot.0.tee")
        tap("newRound.slot.0.tee.blue")
        XCTAssertTrue(element("newRound.slot.0.tee").label.contains("Blue"))
    }

    func testMatchDragAndRefusedEmptySide() {
        open()
        for slot in 0..<4 { fill(slot) }
        tap("newRound.format.match")
        assertExists("newRound.vs")
        XCTAssertEqual(players(on: "a"), 2)
        XCTAssertEqual(players(on: "b"), 2)
        tap("newRound.reorder")
        dragHandle(0, to: 3)
        // The authoritative rows refresh after UIKit finishes settling the drop.
        waitForCount("newRound.side.a.player.", 1)
        waitForCount("newRound.side.b.player.", 3)
        dragHandle(0, to: 2)
        XCTAssertEqual(players(on: "a"), 1)
        XCTAssertEqual(players(on: "b"), 3)
    }

    func testNativeLongPressMoveAndCancelledDrag() {
        open()
        fill(0)
        fill(1)
        let first = element("newRound.slot.0.tee").label
        let second = element("newRound.slot.1.tee").label
        let source = element("newRound.slot.0").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        let outsideTable = element("newRound.players.table").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: -20))
        source.press(forDuration: 0.8, thenDragTo: outsideTable)
        XCTAssertEqual(element("newRound.slot.0.tee").label, first)
        XCTAssertEqual(element("newRound.slot.1.tee").label, second)
        source.press(forDuration: 0.8, thenDragTo: element("newRound.slot.1").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.9)))
        XCTAssertEqual(element("newRound.slot.1.tee").label, first)
        XCTAssertEqual(element("newRound.slot.0.tee").label, second)
    }

    func testNativeSwipeRemovalLeavesFillableSlot() {
        open()
        fill(0)
        fill(1)
        element("newRound.slot.0").swipeLeft()
        // UIKit owns the contextual action button. Tap its trailing position relative to
        // the identified row, without depending on the system button's localized title.
        element("newRound.slot.0").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        assertMissing("newRound.slot.0.tee")
        assertExists("newRound.slot.1.tee")
        fill(0)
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
        assertExists("leaderboard.side.a")
        assertExists("leaderboard.side.b")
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
        let allowance = reveal("newRound.handicap.allowance")
        allowance.adjust(toNormalizedSliderPosition: 0.5)
        let percent = Int((allowance.value as? String ?? "").filter(\.isNumber))
        XCTAssertTrue((40...60).contains(percent ?? -1), "the native slider should keep tracking through value updates")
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
