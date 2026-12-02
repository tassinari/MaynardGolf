//
//  CourseDirectoryTests.swift
//  MaynardGolfTests
//

import Foundation
import Testing
@testable import MaynardGolf

/// 20-course-search CS-SR, CS-DIR (#297): the pure search over a small list, the resource format, and the bundled list.
struct CourseDirectoryTests {
    private static let home = Coordinate(latitude: 42.44322, longitude: -71.44873)
    private let directory = CourseDirectory(entries: CourseDirectoryEntry.fixtures, excludingNear: Self.home)

    private func names(_ query: String, near: Coordinate? = nil) -> [String] { directory.search(query, near: near).map(\.name) }

    /// CS-SR-01: normalize case and diacritics, remove apostrophes, and split on other punctuation.
    @Test(arguments: [("St. Andrews — Old Course", ["st", "andrews", "old", "course"]),
                      ("Ève No.2", ["eve", "no", "2"]), ("Mary's O’Neill", ["marys", "oneill"])])
    func words(text: String, expected: [String]) {
        #expect(CourseDirectory.words(text) == expected)
        #expect(CourseDirectory.normalize("ÉMERALD") == "emerald")
    }

    @Test(arguments: ["marys", "mary's", "mary’s", "mary"])
    func apostrophes(query: String) {
        #expect(names(query) == ["St. Mary's"])
        #expect(names("oneill") == ["O'Neill"])
    }

    /// CS-SR-02: fewer than 2 characters lists nothing.
    @Test(arguments: ["", "p", "  p  ", " - "])
    func shortQueriesListNothing(query: String) {
        #expect(directory.search(query).isEmpty)
    }

    /// CS-SR-03: the name starting with the typed words first, A–Z; then a word of the name; then the city.
    @Test func ranking() {
        #expect(names("pine") == ["Pine Needles Lodge & Golf Club", "Pine Valley Golf Club", "Pinehurst Resort No. 2"])
        #expect(names("PINE val") == ["Pine Valley Golf Club"])
        #expect(names("st acres") == ["Stow Acres Country Club"]) // a word of the name, not its start
        #expect(names("hudson") == ["Cedar Ridge Golf Course"]) // only the city
        #expect(names("golf club") == ["Heron Bay Golf Club", "Pine Needles Lodge & Golf Club", "Pine Valley Golf Club"])
        // "golf" starts no name here but is a word in four; "Golf" in the city wouldn't change the tier.
        #expect(names("golf") == ["Cedar Ridge Golf Course", "Ève Golf Links", "Heron Bay Golf Club",
                                  "Pine Needles Lodge & Golf Club", "Pine Valley Golf Club"])
        #expect(names("pine southern") == ["Pine Needles Lodge & Golf Club"]) // name and city together: tier 2
        #expect(names("cedar valley").isEmpty)
    }

    /// CS-SR-01: diacritics and punctuation are ignored; a course without a city shows only its state.
    @Test func diacriticsAndPlaces() throws {
        let eve = try #require(directory.search("eve").first)
        #expect(eve.name == "Ève Golf Links" && eve.place == "VT" && eve.holes == nil)
        #expect(directory.search("ridge").first?.place == "Hudson, MA")
        #expect(names("no 2") == ["Pinehurst Resort No. 2"])
    }

    /// CS-SR-03: with a position (location already allowed), courses within 50 miles come first in each tier.
    @Test func nearbyFirstWithinATier() {
        let hudson = Coordinate(latitude: 42.39, longitude: -71.56)
        #expect(names("golf", near: hudson).first == "Cedar Ridge Golf Course")
        #expect(names("club", near: hudson) == ["Stow Acres Country Club", "Heron Bay Golf Club", "Pine Needles Lodge & Golf Club",
                                                "Pine Valley Golf Club"])
    }

    /// CS-SR-02: at most `limit` results.
    @Test func theLimit() {
        #expect(directory.search("golf", limit: 2).count == 2)
        #expect(CourseDirectory.limit == 20)
    }

    /// CS-DIR-04: the home course is left out; without a home it's found.
    @Test func theHomeCourseIsLeftOut() {
        #expect(names("maynard").isEmpty)
        #expect(!directory.entries.contains { $0.id == "a8" })
        #expect(CourseDirectory(entries: CourseDirectoryEntry.fixtures).search("maynard").map(\.id) == ["a8"])
    }

    /// CS-DIR-02: the header names the format; a line without seven fields or numeric coordinates is skipped.
    @Test func parsing() throws {
        let text = "#MaynardGolf course directory 1\topengolfapi/data v2.1.0\trows=3\n"
            + "abc\tStow Acres\tStow\tMA\t36\t42.4185\t-71.5233\n"
            + "def\tShort Row\tStow\tMA\n"
            + "ghi\tNo Holes\t\tMA\t\t42.1\tnot-a-number\n"
            + "jkl\tNo City\t\tNH\t\t43.0\t-71.0\n"
        let entries = try CourseDirectory.parse(text)
        #expect(entries.map(\.id) == ["abc", "jkl"])
        #expect(entries[0] == CourseDirectoryEntry(id: "abc", name: "Stow Acres", city: "Stow", state: "MA", holes: 36,
                                                    coordinate: Coordinate(latitude: 42.4185, longitude: -71.5233)))
        #expect(entries[1].holes == nil && entries[1].place == "NH")
        #expect(throws: CourseDirectoryError.unknownFormat("MaynardGolf course directory 2")) {
            try CourseDirectory.parse("#MaynardGolf course directory 2\tx\nabc\n")
        }
        #expect(throws: CourseDirectoryError.unknownFormat("")) { try CourseDirectory.parse("abc\tno header\n") }
        #expect(throws: CourseDirectoryError.unknownFormat("")) { try CourseDirectory.parse("") }
        #expect(throws: CourseDirectoryError.unreadable) { try CourseDirectory.decode(Data("not deflate".utf8)) }
    }
}

/// CS-SR-05, CS-SR-04: the bundled list, loaded once off the main actor, and the per-keystroke budget on all of it.
struct BundleCourseDirectoryTests {
    private final class TestBundleToken {}

    @Test func theBundledListSearchesWithoutTheHomeCourse() async throws {
        let directory = BundleCourseDirectory(home: Coordinate(latitude: 42.44322, longitude: -71.44873))
        try await directory.prepare()
        #expect(try await directory.search("maynard golf", near: nil).isEmpty)
        let pine = try await directory.search("pine valley golf club", near: nil)
        #expect(pine.contains { $0.name == "Pine Valley Golf Club Championship" && $0.place == "Clementon, NJ" })
        #expect(try await directory.search("stow acres", near: nil).first?.state == "MA")
    }

    @Test func aMissingResourceFails() async {
        let directory = BundleCourseDirectory(bundle: Bundle(for: TestBundleToken.self), home: nil)
        await #expect(throws: CourseDirectoryError.unreadable) { try await directory.search("pine", near: nil) }
    }

    /// CS-SR-04: the worst keystrokes (a common word with ~10,000 matches) stay well inside 16 ms; measured on the
    /// simulator, which runs on the Mac, so it's only a regression guard for the phone's budget.
    @Test func theBudgetOnTheFullList() throws {
        let url = try #require(Bundle.main.url(forResource: BundleCourseDirectory.resourceName,
                                               withExtension: BundleCourseDirectory.resourceExtension))
        let clock = ContinuousClock()
        var directory: CourseDirectory?
        let build = try clock.measure { directory = CourseDirectory(entries: try CourseDirectory.decode(Data(contentsOf: url))) }
        let full = try #require(directory)
        #expect(full.entries.count > 15_000)
        #expect(build < .milliseconds(1_500))
        for query in ["go", "golf", "country club", "pi", "pine val"] {
            let rounds = 5
            let elapsed = clock.measure { for _ in 0..<rounds { _ = full.search(query) } }
            #expect(elapsed / rounds < .milliseconds(16), "\(query) took \(elapsed / rounds)")
        }
    }

    @Test func aStaticListSearches() async throws {
        let directory = StaticCourseDirectory(CourseDirectoryEntry.fixtures)
        #expect(try await directory.search("pine val", near: nil).map(\.id) == ["a2"])
    }
}
