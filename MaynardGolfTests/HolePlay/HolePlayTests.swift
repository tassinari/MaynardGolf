//
//  HolePlayTests.swift
//  MaynardGolfTests
//

import Foundation
import MaynardUI
import Observation
import SwiftData
import Testing
import UIKit
@testable import MaynardGolf

// MARK: - ScoreEntryModel

/// HP-DT-03, HP-ES-03…06, 09: bounds, the starting value, the name and the quick picks (100 %).
struct ScoreEntryModelTests {
    /// HP-ES-04: the saved score, or par; both clamped to 1…12.
    @Test(arguments: [(4, nil, 4), (3, 7, 7), (5, 15, 12), (4, 0, 1)] as [(Int, Int?, Int)])
    func startingValue(par: Int, saved: Int?, value: Int) {
        #expect(ScoreEntryModel(par: par, saved: saved).value == value)
    }

    /// HP-ES-03: the stepper stops at 1 and 12.
    @Test func bounds() {
        var entry = ScoreEntryModel(par: 3, saved: 2)
        #expect(entry.canDecrease && entry.canIncrease)
        entry.decrease()
        #expect(entry.value == 1 && !entry.canDecrease)
        entry.decrease()
        #expect(entry.value == 1)
        entry.set(12)
        #expect(!entry.canIncrease)
        entry.increase()
        #expect(entry.value == 12)
        entry.set(40)
        #expect(entry.value == 12)
    }

    /// HP-ES-05: the name follows score − par; 1 is an ace.
    @Test func names() {
        #expect(ScoreEntryModel(par: 4, saved: 3).name == .birdie)
        #expect(ScoreEntryModel(par: 4, saved: nil).name == .par)
        #expect(ScoreEntryModel(par: 4, saved: 1).name == .ace)
        #expect(ScoreEntryModel(par: 5, saved: 9).name == .over)
    }

    /// HP-ES-06: par − 1 … par + 2, inside the bounds.
    @Test func quickPicks() {
        #expect(ScoreEntryModel(par: 4, saved: nil).quickPicks == [3, 4, 5, 6])
        #expect(ScoreEntryModel(par: 1, saved: nil).quickPicks == [1, 2, 3])
    }

    /// HP-ES-09: "4, Par" for VoiceOver.
    @Test func spokenValue() {
        #expect(ScoreEntryModel(par: 4, saved: nil).accessibilityValue == "4, Par")
        #expect(ScoreEntryModel(par: 4, saved: 3).accessibilityValue == "3, Birdie")
    }
}

// MARK: - HolePlayViewModel

/// Counts haptics.
@MainActor
private final class Haptics: HapticsProviding {
    private(set) var played: [HapticEvent] = []
    func play(_ event: HapticEvent) { played.append(event) }
}

/// The store's rounds, with saves and the current hole that can fail, a missing round, and a change
/// stream that yields once.
@MainActor
private final class Rounds: RoundRepository {
    struct Failure: Error {}
    private let base: RoundRepository
    var failsSave = false, failsHole = false, failsRead = false, missing = false
    init(_ base: RoundRepository) { self.base = base }
    func inProgress() throws -> [Round] { try base.inProgress() }
    func recentCompleted(limit: Int?) throws -> [Round] { try base.recentCompleted(limit: limit) }
    func rounds(for player: Player) throws -> [Round] { try base.rounds(for: player) }
    func round(id: UUID) throws -> Round? {
        if failsRead { throw Failure() }
        return missing ? nil : try base.round(id: id)
    }
    func allRounds(offset: Int, limit: Int) throws -> [Round] { try base.allRounds(offset: offset, limit: limit) }
    func create(setup: RoundSetup, weather: WeatherSnapshot?) throws -> Round {
        try base.create(setup: setup, weather: weather)
    }
    func saveScore(_ strokes: Int, hole: Int, for entry: RoundEntry) throws {
        if failsSave { throw Failure() }
        try base.saveScore(strokes, hole: hole, for: entry)
    }
    func saveScore(_ strokes: Int, hole: Int, for team: RoundTeam) throws {
        if failsSave { throw Failure() }
        try base.saveScore(strokes, hole: hole, for: team)
    }
    func addWeather(_ weather: WeatherSnapshot, toRound id: UUID) throws { try base.addWeather(weather, toRound: id) }
    func setCurrentHole(_ hole: Int, for round: Round) throws {
        if failsHole { throw Failure() }
        try base.setCurrentHole(hole, for: round)
    }
    func deletedRounds(offset: Int, limit: Int) throws -> [Round] { try base.deletedRounds(offset: offset, limit: limit) }
    func permanentlyDelete(id: UUID) throws { try base.permanentlyDelete(id: id) }
    func restore(id: UUID) throws { try base.restore(id: id) }
    func emptyTrash() throws { try base.emptyTrash() }
    func delete(_ round: Round) throws { try base.delete(round) }
    func changes() -> AsyncStream<ModelChanges> { AsyncStream { $0.yield(ModelChanges()); $0.finish() } }
}

/// A location service the test drives: the answer to the prompt, the fix, and permission changes later.
/// Observable, as `LocationProviding` requires, so a test can watch the answer reach the model.
@MainActor
@Observable
private final class FakeLocation: LocationProviding {
    var authorization: LocationAuthorization
    var position: Coordinate?
    var isUnavailable = false
    var isApproximate = false
    private let answer: LocationAuthorization
    private(set) var requests = 0
    private(set) var starts = 0
    private(set) var stops = 0
    init(_ authorization: LocationAuthorization = .notDetermined, answer: LocationAuthorization = .granted, position: Coordinate? = nil) {
        self.authorization = authorization
        self.answer = answer
        self.position = position
    }
    func requestAuthorization() { requests += 1 }
    /// The user answers the system prompt.
    func answerPrompt() { authorization = answer }
    func startUpdating() { starts += 1 }
    func stopUpdating() { stops += 1 }
}

/// 07-hole-play: loading, holes, totals, the sheets, saving and what follows (#53, #55, #56, #58–#63).
@MainActor
struct HolePlayViewModelTests {
    @Test func playerlessImportedRoundUsesFallbackMapTee() throws {
        let orphan = Round()
        context.insert(orphan)
        try context.save()
        let value = model(orphan)
        value.load()
        #expect(value.tee == .white && value.cards.isEmpty)
    }
    private let context: ModelContext
    private let store: SwiftDataRoundRepository
    private let haptics = Haptics()
    private let images = FakeCourseImagery()

    init() throws {
        context = try makeInMemoryContext()
        store = SwiftDataRoundRepository(context: context, tracker: ModelChangeTracker(context: context),
                                         clock: FixedClock(now: TestDates.teeOff))
    }

    private func round(_ names: [String], holeCount: HoleCount = .nine, thru: Int = 0, tee: Tee = .white) throws -> Round {
        let players = names.map { ModelFixtures.player($0, in: context) }
        return try ModelFixtures.round(players: players, holeCount: holeCount, tee: tee, thru: thru, in: context)
    }

    private func model(_ round: Round, rounds: RoundRepository? = nil, settings: SettingsStore = .inMemory(),
                       location: LocationProviding = FakeLocation(), mode: HolePlayViewModel.Mode = .play) -> HolePlayViewModel {
        let model = HolePlayViewModel(roundID: round.id, rounds: rounds ?? store, courses: BundleCourseProvider(),
                                      settings: settings, haptics: haptics, courseImagery: images, location: location, mode: mode)
        model.load()
        return model
    }

    /// Enters `strokes` for the card at `index` on the hole shown and saves.
    @discardableResult
    private func score(_ model: HolePlayViewModel, _ index: Int, _ strokes: Int) -> HolePlayViewModel.SaveOutcome {
        model.openScore(for: model.cards[index].id)
        model.set(strokes)
        return model.save()
    }

    /// HP-HOLE-01, HP-NAV-04, 05: the round's holes and tee, resuming on its current hole.
    @Test func loadsTheRound() throws {
        let played = try round(["Mark", "Phil"], holeCount: .eighteen, thru: 11, tee: .blue)
        try store.setCurrentHole(12, for: played)
        let model = model(played)
        #expect(model.holes.map(\.number) == Array(1...18))
        #expect(model.currentHole == 12)
        #expect(model.hole?.source.number == 3) // hole 12 replays hole 3
        #expect(model.yards == model.hole?.source.yards(from: .blue))
        #expect(model.holeSubtitle == "Hole 12")
        #expect(model.holeTitle == "Hole 12")
        #expect(model.parSubtitle == "Par \(model.hole!.par)")
        #expect(model.cards.map(\.firstName) == ["Mark", "Phil"])
    }

    /// HP-LB-03, HP-DT-04: to-par over the scored holes, or the gross, per Settings.
    @Test func totals() throws {
        let played = try round(["Mark"])
        let toPar = model(played)
        score(toPar, 0, (toPar.hole?.par ?? 4) + 2)
        #expect(toPar.total(toPar.cards[0]) == 2)
        let gross = model(played, settings: .inMemory([.showToPar: false]))
        #expect(gross.total(gross.cards[0]) == (gross.hole?.par ?? 4) + 2)
    }

    /// HP-NAV-01, 04: a swipe shows the hole and remembers it; out of range does nothing.
    @Test func navigation() throws {
        let played = try round(["Mark"])
        let model = model(played)
        model.show(hole: 3)
        #expect(model.currentHole == 3 && played.currentHole == 3)
        model.show(hole: 0)
        model.show(hole: 10)
        #expect(model.currentHole == 3)
        model.load() // a reload keeps the hole shown
        #expect(model.currentHole == 3)
    }

    /// Remembering the hole can fail without stopping play.
    @Test func aFailedCurrentHoleIsntFatal() throws {
        let rounds = Rounds(store)
        rounds.failsHole = true
        let model = model(try round(["Mark"]), rounds: rounds)
        model.show(hole: 2)
        #expect(model.currentHole == 2 && model.saveError == nil)
    }

    /// HP-PS-05, HP-ES-02, 04: Enter score starts from par or the saved score; Back and Close.
    @Test func boardPages() throws {
        let model = model(try round(["Mark", "Phil"]))
        #expect(model.board == .collapsed && !model.isBoardOpen && model.entry == nil)
        model.openPlayers()
        #expect(model.board == .players && model.scoringCard == nil && model.isBoardOpen)
        let par = try #require(model.hole?.par)
        model.openScore(for: model.cards[1].id)
        #expect(model.board == .entering(model.cards[1].id, ScoreEntryModel(par: par, saved: nil)))
        #expect(model.boardState == ScoreBoardState(layout: .two, page: .entry(model.cards[1].id)))
        #expect(model.scoringCard?.firstName == "Phil")
        #expect(model.entry?.value == par)
        model.backToPlayers()
        #expect(model.board == .players && model.entry == nil)
        model.openScore(for: UUID()) // not a card: nothing happens
        #expect(model.board == .players)
        model.closeBoard()
        #expect(model.board == .collapsed)
    }

    /// HP-ES-08: a change plays the selection haptic; one that doesn't move the value doesn't.
    @Test func stepperHaptics() throws {
        let model = model(try round(["Mark"]))
        model.decrease() // no entry open: nothing
        model.openScore(for: model.cards[0].id)
        model.increase()
        model.decrease()
        model.set(model.entry!.value) // same value
        #expect(haptics.played == [.selection, .selection])
    }

    /// HP-ES-07, HP-PS-06: saving goes back to Players while someone on the hole has no score.
    @Test func saveMovesToTheNextPlayer() throws {
        let model = model(try round(["Mark", "Phil", "Tiger"]))
        let outcome = score(model, 1, 5)
        #expect(outcome == .nextPlayer(model.cards[0].id))
        #expect(model.board == .players)
        #expect(model.score(model.cards[1]) == 5)
        #expect(haptics.played.last == .success)
    }

    /// HP-NAV-02: the last score on a hole closes the sheet and advances when Auto-advance is on; an edit
    /// on a complete hole doesn't; with it off the hole stays.
    @Test func autoAdvance() throws {
        let model = model(try round(["Mark"])) // on by default (SET-OPT-03)
        #expect(score(model, 0, 4) == .advance(from: 1, to: 2))
        #expect(model.board == .collapsed)
        #expect(score(model, 0, 5) == .stay) // the hole was already complete
        let off = self.model(try round(["Phil"]), settings: .inMemory([.autoAdvance: false]))
        #expect(score(off, 0, 4) == .stay)
    }

    /// HP-NAV-03: the round's last score finishes it; the last hole never "advances".
    @Test func theLastScoreFinishesTheRound() throws {
        let played = try round(["Mark"], thru: 8)
        let model = model(played)
        model.show(hole: 9)
        #expect(score(model, 0, 4) == .finished)
        #expect(model.isFinished && played.isComplete && model.board == .collapsed)
        #expect(score(model, 0, 5) == .stay) // an edit afterwards
    }

    /// HP-NAV-02: the advance moves on from the scored hole only; a swipe before it runs wins (#157's review:
    /// no skipped hole).
    @Test func aSwipeBeforeTheAdvanceWins() throws {
        let played = try round(["Mark"])
        let model = model(played, settings: .inMemory([.autoAdvance: true]))
        guard case .advance(let from, let target) = score(model, 0, 4) else { Issue.record("expected an advance"); return }
        #expect(model.shouldAdvance(from: from))
        model.show(hole: target)
        #expect(model.currentHole == 2 && played.currentHole == 2)
        guard case .advance(let next, _) = score(model, 0, 4) else { Issue.record("expected an advance"); return }
        model.show(hole: 3) // the user swiped on first
        #expect(!model.shouldAdvance(from: next))
    }

    /// HM-TR-09 (#181): a drag past either end stretches toward the hole across it, with a `.selection` tick.
    @Test func edgeStretchTargetsAndHaptic() throws {
        let model = model(try round(["Mark"]))
        #expect(model.wrapHole(inDirection: -1) == 9 && model.wrapHole(inDirection: 1) == nil) // on hole 1
        model.show(hole: 9)
        #expect(model.wrapHole(inDirection: 1) == 1 && model.wrapHole(inDirection: -1) == nil)
        let eighteen = self.model(try round(["Phil"], holeCount: .eighteen))
        eighteen.show(hole: 18)
        #expect(eighteen.wrapHole(inDirection: 1) == 1)
        let before = haptics.played.count
        model.edgeStretchBegan()
        #expect(haptics.played.count == before + 1 && haptics.played.last == .selection)
    }

    // MARK: Edit mode (HP-ED, #87)

    /// HP-ED-01, 04: editing opens at hole 1 whatever hole the round was left on, and moving between holes
    /// doesn't change it.
    @Test func editingOpensAtHoleOneAndLeavesTheCurrentHole() throws {
        let played = try round(["Mark", "Phil"], thru: 9)
        try store.setCurrentHole(9, for: played)
        let model = model(played, mode: .edit)
        #expect(model.mode == .edit && model.currentHole == 1)
        model.show(hole: 4)
        #expect(model.currentHole == 4 && played.currentHole == 9)
        #expect(model.missedHole == nil)
    }

    /// HP-ED-03, 04, 05: a changed score saves, never advances or finishes, and the round keeps its finish time.
    @Test func editingSavesWithoutAdvancingOrFinishing() throws {
        let played = try round(["Mark"], thru: 9)
        let finishedAt = try #require(played.finishedAt)
        let model = model(played, settings: .inMemory([.autoAdvance: true]), mode: .edit)
        model.show(hole: 3)
        #expect(score(model, 0, 7) == .stay)
        #expect(played.sortedEntries[0].strokes(forHole: 3) == 7)
        #expect(played.isComplete && played.finishedAt == finishedAt)
        #expect(!model.isFinished && model.currentHole == 3)
    }

    // MARK: Show my location (HP-CTL-03, #57)

    /// A model on hole 1 with the map's manifest read, so positions can be checked against the course.
    private func locating(_ location: FakeLocation) async throws -> HolePlayViewModel {
        let model = model(try round(["Mark"]), location: location)
        await model.loadMap()
        await model.imagery.waitForLoads()
        return model
    }

    /// On the course, by the first hole.
    private let onCourse = Coordinate(latitude: 42.44322, longitude: -71.44873)

    /// HP-CTL-03, X-17: the first tap asks; once granted, updates start, the dot shows and TO TARGET measures
    /// from the player (SL-YD-04). A second tap turns it off.
    @Test func showMyLocationAsksThenMeasuresFromThePlayer() async throws {
        let location = FakeLocation(position: onCourse)
        let model = try await locating(location)
        let fromTee = try #require(model.shotYardages?.waypoints.first).toTarget
        model.toggleLocation()
        #expect(location.requests == 1 && !model.isShowingLocation) // waiting for the answer
        #expect(model.playerPosition == nil)
        location.answerPrompt()
        #expect(model.locationState == .init(authorization: .granted, isApproximate: false))
        model.locationAuthorizationChanged()
        #expect(model.isShowingLocation && location.starts == 1)
        #expect(model.playerPosition == onCourse)
        #expect(try #require(model.shotYardages?.waypoints.first).toTarget != fromTee)
        // The overview places the same position on the master (HM-OV-05, #227).
        let imagery = try #require(model.imagery.manifest)
        #expect(model.overviewLocation == CourseOverview.mapPoint(onCourse, master: imagery.master))
        model.toggleLocation()
        #expect(!model.isShowingLocation && location.stops == 1 && model.playerPosition == nil)
        #expect(model.overviewLocation == nil)
        model.locationAuthorizationChanged() // nothing pending: no change
        #expect(!model.isShowingLocation)
    }

    /// HP-CTL-03: already granted, a tap turns it on straight away; a position off the course is ignored.
    @Test func aPositionOffTheCourseIsIgnored() async throws {
        let location = FakeLocation(.granted, position: Coordinate(latitude: 40.7, longitude: -74.0))
        let model = try await locating(location)
        model.toggleLocation()
        #expect(model.isShowingLocation && location.requests == 0)
        #expect(model.playerPosition == nil) // New York isn't on the course
        location.position = nil
        #expect(model.playerPosition == nil) // no fix
    }

    /// HP-CTL-03: denied (now or when the prompt is answered) shows the alert and stays off.
    @Test func deniedShowsTheAlert() async throws {
        let denied = FakeLocation(.denied)
        let model = try await locating(denied)
        model.toggleLocation()
        #expect(model.locationAlert == .denied && !model.isShowingLocation && denied.starts == 0)
        let asking = FakeLocation(answer: .denied)
        let other = try await locating(asking)
        other.toggleLocation()
        asking.answerPrompt()
        other.locationAuthorizationChanged()
        #expect(other.locationAlert == .denied && !other.isShowingLocation)
        other.locationAlert = nil
        other.toggleLocation() // tapping again shows the alert again, without asking
        #expect(other.locationAlert == .denied && asking.requests == 1)
    }

    /// HP-CTL-03 (#208's review): the Card covering Hole play pauses the updates but keeps it on; coming back
    /// resumes them. With it off, neither does anything.
    @Test func coveringHolePlayPausesAndResumes() async throws {
        let location = FakeLocation(.granted, position: onCourse)
        let model = try await locating(location)
        model.pauseLocation()
        model.resumeLocation()
        #expect(location.starts == 0 && location.stops == 0) // off: nothing to pause
        model.toggleLocation()
        model.pauseLocation()
        #expect(model.isShowingLocation && location.stops == 1)
        model.resumeLocation()
        #expect(model.isShowingLocation && location.starts == 2)
    }

    /// HP-CTL-03 (#208's review): with only Approximate location the alert explains, no dot shows and TO TARGET
    /// stays from the tee, even if a fix comes in; turning Precise Location off while on alerts too.
    @Test func approximateLocationMeasuresFromTheTee() async throws {
        let location = FakeLocation(.granted, position: onCourse)
        location.isApproximate = true
        let model = try await locating(location)
        model.toggleLocation()
        #expect(model.isShowingLocation && model.locationAlert == .approximate)
        #expect(model.playerPosition == nil)
        model.locationAlert = nil
        location.isApproximate = false
        model.locationAuthorizationChanged()
        #expect(model.locationAlert == nil && model.playerPosition == onCourse)
        location.isApproximate = true
        model.locationAuthorizationChanged()
        #expect(model.locationAlert == .approximate && model.playerPosition == nil)
    }

    /// #208's review: the prompt's answer reaches the view through observation of `locationState`.
    @Test func thePromptsAnswerIsObservable() async throws {
        let location = FakeLocation()
        let model = try await locating(location)
        /// Set from the (sendable) change handler, which fires synchronously on this actor.
        final class Flag: @unchecked Sendable { var raised = false }
        let changed = Flag()
        withObservationTracking { _ = model.locationState } onChange: { changed.raised = true }
        location.answerPrompt()
        #expect(changed.raised)
    }

    /// HP-CTL-03: access revoked in Settings while it's on turns it off; tapping while waiting cancels the wait.
    @Test func revokedAccessTurnsItOff() async throws {
        let location = FakeLocation(.granted, position: onCourse)
        let model = try await locating(location)
        model.toggleLocation()
        location.authorization = .denied
        model.locationAuthorizationChanged()
        #expect(!model.isShowingLocation && location.stops == 1 && model.locationAlert == nil)
        let waiting = FakeLocation()
        let other = try await locating(waiting)
        other.toggleLocation()
        other.toggleLocation() // changed their mind before answering
        waiting.answerPrompt()
        other.locationAuthorizationChanged()
        #expect(!other.isShowingLocation && waiting.starts == 0)
        model.stopLocation() // leaving the screen with it off does nothing more
        #expect(location.stops == 1)
    }

    // MARK: Out of order (HP-OO, #192)

    /// Scores `strokes` for every card on `hole`, then shows `current` again.
    private func fill(_ model: HolePlayViewModel, hole: Int, cards: [Int]? = nil, then current: Int) {
        model.show(hole: hole)
        for index in cards ?? Array(model.cards.indices) { score(model, index, 4) }
        model.show(hole: current)
    }

    /// HP-OO-01, 02: the button's hole is the lowest earlier hole missing a score; the hole shown and later
    /// holes don't count, and it follows saves and hole changes.
    @Test func theMissedHoleFollowsScoresAndTheHoleShown() throws {
        let played = try round(["Mark", "Phil"], thru: 2)
        let model = model(played) // resumes on hole 3
        #expect(model.missedHole == nil) // holes 1 and 2 are complete; hole 3 is the one shown
        model.show(hole: 6)
        #expect(model.missedHole == 3)
        fill(model, hole: 3, then: 6)
        #expect(model.missedHole == 4)
        fill(model, hole: 4, then: 6)
        fill(model, hole: 5, cards: [0], then: 6) // Phil still has no score on 5
        #expect(model.missedHole == 5)
        model.show(hole: 5)
        #expect(model.missedHole == nil) // only holes before the one shown count
        model.show(hole: 1)
        #expect(model.missedHole == nil)
    }

    /// HP-OO-01: nothing is missed before the round has loaded.
    @Test func noMissedHoleBeforeLoading() throws {
        let played = try round(["Mark"], thru: 3)
        let rounds = Rounds(store)
        rounds.failsRead = true
        #expect(model(played, rounds: rounds).missedHole == nil)
    }

    /// HP-OO-02, HP-ED: a completed round being edited has no missed hole anywhere.
    @Test func aCompletedRoundHasNoMissedHole() throws {
        let model = model(try round(["Mark", "Phil"], thru: 9))
        for hole in 1...9 {
            model.show(hole: hole)
            #expect(model.missedHole == nil)
        }
    }

    /// HP-OO-06: completing a missed hole advances to the next hole that isn't complete, past complete ones.
    @Test func autoAdvanceSkipsCompleteHoles() throws {
        // Holes 1–6 played, except Bo's score on 3; play is on hole 7.
        let model = model(try round(["Ann", "Bo"]), settings: .inMemory([.autoAdvance: true]))
        for hole in 1...6 { fill(model, hole: hole, cards: hole == 3 ? [0] : nil, then: 7) }
        #expect(model.missedHole == 3)
        model.show(hole: 3)
        #expect(score(model, 1, 4) == .advance(from: 3, to: 7)) // 4–6 are complete: on to 7, where play was
    }

    /// HP-OO-06: the last hole completed while an earlier one is missing moves back to that hole, not `.stay`.
    @Test func finishingTheLastHoleGoesBackToAMissedOne() throws {
        let played = try round(["Ann", "Bo"])
        let model = model(played, settings: .inMemory([.autoAdvance: true]))
        for hole in 1...8 { fill(model, hole: hole, cards: hole == 2 ? [0] : nil, then: 9) }
        #expect(model.missedHole == 2)
        score(model, 0, 4)
        #expect(score(model, 1, 4) == .advance(from: 9, to: 2))
        #expect(!played.isComplete)
        model.show(hole: 2)
        #expect(score(model, 1, 5) == .finished) // the round's last missing score
    }

    /// Removes the round's entry at `index`, as a sync from another device would, and reloads.
    private func removeEntry(_ index: Int, from played: Round, reloading model: HolePlayViewModel) {
        let removed = played.sortedEntries[index]
        played.entries?.removeAll { $0.id == removed.id }
        context.delete(removed)
        model.load()
    }

    /// #209's review: a sync that removes a player while the board is open leaves it on a page it can show, never
    /// an empty panel: Players needs 3–4 players, Enter score needs its player.
    @Test func aSyncedRemovalKeepsTheBoardOnAPage() throws {
        let threeOnPlayers = try round(["Mark", "Phil", "Tiger"])
        let players = model(threeOnPlayers)
        players.openPlayers()
        removeEntry(2, from: threeOnPlayers, reloading: players)
        #expect(players.leaderboardLayout == .two && players.board == .collapsed && !players.isBoardOpen)

        let threeScoring = try round(["Mark", "Phil", "Tiger", "Rory"])
        let scoring = model(threeScoring)
        scoring.openScore(for: scoring.cards[3].id)
        removeEntry(3, from: threeScoring, reloading: scoring)
        #expect(scoring.board == .players && scoring.scoringCard == nil)

        let two = try round(["Mark", "Phil"])
        let pair = model(two)
        pair.tap(card: pair.cards[1].id)
        removeEntry(1, from: two, reloading: pair)
        #expect(pair.board == .collapsed)

        let kept = try round(["Mark", "Phil"])
        let still = model(kept)
        still.tap(card: still.cards[0].id)
        removeEntry(1, from: kept, reloading: still) // another player went: Enter score stays
        #expect(still.scoringCard?.id == still.cards[0].id)
    }

    /// A card removed (by a sync) while Enter score is open: the alert says so and the sheet closes.
    @Test func aVanishedCardShowsTheAlert() throws {
        let played = try round(["Mark", "Phil"])
        let model = model(played)
        model.openScore(for: model.cards[1].id)
        let phil = played.sortedEntries[1]
        played.entries?.removeAll { $0.id == phil.id }
        context.delete(phil)
        #expect(model.save() == .failed)
        #expect(model.saveError != nil && model.board == .collapsed)
    }

    /// HP-OO-06: the last hole scored before the earlier ones never advances past the end; it goes back to the
    /// lowest hole that isn't complete.
    @Test func noAdvancePastTheLastHole() throws {
        let played = try round(["Mark"])
        let model = model(played, settings: .inMemory([.autoAdvance: true]))
        model.show(hole: 9)
        #expect(score(model, 0, 4) == .advance(from: 9, to: 1))
    }

    /// X-11: a failed save keeps the sheet open and shows the alert; a save with no sheet does nothing.
    @Test func aFailedSave() throws {
        let rounds = Rounds(store)
        let model = model(try round(["Mark"]), rounds: rounds)
        #expect(model.save() == .failed)
        rounds.failsSave = true
        #expect(score(model, 0, 4) == .failed)
        #expect(model.saveError == "The score couldn't be saved. Try again.")
        #expect(model.scoringCard?.id == model.cards[0].id && model.entry?.value == 4)
    }

    /// HM-TR-09 (#202's review): the overview and a jump don't start while a stretch past an end is live, so the
    /// stretch is never left behind.
    @Test func noOverviewOrJumpDuringAStretch() async throws {
        let model = model(try round(["Mark"], thru: 2)) // on hole 3, hole 1… 2 scored
        await model.loadMap()
        await model.imagery.waitForLoads()
        #expect(model.isOverviewReady)
        let motion = MapMotion()
        motion.stretch(toward: 9, progress: 0.05)
        motion.toggleOverview(model: model, reduceMotion: true)
        #expect(!model.isOverviewOpen)
        motion.jump(to: 1, model: model, reduceMotion: true) { model.show(hole: $0) }
        #expect(model.currentHole == 3)
        motion.endStretch()
        motion.toggleOverview(model: model, reduceMotion: true) // without the stretch it opens
        #expect(model.isOverviewOpen)
    }

    /// A round deleted elsewhere closes the screen; a failed read shows the error.
    @Test func missingAndUnreadable() throws {
        let rounds = Rounds(store)
        rounds.missing = true
        #expect(model(try round(["Mark"]), rounds: rounds).isMissing)
        rounds.missing = false
        rounds.failsRead = true
        let model = model(try round(["Phil"]), rounds: rounds)
        #expect(model.loadError == "The round couldn't be loaded.")
        #expect(model.hole == nil && model.holeSubtitle.isEmpty && model.yards == 0)
        #expect(model.holeTitle.isEmpty && model.parSubtitle.isEmpty)
    }

    /// A card whose player is gone (a deletion still syncing, DM-PL-08) still shows, unnamed; a hole
    /// outside the round has no score; nothing moves before the round is loaded.
    @Test func edgeCases() throws {
        let played = try round(["Mark"])
        played.sortedEntries[0].player = nil
        let model = model(played)
        #expect(model.cards[0].firstName.isEmpty && model.cards[0].playerID == nil)
        #expect(model.cards[0].score(onHole: 0) == nil)
        let unloaded = HolePlayViewModel(roundID: played.id, rounds: store, courses: BundleCourseProvider(),
                                         settings: .inMemory(), haptics: haptics, courseImagery: images,
                                      location: FakeLocation())
        unloaded.show(hole: 2)
        #expect(unloaded.currentHole == 1)
    }

    /// 16-hole-map: the map's window, cameras and pieces for a round; nothing before it loads.
    @Test func mapPieces() async throws {
        let played = try round(["Mark"])
        let unloaded = HolePlayViewModel(roundID: played.id, rounds: store, courses: BundleCourseProvider(),
                                         settings: .inMemory(), haptics: haptics, courseImagery: images,
                                      location: FakeLocation())
        #expect(unloaded.mapWindow.isEmpty && unloaded.pieces(toward: nil) == nil)
        await unloaded.loadMap()
        #expect(unloaded.mapWindow.isEmpty) // a manifest but no round: no overview on its own either
        let model = model(played)
        #expect(model.mapWindow.isEmpty) // the manifest isn't read yet
        await model.loadMap()
        await model.imagery.waitForLoads()
        // The overview comes last, so the Course map button is ready without delaying the hole (HM-OV-01).
        #expect(model.mapWindow == [.hole(1), .hole(2), .transition(from: 1), .overview])
        #expect(Set(images.loads) == ["hole1.heic", "hole2.heic", "transition-1-2.heic", "overview.heic"])
        #expect(images.loads.last == "overview.heic")
        #expect(model.pieces(toward: nil)?.map(\.id) == ["hole1.heic"])
        #expect(model.pieces(toward: 2)?.map(\.id) == ["transition-1-2.heic", "hole1.heic", "hole2.heic"])
        #expect(model.pieces(toward: 3) == nil) // not loaded: the move crossfades instead
        #expect(model.screenCamera(forRoundHole: 1, size: CGSize(width: 402, height: 874)) != nil)
        #expect(model.screenCamera(forRoundHole: 10, size: CGSize(width: 402, height: 874)) == nil)
        #expect(model.yards(for: model.holes[0]) == model.yards)
    }

    /// HM-OV-01…03: the overview opens only once its image is loaded, draws the course under the hole's
    /// crop, and badges every round hole with the current one and the scored ones marked.
    @Test func courseOverview() async throws {
        let played = try round(["Mark", "Phil"], thru: 2)
        let model = model(played)
        let size = CGSize(width: 402, height: 874)
        #expect(model.overviewCamera(size: size) == nil && model.overviewBadges.isEmpty)
        model.setOverview(open: true)
        #expect(!model.isOverviewOpen && !model.isOverviewReady) // nothing to show yet
        await model.loadMap()
        await model.imagery.waitForLoads()
        #expect(model.overviewPieces()?.map(\.id) == ["overview.heic", "hole3.heic"]) // thru 2 resumes on hole 3
        #expect(model.overviewPieces()?.map(\.fadesWithZoom) == [false, true]) // the crop fades as it zooms out (#227)
        #expect(model.isOverviewReady)
        let camera = try #require(model.overviewCamera(size: size))
        #expect(abs(camera.rotation - -105 * .pi / 180) < 1e-9) // turned to fit a portrait screen (#227)
        model.setOverview(open: true)
        #expect(model.isOverviewOpen && model.isBrowsingOverview) // the Course map button: only map, Exit and GPS show
        let badges = model.overviewBadges
        #expect(badges.map(\.roundHole) == Array(1...9))
        #expect(badges.filter(\.isCurrent).map(\.roundHole) == [3])
        #expect(badges.filter(\.isScored).map(\.roundHole) == [1, 2]) // thru 2 for both players
        #expect(!model.shouldAdvance(from: 3)) // an auto-advance due under the overview doesn't move it (HM-OV-04)
        #expect(model.currentHole == 3)
        model.pickFromOverview(hole: 5)
        #expect(model.currentHole == 5 && played.currentHole == 5)
        #expect(model.hidesHoleChrome)
        model.beginLeavingOverview() // the flight back starts: controls, hole card and Out of order return (#237)
        #expect(model.isOverviewOpen && !model.isBrowsingOverview && model.isLeavingOverview && !model.hidesHoleChrome)
        #expect(!model.shouldAdvance(from: 5)) // still open until the camera lands
        model.setOverview(open: false)
        #expect(!model.isOverviewOpen && !model.isBrowsingOverview && !model.isLeavingOverview && !model.hidesHoleChrome)
        model.beginLeavingOverview() // nothing to leave
        #expect(!model.isLeavingOverview)
        // A flight through the overview (HP-OO-04) isn't browsing, so Hole play keeps its controls; the hole card and
        // Out of order hide until its way in.
        model.setOverview(open: true, browsing: false)
        #expect(model.isOverviewOpen && !model.isBrowsingOverview && model.hidesHoleChrome)
        model.beginLeavingOverview()
        #expect(!model.hidesHoleChrome)
    }

    /// HM-OV-01: an 18-hole round has 18 badges; 10–18 share 1–9's fairways, beside them.
    @Test func eighteenHoleOverview() async throws {
        let model = model(try round(["Mark"], holeCount: .eighteen))
        await model.loadMap()
        let badges = model.overviewBadges
        #expect(badges.count == 18)
        #expect(badges[9].mapPoint == badges[0].mapPoint && badges[9].slot == 1 && badges[0].slot == 0)
    }

    /// Without the hole's crop, the overview still opens on the course image alone.
    @Test func overviewWithoutTheHoleCrop() async throws {
        images.failing = ["hole1.heic"]
        let model = model(try round(["Mark"]))
        await model.loadMap()
        await model.imagery.waitForLoads()
        #expect(model.overviewPieces()?.map(\.id) == ["overview.heic"])
    }

    /// HM-TR-08: a swipe goes to a neighbour, never past either end of the round.
    @Test func neighbours() throws {
        let model = model(try round(["Mark"]))
        #expect(model.neighbour(inDirection: 1) == 2)
        #expect(model.neighbour(inDirection: -1) == nil)
        #expect(model.neighbour(inDirection: 0) == nil)
        model.show(hole: 9)
        #expect(model.neighbour(inDirection: 1) == nil)
        #expect(model.courseHole(9) == 9 && model.courseHole(10) == nil)
        let eighteen = self.model(try round(["Phil"], holeCount: .eighteen))
        eighteen.show(hole: 9)
        #expect(eighteen.neighbour(inDirection: 1) == 10 && eighteen.courseHole(10) == 1)
    }

    /// Display helpers and the change stream.
    @Test func helpersAndChanges() async throws {
        let played = try round(["Mark"])
        let model = HolePlayViewModel(roundID: played.id, rounds: Rounds(store), courses: BundleCourseProvider(),
                                      settings: .inMemory(), haptics: haptics, courseImagery: images,
                                      location: FakeLocation())
        await model.observe()
        #expect(model.cards.count == 1)
        #expect(model.avatar(model.cards[0]) == nil)
        #expect(!model.isComplete(hole: 1))
        #expect(model.showToPar)
        // Hold the dependencies: a ModelContext doesn't keep its container alive (CLAUDE.md).
        let dependencies = AppDependencies.preview(.freshInstall)
        let live = HolePlayViewModel(roundID: UUID(), dependencies: dependencies)
        live.load()
        #expect(live.isMissing)
    }
}

/// `RoundRepository.round(id:)` (HP-DT-01).
@MainActor
struct RoundByIDTests {
    @Test func findsTheRound() throws {
        let context = try makeInMemoryContext()
        let rounds = SwiftDataRoundRepository(context: context, tracker: ModelChangeTracker(context: context),
                                              clock: FixedClock(now: TestDates.teeOff))
        let round = try ModelFixtures.completedRound(players: [ModelFixtures.player("Mark", in: context)], in: context)
        #expect(try rounds.round(id: round.id)?.id == round.id)
        #expect(try rounds.round(id: UUID()) == nil)
    }
}

// MARK: - Shot lines (14-shot-lines, #106)

/// The view model's shot line: the waypoint and pin per hole, drags, VoiceOver steps, yardages and the setting.
@MainActor
struct HolePlayShotLineTests {
    private let context: ModelContext
    private let store: SwiftDataRoundRepository
    private let haptics = Haptics()
    private let images = FakeCourseImagery()
    private let screen = CGSize(width: 402, height: 874)

    init() throws {
        context = try makeInMemoryContext()
        store = SwiftDataRoundRepository(context: context, tracker: ModelChangeTracker(context: context),
                                         clock: FixedClock(now: TestDates.teeOff))
    }

    private func model(tee: Tee = .white, settings: SettingsStore = .inMemory()) throws -> HolePlayViewModel {
        let played = try ModelFixtures.round(players: [ModelFixtures.player("Mark", in: context)], tee: tee, thru: 0, in: context)
        let model = HolePlayViewModel(roundID: played.id, rounds: store, courses: BundleCourseProvider(),
                                      settings: settings, haptics: haptics, courseImagery: images,
                                      location: FakeLocation())
        model.load()
        return model
    }

    /// SL-TG-05: the waypoint and pin start for the hole shown, go back to the start when the hole changes, and
    /// stay where they were dragged when a score reloads the round.
    @Test func targetsFollowTheHole() throws {
        let model = try model()
        let start = try #require(model.shot)
        #expect(start.hole == 1)
        model.step(.waypoint(0), towardPin: true)
        model.step(.pin, towardPin: true)
        model.load() // a reload (a saved score) keeps the drag
        #expect(model.shot?.placed.isEmpty == false && model.shot?.pin != start.pin)
        model.show(hole: 2)
        #expect(model.shot?.hole == 2 && model.shot?.placed.isEmpty == true && model.shotRoute?.waypoints.first != nil)
        model.show(hole: 1)
        #expect(model.shot == start) // back at the start
    }

    /// SL-PJ-02, SL-TG-02, 04, 06, 08, 10: a drag plays the selection haptic, activates the target and moves it, held
    /// inside the playable area; a tap on the green zooms in and a touch places the pin; the yardages and announcement
    /// follow.
    @Test func dragsAndYardages() async throws {
        let model = try model()
        #expect(model.shotProjection(size: screen) == nil) // no manifest yet
        await model.loadMap()
        let projection = try #require(model.shotProjection(size: screen))
        model.show(hole: 2)
        let before = try #require(model.shotYardages)
        #expect(before.waypoints.first != nil)
        model.beginDrag(.waypoint(0))
        #expect(haptics.played.last == .selection && model.shot?.active == .waypoint(0))
        #expect(!model.isPlacingPin) // only a tap on the green zooms (SL-TG-10)
        let playable = ShotLayout.playable(screen: screen, top: 250, bottom: 700)
        model.move(.waypoint(0), to: CGPoint(x: -100, y: 400), playable: playable, projection: projection)
        let moved = try #require(model.shot?.placed[0])
        #expect(abs(projection.point(for: moved).x - playable.minX) < 0.5) // held at the edge
        let after = try #require(model.shotYardages)
        #expect(after.waypoints.first != before.waypoints.first)
        let yardage = try #require(after.waypoints.first)
        #expect(model.yardageAnnouncement == "\(Int(yardage.toTarget.rounded())) yards to target, \(Int(yardage.toPin.rounded())) to pin")
        // Placing the pin needs the green tapped first (SL-TG-10).
        let green = try #require(model.shot?.green)
        model.placePin(under: CGPoint(x: 200, y: 400), playable: playable, projection: projection)
        #expect(model.shot?.pin == green)
        model.beginPlacingPin(playable: .null, projection: projection) // no screen yet: nothing to zoom
        #expect(!model.isPlacingPin)
        // Tapped, the green zooms in to the middle of the playable area; the pin is the active marker, with the
        // selection haptic, and hasn't moved yet (SL-TG-08, 10).
        let haptic = haptics.played.count
        model.beginPlacingPin(playable: playable, projection: projection)
        #expect(model.isPlacingPin && model.greenZoom.focus == CGPoint(x: playable.midX, y: playable.midY))
        #expect(model.greenZoom.anchor == projection.point(for: green))
        #expect(haptics.played.count == haptic + 1 && haptics.played.last == .selection && model.shot?.active == .pin && model.shot?.pin == green)
        // A touch places it under the finger and a drag moves it, while the green stays still.
        let zoomedIn = projection.zoomed(model.greenZoom.settled)
        func underFinger(_ finger: CGPoint) throws -> Bool {
            let at = zoomedIn.point(for: try #require(model.shot?.pin))
            return abs(at.x - finger.x) < 0.5 && abs(at.y - finger.y) < 0.5
        }
        model.placePin(under: CGPoint(x: 150, y: 420), playable: playable, projection: projection)
        #expect(try underFinger(CGPoint(x: 150, y: 420)))
        model.placePin(under: CGPoint(x: 220, y: 500), playable: playable, projection: projection)
        #expect(try underFinger(CGPoint(x: 220, y: 500)) && model.greenZoom.anchor == projection.point(for: green))
        // Placed onto the map buttons, it's kept off them (SL-TG-04).
        let buttons = CGRect(x: 180, y: 250, width: 200, height: 56)
        model.placePin(under: CGPoint(x: 300, y: 260), playable: playable, avoiding: [buttons],
                       projection: projection)
        let kept = zoomedIn.point(for: try #require(model.shot?.pin))
        #expect(abs(kept.y - buttons.maxY) < 0.5 && abs(kept.x - 300) < 0.5)
        model.placePin(under: CGPoint(x: 220, y: 500), playable: playable, projection: projection)
        // Lifting the finger keeps it there and zooms out; its panel and announcement are TO PIN alone (SL-YD-08).
        model.endPlacingPin()
        let placed = try #require(model.shot?.pin)
        #expect(!model.isPlacingPin && placed != green && model.shotRoute?.active == .pin)
        let pin = try #require(model.shotYardages).pin
        #expect(pin != before.pin && model.yardageAnnouncement == "\(Int(pin.rounded())) yards to pin")
        model.placePin(under: CGPoint(x: 100, y: 300), playable: playable, projection: projection) // zoomed out: ignored
        #expect(model.shot?.pin == placed)
        // Cancel (the x button) puts the pin and the active marker back and zooms out; with nothing open it does nothing.
        model.beginDrag(.waypoint(0))
        model.beginPlacingPin(playable: playable, projection: projection)
        model.placePin(under: CGPoint(x: 120, y: 380), playable: playable, projection: projection)
        model.cancelPlacingPin()
        #expect(!model.isPlacingPin && model.shot?.pin == placed && model.shot?.active == .waypoint(0))
        model.cancelPlacingPin()
        #expect(model.shot?.pin == placed && model.shot?.active == .waypoint(0))
        // Opening the course map ends it (#249's review), and so does a hole change.
        model.beginPlacingPin(playable: playable, projection: projection)
        await model.imagery.waitForLoads()
        try #require(model.isOverviewReady)
        model.setOverview(open: true)
        #expect(!model.isPlacingPin && model.isOverviewOpen)
        model.setOverview(open: false)
        model.beginPlacingPin(playable: playable, projection: projection)
        model.show(hole: 3)
        #expect(!model.isPlacingPin && model.shot?.pin == model.shot?.green)
    }

    /// SL-DR-04, SL-YD-08 (#185): a par 3 has no waypoint; the pin owns the panel, measured from the tee.
    @Test func parThreesPinIsTheTarget() async throws {
        let model = try model()
        await model.loadMap()
        model.show(hole: 3)
        let yardages = try #require(model.shotYardages)
        #expect(yardages.waypoints.first == nil && yardages.pin > 100 && model.shotRoute?.active == .pin)
        #expect(model.yardageAnnouncement == "\(Int(yardages.pin.rounded())) yards to pin")
    }

    /// SL-GP-02 (#185): with Show my location on, standing in hole 1's fairway, the line starts at the player.
    @Test func theLineStartsAtThePlayer() async throws {
        let location = FakeLocation(position: nil)
        let played = try ModelFixtures.round(players: [ModelFixtures.player("Mark", in: context)], tee: .white, thru: 0, in: context)
        let model = HolePlayViewModel(roundID: played.id, rounds: store, courses: BundleCourseProvider(), settings: .inMemory(),
                                      haptics: haptics, courseImagery: images, location: location)
        model.load()
        await model.loadMap()
        let shot = try #require(model.shot)
        let fairway = Coordinate(latitude: (shot.tee.latitude + shot.line[1].latitude) / 2,
                                 longitude: (shot.tee.longitude + shot.line[1].longitude) / 2)
        location.position = fairway
        location.answerPrompt()
        model.toggleLocation()
        model.locationAuthorizationChanged()
        #expect(model.shotRoute?.startsAtPlayer == true && model.shotRoute?.start == fairway)
        let waypoint = try #require(model.shotRoute?.waypoints.first)
        #expect(model.shotYardages?.waypoints.first?.toTarget == YardageCalculator.yards(from: fairway, to: waypoint))
        // SL-GP-03 (#422): a stepped waypoint lasts for this shot; 30 yards on it's forgotten.
        model.step(.waypoint(0), towardPin: false)
        let target = try #require(model.shot?.placed[0])
        #expect(model.shotRoute?.waypoints.first == target && model.shotRoute?.active == .waypoint(0))
        model.positionChanged() // same spot: kept
        #expect(model.shot?.placed[0] == target)
        let walked = HoleLine.point(along: shot.line, at: HoleLine.progress(of: fairway, along: shot.line) + 40)
        location.position = walked
        model.positionChanged()
        #expect(model.shot?.placed.isEmpty == true && model.shotRoute?.waypoints.first != target)
        // SL-GP-06 (#422): on the green nothing is planned.
        location.position = shot.green
        model.locationAuthorizationChanged()
        #expect(model.shotRoute?.isAtGreen == true && model.shotRoute?.waypoints.first == nil)
    }

    /// SL-GP-06, SL-TG-10 (#422): reaching the green while placing the pin ends placing, leaves the pin where it was
    /// placed and zooms the map out; it can't start there, and walking back off lets it start again.
    @Test func reachingTheGreenEndsPlacingThePin() async throws {
        let location = FakeLocation(.granted)
        let played = try ModelFixtures.round(players: [ModelFixtures.player("Mark", in: context)], tee: .white, thru: 0, in: context)
        let model = HolePlayViewModel(roundID: played.id, rounds: store, courses: BundleCourseProvider(), settings: .inMemory(),
                                      haptics: haptics, courseImagery: images, location: location)
        model.load()
        await model.loadMap()
        let shot = try #require(model.shot)
        let projection = try #require(model.shotProjection(size: screen))
        let playable = ShotLayout.playable(screen: screen, top: 250, bottom: 700)
        location.position = HoleLine.point(along: shot.line, at: HoleLine.length(of: shot.line) - 60)
        model.toggleLocation()
        try #require(model.shotRoute?.startsAtPlayer == true && model.shotRoute?.isAtGreen == false)
        model.beginPlacingPin(playable: playable, projection: projection)
        model.placePin(under: CGPoint(x: 220, y: 500), playable: playable, projection: projection)
        let placed = try #require(model.shot?.pin)
        model.atGreenChanged() // still short of the green: placing goes on
        #expect(model.isPlacingPin && placed != shot.green)
        location.position = shot.green
        model.atGreenChanged()
        #expect(!model.isPlacingPin && model.shot?.pin == placed)
        model.beginPlacingPin(playable: playable, projection: projection)
        #expect(!model.isPlacingPin)
        location.position = HoleLine.point(along: shot.line, at: HoleLine.length(of: shot.line) - 60)
        model.atGreenChanged()
        model.beginPlacingPin(playable: playable, projection: projection)
        #expect(model.isPlacingPin)
    }

    /// SL-YD-03, SL-TS-03: the line starts at the round's tee and the waypoint is planned 250 yards along the hole
    /// from it (#422).
    @Test(arguments: [Tee.blue, .red]) func theRoundsTeeSetsTheYards(tee: Tee) throws {
        let model = try model(tee: tee)
        model.show(hole: 2) // the par 5, long enough from every tee for the full 250
        let shot = try #require(model.shot), route = try #require(model.shotRoute)
        let box = try #require(model.hole).source.teeBoxes[tee]
        #expect(route.start == box)
        let waypoint = try #require(route.waypoints.first)
        #expect(abs(HoleLine.progress(of: waypoint, along: shot.line) - ShotRoute.reach) < 0.5)
        // The panel measures from the tee box, before the map's images have loaded too.
        #expect(model.shotYardages?.waypoints.first?.toTarget == YardageCalculator.yards(from: box, to: waypoint))
    }

    /// SL-DR-06: the setting comes from Settings; before a load there's no shot and nothing to announce.
    @Test func settingAndEmptyState() throws {
        let off = SettingsStore.inMemory([.showShotLine: false])
        #expect(try !model(settings: off).showShotLine)
        #expect(try model().showShotLine)
        let unloaded = HolePlayViewModel(roundID: UUID(), rounds: store, courses: BundleCourseProvider(),
                                         settings: .inMemory(), haptics: haptics, courseImagery: images,
                                      location: FakeLocation())
        #expect(unloaded.shot == nil && unloaded.shotRoute == nil && unloaded.shotYardages == nil && unloaded.yardageAnnouncement == nil)
    }
}

// MARK: - The bottom card and its panel (#184)

extension HolePlayViewModelTests {
    /// HP-LB-07, HP-LB-08: a tap opens Enter score with 1–2 players and Players with 3–4; the board grows from
    /// the whole bottom card either way.
    @Test func tapsByPlayerCount() throws {
        let one = model(try round(["Mark"]))
        one.tap(card: one.cards[0].id)
        #expect(one.boardState == ScoreBoardState(layout: .one, page: .entry(one.cards[0].id)) && one.entry != nil)
        #expect(one.leaderboardLayout == .one)

        let two = model(try round(["Mark", "Phil"]))
        two.tap(card: two.cards[1].id)
        #expect(two.boardState == ScoreBoardState(layout: .two, page: .entry(two.cards[1].id)))

        let three = model(try round(["Mark", "Phil", "Tiger"]))
        three.tap(card: three.cards[2].id)
        #expect(three.board == .players && three.entry == nil)
    }

    /// HP-ES-07 (#225): either player's save closes entry; the other must be opened from the leaderboard.
    /// Auto-advance waits for both scores, and editing the first score never opens the other player.
    @Test(arguments: [0, 1], [false, true])
    func twoPlayerSavesReturnToLeaderboard(firstIndex: Int, autoAdvance: Bool) throws {
        let model = model(try round(["Mark", "Phil"]), settings: .inMemory([.autoAdvance: autoAdvance]))
        let first = model.cards[firstIndex]
        let second = model.cards[1 - firstIndex]
        let hole = model.currentHole
        model.tap(card: first.id)
        model.set(5)
        #expect(model.save() == .nextPlayer(second.id))
        #expect(model.board == .collapsed && model.scoringCard == nil && model.entry == nil)
        #expect(model.score(model.cards[firstIndex]) == 5 && model.score(model.cards[1 - firstIndex]) == nil)
        #expect(model.currentHole == hole)

        model.tap(card: first.id)
        #expect(model.entry?.value == 5)
        model.set(6)
        #expect(model.save() == .nextPlayer(second.id))
        #expect(model.board == .collapsed && model.entry == nil)
        #expect(model.score(model.cards[firstIndex]) == 6 && model.score(model.cards[1 - firstIndex]) == nil)

        model.tap(card: second.id)
        #expect(model.scoringCard?.id == second.id && model.entry != nil)
        model.set(4)
        let expected: HolePlayViewModel.SaveOutcome = autoAdvance ? .advance(from: hole, to: hole + 1) : .stay
        #expect(model.save() == expected)
        #expect(model.board == .collapsed && model.entry == nil)
        #expect(model.score(model.cards[firstIndex]) == 6 && model.score(model.cards[1 - firstIndex]) == 4)
    }

    /// HP-LB-02, 06: the one-player card's full name, and totals that read "E" until the first score.
    @Test func bottomCardValues() throws {
        let players = [ModelFixtures.player("Mark", "Tassinari", in: context)]
        let played = try ModelFixtures.round(players: players, thru: 0, in: context)
        let model = self.model(played)
        #expect(model.cards[0].fullName == "Mark Tassinari")
        #expect(model.leaderboardTotal(model.cards[0]) == .even)
        model.tap(card: model.cards[0].id)
        model.set(model.hole!.par + 1)
        _ = model.save()
        #expect(model.leaderboardTotal(model.cards[0]) == .toPar(1))
        let gross = self.model(played, settings: .inMemory([.showToPar: false]))
        #expect(gross.leaderboardTotal(gross.cards[0]) == .gross(model.hole!.par + 1))
    }
}

extension HolePlayViewModelTests {
    @Test(arguments: [Fixture.matchSingles, .matchTwoVsOne, .matchBestBall, .matchScramble, .matchScrambleThreeVsOne, .matchClosedEarly, .matchHalved, .matchBestBallClosedEarly])
    func matchCardsReadAuthoritativeScores(fixture: Fixture) throws {
        try fixture.populate(context)
        let round = try #require(try store.allRounds(offset: 0, limit: 10).first)
        let value = model(round)
        value.load()
        #expect(value.matchLeaderboard != nil && value.leaderboardLayout.isMatch)
        #expect(value.sharedTeamMatchTag == value.matchLeaderboard?.sharedTeamTag)
        for side in 0...1 { #expect(value.teamMatchTag(for: side) == value.matchLeaderboard?.teamTag(for: side)) }
        #expect(!value.boardState.usesFloatingAvatars)
        #expect(value.cards.map(\.id) == RoundSnapshot(round).scoreRows.map(\.id))
        #expect(value.cards.map(\.strokes) == RoundSnapshot(round).scoreRows.map(\.strokes))
        #expect(value.cards.allSatisfy { !$0.members.isEmpty })
        for card in value.cards {
            #expect(value.matchTag(for: card) == value.matchLeaderboard?.tag(for: card.side!))
            _ = value.matchAccessibilityValue(for: card)
        }
        if value.usesTeamCards {
            #expect(value.cards.count == 2 && !value.leaderboardLayout.hasPlayersPage)
            #expect(value.cards.map { $0.members.count } == (fixture == .matchScrambleThreeVsOne ? [3, 1] : [2, 2]))
            value.tap(card: value.cards[0].id)
            #expect(value.scoringCard?.id == value.cards[0].id)
        } else if value.cards.count > 2 {
            #expect(value.leaderboardLayout.hasPlayersPage)
            value.tap(card: value.cards[0].id)
            #expect(value.board == .players)
        }
    }
}


extension HolePlayViewModelTests {
    @Test func strokeCardsKeepTheirOriginalPresentation() throws {
        let value = model(try round(["Mark", "Phil"]))
        let card = try #require(value.cards.first)
        #expect(value.matchLeaderboard == nil && value.matchTag(for: card) == nil)
        #expect(value.matchAccessibilityValue(for: card) == "Even par, No score yet")
        #expect(value.leaderboardLayout == .two && value.boardState.usesFloatingAvatars)
    }
}


extension HolePlayViewModelTests {
    @Test func entryUsesFrozenHandicapAndSavesGross() throws {
        try Fixture.strokeNet.populate(context)
        let round = try #require(try store.inProgress().first)
        let value = model(round)
        value.show(hole: 1)
        let card = try #require(value.cards.first)
        let handicap = try #require(value.entryHandicap(for: card, gross: 7))
        #expect(handicap.netScore < 7)
        value.openScore(for: card.id)
        value.set(7)
        _ = value.save()
        #expect(round.sortedEntries[0].strokes(forHole: 1) == 7)
        try round.sortedEntries[0].player?.setHandicapIndex(40)
        #expect(value.entryHandicap(for: card, gross: 7) == handicap)
    }
}

extension HolePlayViewModelTests {
    @Test(arguments: [Fixture.matchScramble, .matchScrambleThreeVsOne])
    func scrambleSaveAndAdvanceCountSideCards(fixture: Fixture) throws {
        try fixture.populate(context)
        let round = try #require(try store.inProgress().first)
        let settings = SettingsStore.inMemory([.autoAdvance: true])
        let value = model(round, settings: settings)
        value.show(hole: 4)
        let a = value.cards[0].id, b = value.cards[1].id
        #expect(value.avatar(value.cards[0].members[0]) == nil)
        #expect(value.cards[0].hasMixedTees && !value.cards[1].hasMixedTees)
        value.openScore(for: a)
        value.set(7)
        #expect(value.save() == .nextPlayer(b) && value.board == .collapsed)
        #expect(!value.isComplete(hole: 4))
        #expect(round.sortedTeams[0].strokes[3] == 7 && round.sortedTeams[1].strokes[3] == nil)
        #expect(round.sortedEntries.allSatisfy { $0.strokes.allSatisfy { $0 == nil } })
        value.openScore(for: b)
        value.set(5)
        #expect(value.save() == .advance(from: 4, to: 5) && value.board == .collapsed)
        #expect(value.isComplete(hole: 4) && round.thru == 4 && !round.isComplete)
        let allocated = StrokeAllocation.strokes(onHoleRanked: value.hole!.handicap, handicapStrokes: value.cards[1].handicapStrokes, holes: 9)
        #expect(value.entryHandicap(for: value.cards[1], gross: 5)?.strokes == (allocated == 0 ? nil : allocated))
        value.show(hole: 6)
        #expect(value.missedHole == 5)
        value.show(hole: 5)
        value.openScore(for: a); value.set(4)
        #expect(value.save() == .nextPlayer(b))
        value.openScore(for: b); value.set(4)
        #expect(value.save() == .advance(from: 5, to: 6))
    }

    @Test func scrambleCloseOutStillRequiresEveryHoleAndEditUsesTeams() throws {
        try Fixture.matchScramble.populate(context)
        let round = try #require(try store.inProgress().first)
        for hole in 1...8 {
            try round.sortedTeams[0].setStrokes(1, forHole: hole)
            try round.sortedTeams[1].setStrokes(12, forHole: hole)
        }
        let value = model(round)
        #expect(value.matchLeaderboard?.match.isFinal == true && !round.isComplete)
        let result = value.matchTag(for: value.cards[0])
        value.show(hole: 9)
        value.openScore(for: value.cards[0].id); value.set(12)
        #expect(value.save() == .nextPlayer(value.cards[1].id))
        value.openScore(for: value.cards[1].id); value.set(1)
        #expect(value.save() == .finished && round.isComplete && value.isFinished)
        #expect(value.matchTag(for: value.cards[0]) == result)
        let originalCurrentHole = round.currentHole
        let edit = model(round, settings: .inMemory([.autoAdvance: true]), mode: .edit)
        edit.show(hole: 2)
        edit.openScore(for: edit.cards[0].id)
        #expect(edit.entry?.value == 1)
        edit.set(6)
        #expect(edit.save() == .stay && edit.currentHole == 2 && !edit.isFinished)
        #expect(round.sortedTeams[0].strokes[1] == 6 && round.currentHole == originalCurrentHole)
    }

    @Test func scrambleSaveFailureAndEmptySideRefuseStaleEntry() throws {
        try Fixture.matchScrambleThreeVsOne.populate(context)
        let round = try #require(try store.inProgress().first)
        let failing = Rounds(store)
        let value = model(round, rounds: failing)
        value.openScore(for: value.cards[0].id); value.set(8)
        failing.failsSave = true
        #expect(value.save() == .failed && value.entry?.value == 8 && value.saveError != nil)
        #expect(round.sortedTeams[0].strokes[3] == nil)
        failing.failsSave = false
        #expect(value.save() == .nextPlayer(value.cards[1].id))
        value.openScore(for: value.cards[1].id)
        round.deletedAt = TestDates.teeOff
        try ModelDeletion.apply(try #require(round.sortedEntries.last?.player), in: context, at: TestDates.teeOff)
        #expect(value.save() == .failed && value.board == .collapsed)
        round.deletedAt = nil
        let surviving = model(round, settings: .inMemory([.autoAdvance: false]))
        #expect(surviving.cards.count == 1 && surviving.usesTeamCards && surviving.matchLeaderboard == nil)
        #expect(!surviving.boardState.usesFloatingAvatars)
        surviving.show(hole: 4)
        surviving.openScore(for: surviving.cards[0].id); surviving.set(9)
        #expect(surviving.save() == .stay && round.sortedTeams[0].strokes[3] == 9)
        #expect(round.sortedTeams[1].strokes[3] == nil)
        for hole in 5...8 { try round.sortedTeams[0].setStrokes(4, forHole: hole) }
        surviving.load()
        surviving.show(hole: 9)
        surviving.openScore(for: surviving.cards[0].id); surviving.set(4)
        #expect(surviving.save() == .finished && round.isComplete && round.thru == 9)
        #expect(round.sortedTeams[1].strokes[8] == nil)
        try round.validateInvariants()
    }

    @Test(arguments: [3, 4])
    func freshScrambleHoleOneAndReadFailureUseSavedTeamCards(count: Int) throws {
        try Fixture.matchScramble.populate(context)
        let seeded = try #require(try store.inProgress().first)
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        let fresh = try Round.start(in: context, setup: RoundSetup(players: seeded.sortedEntries.prefix(count).enumerated().map { index, entry in
            .init(id: entry.player!.id, tee: entry.tee, side: index < 2 ? 0 : 1)
        }, course: course, format: .match, teamFormat: .scramble))
        let repository = Rounds(store)
        let value = model(fresh, rounds: repository, settings: .inMemory([.autoAdvance: true]))
        let a = value.cards[0].id, b = value.cards[1].id
        value.openScore(for: a); value.set(4)
        repository.failsRead = true
        #expect(value.save() == .nextPlayer(b))
        #expect(fresh.sortedTeams[0].strokes[0] == 4 && fresh.thru == 0)
        if count == 3 {
            for team in fresh.sortedTeams { try team.setStrokes(4, forHole: 2) }
        }
        value.openScore(for: b); value.set(5)
        #expect(value.save() == .advance(from: 1, to: count == 3 ? 3 : 2))
        #expect(fresh.thru == (count == 3 ? 2 : 1) && value.loadError != nil)
        repository.failsRead = false
        value.load()
        #expect(value.isComplete(hole: 1))
    }
}


extension HolePlayViewModelTests {
    /// HP-LB-MP-02/04: compact teams preserve individual ownership and open the full Players panel (#358).
    @Test func fourBallSidesKeepTheirPlayersAndOpenThePanel() throws {
        try Fixture.matchBestBall.populate(context)
        let round = try #require(try store.inProgress().first)
        let value = model(round)
        let a = value.cards(onSide: 0), b = value.cards(onSide: 1)
        #expect(a.map(\.firstName) == ["Mark", "Scottie"])
        #expect(b.map(\.firstName) == ["Phil", "Tiger"])
        #expect(a.map(\.id) == Array(round.sortedEntries.prefix(2)).map(\.id))
        #expect(b.map(\.id) == Array(round.sortedEntries.suffix(2)).map(\.id))
        #expect(value.cards(onSide: 99).isEmpty)
        #expect(value.cards.count == 4 && !value.usesTeamCards)
        for card in a + b {
            value.tap(card: card.id)
            #expect(value.board == .players)
            value.openScore(for: card.id)
            #expect(value.scoringCard?.id == card.id)
            value.closeBoard()
        }
    }
}


extension HolePlayViewModelTests {
    @Test(arguments: [(.nine, nil, 1, 0), (.nine, 0, 1, 0), (.nine, 1, 1, 1), (.nine, 1, 9, 0),
                      (.nine, 9, 9, 1), (.nine, 18, 1, 2), (.nine, -1, 9, 0), (.nine, -9, 1, 0),
                      (.eighteen, 18, 18, 1), (.eighteen, 36, 1, 2), (.eighteen, 1, 18, 0),
                      (.eighteen, 1, 1, 1)] as [(HoleCount, Int?, Int, Int)])
    func dotsUseReceivedStrokesBeforeAndAfterScoring(holeCount: HoleCount, strokes: Int?, rank: Int, expected: Int) throws {
        let player = ModelFixtures.player("Mark", in: context)
        let course = try BundleCourseProvider().course(id: "MaynardGC")
        var overrides = PlayingHandicaps.Overrides()
        if let strokes { overrides.set(.strokes(strokes), for: player.id) }
        let setup = try RoundSetup(players: [.init(id: player.id, tee: .white)], course: course,
                                   holeCount: holeCount, usesHandicaps: strokes != nil, overrides: overrides)
        let played = try Round.start(in: context, setup: setup)
        let entry = try #require(played.sortedEntries.first)
        let value = model(played)
        let hole = try #require(value.holes.first { $0.handicap == rank })
        value.show(hole: hole.number)
        let card = try #require(value.cards.first)
        #expect(value.score(card) == nil)
        #expect(value.handicapDotCount(for: card) == expected)
        try entry.player?.setHandicapIndex(40)
        #expect(value.handicapDotCount(for: card) == expected)
        try entry.setStrokes(12, forHole: hole.number)
        value.load()
        #expect(value.handicapDotCount(for: try #require(value.cards.first)) == expected)
        // A not-yet-loaded board has no current allocation to draw.
        let unloaded = HolePlayViewModel(roundID: played.id, rounds: store, courses: BundleCourseProvider(),
                                         settings: .inMemory(), haptics: haptics, courseImagery: images, location: FakeLocation())
        #expect(unloaded.handicapDotCount(for: card) == 0)
    }
}


extension HolePlayViewModelTests {
    @Test func scrambleDotsUseTheTeamCard() throws {
        try Fixture.matchScramble.populate(context)
        let played = try #require(try store.inProgress().first)
        played.sortedTeams[0].handicapStrokes = 18
        played.sortedTeams[1].handicapStrokes = 0
        for entry in played.sortedEntries { entry.handicapStrokes = 0 }
        let value = model(played)
        value.show(hole: 9)
        #expect(value.usesTeamCards && value.cards.count == 2)
        #expect(value.handicapDotCount(for: value.cards[0]) == 2)
        #expect(value.handicapDotCount(for: value.cards[1]) == 0)
    }
}


extension ScoreEntryModelTests {
    @Test(arguments: [(4, nil, 1, 5), (4, nil, 2, 6), (4, nil, -1, 3),
                      (3, nil, -5, 1), (5, nil, 10, 12), (4, 3, 2, 3)] as [(Int, Int?, Int, Int)])
    func expectedGrossDefault(par: Int, saved: Int?, strokes: Int, expected: Int) {
        #expect(ScoreEntryModel(par: par, saved: saved, expectedStrokes: strokes).value == expected)
    }
}

extension HolePlayViewModelTests {
    /// HP-ES-04 / #397: full-course strokes suggest gross scores even when net scoring is off or zeroed.
    @Test(arguments: [(HoleCount.nine, 9, false), (.eighteen, 18, false), (.nine, 9, true)])
    func expectedEntryUsesFrozenCourseHandicap(count: HoleCount, handicap: Int, enabled: Bool) throws {
        let played = try round(["Mark"], holeCount: count)
        let entry = try #require(played.sortedEntries.first)
        played.usesHandicaps = enabled
        entry.courseHandicap = handicap
        entry.handicapStrokes = enabled ? 0 : nil
        try context.save()
        let value = model(played)
        for hole in 1...count.rawValue {
            value.show(hole: hole)
            value.openScore(for: value.cards[0].id)
            #expect(value.entry?.value == value.hole!.par + 1)
            value.closeBoard()
        }
        try entry.player?.setHandicapIndex(40)
        try context.save()
        value.load()
        value.show(hole: 1)
        value.openScore(for: value.cards[0].id)
        #expect(value.entry?.value == value.hole!.par + 1) // never recalculated from the later player index
        try entry.setStrokes(3, forHole: 1)
        try context.save()
        value.load()
        value.openScore(for: value.cards[0].id)
        #expect(value.entry?.value == 3) // editing keeps the saved gross score
    }
}
