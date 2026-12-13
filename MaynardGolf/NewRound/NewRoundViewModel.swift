//
//  NewRoundViewModel.swift
//  MaynardGolf
//

import Foundation
import MaynardUI
import Observation
import OSLog
import Synchronization
import UIKit

/// New round setup (NR-FMT/PLY/TM/TEE): four ordered slots, per-player tees and frozen Tee off inputs.
/// Nothing is saved before Tee off, so Cancel just closes (NR-NAV-01).
@MainActor
@Observable
final class NewRoundViewModel {
    /// One tee card (NR-TEE-03, 06): its name, the yards for the round's holes and the rating / slope.
    struct TeeOption: Identifiable, Equatable, Sendable {
        let id: Tee
        let name: String
        /// "3,013 yds", always yards (NR-TEE-03).
        let yards: String
        /// "Rating / slope 34.1 / 123": half the 18-hole rating for 9 holes (NR-TEE-06).
        let ratingAndSlope: String
    }

    /// One row of the players list (NR-PLY-02).
    struct PlayerOption: Identifiable, Equatable, Sendable {
        let id: UUID
        let firstName: String
        let color: PlayerColor
        let photoData: Data?
    }

    /// The most players in a round (NR-PLY-03).
    static let maximumPlayers = 4

    /// 9 or 18 (NR-HOL-01, 02).
    var holeCount: HoleCount
    /// Default for newly filled slots; existing players always retain their independent tees (NR-TEE-04).
    var tee: Tee
    private(set) var slots: PlayerSlots
    var format: RoundFormat {
        get { slots.format }
        set { slots.setFormat(newValue) }
    }
    /// Round-local handicap choices, remembered only after successful Tee off (NR-HC-01/07).
    var usesHandicaps: Bool
    private(set) var allowancePercent: Int
    private(set) var overrides = PlayingHandicaps.Overrides()
    var teamFormat: TeamFormat
    var showsTeamFormat: Bool { slots.showsTeamFormat }
    private(set) var marqueePlayerID: UUID?
    var selection: [UUID] { slots.players.map(\.id) }
    /// Every player in NR-PLY-05's order.
    private(set) var players: [PlayerOption] = []
    /// The course's tees, or empty when the course can't be read.
    private(set) var courseTees: [TeeInfo] = []
    /// True from the tap on Tee off, and false again only if the save fails (NR-CTA-05). It stays true after a save
    /// so a second tap while the screen closes can't start another round.
    private(set) var isTeeingOff = false
    /// A read failure, shown in place of the lists.
    private(set) var loadError: String?
    /// A save failure, shown as an alert; the screen stays open (NR-CTA-05).
    var saveError: String?

    @ObservationIgnored private let playerRepository: PlayerRepository
    @ObservationIgnored private let rounds: RoundRepository
    @ObservationIgnored private let courses: CourseProvider
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let weather: WeatherProviding
    @ObservationIgnored private let handicaps: HandicapManager
    @ObservationIgnored private let haptics: HapticsProviding?
    @ObservationIgnored private let courseID: String
    /// How long the weather may take to arrive after Tee off; later, it's no longer the weather at tee off (NR-CTA-04).
    @ObservationIgnored private let weatherTimeout: Duration
    /// The weather on its way to the round just saved. It holds no reference to this model, so it finishes after the
    /// screen has closed; tests wait for it.
    @ObservationIgnored private(set) var weatherTask: Task<Void, Never>?
    @ObservationIgnored private var course: Course?
    @ObservationIgnored private let log = Logger(subsystem: "MaynardGolf", category: "NewRound")
    @ObservationIgnored private let avatars = AvatarCache()

    init(players: PlayerRepository, rounds: RoundRepository, courses: CourseProvider, settings: SettingsStore,
         weather: WeatherProviding, handicaps: HandicapManager, courseID: String = AppDependencies.courseID,
         weatherTimeout: Duration = .seconds(30), haptics: HapticsProviding? = nil) {
        self.playerRepository = players
        self.rounds = rounds
        self.courses = courses
        self.settings = settings
        self.weather = weather
        self.handicaps = handicaps
        self.haptics = haptics
        self.courseID = courseID
        self.weatherTimeout = weatherTimeout
        holeCount = settings.lastHoleCount
        tee = settings.defaultTee
        slots = PlayerSlots(format: settings.lastFormat)
        teamFormat = settings.lastTeamFormat
        usesHandicaps = settings.lastUsesHandicaps
        allowancePercent = settings.lastAllowance
    }

    /// The app's repositories and services.
    convenience init(dependencies: AppDependencies) {
        self.init(players: dependencies.players, rounds: dependencies.rounds, courses: dependencies.courses,
                  settings: dependencies.settings, weather: dependencies.weather, handicaps: dependencies.handicaps, haptics: dependencies.haptics)
    }

    // MARK: Display values

    /// One card per tee on the course, for the chosen hole count (NR-TEE-02, NR-HOL-05).
    var tees: [TeeOption] {
        guard let course else { return [] }
        return courseTees.map { info in
            let yards = RoundHoleBuilder.yards(course: course, holeCount: holeCount, tee: info.id)
            let rating = info.rating(for: holeCount).formatted(.number.precision(.fractionLength(1)))
            return TeeOption(id: info.id, name: info.localizedName,
                             yards: String(localized: "\(yards.formatted(.number.grouping(.automatic))) yds",
                                           comment: "Tee card: total yardage for the round, e.g. '3,013 yds'."),
                             ratingAndSlope: String(localized: "Rating / slope \(rating) / \(info.slope)",
                                                    comment: "Tee card: course rating and slope, e.g. 'Rating / slope 34.1 / 123'."))
        }
    }

    /// Holes and format, with no ambiguous round-wide tee (NR-CTA-01).
    var teeOffTitle: String {
        let name = format == .stroke ? String(localized: "Stroke") : String(localized: "Match")
        return String(localized: "Tee off · \(holeCount.rawValue) holes · \(name)", comment: "New round button: holes and format.")
    }

    /// Tee off needs a player and the course (NR-CTA-02).
    var canTeeOff: Bool { slots.canStart && course != nil && !isTeeingOff }

    /// Four players are picked; the other rows dim and ignore taps (NR-PLY-03).
    var isFull: Bool { selection.count >= Self.maximumPlayers }

    func isSelected(_ id: UUID) -> Bool { selection.contains(id) }

    /// A row can be tapped unless four others are already picked (NR-PLY-03).
    func canToggle(_ id: UUID) -> Bool { isSelected(id) || !isFull }

    /// A player's photo for the row's avatar, decoded once (`AvatarCache`).
    func avatar(for player: PlayerOption) -> UIImage? { avatars.image(for: player.id, photo: player.photoData) }

    /// A selected player's first name for the Handicap tables; blank if they've just been deleted (NR-HC-02).
    func firstName(for id: UUID) -> String { players.first { $0.id == id }?.firstName ?? "" }

    /// The handicap from the manager, the only source (HC-MG-01).
    func handicap(for id: UUID) -> PlayerHandicap { handicaps.handicap(for: id) }

    /// "HCP 8.4", or "HCP —" without an index (NR-PLY-02).
    func handicapCaption(for id: UUID) -> String {
        String(localized: "HCP \(indexText(for: id))", comment: "New round player row: the handicap index, e.g. 'HCP 8.4'.")
    }

    /// Index overrides affect every setup caption, without changing manager provenance (NR-HC-06).
    func indexText(for id: UUID) -> String {
        if usesHandicaps, case .index(let value) = overrides[id] { return DisplayFormatting.handicapIndex(value) }
        return handicap(for: id).displayText()
    }

    /// Slider binding: integer percentages and an inclusive ±3 point detent at 85 (NR-HC-03).
    var allowance: Double {
        get { Double(allowancePercent) }
        set {
            guard !isTeeingOff, newValue.isFinite else { return }
            let rounded = Int(min(100, max(0, newValue)).rounded())
            let value = abs(rounded - 85) <= 3 ? 85 : rounded
            if value == 85 && allowancePercent != 85 { haptics?.play(.selection) }
            allowancePercent = value
        }
    }

    /// "85%", trailing the Handicap allowance label (NR-HC-03).
    var allowanceText: String {
        String(localized: "\(allowancePercent)%", comment: "New round: the handicap allowance, e.g. '85%'.")
    }

    /// Live values use the same own-tee inputs, settings and overrides as RoundSetup (NR-HC-02/08).
    var handicapSection: NewRoundHandicapSection? { handicapSection(enabled: usesHandicaps) }

    /// What the Handicap details show, worked out as if the switch were on, whatever it is now (NR-HC-01, #452).
    /// The details stay laid out while they're closed, so the table can measure them before they open and keep them
    /// on screen while they close; a switch that just turned on or off never changes their height mid-animation.
    /// Display only: tee off and every saved value read `handicapSection`, which follows `usesHandicaps`.
    var handicapDetails: NewRoundHandicapSection? { handicapSection(enabled: true) }

    private func handicapSection(enabled: Bool) -> NewRoundHandicapSection? {
        guard let course else { return nil }
        var inputs: [PlayingHandicaps.Player] = []
        for card in slots.players {
            guard let tee = course.tee(card.tee) else { return nil }
            inputs.append(.init(id: card.id, handicap: handicaps.handicap(for: card.id), tee: tee,
                                side: card.side == 1 ? .b : .a))
        }
        let values = PlayingHandicaps(players: inputs, course: course, holeCount: holeCount,
                                     format: format == .stroke ? .stroke : .match,
                                     teamFormat: showsTeamFormat && teamFormat == .scramble ? .scramble : .bestBall,
                                     allowance: allowancePercent, handicapsEnabled: enabled, overrides: overrides)
        return NewRoundHandicapSection(enabled: enabled, format: format, calculation: values)
    }

    /// Replaces either override kind for a selected player; invalid input leaves the last valid value (NR-OV).
    @discardableResult
    func setOverride(_ value: PlayingHandicaps.Override?, for id: UUID) -> Bool {
        guard !isTeeingOff, isSelected(id) else { return false }
        return overrides.set(value, for: id)
    }

    func resetOverrides() { guard !isTeeingOff else { return }; overrides.reset() }

    // MARK: Actions

    /// Selects or clears a player; a fifth is refused (NR-PLY-03).
    func toggle(_ id: UUID) {
        if isSelected(id) { remove(id) }
        else if let destination = slots.nextDestination { select(id, for: destination) }
    }

    /// Fills only the picker destination that was requested (NR-PLY-06).
    @discardableResult
    func select(_ id: UUID, for destination: PlayerSlots.Destination) -> Bool {
        guard !isTeeingOff, players.contains(where: { $0.id == id }) else { return false }
        return slots.add(id, tee: tee, to: destination)
    }

    func remove(_ id: UUID) {
        guard !isTeeingOff else { return }
        slots.remove(id)
        overrides.retainPlayers(Set(selection))
    }
    func setTee(_ tee: Tee, for id: UUID) {
        guard !isTeeingOff, courseTees.contains(where: { $0.id == tee }) else { return }
        slots.setTee(tee, for: id)
    }
    @discardableResult
    func move(_ id: UUID, to index: Int, side: Int? = nil) -> Bool {
        guard !isTeeingOff else { return false }
        return slots.move(id, to: index, side: side)
    }


    /// Reads atomically, prefilling only the marquee on the first successful load (NR-PLY-04).
    func load() {
        do {
            let course = try courses.course(id: courseID)
            let models = try playerRepository.recentPlayers(limit: nil)
            var seen = Set<UUID>() // ids aren't unique-constrained (DM-PL-01): keep the first record
            let unique = models.filter { seen.insert($0.id).inserted }
            let isFirstLoad = self.course == nil
            // Every read happens before any state changes, so a failed read leaves the screen as it was
            // and the first successful load still prefills the marquee (NR-PLY-04).
            self.course = course
            courseTees = course.tees
            if course.tee(tee) == nil, let first = course.tees.first { tee = first.id } // NR-TEE-05's fallback
            players = Self.ordered(unique).map {
                PlayerOption(id: $0.id, firstName: $0.firstName, color: $0.color, photoData: $0.photoData)
            }
            let ids = Set(players.map(\.id))
            for id in selection where !ids.contains(id) { slots.remove(id) } // a deleted player drops out
            if isFirstLoad {
                marqueePlayerID = MarqueeSelection.selectedID(in: unique.map(PlayerSnapshot.init))
                slots = PlayerSlots(format: format, marqueeID: marqueePlayerID, tee: tee)
            }
            overrides.retainPlayers(Set(selection))
            loadError = nil
        } catch {
            log.error("New round couldn't read its data: \(String(describing: error), privacy: .public)")
            loadError = String(localized: "The players couldn't be loaded.", comment: "New round: shown when the players or course can't be read.")
        }
    }

    /// Loads, then again on every store change while the screen is open.
    func observe() async {
        load()
        for await _ in playerRepository.changes() { load() }
    }

    /// Saves the round at once and remembers the hole count (NR-CTA-03, NR-HOL-02); its weather follows by itself, so
    /// Tee off never waits for the network (NR-CTA-04). Returns the round's id for Hole play, or nil with `saveError` set.
    func teeOff() -> UUID? {
        guard canTeeOff, let course else { return nil }
        let picked = slots.players, holes = holeCount, chosenFormat = format
        let chosenUsesHandicaps = usesHandicaps, chosenAllowance = allowancePercent
        let chosenOverrides = usesHandicaps ? overrides : .init()
        let rememberedTeamFormat = teamFormat
        let chosenTeamFormat = showsTeamFormat ? rememberedTeamFormat : nil, marquee = marqueePlayerID
        let inputs = picked.map { card in
            RoundSetup.Player(id: card.id, tee: card.tee, side: card.side, handicap: handicaps.handicap(for: card.id))
        }
        isTeeingOff = true
        do {
            let all = try playerRepository.allPlayers()
            let chosen = picked.compactMap { card in all.first { $0.id == card.id } }
            guard !chosen.isEmpty, chosen.count == picked.count else { throw MissingPlayer() }
            let setup = try RoundSetup(players: inputs, course: course, holeCount: holes, format: chosenFormat, teamFormat: chosenTeamFormat,
               usesHandicaps: chosenUsesHandicaps, allowancePercent: chosenAllowance, overrides: chosenOverrides, marqueePlayerID: marquee)
            let round = try rounds.create(setup: setup, weather: nil)
            settings.lastHoleCount = holes
            settings.lastFormat = chosenFormat
            settings.lastTeamFormat = rememberedTeamFormat
            settings.lastUsesHandicaps = chosenUsesHandicaps
            settings.lastAllowance = chosenAllowance
            weatherTask = Self.addWeather(to: round.id, in: rounds, from: weather, at: course.coordinate,
                                          timeout: weatherTimeout, log: log)
            return round.id
        } catch {
            isTeeingOff = false
            log.error("New round couldn't be saved: \(String(describing: error), privacy: .public)")
            saveError = String(localized: "The round couldn't be started. Try again.", comment: "New round: alert when saving the round fails.")
            return nil
        }
    }

    // MARK: Pure helpers

    /// A selected player was deleted before Tee off.
    struct MissingPlayer: Error {}

    /// NR-PLY-05: the repository's most-recently-played order for players with a round, then everyone
    /// else alphabetically by first name, then full name, ignoring case and accents.
    static func ordered(_ players: [Player]) -> [Player] {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let hasPlayed: (Player) -> Bool = { $0.entries?.isEmpty == false }
        let played = players.filter(hasPlayed)
        let rest = players.filter { !hasPlayed($0) }.sorted { lhs, rhs in
            let order = lhs.firstName.compare(rhs.firstName, options: options)
            return order == .orderedSame ? lhs.fullName.compare(rhs.fullName, options: options) == .orderedAscending
                : order == .orderedAscending
        }
        return played + rest
    }

    /// Fetches the weather for a round that's already saved and adds it when it arrives (NR-CTA-04). Without weather, or
    /// if it can't be saved, the round simply has none: both are logged, and nothing interrupts the golfer.
    static func addWeather(to round: UUID, in rounds: RoundRepository, from service: WeatherProviding,
                           at coordinate: Coordinate, timeout: Duration, log: Logger) -> Task<Void, Never> {
        Task {
            guard let snapshot = await weather(from: service, at: coordinate, timeout: timeout, log: log) else { return }
            do { try rounds.addWeather(snapshot, toRound: round) } catch {
                log.error("The weather couldn't be saved: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// The current weather, or nil when it fails or takes longer than `timeout` (NR-CTA-04). The fetch runs in its
    /// own task and is only asked to stop at the timeout, so a late answer from a fetch that ignores cancellation is
    /// dropped (#156's review): whichever of the two finishes first resumes the wait, once.
    static func weather(from service: WeatherProviding, at coordinate: Coordinate, timeout: Duration,
                        log: Logger) async -> WeatherSnapshot? {
        await withCheckedContinuation { continuation in
            let answer = ResumeOnce(continuation)
            let fetch = Task {
                do { answer.resume(with: try await service.currentWeather(at: coordinate)) } catch {
                    log.notice("Weather unavailable at tee off: \(String(describing: error), privacy: .public)")
                    answer.resume(with: nil)
                }
            }
            Task {
                try? await Task.sleep(for: timeout)
                fetch.cancel()
                answer.resume(with: nil)
            }
        }
    }

}

/// Resumes a continuation with the first value it's given and ignores the rest, from any thread.
final class ResumeOnce<Value: Sendable>: Sendable {
    private let continuation: Mutex<CheckedContinuation<Value, Never>?>

    init(_ continuation: CheckedContinuation<Value, Never>) {
        self.continuation = Mutex(continuation)
    }

    func resume(with value: Value) {
        continuation.withLock { pending in
            pending?.resume(returning: value)
            pending = nil
        }
    }
}
