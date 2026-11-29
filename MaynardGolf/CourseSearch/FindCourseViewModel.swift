//
//  FindCourseViewModel.swift
//  MaynardGolf
//

import Foundation
import Observation
import OSLog

/// Find course (19-handicap-screen §4, #301): searches the course list on the device as the golfer types, and on a
/// tap looks the course's ratings up (20-course-search CS-RT) behind an activity view. Rated tees open the tee sheet;
/// no rating, or any failure, opens the rating sheet. Either sheet saves the course permanently, hands it to Add score
/// (`OutsideCourseHandoff`) and finishes, which pops back to Add score.
@MainActor
@Observable
final class FindCourseViewModel {
    /// Why the rating sheet is up (HS-FC-07).
    enum ManualReason: Equatable, Sendable {
        /// Any failure, or a skipped lookup (CS-FB-02): "Could Not Connect".
        case couldNotConnect
        /// GolfCore answered without a usable rating (CS-FB-01): "Rating Not Found".
        case notFound
    }

    /// The sheet over Find course.
    enum Sheet: Equatable, Identifiable {
        case tees(CourseDirectoryEntry, [TeeSheet.Section])
        case rating(CourseDirectoryEntry, ManualReason)

        var id: String {
            switch self {
            case .tees(let course, _): "tees-\(course.id)"
            case .rating(let course, _): "rating-\(course.id)"
            }
        }

        var course: CourseDirectoryEntry {
            switch self {
            case .tees(let course, _), .rating(let course, _): course
            }
        }
    }

    /// The search field (HS-FC-02).
    var query = ""
    /// Up to 20 courses for `query` (CS-SR-02).
    private(set) var results: [CourseDirectoryEntry] = []
    /// The results are for 2+ typed characters (an empty field lists nothing and shows no "No courses found").
    private(set) var hasSearched = false
    /// The rating lookup is running: the activity view is up (HS-FC-05).
    private(set) var isLookingUp = false
    var sheet: Sheet?
    /// The rating sheet's fields (HS-FC-08).
    var manual = ManualCourseEntry()
    /// A duplicate or a failed save, shown on the sheet.
    private(set) var sheetError: String?
    /// True once a course was saved or picked: the screen pops back to Add score.
    private(set) var didFinish = false

    @ObservationIgnored private let directory: CourseDirectorySearching
    @ObservationIgnored private let ratings: CourseRatingProviding
    @ObservationIgnored private let outsideScores: OutsideScoreRepository
    @ObservationIgnored private let handoff: OutsideCourseHandoff
    @ObservationIgnored private let location: LocationProviding
    @ObservationIgnored private let log = Logger(subsystem: "MaynardGolf", category: "CourseSearch")

    init(directory: CourseDirectorySearching, ratings: CourseRatingProviding, outsideScores: OutsideScoreRepository,
         handoff: OutsideCourseHandoff, location: LocationProviding) {
        self.directory = directory
        self.ratings = ratings
        self.outsideScores = outsideScores
        self.handoff = handoff
        self.location = location
    }

    convenience init(dependencies: AppDependencies) {
        self.init(directory: dependencies.courseDirectory, ratings: dependencies.courseRatings, outsideScores: dependencies.outsideScores,
                  handoff: dependencies.courseHandoff, location: dependencies.location)
    }

    /// "4 results" over the list (HS-FC-03).
    var countLabel: String {
        String(localized: "\(results.count) results", comment: "Find course: how many courses match, over the list, e.g. '4 results' (shown in caps).")
    }

    /// No match for 2+ characters: "No courses found" (HS-FC-04).
    var showsNoMatch: Bool { hasSearched && results.isEmpty }

    /// Warms the index so the first keystroke doesn't wait for it.
    func prepare() async {
        do { try await directory.prepare() } catch { log.error("The course list couldn't be prepared") }
    }

    /// Searches for the current `query` (CS-SR). Nearby courses rank first only when location is already allowed and
    /// has a position; the app never asks for it here (X-17).
    func search() async {
        let typed = query
        let near = location.authorization == .granted ? location.position : nil
        let found: [CourseDirectoryEntry]
        do {
            found = try await directory.search(typed, near: near)
        } catch {
            log.error("Course search failed")
            found = []
        }
        guard typed == query else { return } // a newer search is running
        results = found
        hasSearched = typed.trimmingCharacters(in: .whitespacesAndNewlines).count >= CourseDirectory.minimumQueryLength
    }

    /// The golfer tapped a course (HS-FC-05): look its ratings up, then open the tee sheet or the rating sheet.
    func pick(_ course: CourseDirectoryEntry) async {
        guard !isLookingUp else { return }
        isLookingUp = true
        defer { isLookingUp = false }
        sheetError = nil
        let answer: CourseRatingAnswer?
        do { answer = try await ratings.ratings(for: course) } catch { answer = nil }
        // The screen went away meanwhile: no sheet (#310's review).
        guard !Task.isCancelled else { return }
        switch answer {
        case .rated(let layouts)?: sheet = .tees(course, TeeSheet.sections(layouts))
        case .noRating?: openRatingSheet(course, .notFound)
        case nil: openRatingSheet(course, .couldNotConnect)
        }
    }

    private func openRatingSheet(_ course: CourseDirectoryEntry, _ reason: ManualReason) {
        manual = ManualCourseEntry()
        sheet = .rating(course, reason)
    }

    /// The saved course with this course's name and tee, if any (the tee sheet's checkmark, HS-FC-06).
    func savedCourseID(for row: TeeSheet.Row, of course: CourseDirectoryEntry) -> UUID? {
        let name = TeeSheet.courseName(course.name, layout: row.layout)
        return (try? outsideScores.courses())?.first {
            OutsideScoreRules.sameCourse(name: $0.name, tee: $0.teeName, as: name, tee: row.savedTeeName)
        }?.id
    }

    /// A tee was picked (HS-FC-06): select the course already saved with it, or save it, then finish.
    func choose(_ row: TeeSheet.Row, of course: CourseDirectoryEntry) {
        if let saved = savedCourseID(for: row, of: course) {
            finish(with: saved)
            return
        }
        save(name: TeeSheet.courseName(course.name, layout: row.layout), tee: row.savedTeeName, rating: row.tee.rating, slope: row.tee.slope)
    }

    /// The rating sheet's OK (HS-FC-08): checks the numbers; when valid, saves the course with the picked name.
    func saveManual(for course: CourseDirectoryEntry) {
        manual.showsAllErrors = true
        guard manual.isValid, let rating = manual.rating, let slope = manual.slope else { return }
        save(name: TeeSheet.trimmed(course.name), tee: manual.tee.name, rating: rating, slope: slope)
    }

    private func save(name: String, tee: String, rating: Double, slope: Int) {
        do {
            let saved = try outsideScores.addCourse(name: name, teeName: tee, courseRating: rating, slope: slope)
            finish(with: saved.id)
        } catch OutsideScoreError.duplicateCourseName {
            sheetError = String(localized: "You already have this course with these tees.",
                                comment: "Find course and Add course: a course with this name and tee is already saved.")
        } catch {
            log.error("Couldn't save a course: \(String(describing: error), privacy: .public)")
            sheetError = String(localized: "The course couldn't be saved.", comment: "Add course: saving failed; Try again is offered.")
        }
    }

    private func finish(with id: UUID) {
        handoff.hand(id)
        sheet = nil
        didFinish = true
    }

    /// The sheet was swiped away: back on Find course, nothing saved (HS-FC-06, 08).
    func dismissSheet() {
        sheet = nil
        sheetError = nil
    }
}
