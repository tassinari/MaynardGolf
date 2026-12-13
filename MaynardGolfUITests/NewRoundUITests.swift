import XCTest

/// Setup screen wiring only; slot rules are unit-tested (NR-FMT/PLY/TM/TEE, #326).
final class NewRoundUITests: MaynardUITestCase {
    private func open(_ seed: Seed = .fullHistory, flags: [String] = []) {
        launch(Options(seed: seed, route: "newRound", flags: flags))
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

    /// UIKit completes the native move and rebuilds the hosted accessibility rows asynchronously.
    private func waitForName(_ name: String, in slot: Int) {
        let label = element("newRound.slot.\(slot)").staticTexts.firstMatch
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", name), object: label)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: timeout), .completed)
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

    func testGroupedSetupAndInlineTeeSelection() {
        open(.twoPlayersMarquee)
        XCTAssertGreaterThanOrEqual(element("newRound.setup.title").frame.minY, element("newRound.cancel").frame.maxY)
        let format = element("newRound.format.stroke")
        let holes = element("newRound.holes.0")
        let player = element("newRound.slot.0")
        XCTAssertLessThan(format.frame.maxY, holes.frame.minY)
        XCTAssertLessThan(holes.frame.maxY, player.frame.minY)
        XCTAssertGreaterThan(format.frame.minX, player.frame.midX)
        assertMissing("newRound.teamFormat.bestBall")
        for tee in ["red", "yellow", "white", "blue"] {
            tap("newRound.slot.0.tee.\(tee)")
            XCTAssertTrue(element("newRound.slot.0.tee.\(tee)").isSelected)
        }
        let stroke = XCTAttachment(screenshot: app.screenshot())
        stroke.name = "New round stroke grouped Setup and inline tees"
        stroke.lifetime = .keepAlways
        add(stroke)
        fill(1)
        tap("newRound.format.match")
        let team = element("newRound.teamFormat.bestBall")
        XCTAssertLessThan(element("newRound.holes.0").frame.maxY, team.frame.minY)
        XCTAssertLessThan(team.frame.maxY, element("newRound.slot.0").frame.minY)
        XCTAssertTrue(element("newRound.slot.0.tee.blue").isSelected)
        XCTAssertFalse(element("newRound.slot.1.tee.blue").isSelected)
        let match = XCTAttachment(screenshot: app.screenshot())
        match.name = "New round match grouped Setup and side cards"
        match.lifetime = .keepAlways
        add(match)
    }

    func testStrokeNativeReorderInBothDirections() {
        open()
        for slot in 0..<4 { fill(slot) }
        XCTAssertTrue(app.tables["newRound.players.table"].exists)
        let firstName = element("newRound.slot.0").staticTexts.firstMatch.label
        tap("newRound.reorder")
        for slot in 0..<4 { assertMissing("newRound.slot.\(slot).tee.blue") }
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Native player reorder controls"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        dragHandle(0, to: 3)
        waitForName(firstName, in: 3)
        assertMissing("newRound.slot.3.tee.blue")
        dragHandle(3, to: 0)
        waitForName(firstName, in: 0)
        assertMissing("newRound.slot.0.tee.blue")
        // Format must still regroup the native table while Reorder remains active.
        tap("newRound.format.match")
        assertExists("newRound.vs")
        waitForCount("newRound.side.a.player.", 2)
        waitForCount("newRound.side.b.player.", 2)
        tap("newRound.format.stroke")
        assertMissing("newRound.vs")
        waitForCount("newRound.player.", 4)
        tap("newRound.reorder")
        tap("newRound.slot.0.tee.blue")
        XCTAssertTrue(element("newRound.slot.0.tee.blue").isSelected)
    }

    func testMatchDragAndRefusedEmptySide() {
        open()
        for slot in 0..<4 { fill(slot) }
        tap("newRound.format.match")
        assertExists("newRound.vs")
        XCTAssertEqual(players(on: "a"), 2)
        XCTAssertEqual(players(on: "b"), 2)
        tap("newRound.reorder")
        for slot in 0..<4 { assertMissing("newRound.slot.\(slot).tee.blue") }
        // Aim inside the other team card: lifting the source shifts the final row upward.
        dragHandle(0, to: 2)
        // The authoritative rows refresh after UIKit finishes settling the drop.
        waitForCount("newRound.side.a.player.", 1)
        waitForCount("newRound.side.b.player.", 3)
        dragHandle(0, to: 2)
        XCTAssertEqual(players(on: "a"), 1)
        XCTAssertEqual(players(on: "b"), 3)
    }

    /// NR-TEE-03: Done brings every row's tees back at once, without touching a row. XCUITest lists the tee buttons
    /// even while they aren't drawn, so this samples the screenshot at the Blue dot instead of trusting the element.
    func testDoneRestoresTeesWithoutTouchingARow() {
        open(.twoPlayersMarquee)
        fill(1)
        assertExists("newRound.slot.0.tee.blue")
        XCTAssertTrue(isDrawn("newRound.slot.0.tee.blue"))
        tap("newRound.reorder")
        assertMissing("newRound.slot.0.tee.blue")
        tap("newRound.reorder")
        assertExists("newRound.slot.0.tee.blue")
        XCTAssertTrue(isDrawn("newRound.slot.0.tee.blue"), "Row 1's tees aren't drawn after Done")
        XCTAssertTrue(isDrawn("newRound.slot.1.tee.blue"), "Row 2's tees aren't drawn after Done")
    }

    func testLongPressReleaseRestoresTeesAndFormatUpdates() {
        open(.twoPlayersMarquee)
        fill(1)
        let firstTee = element("newRound.slot.0.tee").label
        let secondTee = element("newRound.slot.1.tee").label
        let avatar = element("newRound.slot.0").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        // Release the lift in place without beginning a row move.
        avatar.press(forDuration: 0.8)
        assertExists("newRound.slot.0.tee.blue")
        assertExists("newRound.slot.1.tee.blue")
        XCTAssertTrue(isDrawn("newRound.slot.0.tee.blue"), "Row 1's tees aren't drawn after a released lift")
        XCTAssertTrue(isDrawn("newRound.slot.1.tee.blue"), "Row 2's tees aren't drawn after a released lift")
        XCTAssertEqual(element("newRound.slot.0.tee").label, firstTee)
        XCTAssertEqual(element("newRound.slot.1.tee").label, secondTee)
        tap("newRound.format.match")
        assertExists("newRound.vs")
        waitForCount("newRound.side.a.player.", 1)
        waitForCount("newRound.side.b.player.", 1)
        tap("newRound.format.stroke")
        assertMissing("newRound.vs")
        waitForCount("newRound.player.", 2)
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
        // NR-TEE-03: a cancelled drag changes no rows, so nothing reloads them; the tees must still be drawn.
        XCTAssertTrue(isDrawn("newRound.slot.0.tee.blue"), "Row 1's tees aren't drawn after a cancelled drag")
        XCTAssertTrue(isDrawn("newRound.slot.1.tee.blue"), "Row 2's tees aren't drawn after a cancelled drag")
        source.press(forDuration: 0.8, thenDragTo: element("newRound.slot.1").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.9)))
        XCTAssertEqual(element("newRound.slot.1.tee").label, first)
        XCTAssertEqual(element("newRound.slot.0.tee").label, second)
    }

    /// NR-TEE-03: swiping a row to show Remove keeps its tees, and cancelling the swipe leaves them drawn.
    func testCancelledSwipeKeepsTees() {
        open(.twoPlayersMarquee)
        fill(1)
        element("newRound.slot.0").swipeLeft()
        XCTAssertTrue(isDrawn("newRound.slot.0.tee.blue"), "The swiped row's tees aren't drawn while Remove shows")
        element("newRound.slot.1").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        assertExists("newRound.slot.0.tee.blue")
        XCTAssertTrue(isDrawn("newRound.slot.0.tee.blue"), "Row 1's tees aren't drawn after a cancelled swipe")
        XCTAssertTrue(isDrawn("newRound.slot.1.tee.blue"))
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
        tap("newRound.slot.0.tee.blue")
        XCTAssertTrue(element("newRound.slot.0.tee.blue").isSelected)
        tap("newRound.format.match")
        tap("newRound.teamFormat.scramble")
        tap("newRound.teeOff")
        assertExists("leaderboard.side.a")
        assertExists("leaderboard.side.b")
    }

    func testMarqueeDefaultAndMatchSetupControls() {
        open(.twoPlayersMarquee)
        assertExists("newRound.slot.0.tee")
        fill(1)
        tap("newRound.format.match")
        assertExists("newRound.vs")
        assertExists("newRound.teamFormat.scramble")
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
        let toggle = element("newRound.handicap.toggle")
        // Expanded controls are a separate native row; return to the switch if a slider scroll hid it.
        for _ in 0..<4 where element("newRound.handicap.allowance").exists && (!toggle.exists || !toggle.isHittable) {
            app.swipeDown(velocity: .slow)
        }
        reveal("newRound.handicap.toggle")
        guard (toggle.value as? String == "1") != on else { return }
        // A partially visible system control can report hittable even behind the sticky CTA.
        if toggle.frame.maxY >= element("newRound.teeOff").frame.minY - 12 { app.swipeUp(velocity: .slow) }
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
        for _ in 0..<3 where allowance.frame.maxY >= element("newRound.teeOff").frame.minY - 12 {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertLessThan(allowance.frame.maxY, element("newRound.teeOff").frame.minY - 12)
        allowance.adjust(toNormalizedSliderPosition: 0.5)
        let percent = Int((allowance.value as? String ?? "").filter(\.isNumber))
        let track = XCTAttachment(screenshot: app.screenshot())
        track.name = "Allowance track without step ticks"
        track.lifetime = .keepAlways
        add(track)
        XCTAssertTrue((40...60).contains(percent ?? -1), "the native slider should keep tracking through value updates; value: \(allowance.value ?? "nil"), slider: \(allowance.frame), CTA: \(element("newRound.teeOff").frame)")
        XCTAssertTrue(firstStrokes.waitForExistence(timeout: timeout))
        setHandicaps(on: false)
        assertMissing("newRound.handicap.allowance")
        assertMissing("newRound.handicap.override")
        XCTAssertFalse(firstStrokes.exists)
    }

    /// NR-HC-01, #452: expansion keeps the persistent switch in place and repeated changes settle cleanly.
    func testHandicapExpansionKeepsTheSwitchInPlace() {
        openWithTwoPlayers()
        setHandicaps(on: false)
        let toggle = reveal("newRound.handicap.toggle")
        let before = toggle.frame
        for _ in 0..<3 {
            toggle.tap()
            XCTAssertTrue(element("newRound.handicap.allowance").waitForExistence(timeout: timeout))
            XCTAssertEqual(toggle.frame.minY, before.minY, accuracy: 2, "Expansion moved the switch instead of revealing below it")
            toggle.tap()
            assertMissing("newRound.handicap.allowance")
            XCTAssertEqual(toggle.value as? String, "0")
            XCTAssertEqual(toggle.frame.minY, before.minY, accuracy: 2, "Collapse moved the persistent switch")
        }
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
        reveal("newRound.teamFormat.scramble")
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
