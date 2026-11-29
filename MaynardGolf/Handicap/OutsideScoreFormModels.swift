//
//  OutsideScoreFormModels.swift
//  MaynardGolf
//

import Foundation
import Observation
import OSLog

/// Add score (19-handicap-screen §3, #253, #300): posts a score a player shot at an outside course, as the iPhone C
/// Add score board draws it. **Nothing is selected on load** and Save stays off until a course is selected and the score
/// is in range (HS-AS-03, 06). Scores from Maynard come from rounds, so only outside courses are listed (HS-AS-05).
/// The tee belongs to the course and is only shown (HS-AS-03). Validation is `OutsideScoreRules` (DM-OS-02, 04); a
/// failed save keeps the values and offers Try again.
@MainActor
@Observable
final class AddOutsideScoreViewModel {
    let playerID: UUID
    /// The score as typed (HS-AS-03).
    var scoreText = ""
    /// The day played: today by default, never later (HS-AS-03).
    var playedOn: Date
    /// 18 by default (HS-AS-03).
    var holeCount: HoleCount = .eighteen
    /// The selected course: none on load; a tap, or a course handed back from Find course or Add course (HS-AS-04).
    private(set) var courseID: UUID?
    /// The outside courses, A–Z by name, then tee (DM-OC-08).
    private(set) var courses: [OutsideCourseSnapshot] = []
    /// A failed save, shown with Try again (which saves again).
    private(set) var saveError: String?
    /// A failed read of the courses, shown in the Courses card with Try again (which reads again); cleared by the
    /// next read that succeeds (HS-AS-05).
    private(set) var loadError: String?
    /// A failed delete, shown under the Courses card (HS-AS-04).
    private(set) var deleteError: String?
    /// True once saved: the screen goes back to Handicap.
    private(set) var didSave = false

    @ObservationIgnored private let players: PlayerRepository
    @ObservationIgnored private let outsideScores: OutsideScoreRepository
    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let handoff: OutsideCourseHandoff
    /// The home course's name, from the course data (X-16), for the intro.
    @ObservationIgnored private let homeCourseName: String?
    @ObservationIgnored private let log = Logger(subsystem: "MaynardGolf", category: "Handicap")

    init(playerID: UUID, players: PlayerRepository, outsideScores: OutsideScoreRepository, clock: AppClock, homeCourseName: String?,
         handoff: OutsideCourseHandoff = OutsideCourseHandoff()) {
        self.playerID = playerID
        self.players = players
        self.outsideScores = outsideScores
        self.clock = clock
        self.homeCourseName = homeCourseName
        self.handoff = handoff
        playedOn = clock.now
    }

    convenience init(playerID: UUID, dependencies: AppDependencies) {
        self.init(playerID: playerID, players: dependencies.players, outsideScores: dependencies.outsideScores, clock: dependencies.clock,
                  homeCourseName: try? dependencies.course().name, handoff: dependencies.courseHandoff)
    }

    /// "Scores from Maynard Golf Club tracked by this app do not need to be entered" (HS-AS-02), or nil without course data.
    var homeCourseNote: String? {
        homeCourseName.map {
            String(localized: "Scores from \($0) tracked by this app do not need to be entered",
                   comment: "Add score: the intro's second line; rounds at the home course (its name) count without being added here.")
        }
    }

    /// The latest day the date picker allows (DM-OS-04).
    var latestDate: Date { clock.now }

    /// The gross as a number, or nil while it isn't one.
    var gross: Int? { Int(scoreText.trimmingCharacters(in: .whitespaces)) }

    /// "Enter a score from 40 to 200." once something that isn't a valid score is typed (DM-OS-02).
    var scoreError: String? {
        guard !scoreText.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let range = OutsideScoreRules.grossRange(for: holeCount)
        guard let gross, range.contains(gross) else {
            return String(localized: "Enter a score from \(range.lowerBound) to \(range.upperBound).",
                          comment: "Add score: the score isn't valid for the holes played, e.g. 'Enter a score from 40 to 200.'")
        }
        return nil
    }

    /// No outside course yet: the Courses card says to add one (HS-AS-04). Not while the read is failing.
    var hasNoCourses: Bool { courses.isEmpty && loadError == nil }

    /// Save is enabled with a valid score and a selected course (HS-AS-06).
    var canSave: Bool {
        guard let gross, selectedCourse != nil else { return false }
        return OutsideScoreRules.grossRange(for: holeCount).contains(gross)
    }

    var selectedCourse: OutsideCourseSnapshot? { courses.first { $0.id == courseID } }

    /// The Tee row (HS-AS-03): the selected course's tee, "White tees"; "—" with no course or an unknown tee.
    var teeText: String {
        guard let tee = selectedCourse?.teeName, !tee.isEmpty else { return "—" }
        return Self.tees(tee)
    }

    /// "White tees" (HS-AS-03, HS-FC-06).
    nonisolated static func tees(_ tee: String) -> String {
        String(localized: "\(tee) tees", comment: "A tee, e.g. 'White tees'; the tee's name comes from the scorecard or GolfCore.")
    }

    /// A course row's second line (HS-AS-04): "White Tees: 70.8/130", or "70.8/130" with an unknown tee.
    static func detail(_ course: OutsideCourseSnapshot, locale: Locale = .current) -> String {
        let numbers = ratingAndSlope(rating: course.courseRating, slope: course.slope, locale: locale)
        guard !course.teeName.isEmpty else { return numbers }
        return String(localized: "\(course.teeName) Tees: \(numbers)",
                      comment: "Add score: a course's tee, rating and slope under its name, e.g. 'White Tees: 70.8/130'.")
    }

    /// "70.8/130": the rating to one decimal in the locale, then the slope (HS-AS-04, HS-FC-06).
    nonisolated static func ratingAndSlope(rating: Double, slope: Int, locale: Locale = .current) -> String {
        "\(rating.formatted(.number.precision(.fractionLength(1)).locale(locale)))/\(slope)"
    }

    /// Selects a course (one at a time; tapping the selected one keeps it).
    func select(_ id: UUID) {
        guard courses.contains(where: { $0.id == id }) else { return }
        courseID = id
    }

    /// Reads the courses; also the Courses card's Try again. The selection stays while its course does. A course handed
    /// over by Find course or Add course is selected by the first read that lists it, so a failed read in between
    /// doesn't lose it (#309's review).
    func loadCourses() {
        do {
            courses = try outsideScores.courses().map(OutsideCourseSnapshot.init)
            if let courseID, !courses.contains(where: { $0.id == courseID }) { self.courseID = nil }
            if let handed = handoff.courseID, courses.contains(where: { $0.id == handed }) { courseID = handoff.take() }
            loadError = nil
        } catch {
            log.error("Add score couldn't read courses: \(String(describing: error), privacy: .public)")
            loadError = String(localized: "The courses couldn't be loaded.", comment: "Add score: reading the outside courses failed.")
        }
    }

    /// Back on screen (HS-AS-04): reads the courses, which selects the one Find course or Add course handed over.
    func didAppear() {
        loadCourses()
    }

    /// Reads the courses, then again on every store change.
    func observe() async {
        loadCourses()
        for await _ in outsideScores.changes() { loadCourses() }
    }

    /// Deletes a course permanently (swipe, HS-AS-04, DM-OC-07): its posted scores keep their copied values.
    func delete(_ course: OutsideCourseSnapshot) {
        do {
            guard let model = try outsideScores.courses().first(where: { $0.id == course.id }) else { loadCourses(); return }
            try outsideScores.deleteCourse(model)
            deleteError = nil
            loadCourses()
        } catch {
            log.error("Couldn't delete an outside course: \(String(describing: error), privacy: .public)")
            deleteError = String(localized: "The course couldn't be deleted.", comment: "Add score: deleting a course from the list failed.")
            loadCourses()
        }
    }

    /// Saves the score; also Try again.
    func save() {
        guard canSave, let gross, let courseID else { return }
        do {
            guard let player = try players.allPlayers().first(where: { $0.id == playerID }),
                  let course = try outsideScores.courses().first(where: { $0.id == courseID }) else {
                saveError = Self.saveFailed
                return
            }
            try outsideScores.addScore(for: player, course: course, gross: gross, holeCount: holeCount, playedOn: playedOn)
            saveError = nil
            didSave = true
        } catch let error as OutsideScoreError {
            saveError = error == .futureDate
                ? String(localized: "The date can't be in the future.", comment: "Add score: the day played is after today.")
                : Self.saveFailed
        } catch {
            log.error("Couldn't save an outside score: \(String(describing: error), privacy: .public)")
            saveError = Self.saveFailed
        }
    }

    private static var saveFailed: String {
        String(localized: "Your score couldn't be saved.", comment: "Add score: saving failed; Try again is offered.")
    }
}

/// Add course (19-handicap-screen §4, #253): a course other than Maynard with its rating and slope
/// (DM-OC-02…05). The rating accepts a dot or a comma; errors show under their field.
@MainActor
@Observable
final class AddOutsideCourseViewModel {
    var name = ""
    /// The 18-hole rating as typed, e.g. "71.2" or "71,2".
    var ratingText = ""
    var slopeText = ""
    /// Set when the save found the name taken (DM-OC-03).
    private(set) var nameError: String?
    /// A failed save, shown with Try again.
    private(set) var saveError: String?
    /// True once saved: the screen goes back to Add score, which selects the new course.
    private(set) var didSave = false

    @ObservationIgnored private let outsideScores: OutsideScoreRepository
    @ObservationIgnored private let log = Logger(subsystem: "MaynardGolf", category: "Handicap")

    init(outsideScores: OutsideScoreRepository) {
        self.outsideScores = outsideScores
    }

    /// The rating as a number with at most one decimal, after a dot or a comma; nil otherwise.
    var rating: Double? {
        let text = ratingText.trimmingCharacters(in: .whitespaces)
        guard text.wholeMatch(of: /\d{2}([.,]\d)?/) != nil else { return nil }
        return Double(text.replacingOccurrences(of: ",", with: "."))
    }

    var slope: Int? { Int(slopeText.trimmingCharacters(in: .whitespaces)) }

    /// "Enter a rating from 50.0 to 85.0." once something invalid is typed (DM-OC-04).
    var ratingError: String? {
        guard !ratingText.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        if let rating, (try? OutsideScoreRules.courseRating(rating)) != nil { return nil }
        return String(localized: "Enter a rating from 50.0 to 85.0.", comment: "Add course: the course rating isn't valid.")
    }

    /// "Enter a slope from 55 to 155." once something invalid is typed (DM-OC-05).
    var slopeError: String? {
        guard !slopeText.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        if let slope, OutsideScoreRules.slopeRange.contains(slope) { return nil }
        return String(localized: "Enter a slope from 55 to 155.", comment: "Add course: the slope rating isn't valid.")
    }

    /// Save course is enabled with a name, a valid rating and a valid slope (HS-AC-03).
    var canSave: Bool {
        guard (try? OutsideScoreRules.courseName(name)) != nil, let rating, let slope else { return false }
        return (try? OutsideScoreRules.courseRating(rating)) != nil && OutsideScoreRules.slopeRange.contains(slope)
    }

    /// A new name clears the duplicate error.
    func nameChanged() { nameError = nil }

    /// Saves the course; also Try again.
    func save() {
        guard canSave, let rating, let slope else { return }
        do {
            // The tee joins this form in #302; until then a course saved here has none (DM-OC-09).
            try outsideScores.addCourse(name: name, teeName: "", courseRating: rating, slope: slope)
            saveError = nil
            didSave = true
        } catch OutsideScoreError.duplicateCourseName {
            nameError = String(localized: "A course with this name already exists.", comment: "Add course: another outside course has this name.")
        } catch {
            log.error("Couldn't save an outside course: \(String(describing: error), privacy: .public)")
            saveError = String(localized: "The course couldn't be saved.", comment: "Add course: saving failed; Try again is offered.")
        }
    }
}
