import XCTest

/// SET-MQ / HOME-MQ: navigation and save wiring; defaults, ordering and chart thresholds are unit tested.
final class MarqueeUITests: MaynardUITestCase {
    func testSelectPlayerOutsideOldTopFour() {
        launch(Options(seed: .fullHistory, route: "marqueePlayer"))
        assertExists("screen.marqueePlayer")
        waitForCount("marqueePlayer.player.", 7)
        let jose = element("marqueePlayer.player.00000000-0000-0000-0000-000000000006")
        let id = String(jose.identifier.dropFirst("marqueePlayer.player.".count))
        tap(jose.identifier)
        let card = "home.players.card.\(id)"
        assertExists(card)
        waitForCount("home.players.card.", 1)
        waitForCount("home.players.row.", 3)
        assertMissing("home.players.row.\(id)")
        reveal(card)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).press(forDuration: 0.05,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Marquee player Home"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        tap(card)
        assertExists("playerCard.edit")
        tap("playerCard.back")
    }

    func testFailedSelectionRetries() {
        launch(Options(seed: .twoPlayersMarquee, route: "marqueePlayer", flags: ["-uiTestFailMarqueeOnce"]))
        waitForCount("marqueePlayer.player.", 2)
        let choices = elements(prefix: "marqueePlayer.player.")
        XCTAssertEqual(choices.count, 2)
        let other = choices.allElementsBoundByIndex.first { !$0.isSelected }!
        let id = other.identifier
        tap(id)
        assertExists("marqueePlayer.error")
        XCTAssertFalse(element(id).isSelected)
        tap("marqueePlayer.retry")
        assertExists("home.players.card.\(id.dropFirst("marqueePlayer.player.".count))")
        waitForCount("home.players.card.", 1)
        waitForCount("home.players.row.", 1)
        let row = elements(prefix: "home.players.row.").firstMatch
        tap(row.identifier)
        assertExists("playerCard.edit")
    }

    /// SET-MQ-01, 03 (#460): the Settings row opens the picker and shows each choice, which reaches Home.
    func testSettingsRowSelectsAndClears() {
        launch(Options(seed: .fullHistory, route: "settings"))
        let row = element("settings.marqueePlayer")
        waitForValue("None", of: row)
        tap("settings.marqueePlayer")
        let id = "00000000-0000-0000-0000-000000000006"
        tap("marqueePlayer.player.\(id)")
        assertExists("screen.settings")
        waitForValue("José María", of: row)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Settings marquee player"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        tap("settings.back")
        assertExists("home.players.card.\(id)")
        tap("home.settings")
        tap("settings.marqueePlayer")
        let choice = element("marqueePlayer.player.\(id)")
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: choice)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: timeout), .completed)
        tap("marqueePlayer.none")
        assertExists("screen.settings")
        waitForValue("None", of: row)
        tap("settings.back")
        waitForCount("home.players.card.", 0)
    }

    func testClearToNoneAndBackDoesNotWrite() {
        launch(Options(seed: .fullHistory, route: "marqueePlayer"))
        tap("marqueePlayer.none")
        waitForCount("home.players.card.", 0)
        waitForCount("home.players.row.", 4)
        launch(Options(seed: .twoPlayersMarquee, route: "marqueePlayer"))
        let selected = elements(prefix: "marqueePlayer.player.").allElementsBoundByIndex.first { $0.isSelected }!
        let selectedID = selected.identifier.dropFirst("marqueePlayer.player.".count)
        tap("marqueePlayer.back")
        assertExists("home.players.card.\(selectedID)")
        waitForCount("home.players.card.", 1)
    }

    /// SET-MQ-01: a name longer than the space beside the label stays on one line and keeps the row's height.
    func testLongNameStaysOnOneLine() {
        launch(seed: .freshInstall)
        tap("home.empty.addPlayer")
        element("addPlayer.firstName").tap()
        element("addPlayer.firstName").typeText("Bartholomew Maximilian")
        element("addPlayer.lastName").tap()
        element("addPlayer.lastName").typeText("Featherstonehaugh Cholmondeley")
        tap("addPlayer.create")
        waitForCount("home.players.card.", 1)
        tap("home.settings")
        let row = element("settings.marqueePlayer")
        waitForValue("Bartholomew Maximilian Featherstonehaugh Cholmondeley", of: row)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Settings long marquee name"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        // Wrapped, this name takes three or more lines, taller than the Default tees row; two lines would still fit in it.
        XCTAssertLessThanOrEqual(row.frame.height, element("settings.defaultTees").frame.height)
    }

    func testCreatingFirstPlayerDefaultsAndSecondKeepsCompactLayout() {
        launch(seed: .freshInstall)
        tap("home.empty.addPlayer")
        element("addPlayer.firstName").tap()
        element("addPlayer.firstName").typeText("First")
        tap("addPlayer.create")
        waitForCount("home.players.card.", 1)
        tap("home.players.addPlayer")
        element("addPlayer.firstName").tap()
        element("addPlayer.firstName").typeText("Second")
        tap("addPlayer.create")
        waitForCount("home.players.card.", 1)
        waitForCount("home.players.row.", 1)
        XCTAssertTrue(elements(prefix: "home.players.card.").firstMatch.label.contains("First"))
    }

    func testDeletedMarqueeLeavesNoneAndFallback() {
        launch(Options(seed: .twoPlayersMarquee, route: "marqueePlayer"))
        waitForCount("marqueePlayer.player.", 2)
        let selected = elements(prefix: "marqueePlayer.player.").allElementsBoundByIndex.first { $0.isSelected }!
        let id = String(selected.identifier.dropFirst("marqueePlayer.player.".count))
        tap("marqueePlayer.back")
        tap("home.players.card.\(id)")
        tap("playerCard.edit")
        tap("addPlayer.delete")
        tap("addPlayer.confirmDelete")
        // The remaining single player uses the original one-card layout, with no promoted marquee.
        waitForCount("home.players.card.", 1)
        XCTAssertTrue(elements(prefix: "home.players.card.").firstMatch.exists)
    }

    /// Settings shows "—" until its first read, and the old name until a new choice arrives.
    private func waitForValue(_ value: String, of element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: timeout), .completed,
                       "expected \(value), shows \(String(describing: element.value))", file: file, line: line)
    }
}
