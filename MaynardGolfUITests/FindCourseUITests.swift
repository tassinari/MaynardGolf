//
//  FindCourseUITests.swift
//  MaynardGolfUITests
//

import XCTest

/// 19-handicap-screen HS-FC (#301): what only the running app shows: the search over the bundled course list, the
/// activity view, the tee and rating sheets, and the pop back to Add score with the course selected. Every test mocks
/// the rating lookup (`-uiTestMockCourseRatings`); none calls GolfCore. Ranking, matching and validation are unit-tested.
final class FindCourseUITests: MaynardUITestCase {
    private func open(_ ratings: String) {
        launch(Options(seed: .outsideScores, route: "addOutsideScore", flags: ["-uiTestMockCourseRatings", ratings]))
        tap("addScore.addCourse") // establish the Add score instance that owns the handoff
        assertExists("findCourse.screen")
    }

    /// Types `query` and taps the first result.
    private func pickFirst(_ query: String = "pine valley golf club") {
        tap("findCourse.search")
        app.typeText(query)
        let first = elements(prefix: "findCourse.result.").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: timeout), "no results for \(query)")
        first.tap()
    }

    /// Add score is back with the course selected and its tee on the Tee row.
    private func assertBackOnAddScore(tee: String, course: String = "Pine Valley") {
        assertExists("addScore.screen")
        let tees = element("addScore.tee")
        XCTAssertTrue(tees.waitForExistence(timeout: timeout))
        XCTAssertEqual(tees.value as? String, tee)
        let selected = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'addScore.course.' AND label CONTAINS %@", course)).firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: timeout) && selected.isSelected, "the new course isn't selected")
    }

    /// HS-FC-05, 06: rated tees → the tee sheet (Men / Women when a name repeats) → pick → Add score with it selected.
    func testPickingATeeReturnsToAddScore() {
        open("tees")
        pickFirst()
        assertExists("findCourse.tees")
        assertExists("findCourse.tee.White (Women)")
        tap("findCourse.tee.Blue")
        assertBackOnAddScore(tee: "Blue tees")
    }

    /// HS-FC-06: several layouts list their own tees.
    func testLayoutsListTheirTees() {
        open("layouts")
        pickFirst()
        assertExists("findCourse.tees")
        assertExists("findCourse.tee.Gold")
        assertExists("findCourse.tee.Blue")
    }

    /// HS-FC-07, 08: no rating → "Rating Not Found"; OK with nothing typed stays with the messages; valid numbers → back.
    func testRatingNotFoundTakesTypedNumbers() {
        open("none")
        pickFirst()
        assertExists("findCourse.manual")
        XCTAssertEqual(element("findCourse.manual.title").label, "Rating Not Found")
        tap("findCourse.manual.ok") // nothing typed: both messages, and the sheet stays
        assertExists("findCourse.manual.rating.error")
        assertExists("findCourse.manual.slope.error")
        tap("findCourse.manual.rating")
        app.typeText("70.4")
        tap("findCourse.manual.slope")
        app.typeText("126")
        tap("findCourse.manual.ok")
        assertBackOnAddScore(tee: "White tees")
    }

    /// HS-FC-07: a failed lookup says "Could Not Connect"; swiping the sheet away stays on Find course.
    func testCouldNotConnectAndDismiss() {
        open("fail")
        pickFirst()
        assertExists("findCourse.manual")
        XCTAssertEqual(element("findCourse.manual.title").label, "Could Not Connect")
        app.swipeDown(velocity: .fast)
        if element("findCourse.manual").exists { element("findCourse.manual.title").swipeDown(velocity: .fast) }
        assertMissing("findCourse.manual")
        assertExists("findCourse.screen")
    }

    /// HS-FC-04: no match shows the empty state, whose Add manually opens Add course.
    func testNoMatchOffersAddManually() {
        open("tees")
        tap("findCourse.search")
        app.typeText("zzqqxx")
        assertExists("findCourse.empty")
        tap("findCourse.empty.addManually")
        assertExists("addCourse.screen")
    }

    /// Fills in Add course: the name, a tee from the menu, the rating and slope.
    private func fillAddCourse(name: String, tee: String, rating: String, slope: String) {
        assertExists("addCourse.screen")
        tap("addCourse.name")
        app.typeText(name)
        tap("addCourse.tees")
        let option = app.buttons[tee]
        XCTAssertTrue(option.waitForExistence(timeout: timeout), "no \(tee) in the tee menu")
        option.tap()
        tap("addCourse.rating")
        app.typeText(rating)
        tap("addCourse.slope")
        app.typeText(slope)
        tap("addCourse.save")
    }

    /// HS-AC-02, 03 (#302): Add manually › name, tees, rating, slope › Save course pops past Find course to Add score,
    /// with the course selected and its tee shown.
    func testAddManuallyReturnsToAddScore() {
        open("fail")
        tap("findCourse.addManually")
        fillAddCourse(name: "Pine Hollow", tee: "Blue tees", rating: "70.4", slope: "126")
        assertBackOnAddScore(tee: "Blue tees", course: "Pine Hollow")
        assertMissing("findCourse.screen")
    }

    /// HS-AC-04, DM-OC-03: a name and tee already saved shows the error and stays on Add course.
    func testADuplicateCourseAndTeeStays() {
        open("fail")
        tap("findCourse.addManually")
        fillAddCourse(name: "cedar ridge", tee: "White tees", rating: "71.2", slope: "128")
        assertExists("addCourse.name.error")
        assertExists("addCourse.screen")
    }
}
