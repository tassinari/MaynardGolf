import XCTest

/// Pushed picker, disabled membership and exact-destination creation wiring (AP-PP, #327).
final class PickPlayerUITests: MaynardUITestCase {
    func testPickingIntoTheRequestedSlotAndInRoundStatus() {
        launch(seed: .fullHistory)
        tap("home.newRound")
        tap("newRound.slot.2")
        let choice = elements(prefix: "pickPlayer.row.").firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: timeout))
        let id = choice.identifier
        choice.tap()
        assertExists("newRound.slot.2.tee")
        assertMissing("newRound.slot.0.tee")
        tap("newRound.slot.0")
        XCTAssertFalse(element(id).isEnabled)
        XCTAssertTrue(element(id).label.contains("In round"))
        tap("pickPlayer.search")
        app.typeText("zzzznomatch")
        assertExists("pickPlayer.noResults")
        tap("pickPlayer.back")
        assertExists("newRound.slot.2.tee")
    }

    func testNewPlayerFillsTheRequestedEmptySlot() {
        launch(seed: .freshInstall)
        tap("home.newRound")
        tap("newRound.slot.3")
        assertExists("pickPlayer.empty")
        tap("pickPlayer.newPlayer")
        tap("addPlayer.firstName")
        app.typeText("Rory")
        tap("addPlayer.create")
        assertExists("newRound.slot.3.tee")
        assertMissing("newRound.slot.0.tee")
        XCTAssertTrue(element("newRound.teeOff").isEnabled)
    }

    func testNewPlayerFillsTheRequestedMatchSide() {
        launch(seed: .twoPlayersMarquee)
        tap("home.newRound")
        tap("newRound.format.match")
        XCTAssertFalse(element("newRound.teeOff").isEnabled)
        tap("newRound.side.b.add")
        tap("pickPlayer.newPlayer")
        tap("addPlayer.firstName")
        app.typeText("Rory")
        tap("addPlayer.create")
        assertExists("newRound.slot.1.tee")
        XCTAssertTrue(element("newRound.teeOff").isEnabled)
        assertExists("newRound.vs")
    }
}
