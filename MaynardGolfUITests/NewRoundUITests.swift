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
