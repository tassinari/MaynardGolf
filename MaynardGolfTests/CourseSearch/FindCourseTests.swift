//
//  FindCourseTests.swift
//  MaynardGolfTests
//

import Foundation
import Testing
@testable import MaynardGolf

/// 19-handicap-screen HS-FC (#301): the rating sheet's fields, the tee sheet's rows, the saved names and the swatches.
struct CourseEntryTests {
    private let en = Locale(identifier: "en_US")

    /// HS-FC-08, DM-OC-04, 05: the typed numbers, a dot or a comma, and the messages once typed or once OK was tapped.
    @Test func manualEntry() {
        var entry = ManualCourseEntry()
        #expect(entry.tee == .white && !entry.isValid && entry.ratingError == nil && entry.slopeError == nil)
        entry.showsAllErrors = true
        #expect(entry.ratingError == "Enter a rating from 50.0 to 85.0." && entry.slopeError == "Enter a slope from 55 to 155.")
        entry.ratingText = "71,2"
        entry.slopeText = " 128 "
        #expect(entry.rating == 71.2 && entry.slope == 128 && entry.isValid && entry.ratingError == nil && entry.slopeError == nil)
        entry.ratingText = "99"
        entry.slopeText = "20"
        #expect(!entry.isValid && entry.ratingError != nil && entry.slopeError != nil)
        entry.ratingText = "71.25"
        #expect(entry.rating == nil)
        entry.ratingText = "70"
        entry.slopeText = "x"
        #expect(entry.rating == 70 && entry.slope == nil && !entry.isValid)
    }

    @Test func manualTees() {
        #expect(ManualTee.allCases.map(\.name) == ["White", "Blue", "Yellow", "Red", "Black"])
        #expect(ManualTee.blue.id == .blue)
    }

    /// HS-FC-06: one tee name for both genders gets Men / Women in its detail and saved name; others don't.
    @Test func teeSheetRows() {
        let sections = TeeSheet.sections([RatedLayout(name: nil, tees: MockCourseRatingProvider.boardTees)], locale: en)
        #expect(sections.count == 1 && sections[0].title == nil && sections[0].id == "")
        let rows = sections[0].rows
        #expect(rows.map(\.savedTeeName) == ["White (Men)", "White (Women)", "Blue", "Yellow", "Red", "Black"])
        #expect(rows.map(\.detail) == ["70.8/130 · Men", "76.1/137 · Women", "73.0/136", "68.9/124", "67.4/118", "74.6/141"])
        #expect(rows[0].title == "White tees" && rows[0].swatch == .white && rows[5].swatch == .black)
        #expect(Set(rows.map(\.id)).count == rows.count)
        let layouts = TeeSheet.sections([RatedLayout(name: "No. 2", tees: [MockCourseRatingProvider.white]),
                                         RatedLayout(name: "No. 4", tees: [RatedTee(name: "Gold", gender: nil, rating: 74.9, slope: 137)])], locale: en)
        #expect(layouts.map(\.title) == ["No. 2", "No. 4"] && layouts.map(\.id) == ["No. 2", "No. 4"])
        #expect(layouts[1].rows[0].savedTeeName == "Gold" && layouts[1].rows[0].swatch == .yellow)
    }

    /// #310's review: no two rows share a saved name: exact duplicates are dropped, a name without a telling gender gets
    /// its numbers, and a long name is shortened before its suffix.
    @Test func savedTeeNamesAreUnique() {
        let tees = [RatedTee(name: "White", gender: nil, rating: 70.0, slope: 120), RatedTee(name: "White", gender: .men, rating: 70.8, slope: 130),
                    RatedTee(name: "white", gender: .men, rating: 70.8, slope: 130), // an exact duplicate
                    RatedTee(name: "Blue", gender: .men, rating: 72.0, slope: 131), RatedTee(name: "Blue", gender: .men, rating: 72.4, slope: 133)]
        let rows = TeeSheet.sections([RatedLayout(name: nil, tees: tees)], locale: en)[0].rows
        #expect(rows.map(\.savedTeeName) == ["White 70.0/120", "White (Men)", "Blue 72.0/131", "Blue 72.4/133"])
        #expect(rows.map(\.detail) == ["70.0/120", "70.8/130 · Men", "72.0/131", "72.4/133"])
        #expect(Set(rows.map(\.id)).count == rows.count)
        let long = String(repeating: "x", count: 30)
        let pair = TeeSheet.sections([RatedLayout(name: nil, tees: [RatedTee(name: long, gender: .men, rating: 70, slope: 120),
                                                                    RatedTee(name: long, gender: .women, rating: 75, slope: 130)])], locale: en)[0].rows
        #expect(pair.map(\.savedTeeName) == [String(repeating: "x", count: 24) + " (Men)", String(repeating: "x", count: 22) + " (Women)"])
        #expect(pair.allSatisfy { $0.savedTeeName.count <= 30 })
        let differentEnds = TeeSheet.sections([RatedLayout(name: nil, tees: [
            RatedTee(name: long + "a", gender: .men, rating: 70, slope: 120),
            RatedTee(name: long + "b", gender: .women, rating: 75, slope: 130),
        ])], locale: en)[0].rows
        #expect(Set(differentEnds.map(\.savedTeeName)).count == 2)
        #expect(differentEnds.map(\.savedTeeName) == pair.map(\.savedTeeName))
        #expect(TeeSheet.savedName(long + "y", suffix: nil, isGender: false) == long)
    }

    /// DM-OC-09: translations can expand both the format and the gender word. Preserve the complete suffix.
    @Test func translatedGenderNamesFit() throws {
        let base = String(repeating: "é", count: 30)
        let format = { (name: String, gender: String) in "\(name) — pour \(gender)" }
        let names = ["Hommes", "Femmes"].map {
            TeeSheet.savedName(base, suffix: $0, isGender: true, genderFormat: format)
        }
        #expect(names == [String(repeating: "é", count: 16) + " — pour Hommes",
                          String(repeating: "é", count: 16) + " — pour Femmes"])
        #expect(names.allSatisfy { $0.count <= OutsideScoreRules.maximumTeeLength })
        #expect(!OutsideScoreRules.sameName(names[0], names[1]))
        for name in names { #expect(try OutsideScoreRules.teeName(name) == name) }
        #expect(TeeSheet.savedName("Blanc", suffix: "Femmes", isGender: true, genderFormat: format) == "Blanc — pour Femmes")
        #expect(TeeSheet.savedName("  White  ", suffix: nil, isGender: false) == "White")
    }

    /// CS-RT-05, DM-OC-02: the course name with the layout, trimmed to 60 at a word boundary.
    @Test func courseNames() {
        #expect(TeeSheet.courseName("Pinehurst Resort", layout: "No. 2") == "Pinehurst Resort No. 2")
        #expect(TeeSheet.courseName("Pine Valley Golf Club", layout: nil) == "Pine Valley Golf Club")
        #expect(TeeSheet.courseName("Pine Valley Golf Club", layout: "  ") == "Pine Valley Golf Club")
        let long = "The Very Long Name Golf and Country Club at the Lake Resort Village"
        #expect(long.count > 60)
        #expect(TeeSheet.trimmed(long) == "The Very Long Name Golf and Country Club at the Lake Resort")
        #expect(TeeSheet.trimmed(String(repeating: "x", count: 70)).count == 60) // no space: cut at 60
    }

    @Test(arguments: [("White", TeeSwatch.white), ("Blue/White", .blue), ("GOLD", .yellow), ("Red", .red), ("Black Tips", .black),
                      ("Green", .green), ("Championship", .neutral), ("Yellow", .yellow), ("", .neutral)])
    func swatches(name: String, swatch: TeeSwatch) {
        #expect(TeeSwatch(teeName: name) == swatch)
    }
}

/// Location already answered (Find course never asks, X-17), updating, at `position`.
@MainActor
private func location(_ authorization: LocationAuthorization, at position: Coordinate) -> MockLocationService {
    let service = MockLocationService(answer: authorization, position: position, authorization: authorization)
    service.startUpdating()
    return service
}

/// HS-FC-02…08: search, the lookup and its sheets, saving and the handoff.
@MainActor
struct FindCourseViewModelTests {
    private let dependencies = AppDependencies.preview(.outsideScores)
    private let pine = CourseDirectoryEntry.fixtures[1]

    private func model(_ behavior: MockCourseRatingProvider.Behavior = .tees, location: LocationProviding? = nil) -> FindCourseViewModel {
        FindCourseViewModel(directory: dependencies.courseDirectory, ratings: MockCourseRatingProvider(behavior: behavior, delay: .zero),
                            outsideScores: dependencies.outsideScores, handoff: dependencies.courseHandoff,
                            location: location ?? dependencies.location)
    }

    @Test func searching() async {
        let model = model()
        await model.prepare()
        model.query = "p"
        await model.search()
        #expect(model.results.isEmpty && !model.hasSearched && !model.showsNoMatch)
        model.query = "pine"
        await model.search()
        #expect(model.results.count == 3 && model.hasSearched && model.countLabel == "3 results")
        model.query = "zzz"
        await model.search()
        #expect(model.showsNoMatch)
        model.query = "maynard" // the home course is never offered
        await model.search()
        #expect(model.showsNoMatch)
    }

    /// CS-SR-03: nearby first only with location already allowed and a position.
    @Test func nearbyOnlyWhenAllowed() async {
        let hudson = Coordinate(latitude: 42.39, longitude: -71.56)
        let allowed = model(location: location(.granted, at: hudson))
        allowed.query = "golf"
        await allowed.search()
        #expect(allowed.results.first?.name == "Cedar Ridge Golf Course")
        let denied = model(location: location(.denied, at: hudson))
        denied.query = "golf"
        await denied.search()
        #expect(denied.results.first?.name == "Cedar Ridge Golf Course") // A–Z: Cedar first anyway
        denied.query = "club"
        await denied.search()
        #expect(denied.results.first?.name == "Heron Bay Golf Club") // not Stow Acres, which is nearby
    }

    /// HS-FC-06: rated tees open the tee sheet; picking one saves the course, hands it over and finishes.
    @Test func pickingATeeSavesTheCourse() async throws {
        let model = model()
        await model.pick(pine)
        guard case .tees(let course, let sections) = model.sheet else { Issue.record("no tee sheet"); return }
        #expect(course == pine && model.sheet?.course == pine && model.sheet?.id == "tees-a2" && !model.isLookingUp)
        let blue = try #require(sections[0].rows.first { $0.savedTeeName == "Blue" })
        #expect(model.savedCourseID(for: blue, of: pine) == nil)
        model.choose(blue, of: pine)
        #expect(model.didFinish && model.sheet == nil)
        let saved = try #require(try dependencies.outsideScores.courses().first { $0.name == "Pine Valley Golf Club" })
        #expect(saved.teeName == "Blue" && saved.courseRating == 73.0 && saved.slope == 136)
        #expect(dependencies.courseHandoff.take() == saved.id)
    }

    /// HS-FC-06: a tee already saved shows as saved and is selected, not saved again.
    @Test func anAlreadySavedTeeIsSelected() async throws {
        let existing = try dependencies.outsideScores.addCourse(name: "Pine Valley Golf Club", teeName: "Blue", courseRating: 73.0, slope: 136)
        let model = model()
        await model.pick(pine)
        guard case .tees(_, let sections) = model.sheet else { Issue.record("no tee sheet"); return }
        let blue = try #require(sections[0].rows.first { $0.savedTeeName == "Blue" })
        #expect(model.savedCourseID(for: blue, of: pine) == existing.id)
        model.choose(blue, of: pine)
        #expect(model.didFinish && dependencies.courseHandoff.take() == existing.id)
        #expect(try dependencies.outsideScores.courses().filter { $0.name == "Pine Valley Golf Club" }.count == 1)
    }

    /// HS-FC-07: no rating and every failure open the rating sheet with their reason.
    @Test(arguments: [(MockCourseRatingProvider.Behavior.none, FindCourseViewModel.ManualReason.notFound), (.fail, .couldNotConnect),
                      (.limited, .couldNotConnect), (.quota, .couldNotConnect)])
    func ratingSheetReasons(behavior: MockCourseRatingProvider.Behavior, reason: FindCourseViewModel.ManualReason) async {
        let model = model(behavior)
        await model.pick(pine)
        #expect(model.sheet == .rating(pine, reason) && model.sheet?.id == "rating-a2")
    }

    /// HS-FC-08: OK shows what's missing and stays; valid values save the course with the picked name and tee.
    @Test func theRatingSheetSaves() async throws {
        let model = model(.fail)
        await model.pick(pine)
        model.saveManual(for: pine)
        #expect(!model.didFinish && model.manual.ratingError != nil && model.sheet != nil)
        model.manual.tee = .red
        model.manual.ratingText = "70.4"
        model.manual.slopeText = "126"
        model.saveManual(for: pine)
        #expect(model.didFinish)
        let saved = try #require(try dependencies.outsideScores.courses().first { $0.name == "Pine Valley Golf Club" })
        #expect(saved.teeName == "Red" && saved.courseRating == 70.4 && saved.slope == 126)
        #expect(dependencies.courseHandoff.take() == saved.id)
    }

    /// DM-OC-03: the same name and tee typed again says so and stays; a failed save says so too.
    @Test func duplicatesAndFailedSaves() async throws {
        try dependencies.outsideScores.addCourse(name: "Pine Valley Golf Club", teeName: "White", courseRating: 70.8, slope: 130)
        let model = model(.none)
        await model.pick(pine)
        model.manual.ratingText = "70.8"
        model.manual.slopeText = "130"
        model.saveManual(for: pine)
        #expect(model.sheetError == "You already have this course with these tees." && !model.didFinish)
        model.dismissSheet()
        #expect(model.sheet == nil && model.sheetError == nil)

        let failing = SwiftDataOutsideScoreRepository(context: dependencies.container.mainContext, tracker: dependencies.tracker,
                                                      clock: dependencies.clock, failSaves: true)
        let broken = FindCourseViewModel(directory: dependencies.courseDirectory, ratings: MockCourseRatingProvider(behavior: .tees, delay: .zero),
                                         outsideScores: failing, handoff: dependencies.courseHandoff, location: dependencies.location)
        await broken.pick(pine)
        guard case .tees(_, let sections) = broken.sheet else { Issue.record("no tee sheet"); return }
        broken.choose(sections[0].rows[2], of: pine)
        #expect(broken.sheetError == "The course couldn't be saved." && !broken.didFinish)
    }

    /// HS-FC-05: a second tap while looking up does nothing.
    @Test func oneLookupAtATime() async {
        let model = FindCourseViewModel(directory: dependencies.courseDirectory, ratings: MockCourseRatingProvider(behavior: .slow, delay: .milliseconds(200)),
                                        outsideScores: dependencies.outsideScores, handoff: dependencies.courseHandoff, location: dependencies.location)
        let first = Task { await model.pick(pine) }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.isLookingUp)
        await model.pick(CourseDirectoryEntry.fixtures[0]) // ignored
        await first.value
        #expect(!model.isLookingUp && model.sheet?.course == pine)
    }

    /// #310's review: a lookup cancelled because the screen went away opens no sheet.
    @Test func aCancelledLookupOpensNoSheet() async {
        let model = FindCourseViewModel(directory: dependencies.courseDirectory, ratings: MockCourseRatingProvider(behavior: .slow, delay: .milliseconds(200)),
                                        outsideScores: dependencies.outsideScores, handoff: dependencies.courseHandoff, location: dependencies.location)
        let lookup = Task { await model.pick(pine) }
        try? await Task.sleep(for: .milliseconds(50))
        lookup.cancel()
        await lookup.value
        #expect(model.sheet == nil && !model.isLookingUp)
    }

    /// A directory that fails lists nothing.
    @Test func aFailingDirectory() async {
        struct Broken: CourseDirectorySearching {
            func search(_ query: String, near: Coordinate?) async throws -> [CourseDirectoryEntry] { throw CourseDirectoryError.unreadable }
            func prepare() async throws { throw CourseDirectoryError.unreadable }
        }
        let model = FindCourseViewModel(directory: Broken(), ratings: MockCourseRatingProvider(behavior: .tees), outsideScores: dependencies.outsideScores,
                                        handoff: dependencies.courseHandoff, location: dependencies.location)
        await model.prepare()
        model.query = "pine"
        await model.search()
        #expect(model.results.isEmpty && model.showsNoMatch)
        let convenience = FindCourseViewModel(dependencies: dependencies)
        #expect(convenience.results.isEmpty)
    }
}
