//
//  SettingsViewModel.swift
//  MaynardGolf
//

import Foundation
import Observation
import OSLog

/// What the Settings screen shows and changes (SET-DT-02): the option values, read from and written to the
/// shared `SettingsStore`, the course's tees for the Default tees picker, and the local-rules row.
@MainActor
@Observable
final class SettingsViewModel {
    let marquee: MarqueePlayerViewModel
    private let settings: SettingsStore
    /// The course, or nil when its data can't be loaded; the tee picker and local-rules row then hide.
    let course: Course?
    /// The observed account and sync state for the backup row (IC-ST-01).
    let cloud: any CloudAccountProvider
    /// The version, build and device, for About (SET-AB-02, 04).
    let about: AboutInfo

    /// The weather service, for WeatherKit's attribution page (SET-AB-09).
    private let weather: WeatherProviding

    init(settings: SettingsStore, players: PlayerRepository, courses: CourseProvider, courseID: String = AppDependencies.courseID, about: AboutInfo,
         weather: WeatherProviding, cloud: any CloudAccountProvider = LiveCloudAccountProvider()) {
        self.settings = settings
        marquee = MarqueePlayerViewModel(players: players)
        self.about = about
        self.weather = weather
        self.cloud = cloud
        do {
            course = try courses.course(id: courseID)
        } catch {
            // The rows hide (SET-DT-02); Home reports the missing course to the user (DM-CD-06).
            Logger(subsystem: "MaynardGolf", category: "Settings")
                .error("Course \(courseID, privacy: .public) couldn't be loaded: \(String(describing: error), privacy: .public)")
            course = nil
        }
    }

    var iCloudSyncEnabled: Bool {
        get { settings.iCloudSyncEnabled }
        set { settings.iCloudSyncEnabled = newValue }
    }

    /// Remains pending across navigation until a new process opens the requested configuration.
    var syncRestartRequired: Bool { settings.iCloudSyncEnabled != settings.activeICloudSyncEnabled }

    var showToPar: Bool {
        get { settings.showToPar }
        set { settings.showToPar = newValue }
    }

    var showShotLine: Bool {
        get { settings.showShotLine }
        set { settings.showShotLine = newValue }
    }

    var autoAdvance: Bool {
        get { settings.autoAdvance }
        set { settings.autoAdvance = newValue }
    }

    var defaultTee: Tee {
        get { settings.defaultTee }
        set { settings.defaultTee = newValue }
    }

    /// The tees to choose from, in the course's order: Blue, White, Yellow, Red (SET-OPT-04).
    var tees: [TeeInfo] { course?.tees ?? [] }

    /// The chosen tee's details, for the row's dot and name.
    var defaultTeeInfo: TeeInfo? { tees.first { $0.id == defaultTee } }

    /// The local-rules row's title and subtitle: "Maynard Golf Club", "12 local rules" (SET-LR-02). Nil
    /// when the course is missing or has no rules.
    var localRulesSummary: (title: String, subtitle: String)? {
        guard let course, course.hasRules else { return nil }
        return (course.name, Plurals.localRules(course.localRules.count))
    }

    // MARK: About (SET-AB-01…09)

    /// "1.2 (211)": the version and build from the bundle (SET-AB-02).
    var versionText: String { "\(about.version) (\(about.build))" }

    /// The feedback mail's subject (SET-AB-04).
    var feedbackSubject: String {
        String(localized: "Maynard Golf feedback", comment: "Settings: the subject of the feedback mail.")
    }

    /// The feedback mail's body: room to write, then the app version and device (SET-AB-04).
    var feedbackBody: String {
        let details = String(localized: "Maynard Golf \(versionText) on \(about.device), \(about.system)",
                             comment: "Settings: the app and device details at the end of the feedback mail, e.g. 'Maynard Golf 1.2 (211) on iPhone18,1, iOS 27.1'.")
        return "\n\n\n— \n\(details)"
    }

    /// The `mailto:` fallback when Mail can't compose in the app (SET-AB-04).
    var feedbackMailto: URL? { AppLinks.feedbackMailto(subject: feedbackSubject, body: feedbackBody) }

    /// The page Weather data opens (SET-AB-09): the bundled link until `loadWeatherAttribution()` has read
    /// WeatherKit's own page, so a tap never waits on the network.
    private(set) var weatherAttributionPage = AppLinks.weatherAttribution

    /// Reads WeatherKit's attribution page ahead of a tap; keeps the bundled link if it can't be read.
    func loadWeatherAttribution() async {
        if let page = await weather.attributionPage() { weatherAttributionPage = page }
    }

    /// The app's dependencies.
    convenience init(dependencies: AppDependencies) {
        self.init(settings: dependencies.settings, players: dependencies.players, courses: dependencies.courses, about: dependencies.about,
                  weather: dependencies.weather, cloud: dependencies.cloud)
    }
}
