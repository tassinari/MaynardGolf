//
//  NewRoundTests.swift
//  MaynardGolfTests
//

import Foundation
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import MaynardGolf

/// Content whose height changes on its own, as the Handicap details' does (#452).
@Observable private final class DrawerContent { var height: CGFloat = 200 }
private struct DrawerContentView: View {
    let content: DrawerContent
    var body: some View { Color.clear.frame(height: content.height) }
}

/// A store with repositories on it, for New round's view model.
@MainActor
private struct Store {
    let context: ModelContext
    let players: SwiftDataPlayerRepository
    let rounds: SwiftDataRoundRepository

    init() throws {
        context = try makeInMemoryContext()
        let tracker = ModelChangeTracker(context: context)
        let clock = FixedClock(now: TestDates.teeOff)
        players = SwiftDataPlayerRepository(context: context, tracker: tracker, clock: clock)
        rounds = SwiftDataRoundRepository(context: context, tracker: tracker, clock: clock)
    }

    func add(_ names: [String]) -> [Player] {
        names.map { ModelFixtures.player($0, in: context) }
    }
}

private struct NoHandicaps: HandicapDataSource {
    func handicapSnapshots() async throws -> (players: [PlayerSnapshot], rounds: [RoundSnapshot]) { ([], []) }
    func outsideScoreSnapshots() async throws -> [OutsideScoreSnapshot] { [] }
}

/// Weather that never answers in time.
private struct SlowWeather: WeatherProviding {
    func currentWeather(at coordinate: Coordinate) async throws -> WeatherSnapshot {
        try await Task.sleep(for: .seconds(30))
        return ModelFixtures.weather(.sunny)
    }
}

/// Weather that answers when `gate` finishes.
private struct GatedWeather: WeatherProviding {
    let gate: AsyncStream<Void>
    func currentWeather(at coordinate: Coordinate) async throws -> WeatherSnapshot {
        for await _ in gate {}
        return ModelFixtures.weather(.sunny)
    }
}

/// Weather that ignores cancellation and answers after `seconds` (#156's review: the timeout mustn't
/// wait for it).
private struct StubbornWeather: WeatherProviding {
    let seconds: Double
    func currentWeather(at coordinate: Coordinate) async throws -> WeatherSnapshot {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { await Task.yield() }
        return ModelFixtures.weather(.sunny)
    }
}

/// Weather that runs `meanwhile` on the main actor while it's being fetched, then answers.
private struct MeddlingWeather: WeatherProviding {
    let meanwhile: @MainActor @Sendable () -> Void
    func currentWeather(at coordinate: Coordinate) async throws -> WeatherSnapshot {
        await meanwhile()
        return ModelFixtures.weather(.cloudy)
    }
}

/// A course provider that fails, or serves a course with only some tees.
private struct Courses: CourseProvider {
    var tees: [Tee]?
    func course(id: String) throws -> Course {
        let full = try BundleCourseProvider().course(id: id)
        guard let tees else { throw CourseError.missingFile(id) }
        return Course(id: full.id, name: full.name, coordinate: full.coordinate, tees: full.tees.filter { tees.contains($0.id) },
                      holes: full.holes, localRules: full.localRules)
    }
}

/// Rounds whose create fails (NR-CTA-05), and whose change stream yields once.
@MainActor
private final class Rounds: RoundRepository {
    struct Failure: Error {}
    private let base: RoundRepository
    var failsCreate = false
    var failsAllRounds = false
    var failsWeather = false
    private(set) var weatherAttempts = 0
    init(_ base: RoundRepository) { self.base = base }
    func inProgress() throws -> [Round] { try base.inProgress() }
    func recentCompleted(limit: Int?) throws -> [Round] { try base.recentCompleted(limit: limit) }
    func rounds(for player: Player) throws -> [Round] { try base.rounds(for: player) }
    func round(id: UUID) throws -> Round? { try base.round(id: id) }
    func allRounds(offset: Int, limit: Int) throws -> [Round] {
        if failsAllRounds { throw Failure() }
        return try base.allRounds(offset: offset, limit: limit)
    }
    func create(setup: RoundSetup, weather: WeatherSnapshot?) throws -> Round {
        if failsCreate { throw Failure() }
        return try base.create(setup: setup, weather: weather)
    }
    func saveScore(_ strokes: Int, hole: Int, for entry: RoundEntry) throws { try base.saveScore(strokes, hole: hole, for: entry) }
    func saveScore(_ strokes: Int, hole: Int, for team: RoundTeam) throws { try base.saveScore(strokes, hole: hole, for: team) }
    func addWeather(_ weather: WeatherSnapshot, toRound id: UUID) throws {
        weatherAttempts += 1
        if failsWeather { throw Failure() }
        try base.addWeather(weather, toRound: id)
    }
    func setCurrentHole(_ hole: Int, for round: Round) throws { try base.setCurrentHole(hole, for: round) }
    func deletedRounds(offset: Int, limit: Int) throws -> [Round] { try base.deletedRounds(offset: offset, limit: limit) }
    func permanentlyDelete(id: UUID) throws { try base.permanentlyDelete(id: id) }
    func restore(id: UUID) throws { try base.restore(id: id) }
    func emptyTrash() throws { try base.emptyTrash() }
    func delete(_ round: Round) throws { try base.delete(round) }
    func changes() -> AsyncStream<ModelChanges> { base.changes() }
}

/// Players whose change stream yields one change and ends.
@MainActor
private final class OneChangePlayers: PlayerRepository {
    private let base: PlayerRepository
    private(set) var reads = 0
    var fails = false
    var duplicates = false
    struct Failure: Error {}
    init(_ base: PlayerRepository) { self.base = base }
    func allPlayers() throws -> [Player] { try base.allPlayers() }
    func player(id: UUID) throws -> Player? { try allPlayers().first { $0.id == id } }
    func recentPlayers(limit: Int?) throws -> [Player] {
        reads += 1
        if fails { throw Failure() }
        let result = try base.recentPlayers(limit: limit)
        return duplicates ? result + result : result
    }
    func search(_ text: String) throws -> [Player] { try base.search(text) }
    func create(firstName: String, lastName: String, color: PlayerColor, photoData: Data?, startingIndex: Double?) throws -> Player {
        try base.create(firstName: firstName, lastName: lastName, color: color, photoData: photoData, startingIndex: startingIndex)
    }
    func update(_ player: Player, _ change: (Player) throws -> Void) throws { try base.update(player, change) }
    func delete(_ player: Player) throws { try base.delete(player) }
    func setMarquee(_ id: UUID?) throws { try base.setMarquee(id) }
    func normalizeMarquee() throws { try base.normalizeMarquee() }
    func changes() -> AsyncStream<ModelChanges> {
        AsyncStream { $0.yield(ModelChanges()); $0.finish() }
    }
}

/// 04-new-round: defaults, tees, the players list and its limit, and Tee off (#38, #39, #40, #41, #85).
@MainActor
struct NewRoundViewModelTests {
    private func model(_ store: Store, players: PlayerRepository? = nil, rounds: RoundRepository? = nil,
                       courses: CourseProvider = BundleCourseProvider(), settings: SettingsStore = .inMemory(),
                       weather: WeatherProviding = MockWeatherService(behavior: .success(ModelFixtures.weather(.sunny))),
                       timeout: Duration = .seconds(4)) -> NewRoundViewModel {
        NewRoundViewModel(players: players ?? store.players, rounds: rounds ?? store.rounds, courses: courses, settings: settings,
                          weather: weather, handicaps: HandicapManager(source: NoHandicaps(), calculator: nil,
                                                                       clock: FixedClock(now: TestDates.teeOff)),
                          weatherTimeout: timeout)
    }

    /// NR-HOL-02, NR-TEE-05, NR-PLY-04: a first-time user gets 9 holes, the default tee, nobody selected.
    @Test func firstTimeDefaults() throws {
        let home = model(try Store())
        home.load()
        #expect(home.holeCount == .nine)
        #expect(home.tee == .white)
        #expect(home.selection.isEmpty && home.players.isEmpty)
        #expect(!home.canTeeOff)
        #expect(home.teeOffTitle == "Tee off · 9 holes · Stroke")
    }

    /// NR-HOL-02, NR-TEE-05: the last hole count and the Settings tee.
    @Test func defaultsComeFromSettings() throws {
        let newRound = model(try Store(), settings: .inMemory([.lastHoleCount: 18, .defaultTee: "blue"]))
        newRound.load()
        #expect(newRound.holeCount == .eighteen)
        #expect(newRound.tee == .blue)
        #expect(newRound.teeOffTitle == "Tee off · 18 holes · Stroke")
    }

    /// NR-TEE-05: a default tee the course doesn't have falls back to its first tee.
    @Test func aMissingDefaultTeeFallsBack() throws {
        let newRound = model(try Store(), courses: Courses(tees: [.red, .yellow]), settings: .inMemory([.defaultTee: "blue"]))
        newRound.load()
        #expect(newRound.tees.map(\.id) == [.yellow, .red])
        #expect(newRound.tee == .yellow)
    }

    /// NR-TEE-02, 03, 06, NR-HOL-05: one card per tee with the round's yards and rating / slope.
    @Test func teeCardsFollowTheHoleCount() throws {
        let newRound = model(try Store())
        newRound.load()
        #expect(newRound.tees.map(\.id) == [.blue, .white, .yellow, .red])
        let blue = try #require(newRound.tees.first)
        #expect(blue.name == "Blue")
        #expect(blue.yards == "3,013 yds")
        #expect(blue.ratingAndSlope == "Rating / slope 34.1 / 123")
        newRound.holeCount = .eighteen
        #expect(newRound.tees.first?.yards == "6,026 yds")
        #expect(newRound.tees.first?.ratingAndSlope == "Rating / slope 68.2 / 123")
        newRound.tee = .red
        #expect(newRound.teeOffTitle == "Tee off · 18 holes · Stroke")
    }

    /// NR-PLY-04, 05: the last round's players are selected in card order; the list is most recently
    /// played first, then A–Z.
    @Test func onlyTheMarqueeIsSelected() throws {
        let store = try Store()
        let p = store.add(["Zed", "Mark", "Phil", "anne", "Ben"])
        let ann = ModelFixtures.player("anne", "Abbott", in: store.context) // same first name: by full name
        try ModelFixtures.completedRound(players: [p[0]], startedAt: TestDates.minutes(-600), in: store.context)
        try ModelFixtures.completedRound(players: [p[2], p[1]], in: store.context)
        p[1].isMarquee = true
        let newRound = model(store)
        newRound.load()
        #expect(newRound.selection == [p[1].id])
        #expect(Set(newRound.players.prefix(3).map(\.firstName)) == ["Mark", "Phil", "Zed"])
        #expect(newRound.players.suffix(3).map(\.id) == [p[3].id, ann.id, p[4].id]) // "anne" before "anne Abbott"
        #expect(newRound.canTeeOff)
    }

    /// NR-PLY-03: four at most; the rest can't be toggled until one is cleared.
    @Test func noMoreThanFour() throws {
        let store = try Store()
        let p = store.add(["A", "B", "C", "D", "E"])
        let newRound = model(store)
        newRound.load()
        p.forEach { newRound.toggle($0.id) }
        #expect(newRound.selection == p.prefix(4).map(\.id))
        #expect(newRound.isFull)
        #expect(!newRound.canToggle(p[4].id) && newRound.canToggle(p[0].id))
        newRound.toggle(p[1].id)
        #expect(!newRound.isFull && newRound.canToggle(p[4].id))
        newRound.toggle(p[4].id)
        #expect(newRound.selection == [p[0].id, p[4].id, p[2].id, p[3].id])
        newRound.toggle(UUID()) // not a listed player: ignored
        #expect(newRound.selection.count == 4)
    }

    /// Creation returns an exact ID; unrelated changes and cancellation never auto-fill a slot (AP-PP-04).
    @Test func onlyTheCreatedPlayerFillsTheRequestedDestination() throws {
        let store = try Store()
        let m = model(store)
        m.load()
        let unrelated = store.add(["Unrelated"])[0]
        m.load()
        #expect(m.selection.isEmpty)
        let form = PlayerFormViewModel(mode: .create, players: store.players, rounds: store.rounds)
        form.firstName = "Rory"
        #expect(form.savedPlayerID == nil)
        #expect(form.submit())
        let id = try #require(form.savedPlayerID)
        m.load()
        #expect(m.selection.isEmpty)
        #expect(m.select(id, for: .slot(3)))
        #expect(m.slots.positions[3]?.id == id && !m.isSelected(unrelated.id))
        #expect(!m.select(id, for: .slot(0)))
    }

    /// A player deleted while New round is open drops out of the selection.
    @Test func aDeletedPlayerDropsOut() throws {
        let store = try Store()
        let p = store.add(["A", "B"])
        let newRound = model(store)
        newRound.load()
        p.forEach { newRound.toggle($0.id) }
        try store.players.delete(p[0])
        newRound.load()
        #expect(newRound.selection == [p[1].id])
    }

    /// NR-CTA-03, NR-HOL-02, 07: Tee off saves the round with the players in selection order, the hole
    /// count, the tee and the weather, and remembers the hole count.
    @Test func teeOffCreatesTheRound() async throws {
        let store = try Store()
        let p = store.add(["Mark", "Phil"])
        let settings = SettingsStore.inMemory()
        let newRound = model(store, settings: settings)
        newRound.load()
        newRound.toggle(p[1].id)
        newRound.toggle(p[0].id)
        newRound.holeCount = .eighteen
        newRound.selection.forEach { newRound.setTee(.blue, for: $0) }
        let id = try #require(newRound.teeOff())
        let round = try #require(try store.rounds.inProgress().first)
        #expect(round.id == id)
        #expect(round.holeCount == .eighteen && round.sharedTee == .blue)
        #expect(round.sortedEntries.compactMap { $0.player?.firstName } == ["Phil", "Mark"])
        #expect(settings.lastHoleCount == .eighteen)
        await newRound.weatherTask?.value
        #expect(round.weather?.condition == .sunny)
    }

    /// NR-CTA-05: a second tap while the screen closes doesn't start another round.
    @Test func aSecondTapStartsNothing() throws {
        let store = try Store()
        let p = store.add(["Mark"])
        let newRound = model(store)
        newRound.load()
        newRound.toggle(p[0].id)
        #expect(newRound.teeOff() != nil)
        #expect(newRound.isTeeingOff && !newRound.canTeeOff)
        #expect(newRound.teeOff() == nil)
        #expect(try store.rounds.inProgress().count == 1)
    }

    @Test(arguments: [TeamFormat.bestBall, .scramble])
    func matchSetupKeepsOwnTeesAndRemembersChoices(team: TeamFormat) async throws {
        let store = try Store()
        let p = store.add(["A", "B", "C"])
        p[2].isMarquee = true
        let settings = SettingsStore.inMemory([.lastFormat: "match", .lastTeamFormat: team.rawValue])
        let m = model(store, settings: settings)
        m.load()
        #expect(m.format == .match && m.teamFormat == team && !m.canTeeOff)
        #expect(m.select(p[0].id, for: .side(0)))
        #expect(m.select(p[1].id, for: .side(1)))
        m.setTee(.blue, for: p[0].id)
        m.setTee(.red, for: p[1].id)
        m.setTee(.yellow, for: UUID())
        m.setTee(.white, for: p[2].id)
        #expect(m.showsTeamFormat && m.teeOffTitle == "Tee off · 9 holes · Match")
        let id = try #require(m.teeOff())
        let round = try #require(try store.rounds.round(id: id))
        #expect(round.format == .match && round.teamFormat == team && round.referenceSide == 0)
        #expect(round.sortedEntries.map(\.tee) == [.white, .blue, .red])
        #expect(round.sortedTeams.count == (team == .scramble ? 2 : 0))
        #expect(settings.lastFormat == .match && settings.lastTeamFormat == team)
    }

    @Test func slotActionsPreserveOwnTee() throws {
        let store = try Store()
        let p = store.add(["A", "B", "C"])
        let m = model(store)
        m.load()
        #expect(m.select(p[0].id, for: .slot(2)))
        #expect(!m.select(UUID(), for: .slot(0)))
        m.toggle(p[1].id)
        m.toggle(p[2].id)
        m.setTee(.red, for: p[0].id)
        m.format = .match
        #expect(m.move(p[2].id, to: 0, side: 1))
        m.remove(p[1].id)
        #expect(m.slots.players.first { $0.id == p[0].id }?.tee == .red)
        #expect(m.selection.count == 2)
    }

    /// NR-CTA-04: the round is saved and playable before the weather answers, and gets it afterwards, even once
    /// New round has closed.
    @Test func theWeatherFollowsTheRound() async throws {
        let store = try Store()
        let p = store.add(["Mark"])
        let gate = AsyncStream<Void>.makeStream()
        var newRound: NewRoundViewModel? = model(store, weather: GatedWeather(gate: gate.stream))
        newRound?.load()
        newRound?.toggle(p[0].id)
        let id = try #require(newRound?.teeOff())
        let round = try #require(try store.rounds.round(id: id))
        #expect(round.weather == nil)
        try store.rounds.saveScore(4, hole: 1, for: round.sortedEntries[0])
        let task = newRound?.weatherTask
        weak let closed = newRound
        newRound = nil
        #expect(closed == nil) // the fetch doesn't keep the closed screen's model alive
        gate.continuation.finish()
        await task?.value
        #expect(round.weather == ModelFixtures.weather(.sunny))
        #expect(round.sortedEntries[0].strokes[0] == 4)
    }

    /// NR-CTA-04: failing or slow weather leaves the round without any.
    @Test(arguments: [false, true])
    func noWeatherNoProblem(slow: Bool) async throws {
        let store = try Store()
        let p = store.add(["Mark"])
        let weather: WeatherProviding = slow ? SlowWeather() : MockWeatherService(behavior: .failure)
        let newRound = model(store, weather: weather, timeout: .milliseconds(50))
        newRound.load()
        newRound.toggle(p[0].id)
        let id = try #require(newRound.teeOff())
        await newRound.weatherTask?.value
        let round = try #require(try store.rounds.round(id: id))
        #expect(round.weather == nil && newRound.saveError == nil)
    }

    /// NR-CTA-04: an answer after the timeout is dropped, even from a fetch that ignores cancellation.
    @Test func weatherAfterTheTimeoutIsDropped() async throws {
        let store = try Store()
        let p = store.add(["Mark"])
        let newRound = model(store, weather: StubbornWeather(seconds: 1), timeout: .milliseconds(50))
        newRound.load()
        newRound.toggle(p[0].id)
        let id = try #require(newRound.teeOff())
        await newRound.weatherTask?.value
        try await Task.sleep(for: .milliseconds(1200))
        let round = try #require(try store.rounds.round(id: id))
        #expect(round.weather == nil)
    }

    /// NR-CTA-04: weather that can't be saved is logged; the round stays and no alert shows.
    @Test func weatherThatCantBeSaved() async throws {
        let store = try Store()
        let p = store.add(["Mark"])
        let rounds = Rounds(store.rounds)
        rounds.failsWeather = true
        let newRound = model(store, rounds: rounds)
        newRound.load()
        newRound.toggle(p[0].id)
        let id = try #require(newRound.teeOff())
        await newRound.weatherTask?.value
        #expect(rounds.weatherAttempts == 1 && newRound.saveError == nil)
        let round = try #require(try store.rounds.round(id: id))
        #expect(round.weather == nil)
    }

    /// The round is what Tee off said, even if the selection changes while the weather is on its way.
    @Test func teeOffUsesWhatWasTapped() async throws {
        let store = try Store()
        let p = store.add(["Mark", "Phil"])
        var newRound: NewRoundViewModel!
        newRound = model(store, weather: MeddlingWeather {
            newRound.toggle(p[0].id)
            newRound.toggle(p[1].id)
            newRound.holeCount = .eighteen
            newRound.tee = .red
        })
        newRound.load()
        newRound.toggle(p[0].id)
        newRound.toggle(p[1].id)
        let id = try #require(newRound.teeOff())
        await newRound.weatherTask?.value
        let round = try #require(try store.rounds.inProgress().first { $0.id == id })
        #expect(round.weather?.condition == .cloudy) // the changes were tried
        #expect(round.holeCount == .nine && round.sharedTee == .white)
        #expect(round.sortedEntries.compactMap { $0.player?.firstName } == ["Mark", "Phil"])
    }

    /// The only picked player deleted before Tee off: no empty round is saved.
    @Test func noRoundWithoutPlayers() async throws {
        let store = try Store()
        let p = store.add(["Mark"])
        let newRound = model(store)
        newRound.load()
        newRound.toggle(p[0].id)
        try store.players.delete(p[0])
        #expect(newRound.teeOff() == nil)
        #expect(try store.rounds.inProgress().isEmpty)
    }

    @Test func aFailedFirstLoadRetries() throws {
        let store = try Store()
        let p = store.add(["Mark"])
        p[0].isMarquee = true
        let newRound = model(store, courses: Courses(tees: nil))
        newRound.load()
        #expect(newRound.loadError != nil && newRound.players.isEmpty)
        let healthy = model(store)
        healthy.load()
        #expect(healthy.selection == [p[0].id])
    }

    /// NR-CTA-05: a failed save shows the alert and stays.
    @Test func aFailedSaveShowsTheAlert() async throws {
        let store = try Store()
        let p = store.add(["Mark"])
        let rounds = Rounds(store.rounds)
        rounds.failsCreate = true
        let newRound = model(store, rounds: rounds)
        newRound.load()
        newRound.toggle(p[0].id)
        #expect(newRound.teeOff() == nil)
        #expect(newRound.saveError == "The round couldn't be started. Try again.")
        #expect(try store.rounds.inProgress().isEmpty)
        #expect(newRound.weatherTask == nil) // no round, no WeatherKit call
        rounds.failsCreate = false
        #expect(newRound.teeOff() != nil) // Try again works
    }

    /// A selected player deleted before Tee off: nothing is saved and the alert shows.
    @Test func aPlayerDeletedBeforeTeeOff() async throws {
        let store = try Store()
        let p = store.add(["Mark", "Phil"])
        let newRound = model(store)
        newRound.load()
        p.forEach { newRound.toggle($0.id) }
        try store.players.delete(p[1])
        #expect(newRound.teeOff() == nil)
        #expect(newRound.saveError != nil)
    }

    /// The course can't be read: an error instead of the lists, and no Tee off.
    @Test func aMissingCourse() async throws {
        let store = try Store()
        _ = store.add(["Mark"])
        let newRound = model(store, courses: Courses(tees: nil))
        newRound.load()
        #expect(newRound.loadError == "The players couldn't be loaded.")
        #expect(newRound.tees.isEmpty && !newRound.canTeeOff)
        #expect(newRound.teeOffTitle == "Tee off · 9 holes · Stroke")
        #expect(newRound.teeOff() == nil)
    }

    /// NR-PLY-02: the caption reads the manager's index; no photo, no image.
    @Test func rowValues() throws {
        let store = try Store()
        let mark = store.add(["Mark"])[0]
        let newRound = model(store)
        newRound.load()
        #expect(newRound.handicapCaption(for: mark.id) == "HCP —")
        #expect(newRound.avatar(for: try #require(newRound.players.first)) == nil)
    }

    /// The list follows the store's change stream.
    @Test func changesReload() async throws {
        let store = try Store()
        let players = OneChangePlayers(store.players)
        let newRound = model(store, players: players)
        _ = store.add(["Mark"])
        await newRound.observe()
        #expect(players.reads == 2)
        #expect(newRound.players.count == 1)
        let live = NewRoundViewModel(dependencies: AppDependencies.preview(.freshInstall))
        live.load()
        #expect(live.players.isEmpty)
    }
}

/// AP-PP: live repository boundary and pure search, preserving New round order.
@MainActor
struct PickPlayerViewModelTests {
    private func manager() -> HandicapManager {
        HandicapManager(source: NoHandicaps(), calculator: nil, clock: FixedClock(now: TestDates.teeOff))
    }

    @Test(arguments: ["", "  ", "emilie", "DUPONT", "Émilie Dupont", "missing"])
    func searchMatchesNamesAndPreservesOrder(query: String) throws {
        let store = try Store()
        let a = ModelFixtures.player("Émilie", "Dupont", in: store.context)
        let b = ModelFixtures.player("Zed", "Other", in: store.context)
        let snapshots = [a, b].map(PlayerSnapshot.init)
        let rows = PickPlayerViewModel.filter(snapshots, query: query)
        #expect(rows.map(\.id) == (query == "missing" ? [] : query.trimmingCharacters(in: .whitespaces).isEmpty ? [a.id, b.id] : [a.id]))
    }

    @Test func loadObserveFailureAndRetry() async throws {
        let store = try Store()
        let p = store.add(["Zed", "Ben", "Anne"])
        try ModelFixtures.completedRound(players: [p[0]], in: store.context)
        let repository = OneChangePlayers(store.players)
        repository.duplicates = true
        let m = PickPlayerViewModel(players: repository, handicaps: manager())
        #expect(m.hasNoPlayers)
        await m.observe()
        #expect(repository.reads == 2)
        #expect(m.rows.map(\.firstName) == ["Zed", "Anne", "Ben"])
        let before = m.all
        repository.fails = true
        m.load()
        #expect(m.loadError == "The players couldn't be loaded." && m.all == before && !m.hasNoPlayers)
        repository.fails = false
        m.load()
        #expect(m.loadError == nil && m.all == before)
        let row = try #require(m.rows.first)
        #expect(m.avatar(row) == nil && m.caption(row) == "HCP —")
        m.query = "not found"
        #expect(m.rows.isEmpty && !m.hasNoPlayers)
    }
}

/// Fixed/mutable manager inputs for round-local handicap tests (NR-HC-06/08).
private actor SetupHandicapSource: HandicapDataSource {
    var players: [PlayerSnapshot]
    init(_ players: [PlayerSnapshot]) { self.players = players }
    func set(_ players: [PlayerSnapshot]) { self.players = players }
    func handicapSnapshots() async throws -> (players: [PlayerSnapshot], rounds: [RoundSnapshot]) { (players, []) }
    func outsideScoreSnapshots() async throws -> [OutsideScoreSnapshot] { [] }
}

@MainActor
private final class SetupHaptics: HapticsProviding {
    var events: [HapticEvent] = []
    func play(_ event: HapticEvent) { events.append(event) }
}

/// One fresh store and manager per setup (TS-UT-04, NR-HC).
@MainActor
private struct HandicapSetupFixture {
    let store: Store
    let players: [Player]
    let source: SetupHandicapSource
    let manager: HandicapManager
    let model: NewRoundViewModel

    init(count: Int = 4, format: RoundFormat = .stroke, team: TeamFormat = .bestBall,
         enabled: Bool = true, order: [Int] = [0, 1, 2, 3]) async throws {
        let store = try Store()
        let players = store.add(["Mark", "Scottie", "Phil", "Tiger"])
        for (player, index) in zip(players, [8.4, 6.1, 1.2, 10.3]) { try player.setHandicapIndex(index) }
        let source = SetupHandicapSource(players.map(PlayerSnapshot.init))
        let manager = HandicapManager(source: source, calculator: nil, clock: FixedClock(now: TestDates.teeOff))
        await manager.refresh()
        let model = NewRoundViewModel(players: store.players, rounds: store.rounds, courses: BundleCourseProvider(),
                                     settings: .inMemory([.defaultTee: "blue"]), weather: MockWeatherService(behavior: .failure), handicaps: manager)
        model.load()
        order.prefix(count).forEach { model.toggle(players[$0].id) }
        model.holeCount = .eighteen
        model.format = format
        model.teamFormat = team
        model.usesHandicaps = enabled
        self.store = store
        self.players = players
        self.source = source
        self.manager = manager
        self.model = model
    }
}

/// The screen arranges shared calculator outputs and freezes exactly those inputs at tee off (#329).
@MainActor
struct NewRoundHandicapTests {
    @Test(arguments: [RoundFormat.stroke, .match])
    func individualRowsAndSavedSnapshot(format: RoundFormat) async throws {
        let f = try await HandicapSetupFixture(format: format)
        let section = try #require(f.model.handicapSection)
        #expect(section.mode == (format == .stroke ? .stroke : .match))
        #expect(section.showsAllowance && section.showsPlayers && section.sides.isEmpty && section.noIndexCaption == nil)
        #expect(section.rows.map(\.strokes) == [6, 4, 0, 8])
        #expect(section.rows.map(\.zeroed) == (format == .stroke ? [nil, nil, nil, nil] : [6, 4, 0, 8]))
        let id = try #require(f.model.teeOff())
        let round = try #require(try f.store.rounds.round(id: id))
        #expect(round.usesHandicaps && round.allowancePercent == 85)
        #expect(round.sortedEntries.map(\.handicapStrokes) == section.rows.map(\.handicapStrokes))
        #expect(round.sortedEntries.map(\.courseHandicap) == [7, 5, 0, 9])
        try f.players[0].setHandicapIndex(30)
        await f.source.set(f.players.map(PlayerSnapshot.init))
        await f.manager.refresh()
        #expect(f.model.handicapSection?.rows[0].strokes != section.rows[0].strokes)
        #expect(round.sortedEntries[0].handicapStrokes == section.rows[0].handicapStrokes)
    }

    @Test(arguments: [2, 3, 4])
    func scrambleRowsAndSideRules(count: Int) async throws {
        let f = try await HandicapSetupFixture(count: count, format: .match, team: .scramble, order: [2, 1, 0, 3])
        let section = try #require(f.model.handicapSection)
        #expect(section.mode == (count == 2 ? .match : .scramble))
        if count > 2 {
            #expect(!section.showsAllowance && section.sides.count == 2)
            #expect(section.sides[0].shareCaption == "Team handicap = 35% low + 15% high")
            #expect(section.sides[1].shareCaption == (count == 3 ? "Full handicap" : "Team handicap = 35% low + 15% high"))
            #expect(section.sides.map(\.team.strokes) == (count == 3 ? [1, 7] : [1, 3]))
            #expect(section.sides.map(\.team.zeroed) == (count == 3 ? [0, 6] : [0, 2]))
            f.model.allowance = 0
            #expect(f.model.handicapSection == section) // the remembered allowance never scales scramble shares
        } else { #expect(section.showsAllowance && section.sides.isEmpty) }
        let id = try #require(f.model.teeOff())
        let round = try #require(try f.store.rounds.round(id: id))
        #expect(round.sortedTeams.map(\.handicapStrokes) == section.sides.map(\.team.handicapStrokes))
    }

    @Test func threePlayerSideAndLiveInputs() async throws {
        let f = try await HandicapSetupFixture(format: .match, team: .scramble)
        #expect(f.model.move(f.players[3].id, to: 2, side: 0))
        #expect(f.model.handicapSection?.sides[0].shareCaption == "Team handicap = 20% low + 15% middle + 10% high")
        #expect(f.model.handicapSection?.sides[0].rows.map(\.id) == [f.players[0].id, f.players[1].id, f.players[3].id])
        let original = f.model.handicapSection
        f.model.holeCount = .nine
        f.model.setTee(.red, for: f.players[3].id)
        #expect(f.model.handicapSection != original)
        #expect(f.model.setOverride(.strokes(10), for: f.players[0].id))
        #expect(f.model.handicapSection?.sides[0].team.strokes == f.model.handicapSection?.sides[0].rows.reduce(0) { $0 + $1.strokes })
        f.model.remove(f.players[0].id)
        #expect(f.model.overrides[f.players[0].id] == nil)
    }

    /// The details keep the "on" layout while the switch is off, so the row opening and closing never resizes
    /// them; tee off still follows the switch (NR-HC-01, #452).
    @Test func detailsKeepTheOnLayoutWhileOff() async throws {
        let f = try await HandicapSetupFixture(format: .match)
        let on = try #require(f.model.handicapSection)
        #expect(f.model.handicapDetails == on)
        f.model.usesHandicaps = false
        #expect(f.model.handicapSection?.mode == .off)
        #expect(f.model.handicapDetails == on)
        let id = try #require(f.model.teeOff())
        let round = try #require(try f.store.rounds.round(id: id))
        #expect(!round.usesHandicaps && round.sortedEntries.allSatisfy { $0.handicapStrokes == nil })
    }

    /// The switch row stays; the details row under it takes no height while off and sizes itself while on (#452).
    @Test(arguments: [false, true])
    func detailsRowFollowsTheSwitch(startsOn: Bool) async throws {
        let f = try await HandicapSetupFixture(enabled: startsOn)
        let table = NewRoundPlayerTable(model: f.model, scrollSafeAreaInsets: .init(), isReordering: .constant(false),
                                        isDragging: .constant(false), pick: { _ in },
                                        header: NewRoundSetupHeader(model: f.model, isReordering: .constant(false)),
                                        footer: NewRoundSetupFooter(model: f.model, override: {}))
        let coordinator = NewRoundPlayerTableCoordinator(parent: table)
        let view = UITableView()
        let section = coordinator.content.sections.count
        let details = IndexPath(row: 1, section: section)
        #expect(coordinator.tableView(view, numberOfRowsInSection: section) == 2)
        for on in [startsOn, !startsOn, startsOn, !startsOn] {
            f.model.usesHandicaps = on
            coordinator.refreshIfIdle(view)
            #expect(coordinator.showsHandicapDetails == on)
            #expect(coordinator.tableView(view, heightForRowAt: details) == (on ? UITableView.automaticDimension : 0))
            #expect(coordinator.tableView(view, heightForRowAt: IndexPath(row: 0, section: section)) == UITableView.automaticDimension)
            #expect(coordinator.tableView(view, numberOfRowsInSection: section) == 2)
        }
    }

    /// The details stay at full height, pinned to the top, at every height the row animates through, and a change made
    /// while the row is closed counts when it opens: players picked first used to open it too short (#452).
    @Test func detailsStayPinnedAndMeasureTheirLatestContent() async throws {
        let content = DrawerContent()
        let cell = NewRoundHandicapDetailsCell(style: .default, reuseIdentifier: nil)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        defer { window.isHidden = true }
        window.addSubview(cell)
        cell.show(DrawerContentView(content: content), in: nil)
        let hosted = try #require(cell.drawer.subviews.first)
        func rowHeight() -> CGFloat {
            cell.systemLayoutSizeFitting(CGSize(width: 300, height: 0), withHorizontalFittingPriority: .required,
                                         verticalFittingPriority: .fittingSizeLevel).height
        }
        for full: CGFloat in [200, 320, 120] {
            cell.drawer.isHidden = true
            cell.frame = CGRect(x: 0, y: 0, width: 300, height: 0)
            cell.layoutIfNeeded()
            content.height = full
            // SwiftUI takes in the change on a later pass, long before anyone can reach the switch.
            for _ in 0..<100 where rowHeight() != full { try await Task.sleep(for: .milliseconds(20)) }
            #expect(rowHeight() == full)
            cell.drawer.isHidden = false
            for height in [0, full / 2, full] {
                cell.frame = CGRect(x: 0, y: 0, width: 300, height: height)
                cell.setNeedsLayout()
                cell.layoutIfNeeded()
                #expect(hosted.frame.minY == 0)
                #expect(hosted.frame.height == full)
                #expect(cell.drawer.frame.height == height && cell.drawer.clipsToBounds)
            }
        }
        cell.show(DrawerContentView(content: content), in: nil)
        #expect(cell.drawer.subviews.count == 1, "an update reuses the hosted view")
    }

    /// With nobody picked the section keeps its switch and allowance but shows no empty table or Override (#354 review).
    @Test func noPlayersShowsNoTables() async throws {
        let f = try await HandicapSetupFixture(count: 1)
        f.model.remove(f.players[0].id)
        let section = try #require(f.model.handicapSection)
        #expect(section.mode == .stroke && section.showsAllowance && !section.showsPlayers && section.noIndexCaption == nil)
    }

    @Test func noIndexOverridesResetAndOffSnapshot() async throws {
        let f = try await HandicapSetupFixture(count: 2, format: .match)
        try f.players[0].setHandicapIndex(nil)
        await f.source.set(f.players.map(PlayerSnapshot.init))
        await f.manager.refresh()
        #expect(f.model.handicapSection?.rows[0].strokes == 0)
        #expect(f.model.handicapSection?.noIndexCaption == "Players without an index get no strokes. Use Override to set them.")
        #expect(f.model.setOverride(.strokes(5), for: f.players[0].id))
        #expect(f.model.handicapSection?.rows[0].strokes == 5)
        #expect(f.model.handicapSection?.noIndexCaption == nil) // they get strokes now (#354 review)
        #expect(f.model.setOverride(.index(8.4), for: f.players[0].id))
        #expect(f.model.indexText(for: f.players[0].id) == "8.4" && f.model.handicapCaption(for: f.players[0].id) == "HCP 8.4")
        #expect(f.model.handicapSection?.noIndexCaption == nil)
        #expect(!f.model.setOverride(.strokes(55), for: f.players[0].id))
        #expect(!f.model.setOverride(.strokes(5), for: UUID()))
        f.model.usesHandicaps = false
        #expect(f.model.handicapSection?.mode == .off && f.model.handicapSection?.rows.isEmpty == true)
        #expect(f.model.handicapSection?.showsAllowance == false && f.model.indexText(for: f.players[0].id) == "—")
        f.model.usesHandicaps = true // off and on again keeps the pending override (NR-HC-01)
        #expect(f.model.overrides[f.players[0].id] == .index(8.4))
        f.model.usesHandicaps = false
        let id = try #require(f.model.teeOff())
        let round = try #require(try f.store.rounds.round(id: id))
        #expect(!round.usesHandicaps && round.sortedEntries.allSatisfy { $0.handicapStrokes == nil && !$0.indexOverridden && !$0.strokesOverridden })
        #expect(round.sortedEntries[0].handicapIndexUsed == nil && f.players[0].handicapIndex == nil)
    }

    @Test func allowanceDetentAndRememberedChoices() async throws {
        let store = try Store()
        let p = store.add(["Mark"])[0]
        let haptics = SetupHaptics()
        let settings = SettingsStore.inMemory([.lastUsesHandicaps: true, .lastAllowance: 80])
        let manager = HandicapManager(source: NoHandicaps(), calculator: nil, clock: FixedClock(now: TestDates.teeOff))
        let m = NewRoundViewModel(players: store.players, rounds: store.rounds, courses: BundleCourseProvider(), settings: settings,
                                 weather: MockWeatherService(behavior: .failure), handicaps: manager, haptics: haptics)
        m.load()
        m.toggle(p.id)
        #expect(m.usesHandicaps && m.allowance == 80 && m.allowanceText == "80%")
        m.allowance = 84
        #expect(m.allowance == 85 && haptics.events == [.selection])
        m.allowance = 88
        #expect(m.allowance == 85 && haptics.events.count == 1)
        m.allowance = 80
        #expect(m.allowance == 80)
        m.allowance = .nan
        #expect(m.allowance == 80)
        m.allowance = 200
        #expect(m.allowance == 100)
        m.allowance = -1
        #expect(m.allowance == 0)
        m.allowance = 90
        #expect(m.teeOff() != nil)
        #expect(settings.lastUsesHandicaps && settings.lastAllowance == 90)
        let next = NewRoundViewModel(players: store.players, rounds: store.rounds, courses: BundleCourseProvider(), settings: settings,
                                    weather: MockWeatherService(behavior: .failure), handicaps: manager)
        #expect(next.usesHandicaps && next.allowance == 90)
        let unloaded = NewRoundViewModel(players: store.players, rounds: store.rounds, courses: Courses(tees: nil), settings: settings,
                                        weather: MockWeatherService(behavior: .failure), handicaps: manager)
        unloaded.load()
        #expect(unloaded.handicapSection == nil)
    }
}

extension NewRoundHandicapTests {
    @Test(arguments: [(RoundFormat.stroke, TeamFormat.bestBall), (.match, .bestBall), (.match, .scramble)])
    func activeOverridesMatchSavedRows(format: RoundFormat, team: TeamFormat) async throws {
        let f = try await HandicapSetupFixture(format: format, team: team)
        #expect(f.model.setOverride(.strokes(10), for: f.players[0].id))
        #expect(f.model.setOverride(.index(8.4), for: f.players[1].id))
        let section = try #require(f.model.handicapSection)
        let id = try #require(f.model.teeOff())
        let round = try #require(try f.store.rounds.round(id: id))
        #expect(round.sortedEntries[0].strokesOverridden && round.sortedEntries[1].indexOverridden)
        #expect(round.sortedEntries[1].handicapIndexUsed == 8.4 && f.players[1].handicapIndex == 6.1)
        #expect(round.sortedEntries.map(\.handicapStrokes) == section.rows.map(\.handicapStrokes))
        #expect(round.sortedTeams.map(\.handicapStrokes) == section.sides.map(\.team.handicapStrokes))
    }

    /// NR-HC-09, NR-OV-02: removing a player drops only their override; Reset clears the rest.
    @Test func removalAndResetClearOverrides() async throws {
        let f = try await HandicapSetupFixture(format: .stroke, team: .bestBall)
        #expect(f.model.setOverride(.strokes(10), for: f.players[0].id))
        #expect(f.model.setOverride(.index(8.4), for: f.players[1].id))
        f.model.toggle(f.players[0].id)
        #expect(f.model.overrides[f.players[0].id] == nil)
        #expect(f.model.overrides[f.players[1].id] == .index(8.4))
        f.model.resetOverrides()
        #expect(f.model.overrides[f.players[1].id] == nil)
    }

    @Test func saveFreezesChoicesAndBlocksOverrideEditsDuringWeather() async throws {
        let store = try Store()
        let player = store.add(["Mark"])[0]
        let settings = SettingsStore.inMemory()
        let manager = HandicapManager(source: NoHandicaps(), calculator: nil, clock: FixedClock(now: TestDates.teeOff))
        var m: NewRoundViewModel!
        m = NewRoundViewModel(players: store.players, rounds: store.rounds, courses: BundleCourseProvider(), settings: settings,
                              weather: MeddlingWeather {
                                  m.usesHandicaps = false
                                  m.allowance = 0
                                  m.resetOverrides()
                                  #expect(!m.setOverride(.strokes(1), for: player.id))
                              }, handicaps: manager)
        m.load()
        m.toggle(player.id)
        m.usesHandicaps = true
        m.allowance = 90
        #expect(m.setOverride(.strokes(5), for: player.id))
        let id = try #require(m.teeOff())
        await m.weatherTask?.value
        let round = try #require(try store.rounds.round(id: id))
        #expect(round.weather?.condition == .cloudy) // the edits were tried
        #expect(round.usesHandicaps && round.allowancePercent == 90 && round.sortedEntries[0].handicapStrokes == 5)
        #expect(settings.lastUsesHandicaps && settings.lastAllowance == 90)
        #expect(m.overrides[player.id] == .strokes(5))
    }

    @Test func failedSaveDoesNotRememberHandicapChanges() async throws {
        let store = try Store()
        let player = store.add(["Mark"])[0]
        let rounds = Rounds(store.rounds)
        rounds.failsCreate = true
        let settings = SettingsStore.inMemory()
        let m = NewRoundViewModel(players: store.players, rounds: rounds, courses: BundleCourseProvider(), settings: settings,
                                  weather: MockWeatherService(behavior: .failure),
                                  handicaps: HandicapManager(source: NoHandicaps(), calculator: nil, clock: FixedClock(now: TestDates.teeOff)))
        m.load()
        m.toggle(player.id)
        m.usesHandicaps = true
        m.allowance = 90
        #expect(m.teeOff() == nil)
        #expect(!settings.lastUsesHandicaps && settings.lastAllowance == 85)
    }
}

/// The Override strokes sheet edits New round's round-local overrides directly (NR-OV, #331).
@MainActor
struct OverrideStrokesTests {
    @Test func rowsFollowCardOrderWithTheTableStrokes() async throws {
        let f = try await HandicapSetupFixture(format: .match)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        #expect(sheet.rows.map(\.id) == f.players.map(\.id))
        #expect(sheet.rows.map(\.firstName) == ["Mark", "Scottie", "Phil", "Tiger"])
        #expect(f.model.firstName(for: f.players[1].id) == "Scottie" && f.model.firstName(for: UUID()) == "")
        #expect(sheet.rows.map(\.strokes) == f.model.handicapSection?.rows.map(\.strokes))
        #expect(sheet.rows[0].handicapCaption == "HCP 8.4")
        #expect(sheet.rows.allSatisfy { $0.indexError == nil && $0.canIncrement && $0.canDecrement })
        #expect(sheet.mode == .strokes && sheet.modeToggleTitle == "Change by Index")
    }

    @Test func scrambleRowsShowEachPlayersShare() async throws {
        let f = try await HandicapSetupFixture(format: .match, team: .scramble)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        #expect(sheet.rows.map(\.strokes) == f.model.handicapSection?.rows.map(\.strokes))
        sheet.increment(f.players[0].id)
        let side = try #require(f.model.handicapSection?.sides.first)
        #expect(side.team.strokes == side.rows.reduce(0) { $0 + $1.strokes })
    }

    @Test func stepsOverrideStrokesAndNeverTheStoredIndex() async throws {
        let f = try await HandicapSetupFixture(format: .match)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let id = f.players[0].id
        let calculated = sheet.rows[0].strokes
        sheet.increment(id)
        #expect(f.model.overrides[id] == .strokes(calculated + 1))
        #expect(f.model.handicapSection?.rows[0].strokes == calculated + 1)
        sheet.decrement(id)
        sheet.decrement(id)
        #expect(f.model.overrides[id] == .strokes(calculated - 1))
        #expect(f.players[0].handicapIndex == 8.4)
        // A new sheet over the same setup (closed and reopened) still shows the override.
        #expect(OverrideStrokesViewModel(setup: f.model).rows[0].strokes == calculated - 1)
    }

    @Test(arguments: [(54, 1, false, true), (-10, -1, true, false)])
    func stepsStopAtTheBounds(start: Int, delta: Int, canIncrement: Bool, canDecrement: Bool) async throws {
        let f = try await HandicapSetupFixture(count: 1)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let id = f.players[0].id
        #expect(f.model.setOverride(.strokes(start), for: id))
        delta > 0 ? sheet.increment(id) : sheet.decrement(id)
        #expect(f.model.overrides[id] == .strokes(start))
        #expect(sheet.rows[0].canIncrement == canIncrement && sheet.rows[0].canDecrement == canDecrement)
    }

    @Test func aMissingPlayerOrCourseDoesNothing() async throws {
        let f = try await HandicapSetupFixture(count: 1)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        sheet.increment(UUID())
        #expect(sheet.rows.count == 1 && f.model.overrides[f.players[0].id] == nil)
        // Before the course is read there's no calculation, so no rows and nothing to step.
        let unloaded = NewRoundViewModel(players: f.store.players, rounds: f.store.rounds, courses: BundleCourseProvider(),
                                         settings: .inMemory(), weather: MockWeatherService(behavior: .failure), handicaps: f.manager)
        let empty = OverrideStrokesViewModel(setup: unloaded)
        empty.increment(f.players[0].id)
        #expect(empty.rows.isEmpty && unloaded.overrides[f.players[0].id] == nil)
    }

    @Test func indexModeTypesAnIndexThroughPlayingHandicaps() async throws {
        let f = try await HandicapSetupFixture(count: 2, format: .match)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let id = f.players[0].id
        #expect(f.model.setOverride(.strokes(20), for: id))
        sheet.toggleMode()
        #expect(sheet.mode == .index && sheet.modeToggleTitle == "Change by strokes")
        #expect(sheet[indexTextFor: id] == "8.4")
        #expect(f.model.overrides[id] == .strokes(20)) // switching modes changes nothing
        sheet[indexTextFor: id] = "8.4"
        #expect(f.model.overrides[id] == .strokes(20)) // an unchanged field isn't an edit
        sheet[indexTextFor: id] = "20,5"
        #expect(f.model.overrides[id] == .index(20.5)) // the Index override replaces the Strokes one
        let typed = PlayingHandicaps(players: [.init(id: id, handicap: f.model.handicap(for: id),
                                                     tee: try #require(BundleCourseProvider().course(id: AppDependencies.courseID).tee(.blue)))],
                                     course: try BundleCourseProvider().course(id: AppDependencies.courseID), holeCount: .eighteen,
                                     overrides: f.model.overrides)
        #expect(sheet.rows[0].strokes == typed.players[0].strokes)
        #expect(sheet.rows[0].handicapCaption == "HCP 20.5")
        #expect(f.players[0].handicapIndex == 8.4)
    }

    @Test(arguments: ["60", "1.25", "abc", "+11"])
    func anInvalidIndexKeepsTheLastValidOverride(text: String) async throws {
        let f = try await HandicapSetupFixture(count: 1)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let id = f.players[0].id
        sheet.toggleMode()
        sheet.setIndexText("12.0", for: id)
        sheet.endEditing(id)
        sheet.setIndexText(text, for: id)
        #expect(f.model.overrides[id] == .index(12))
        #expect(sheet[indexTextFor: id] == text)
        #expect(sheet.rows[0].indexError == "Enter a number from +10.0 to 54.0")
    }

    /// The field applies per keystroke, so clearing it and typing "60" passes "" and "6" first (#353 review).
    @Test func aValidPrefixOfAnInvalidEntryNeverSticks() async throws {
        let f = try await HandicapSetupFixture(count: 1)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let id = f.players[0].id
        #expect(f.model.setOverride(.index(12), for: id))
        sheet.toggleMode()
        for text in ["", "6"] { sheet.setIndexText(text, for: id) }
        #expect(f.model.overrides[id] == .index(6)) // live while it's valid
        sheet.setIndexText("60", for: id)
        #expect(f.model.overrides[id] == .index(12)) // back to before the edit, not 6.0
        #expect(sheet.rows[0].indexError != nil && sheet[indexTextFor: id] == "60")
        // Fixing the entry applies again; ended there, the next edit starts from it.
        sheet.setIndexText("6", for: id)
        sheet.endEditing(id)
        sheet.setIndexText("66", for: id)
        #expect(f.model.overrides[id] == .index(6))
    }

    @Test func anInvalidEntryWithNoOverrideBeforeLeavesNone() async throws {
        let f = try await HandicapSetupFixture(count: 1)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let id = f.players[0].id
        sheet.toggleMode()
        for text in ["8.", "8.4", "8.45"] { sheet.setIndexText(text, for: id) }
        #expect(f.model.overrides[id] == nil)
        // Reset and mode switches end every edit too.
        sheet.setIndexText("7", for: id)
        sheet.reset()
        #expect(f.model.setOverride(.index(5), for: id))
        sheet.setIndexText("99", for: id)
        #expect(f.model.overrides[id] == .index(5))
    }

    @Test func blankClearsTheOverrideAndPlusTogglesTheSign() async throws {
        let f = try await HandicapSetupFixture(count: 1)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let id = f.players[0].id
        sheet.toggleMode()
        sheet.togglePlus(for: id)
        #expect(sheet[indexTextFor: id] == "+8.4" && f.model.overrides[id] == .index(-8.4))
        sheet.togglePlus(for: id)
        #expect(sheet[indexTextFor: id] == "8.4" && f.model.overrides[id] == .index(8.4))
        sheet.setIndexText(" ", for: id)
        #expect(f.model.overrides[id] == nil && sheet.rows[0].indexError == nil)
    }

    @Test func aPlayerWithoutAnIndexStartsBlank() async throws {
        let f = try await HandicapSetupFixture(count: 1)
        try f.players[0].setHandicapIndex(nil)
        await f.source.set(f.players.map(PlayerSnapshot.init))
        await f.manager.refresh()
        let sheet = OverrideStrokesViewModel(setup: f.model)
        sheet.toggleMode()
        #expect(sheet[indexTextFor: f.players[0].id] == "" && sheet.rows[0].handicapCaption == "HCP —")
        #expect(sheet.rows[0].strokes == 0 && sheet.rows[0].indexError == nil)
    }

    @Test func resetRestoresTheCalculation() async throws {
        let f = try await HandicapSetupFixture(count: 2, format: .match)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let calculated = sheet.rows.map(\.strokes)
        sheet.increment(f.players[0].id)
        sheet.toggleMode()
        sheet.setIndexText("99", for: f.players[1].id)
        sheet.setIndexText("30", for: f.players[1].id)
        sheet.reset()
        #expect(f.model.overrides[f.players[0].id] == nil && f.model.overrides[f.players[1].id] == nil)
        #expect(sheet.rows.map(\.strokes) == calculated)
        #expect(sheet[indexTextFor: f.players[1].id] == "6.1")
    }

    @Test func steppingAfterTypingDropsTheTypedText() async throws {
        let f = try await HandicapSetupFixture(count: 1)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        let id = f.players[0].id
        sheet.toggleMode()
        sheet.setIndexText("20.0", for: id)
        sheet.toggleMode()
        sheet.increment(id)
        sheet.toggleMode()
        #expect(sheet[indexTextFor: id] == "8.4") // the Strokes override replaced the index one
    }

    @Test func savedRoundFlagsStrokesOverridden() async throws {
        let f = try await HandicapSetupFixture(count: 2, format: .match)
        let sheet = OverrideStrokesViewModel(setup: f.model)
        sheet.increment(f.players[0].id)
        let expected = f.model.handicapSection?.rows.map(\.handicapStrokes)
        let id = try #require(f.model.teeOff())
        let round = try #require(try f.store.rounds.round(id: id))
        #expect(round.sortedEntries.map(\.strokesOverridden) == [true, false])
        #expect(round.sortedEntries.map(\.handicapStrokes) == expected)
        #expect(f.players[0].handicapIndex == 8.4)
    }
}
