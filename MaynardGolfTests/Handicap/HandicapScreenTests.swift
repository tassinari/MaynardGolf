//
//  HandicapScreenTests.swift
//  MaynardGolfTests
//

import Foundation
import Testing
@testable import MaynardGolf

/// HS-TS-01…05 (#253): the Handicap screen's explanation and the three screens' view models.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct HandicapScreenTests {
    private static let en = Locale(identifier: "en_US")

    private func breakdown(rows count: Int, counting: Int = 0, lowest: Int, adjustment: Double = 0, index: Double? = nil) -> HandicapBreakdown {
        let rows = (0..<count).map { offset in
            HandicapBreakdown.Row(id: UUID(), date: .distantPast, holeCount: .eighteen, gross: 80, tee: .blue, courseName: "Maynard Golf Club",
                                  isOutside: false, differential: 10, counts: offset < counting)
        }
        return HandicapBreakdown(rows: rows, index: index, lowest: lowest, adjustment: adjustment)
    }

    // MARK: HS-TS-01: the explanation (every WHS table row's wording)

    @Test(arguments: [
        (20, 8, 0.0, "Your index is the average of the 8 lowest differentials from your 20 most recent rounds. Rounds that count are highlighted below."),
        (12, 4, 0.0, "Your index is the average of the 4 lowest differentials from your 12 most recent rounds. Rounds that count are highlighted below."),
        (7, 2, 0.0, "Your index is the average of the 2 lowest differentials from your 7 most recent rounds. Rounds that count are highlighted below."),
        (6, 2, -1.0, "Your index is the average of the 2 lowest differentials from your 6 most recent rounds, minus 1.0. Rounds that count are highlighted below."),
        (5, 1, 0.0, "Your index is the lowest differential from your 5 most recent rounds. Rounds that count are highlighted below."),
        (4, 1, -1.0, "Your index is the lowest differential from your 4 most recent rounds, minus 1.0. Rounds that count are highlighted below."),
        (3, 1, -2.0, "Your index is the lowest differential from your 3 most recent rounds, minus 2.0. Rounds that count are highlighted below."),
    ])
    func theExplanationFollowsTheTable(rounds: Int, lowest: Int, adjustment: Double, expected: String) {
        let handicap = PlayerHandicap(index: 8.4, source: .calculated, roundsUsed: rounds)
        let text = HandicapExplanation.text(handicap: handicap, breakdown: breakdown(rows: rounds, lowest: lowest, adjustment: adjustment), locale: Self.en)
        #expect(text == expected)
    }

    /// The count's plural variants are in the String Catalog ("1 more score").
    @Test(arguments: [(0, "Post 3 more scores to get an index."), (1, "Post 2 more scores to get an index."), (2, "Post 1 more score to get an index.")])
    func tooFewRoundsSaysHowManyMore(rounds: Int, expected: String) {
        #expect(HandicapExplanation.text(handicap: .none, breakdown: breakdown(rows: rounds, lowest: 0), locale: Self.en) == expected)
    }

    /// HS-HDR-03 (#268): a starting index says where it comes from and how many scores replace it.
    @Test(arguments: [(0, "This is the starting index from Edit player. Post 3 more scores to get an index from your rounds."),
                      (2, "This is the starting index from Edit player. Post 1 more score to get an index from your rounds.")])
    func aStartingIndexSaysWhereItComesFrom(rounds: Int, expected: String) {
        let starting = PlayerHandicap(index: 5.0, source: .starting, roundsUsed: rounds)
        #expect(HandicapExplanation.text(handicap: starting, breakdown: breakdown(rows: rounds, lowest: 0), locale: Self.en) == expected)
    }

    // MARK: HS-TS-02: the Handicap view model

    /// The seeded player: the manager's index, the rows newest first with Maynard and outside scores mixed.
    @Test func theScreenShowsTheManagersValues() async throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        await dependencies.handicaps.refresh()
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = HandicapViewModel(playerID: mark.id, players: dependencies.players, outsideScores: dependencies.outsideScores,
                                      handicaps: dependencies.handicaps, locale: Self.en, calendar: Self.utc)
        model.load()
        #expect(model.profile?.fullName == "Mark Tassinari")
        #expect(model.handicapText == dependencies.handicaps.handicap(for: mark.id).displayText(locale: Self.en))
        #expect(model.handicapAccessibilityLabel.hasSuffix(", calculated"))
        #expect(model.listTitle == "Last 7 rounds")
        #expect(!model.isEmpty && model.rows.count == 7)
        #expect(model.rows.filter(\.counts).count == 2) // seven rounds: the lowest 2 (HC-CA-05)
        #expect(model.explanation.contains("the 2 lowest differentials from your 7 most recent rounds"))

        let outside = try #require(model.rows.first { $0.isOutside && $0.detail == "9 holes" })
        #expect(outside.courseName == "Heron Bay" && outside.gross == "41")
        // Stored on 13 May (19 days before 1 June), it reads 5/13/2026 even in a zone far west of UTC (DM-OS-04).
        var samoa = Calendar(identifier: .gregorian)
        samoa.timeZone = TimeZone(identifier: "Pacific/Pago_Pago")!
        let west = HandicapViewModel(playerID: mark.id, players: dependencies.players, outsideScores: dependencies.outsideScores,
                                     handicaps: dependencies.handicaps, locale: Self.en, calendar: samoa)
        #expect(west.rows.first { $0.id == outside.id }?.date == "5/13/2026")
        let maynard = try #require(model.rows.first { !$0.isOutside })
        #expect(maynard.courseName == "Maynard Golf Club" && maynard.detail == "White · 9 holes")
        #expect(maynard.accessibilityLabel.hasPrefix("Score \(maynard.gross), Maynard Golf Club, "))
        let dates = model.rows.map(\.date)
        #expect(dates.allSatisfy { $0.contains("/2026") })
        #expect(model.avatar == nil)
    }

    @Test func listTitleAtTwentyAndEmpty() async throws {
        let dependencies = AppDependencies.preview(.fullHistory)
        await dependencies.handicaps.refresh()
        let mark = try #require(try dependencies.players.allPlayers().first { $0.firstName == "Mark" })
        #expect(HandicapViewModel(playerID: mark.id, dependencies: dependencies).listTitle == "Last 20 rounds")

        let empty = AppDependencies.preview(.noRound)
        await empty.handicaps.refresh()
        let tiger = try #require(try empty.players.allPlayers().first)
        let model = HandicapViewModel(playerID: tiger.id, dependencies: empty)
        #expect(model.isEmpty && model.rows.isEmpty && model.handicapText == "—")
    }

    /// HS-LS-06: only outside scores ask; confirming deletes it and the index follows.
    @Test func deletingAnOutsideScore() async throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        await dependencies.handicaps.refresh()
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = HandicapViewModel(playerID: mark.id, dependencies: dependencies)
        let maynard = try #require(model.rows.first { !$0.isOutside })
        model.requestDelete(maynard)
        #expect(model.pendingDelete == nil)

        let outside = try #require(model.rows.first { $0.isOutside })
        model.requestDelete(outside)
        #expect(model.pendingDelete == outside.id)
        model.confirmDelete()
        #expect(model.pendingDelete == nil && model.errorText == nil)
        #expect(try dependencies.outsideScores.scores(for: mark).count == 3)
        await dependencies.handicaps.refresh()
        #expect(model.rows.count == 6 && !model.rows.contains { $0.id == outside.id })
        model.confirmDelete() // nothing pending: nothing happens
        #expect(try dependencies.outsideScores.scores(for: mark).count == 3)
    }

    @Test func aFailedDeleteSaysSo() async throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        await dependencies.handicaps.refresh()
        let mark = try #require(try dependencies.players.allPlayers().first)
        let failing = SwiftDataOutsideScoreRepository(context: dependencies.container.mainContext, tracker: dependencies.tracker,
                                                      clock: dependencies.clock, failSaves: true)
        let model = HandicapViewModel(playerID: mark.id, players: dependencies.players, outsideScores: failing, handicaps: dependencies.handicaps)
        let outside = try #require(model.rows.first { $0.isOutside })
        model.requestDelete(outside)
        model.confirmDelete()
        #expect(model.errorText == "The score couldn't be deleted.")
        #expect(try dependencies.outsideScores.scores(for: mark).count == 4)
    }

    /// A confirmed delete that finds no score (gone already, or on a duplicate player copy) says so.
    @Test func aDeleteThatFindsNothingSaysSo() async throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = HandicapViewModel(playerID: mark.id, dependencies: dependencies)
        model.pendingDelete = UUID()
        model.confirmDelete()
        #expect(model.errorText == "The score couldn't be deleted." && model.pendingDelete == nil)
        #expect(try dependencies.outsideScores.scores(for: mark).count == 4)
    }

    /// #437: the player is read when the model is made, so the push's first frame already has the avatar and name.
    @Test func theProfileIsReadyBeforeTheScreenAppears() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = HandicapViewModel(playerID: mark.id, dependencies: dependencies)
        #expect(model.profile?.fullName == "Mark Tassinari")
    }

    /// HS-DT-01: opening reads the player once; a store change reads again, and so does coming back from Add score,
    /// which catches what changed while the screen was covered.
    @Test func openingReadsThePlayerOnce() async throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let players = FlakyCardPlayers(dependencies.players)
        let model = HandicapViewModel(playerID: mark.id, players: players, outsideScores: dependencies.outsideScores,
                                      handicaps: dependencies.handicaps)
        players.stream = AsyncStream { $0.finish() }
        await model.observe()
        #expect(players.playerReads == 1)

        try dependencies.players.update(mark) { try $0.rename(first: "Marco", last: "Tassinari") }
        players.stream = AsyncStream { $0.finish() }
        await model.observe()
        #expect(players.playerReads == 2 && model.profile?.fullName == "Marco Tassinari")

        players.stream = AsyncStream { $0.yield(ModelChanges()); $0.finish() }
        await model.observe()
        #expect(players.playerReads == 4) // back on screen, then the change
    }

    @Test func aMissingPlayerCloses() {
        let dependencies = AppDependencies.preview(.outsideScores)
        let model = HandicapViewModel(playerID: UUID(), dependencies: dependencies)
        #expect(model.isMissing && model.profile == nil)
    }

    // MARK: HS-TS-03: Add score

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// HS-AS-03, 06 (#300): nothing is selected on load, so Save stays off even with a valid score; the Tee row is "—".
    @Test func addScoreDefaultsAndValidation() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        model.loadCourses()
        #expect(model.playedOn == dependencies.clock.now && model.latestDate == dependencies.clock.now)
        #expect(model.holeCount == .eighteen)
        #expect(model.courses.map(\.name) == ["Cedar Ridge", "Heron Bay"])
        #expect(model.courseID == nil && model.selectedCourse == nil && model.teeText == "—")
        #expect(!model.hasNoCourses && !model.canSave && model.scoreError == nil)
        #expect(model.homeCourseNote == "Scores from Maynard Golf Club tracked by this app do not need to be entered")

        model.scoreText = "84"
        #expect(model.scoreError == nil && !model.canSave) // no course yet
        model.select(model.courses[0].id)
        #expect(model.canSave && model.teeText == "White tees")
        model.scoreText = "30"
        #expect(model.scoreError == "Enter a score from 40 to 200." && !model.canSave)
        model.holeCount = .nine
        #expect(model.scoreError == nil && model.canSave)
        model.scoreText = "abc"
        #expect(model.gross == nil && model.scoreError == "Enter a score from 20 to 100." && !model.canSave)
        model.scoreText = " 84 "
        model.holeCount = .eighteen
        #expect(model.gross == 84 && model.canSave)
        model.select(UUID()) // not a course: the selection stays
        #expect(model.selectedCourse?.name == "Cedar Ridge")
    }

    /// HS-AS-04: a row's second line and the Tee row, in the locale.
    @Test func courseDetails() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let cedar = OutsideCourseSnapshot(try #require(try dependencies.outsideScores.courses().first))
        #expect(AddOutsideScoreViewModel.detail(cedar, locale: Locale(identifier: "en_US")) == "White Tees: 71.2/128")
        #expect(AddOutsideScoreViewModel.ratingAndSlope(rating: 70.8, slope: 130, locale: Locale(identifier: "de_DE")) == "70,8/130")
        let noTee = OutsideCourseSnapshot(try dependencies.outsideScores.addCourse(name: "Old Course", teeName: "", courseRating: 72, slope: 113))
        #expect(AddOutsideScoreViewModel.detail(noTee, locale: Locale(identifier: "en_US")) == "72.0/113")
        #expect(AddOutsideScoreViewModel.tees("Championship") == "Championship tees")
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        model.loadCourses()
        model.select(noTee.id)
        #expect(model.teeText == "—")
    }

    @Test func addScoreSaves() async throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        model.loadCourses()
        model.save() // nothing typed or selected: nothing happens
        #expect(!model.didSave)
        model.scoreText = "84"
        model.select(try #require(model.courses.first { $0.name == "Heron Bay" }).id)
        model.save()
        #expect(model.didSave && model.saveError == nil)
        let newest = try #require(try dependencies.outsideScores.scores(for: mark).first)
        #expect(newest.gross == 84 && newest.courseName == "Heron Bay" && newest.teeName == "Blue" && newest.holeCount == .eighteen)
    }

    @Test func addScoreWithoutCoursesCantSave() throws {
        let dependencies = AppDependencies.preview(.onePlayer)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        model.loadCourses()
        model.scoreText = "84"
        #expect(model.hasNoCourses && model.courseID == nil && !model.canSave)
    }

    /// HS-AS-04: coming back from Find course or Add course selects the course they handed over, once; a course
    /// that's gone from the list is never selected.
    @Test func theHandedOverCourseIsSelected() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        model.didAppear()
        #expect(model.courseID == nil)
        let apple = try dependencies.outsideScores.addCourse(name: "Apple Hill", teeName: "Blue", courseRating: 70, slope: 120)
        model.startFindCourse()
        dependencies.courseHandoff.hand(apple.id)
        model.didAppear()
        #expect(model.selectedCourse?.name == "Apple Hill" && model.teeText == "Blue tees")
        #expect(dependencies.courseHandoff.courseID == nil) // taken
        let other = try #require(model.courses.first { $0.id != apple.id })
        model.select(other.id)
        dependencies.courseHandoff.hand(apple.id) // already consumed this flow: ignore a later handoff
        model.didAppear()
        #expect(model.courseID == other.id)
        model.startFindCourse() // starting a new flow clears the stale handoff
        #expect(dependencies.courseHandoff.courseID == nil)
        model.didAppear()
        #expect(model.courseID == other.id)
        model.startFindCourse()
        dependencies.courseHandoff.hand(UUID())
        model.didAppear()
        #expect(model.courseID == other.id)
    }

    /// #309's review: a failed read when coming back keeps the handed-over course pending; the read that succeeds
    /// (Try again) selects it.
    @Test func aHandedOverCourseSurvivesAFailedRead() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let apple = try dependencies.outsideScores.addCourse(name: "Apple Hill", teeName: "Blue", courseRating: 70, slope: 120)
        let model = AddOutsideScoreViewModel(playerID: mark.id, players: dependencies.players, outsideScores: CoursesFailOnce(dependencies.outsideScores),
                                             clock: dependencies.clock, homeCourseName: nil, handoff: dependencies.courseHandoff)
        model.startFindCourse()
        dependencies.courseHandoff.hand(apple.id)
        model.didAppear() // the read fails
        #expect(model.loadError != nil && model.courseID == nil && dependencies.courseHandoff.courseID == apple.id)
        let later = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        later.didAppear()
        #expect(later.courseID == nil && dependencies.courseHandoff.courseID == apple.id)
        model.loadCourses() // Try again
        #expect(model.loadError == nil && model.courseID == apple.id && dependencies.courseHandoff.courseID == nil)
    }

    /// HS-AS-04: another Add score must not inherit a handoff left by an abandoned screen.
    @Test func anUnrequestedHandoffLeavesNothingSelected() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let player = try #require(try dependencies.players.allPlayers().first)
        let course = try #require(try dependencies.outsideScores.courses().first)
        dependencies.courseHandoff.hand(course.id)
        let model = AddOutsideScoreViewModel(playerID: player.id, dependencies: dependencies)
        model.didAppear()
        #expect(model.courseID == nil)
        #expect(dependencies.courseHandoff.courseID == course.id)
    }

    /// HS-AS-04, DM-OC-07: a swiped course is deleted; deleting the selected one clears the selection; a course removed
    /// elsewhere drops the selection on the next read.
    @Test func deletingACourse() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        model.loadCourses()
        model.select(model.courses[0].id)
        model.scoreText = "84"
        model.delete(model.courses[0])
        #expect(model.courses.map(\.name) == ["Heron Bay"] && model.courseID == nil && !model.canSave && model.deleteError == nil)
        #expect(try dependencies.outsideScores.scores(for: mark).contains { $0.courseName == "Cedar Ridge" }) // its scores stay
        model.select(model.courses[0].id)
        try dependencies.outsideScores.deleteCourse(try #require(try dependencies.outsideScores.courses().first))
        model.loadCourses()
        #expect(model.courseID == nil && model.hasNoCourses)
    }

    /// A failed delete keeps the course and says so.
    @Test func aFailedDeleteSaysSo() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let failing = SwiftDataOutsideScoreRepository(context: dependencies.container.mainContext, tracker: dependencies.tracker,
                                                      clock: dependencies.clock, failSaves: true)
        let model = AddOutsideScoreViewModel(playerID: mark.id, players: dependencies.players, outsideScores: failing, clock: dependencies.clock,
                                             homeCourseName: nil)
        model.loadCourses()
        model.delete(model.courses[0])
        #expect(model.deleteError == "The course couldn't be deleted." && model.courses.count == 2)
        let stale = model.courses[0]
        try dependencies.outsideScores.deleteCourse(try #require(try dependencies.outsideScores.courses().first))
        model.delete(stale) // already gone: just reads again
        #expect(model.courses.count == 1)
    }

    @Test func addScoreFailuresKeepTheValues() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let failing = SwiftDataOutsideScoreRepository(context: dependencies.container.mainContext, tracker: dependencies.tracker,
                                                      clock: dependencies.clock, failSaves: true)
        let model = AddOutsideScoreViewModel(playerID: mark.id, players: dependencies.players, outsideScores: failing, clock: dependencies.clock,
                                             homeCourseName: nil)
        #expect(model.homeCourseNote == nil)
        model.loadCourses()
        model.select(model.courses[0].id)
        model.scoreText = "84"
        model.save()
        #expect(!model.didSave && model.saveError == "Your score couldn't be saved." && model.scoreText == "84")

        let future = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        future.loadCourses()
        future.select(future.courses[0].id)
        future.scoreText = "84"
        future.playedOn = dependencies.clock.now.addingTimeInterval(3 * 86_400)
        future.save()
        #expect(future.saveError == "The date can't be in the future.")

        let gone = AddOutsideScoreViewModel(playerID: UUID(), dependencies: dependencies)
        gone.loadCourses()
        gone.select(gone.courses[0].id)
        gone.scoreText = "84"
        gone.save()
        #expect(gone.saveError == "Your score couldn't be saved." && !gone.didSave)
    }

    /// HS-AS-05: a failed course read shows in the Courses card, not as "No courses yet" or a save error; its Try
    /// again reads again and clears it.
    @Test func aFailedCourseReadOffersTryAgain() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let flaky = CoursesFailOnce(dependencies.outsideScores)
        let model = AddOutsideScoreViewModel(playerID: mark.id, players: dependencies.players, outsideScores: flaky, clock: dependencies.clock,
                                             homeCourseName: nil)
        model.loadCourses()
        #expect(model.loadError == "The courses couldn't be loaded.")
        #expect(!model.hasNoCourses && model.saveError == nil && model.courseID == nil)
        model.loadCourses() // Try again
        #expect(model.loadError == nil && model.courses.count == 2 && model.courseID == nil)
    }

    /// HS-AS-04: Add score observes the store, so a course saved elsewhere appears.
    @Test func coursesFollowTheStore() async throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let mark = try #require(try dependencies.players.allPlayers().first)
        let model = AddOutsideScoreViewModel(playerID: mark.id, dependencies: dependencies)
        let task = Task { await model.observe() }
        defer { task.cancel() }
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.courses.count == 2)
        try dependencies.outsideScores.addCourse(name: "Apple Hill", teeName: "Blue", courseRating: 70, slope: 120)
        for _ in 0..<50 where model.courses.count < 3 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.courses.count == 3)
    }

    // MARK: HS-TS-04: Add course

    @Test(arguments: [("71.2", 71.2), ("71,2", 71.2), ("70", 70.0), (" 69.8 ", 69.8)])
    func ratingsParseWithADotOrAComma(_ text: String, _ value: Double) {
        let model = AddOutsideCourseViewModel(outsideScores: AppDependencies.preview(.freshInstall).outsideScores)
        model.entry.ratingText = text
        #expect(model.entry.rating == value && model.entry.ratingError == nil)
    }

    /// HS-AC-02, 03: a name, a valid rating and slope; White tees by default.
    @Test func addCourseValidation() {
        let model = AddOutsideCourseViewModel(outsideScores: AppDependencies.preview(.freshInstall).outsideScores)
        #expect(!model.canSave && model.entry.tee == .white && model.entry.ratingError == nil && model.entry.slopeError == nil)
        model.name = "Pine Hollow"
        model.entry.ratingText = "99"
        model.entry.slopeText = "20"
        #expect(model.entry.ratingError == "Enter a rating from 50.0 to 85.0." && model.entry.slopeError == "Enter a slope from 55 to 155.")
        model.entry.ratingText = "70.4"
        model.entry.slopeText = "126"
        #expect(model.canSave)
        model.name = "  "
        #expect(!model.canSave)
    }

    /// HS-AC-03, 04, DM-OC-03: the same name and tee is refused and stays; another tee saves, is handed to Add score.
    @Test func addCourseSavesOrReportsADuplicate() throws {
        let dependencies = AppDependencies.preview(.outsideScores)
        let model = AddOutsideCourseViewModel(dependencies: dependencies)
        model.save() // invalid: nothing happens
        #expect(!model.didSave)
        model.name = " cedar ridge" // the seed's Cedar Ridge has White tees
        model.entry.ratingText = "70.0"
        model.entry.slopeText = "120"
        model.save()
        #expect(model.nameError == "You already have this course with these tees." && !model.didSave)
        model.entry.tee = .blue
        model.nameChanged()
        #expect(model.nameError == nil)
        model.save()
        #expect(model.didSave && model.saveError == nil)
        let saved = try #require(try dependencies.outsideScores.courses().first { $0.name == "cedar ridge" && $0.teeName == "Blue" })
        #expect(saved.courseRating == 70 && saved.slope == 120)
        #expect(dependencies.courseHandoff.take() == saved.id)
    }

    @Test func aFailedCourseSaveOffersTryAgain() {
        let dependencies = AppDependencies.preview(.outsideScores)
        let failing = SwiftDataOutsideScoreRepository(context: dependencies.container.mainContext, tracker: dependencies.tracker,
                                                      clock: dependencies.clock, failSaves: true)
        let model = AddOutsideCourseViewModel(outsideScores: failing)
        model.name = "Pine Hollow"
        model.entry.ratingText = "70.4"
        model.entry.slopeText = "126"
        model.save()
        #expect(model.saveError == "The course couldn't be saved." && !model.didSave && model.name == "Pine Hollow")
    }
}

/// An outside-score repository whose first `courses()` read fails, around a real one.
@MainActor
private final class CoursesFailOnce: OutsideScoreRepository {
    struct Failure: Error {}
    private let base: OutsideScoreRepository
    private var failed = false

    init(_ base: OutsideScoreRepository) { self.base = base }

    func courses() throws -> [OutsideCourse] {
        guard failed else {
            failed = true
            throw Failure()
        }
        return try base.courses()
    }

    func addCourse(name: String, teeName: String, courseRating: Double, slope: Int) throws -> OutsideCourse {
        try base.addCourse(name: name, teeName: teeName, courseRating: courseRating, slope: slope)
    }

    func deleteCourse(_ course: OutsideCourse) throws { try base.deleteCourse(course) }

    func scores(for player: Player) throws -> [OutsideScore] { try base.scores(for: player) }

    func addScore(for player: Player, course: OutsideCourse, gross: Int, holeCount: HoleCount, playedOn: Date) throws -> OutsideScore {
        try base.addScore(for: player, course: course, gross: gross, holeCount: holeCount, playedOn: playedOn)
    }

    func delete(_ score: OutsideScore) throws { try base.delete(score) }

    func changes() -> AsyncStream<ModelChanges> { base.changes() }
}
