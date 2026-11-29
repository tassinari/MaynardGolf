//
//  HandicapScreenUITests.swift
//  MaynardGolfUITests
//

import XCTest

/// 19-handicap-screen (#253, #300): what only the running app shows: the Player card's row opening Handicap, Add score's
/// selection and Save, swiping a score or a course away, and a Maynard row opening Round detail. Find course and Add
/// course have their own tests (`FindCourseUITests`). The differentials,
/// which rounds count, the explanation and the validation ranges are unit-tested (`HandicapScreenTests`,
/// `HandicapCalculatorTests`). The `outsideScores` seed: Mark with 3 Maynard rounds and 4 outside scores.
final class HandicapScreenUITests: MaynardUITestCase {
    /// Seven rows in the seed: Mark's three rounds and four outside scores.
    private static let seededRows = 7

    private func openHandicap() {
        launch(Options(seed: .outsideScores, route: "handicap"))
        assertExists("handicap.screen")
        waitForCount("handicap.row.", Self.seededRows)
    }

    /// The first row whose label contains `text`.
    private func row(containing text: String) -> XCUIElement {
        let row = elements(prefix: "handicap.row.").matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: timeout), "no row with \(text)")
        return row
    }

    /// PC-HDR-06, HS-HDR-02: the Player card's index opens Handicap, which shows the same index; Back returns.
    func testThePlayerCardRowOpensHandicap() {
        launch(Options(seed: .outsideScores, route: "playerCard"))
        let index = element("playerCard.handicap")
        XCTAssertTrue(index.waitForExistence(timeout: timeout))
        let cardLabel = index.label
        index.tap()
        assertExists("handicap.screen")
        XCTAssertEqual(element("handicap.index").label, cardLabel)
        waitForCount("handicap.row.", Self.seededRows)
        assertExists("handicap.explanation")
        tap("handicap.back")
        assertExists("screen.playerCard")
    }

    /// A course row on Add score, by its name (rows are `addScore.course.{id}`).
    private func courseRow(_ name: String) -> XCUIElement {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'addScore.course.' AND NOT identifier ENDSWITH '.delete' AND label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: timeout), "no course row \(name)")
        return row
    }

    /// HS-AS-03, 04, 06 (#300): Add score opens with no course selected and Save off; a score alone doesn't turn it on,
    /// selecting a course does; Save returns to Handicap, which lists the score.
    func testAddScoreSelectsACourseThenSaves() {
        openHandicap()
        tap("handicap.addScore")
        assertExists("addScore.screen")
        XCTAssertFalse(element("addScore.save").isEnabled, "Save is on before anything is entered")
        XCTAssertEqual(element("addScore.tee").value as? String, "—")
        tap("addScore.score")
        app.typeText("84")
        XCTAssertFalse(element("addScore.save").isEnabled, "Save is on with no course selected")
        courseRow("Heron Bay").tap()
        XCTAssertTrue(courseRow("Heron Bay").isSelected, "the tapped course isn't selected")
        XCTAssertEqual(element("addScore.tee").value as? String, "Blue tees")
        XCTAssertTrue(element("addScore.save").isEnabled, "Save is off with a score and a course")
        tap("addScore.save")
        assertExists("handicap.screen")
        XCTAssertTrue(row(containing: "Heron Bay").exists)
    }

    /// HS-AS-04: swiping a course row deletes it; + Add opens Find course.
    func testSwipeToDeleteACourseAndAddOpensFindCourse() {
        launch(Options(seed: .outsideScores, route: "addOutsideScore"))
        assertExists("addScore.screen")
        courseRow("Cedar Ridge").swipeLeft()
        let delete = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.delete'")).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: timeout))
        delete.tap()
        let gone = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'addScore.course.' AND label CONTAINS 'Cedar Ridge'")).firstMatch
        XCTAssertTrue(gone.waitForNonExistence(timeout: timeout), "the deleted course is still listed")
        XCTAssertTrue(courseRow("Heron Bay").exists)
        tap("addScore.addCourse")
        assertExists("findCourse.screen")
    }

    /// HS-LS-06: swipe an outside score › Delete › confirm: the row is gone. Maynard rows have no Delete.
    func testSwipeToDeleteAnOutsideScore() {
        openHandicap()
        row(containing: "Cedar Ridge").swipeLeft()
        let delete = elements(prefix: "handicap.delete.").firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: timeout))
        delete.tap()
        tap("handicap.confirmDelete")
        waitForCount("handicap.row.", Self.seededRows - 1)

        row(containing: "Maynard Golf Club").swipeLeft()
        XCTAssertFalse(elements(prefix: "handicap.delete.").firstMatch.waitForExistence(timeout: 1))
    }

    /// HS-LS-05: a Maynard row opens Round detail.
    func testAMaynardRowOpensRoundDetail() {
        openHandicap()
        row(containing: "Maynard Golf Club").tap()
        assertExists("roundDetail.back")
    }
}
