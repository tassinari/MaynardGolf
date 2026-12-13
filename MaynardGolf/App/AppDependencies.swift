//
//  AppDependencies.swift
//  MaynardGolf
//

import Foundation
import OSLog
import SwiftData
import SwiftUI
import UIKit

/// Everything a screen needs, built once and injected (X-08, #18): repositories, the course, services
/// and the router. Live at launch, mocked from launch arguments in UI tests, and in memory for previews.
@MainActor
final class AppDependencies {
    let container: ModelContainer
    let tracker: ModelChangeTracker
    let history: HistoryProcessor
    let players: PlayerRepository
    let rounds: RoundRepository
    /// Outside courses and the scores posted from them (#252).
    let outsideScores: OutsideScoreRepository
    /// The course list Find course searches, on the device (20-course-search CS-SR-05, #297).
    let courseDirectory: CourseDirectorySearching
    /// Finds a picked course's rated tees on GolfCore (20-course-search CS-RT-01, #299).
    let courseRatings: CourseRatingProviding
    /// The course just saved or picked, for Add score to select (HS-AS-04, #300).
    let courseHandoff = OutsideCourseHandoff()
    let courses: CourseProvider
    let weather: WeatherProviding
    let location: LocationProviding
    let haptics: HapticsProviding
    let clock: AppClock
    let settings: SettingsStore
    /// Loads photos picked for a player's avatar (#43).
    let photos: PhotoLoading
    /// The course map's pieces for Hole play (16-hole-map).
    let courseImagery: CourseImageryLoading
    /// Every player's handicap (HC-MG-01); `AppNavigation` starts it.
    let handicaps: HandicapManager
    /// Makes the round PDF for Round detail's Share (15-round-pdf §5).
    let pdf: RoundPDFExporter
    /// Store counts for the empty-store restore caption (IC-BH-03).
    let cloudStore: any CloudStoreReading
    /// The observed account and mirroring state (IC-ST-02).
    let cloud: any CloudAccountProvider
    /// The app version and device, for Settings › About (SET-AB-02, 04).
    let about: AboutInfo
    let router: Router

    /// The Maynard course id (DM-RD-02).
    static let courseID = "MaynardGC"

    init(container: ModelContainer, configuration: PersistenceController.Configuration, courses: CourseProvider,
         weather: WeatherProviding, location: LocationProviding, haptics: HapticsProviding, clock: AppClock,
         settings: SettingsStore, photos: PhotoLoading = LivePhotoLoader(), courseImagery: CourseImageryLoading = BundleCourseImageryLoader(),
         pdf: RoundPDFExporter = RoundPDFExporter(), about: AboutInfo = .live, courseDirectory: CourseDirectorySearching? = nil,
         courseRatings: CourseRatingProviding? = nil, cloud: (any CloudAccountProvider)? = nil,
         failSaves: Bool = false, failMarqueeOnce: Bool = false, router: Router = Router()) {
        self.container = container
        cloudStore = SwiftDataCloudStore(context: container.mainContext)
        tracker = ModelChangeTracker(context: container.mainContext)
        let store = BackgroundStore(modelContainer: container)
        history = HistoryProcessor(store: store, tracker: tracker,
                                   tokens: UserDefaultsHistoryTokenStore(), retention: configuration.historyRetention)
        players = SwiftDataPlayerRepository(context: container.mainContext, tracker: tracker, clock: clock, failSaves: failSaves, marqueeFailures: failMarqueeOnce ? 1 : 0)
        rounds = SwiftDataRoundRepository(context: container.mainContext, tracker: tracker, clock: clock, failSaves: failSaves)
        outsideScores = SwiftDataOutsideScoreRepository(context: container.mainContext, tracker: tracker, clock: clock, failSaves: failSaves)
        self.courses = courses
        // The bundled list, without the home course (CS-DIR-04).
        self.courseDirectory = courseDirectory ?? BundleCourseDirectory(home: try? courses.course(id: Self.courseID).coordinate)
        self.courseRatings = courseRatings
            ?? GolfCoreCourseRatingProvider(cache: CourseRatingCache(fileURL: CourseRatingCache.liveFileURL, clock: clock), clock: clock)
        self.weather = weather
        self.location = location
        self.haptics = haptics
        self.clock = clock
        self.settings = settings
        self.photos = photos
        self.courseImagery = courseImagery
        self.pdf = pdf
        self.about = about
        if let cloud {
            self.cloud = cloud
        } else if case .liveLocal = configuration {
            self.cloud = LiveCloudAccountProvider(isEnabled: false)
        } else if case .live = configuration {
            self.cloud = LiveCloudAccountProvider(settings: settings)
        } else {
            self.cloud = MockCloudAccountProvider()
        }
        self.router = router
        let calculator: HandicapCalculator?
        do {
            calculator = HandicapCalculator(course: try courses.course(id: Self.courseID))
        } catch {
            // Starting indexes still show; everyone else shows "—" (HC-MG-04). Home reports the missing course.
            Logger(subsystem: "MaynardGolf", category: "Handicap")
                .error("No course for handicaps: \(String(describing: error), privacy: .public)")
            calculator = nil
        }
        handicaps = HandicapManager(source: store, calculator: calculator, clock: clock)
    }

    /// The course every round is played on.
    func course() throws -> Course { try courses.course(id: Self.courseID) }

    /// The store configuration for these launch arguments: in memory for any UI test, live otherwise.
    nonisolated static func configuration(for arguments: LaunchArguments, iCloudSyncEnabled: Bool = true) -> PersistenceController.Configuration {
        #if DEBUG
        if let store = arguments.screenshotStore {
            return .file(ScreenshotStore.workingURL(for: ScreenshotStore.sourceURL(store)))
        }
        if arguments.isUITest { return .seeded(arguments.seed ?? .freshInstall) }
        #endif
        return iCloudSyncEnabled ? .live : .liveLocal
    }

    /// `UserDefaults` settings for the app; in-memory defaults for any UI test, so a test never sees what
    /// an earlier one changed (SET-DT-01).
    static func settings(for arguments: LaunchArguments) -> SettingsStore {
        #if DEBUG
        if arguments.isUITest {
            var values: [SettingsStore.Key: Any] = arguments.autoAdvance ? [.autoAdvance: true] : [:]
            if arguments.cloud == "off" { values[.iCloudSyncEnabled] = false }
            return .inMemory(values)
        }
        #endif
        return .live()
    }

    /// The system picker's loader, or a fixed photo (or failure) for `-uiTestMockPhoto`.
    static func photoLoader(for arguments: LaunchArguments) -> PhotoLoading {
        switch arguments.photo {
        case .success?: MockPhotoLoader()
        case .fail?: MockPhotoLoader(fails: true)
        case nil: LivePhotoLoader()
        }
    }

    /// The running app and device, or fixed values in UI tests so they can check the Version row.
    static func about(for arguments: LaunchArguments) -> AboutInfo {
        #if DEBUG
        if arguments.isUITest { return .preview }
        #endif
        return .live
    }

    /// The live PDF renderer, or one that fails or is slow for `-uiTestMockPDF` (RP-TS-08).
    static func pdfRenderer(for arguments: LaunchArguments) -> RoundPDFRendering {
        switch arguments.pdf {
        case .fail?: MockRoundPDFRenderer(behavior: .fail)
        case .slow?: MockRoundPDFRenderer(behavior: .slow(.milliseconds(1500)))
        case nil: LiveRoundPDFRenderer()
        }
    }

    /// GolfCore, or a mock in any UI test (`-uiTestMockCourseRatings`, else `fail`): no UI test calls GolfCore (CS-RT-08).
    static func courseRatings(for arguments: LaunchArguments) -> CourseRatingProviding? {
        #if DEBUG
        if arguments.isUITest { return MockCourseRatingProvider(behavior: arguments.courseRatings ?? .fail) }
        #endif
        return nil
    }

    /// UI tests get a fake even without an explicit state; they never call CloudKit.
    static func cloudProvider(for arguments: LaunchArguments) -> (any CloudAccountProvider)? {
        #if DEBUG
        if arguments.isUITest {
            let busy = arguments.cloud == "importing" || arguments.cloud == "firstSync"
            return MockCloudAccountProvider(status: arguments.cloud.flatMap(CloudBackupStatus.init(rawValue:)) ?? (busy ? .syncing : .on),
                                            isImporting: busy, isAwaitingFirstSync: arguments.cloud == "firstSync")
        }
        #endif
        return nil
    }

    /// The feature switches (X-23): the website's `appcontrol.json`, read from launch, or in any UI test a fixed
    /// answer (`-uiTestAppControl on|off`, on by default so weather mocks still apply): no UI test reads the website.
    static func appControl(for arguments: LaunchArguments) -> AppControlProviding {
        #if DEBUG
        if arguments.isUITest { return StaticAppControl(control: AppControl(weatherData: arguments.appControl != .off)) }
        #endif
        let remote = RemoteAppControl()
        remote.start()
        return remote
    }

    /// Live services, or UI-test mocks where launch arguments ask for them.
    static func make(container: ModelContainer, arguments: LaunchArguments) -> AppDependencies {
        let clock: AppClock = arguments.fixedDate.map { FixedClock(now: $0) } ?? SystemClock()
        let baseWeather: WeatherProviding = switch arguments.weather {
        case .success?: MockWeatherService(behavior: .success(WeatherSnapshot(condition: .partlyCloudy, temperatureF: 68, capturedAt: clock.now)))
        case .fail?: MockWeatherService(behavior: .failure)
        case nil: LiveWeatherService(clock: clock)
        }
        // Weather only while the website's switch says so; off until it's read or when it can't be (X-23, #420).
        let weather = SwitchedWeatherService(base: baseWeather, control: appControl(for: arguments))
        let courses = BundleCourseProvider()
        // Mock positions stand on the course. A missing course is reported by the screens (DM-CD-06);
        // the mock then has nowhere to stand, so it reports no position.
        let course = try? courses.course(id: courseID).coordinate
        let location: LocationProviding = switch arguments.location {
        case .granted?: MockLocationService(answer: .granted, position: course)
        case .denied?: MockLocationService(answer: .denied, position: course)
        case .approximate?: MockLocationService(answer: .granted, position: course, isApproximate: true)
        case nil: LiveLocationService()
        }
        let haptics = HapticsService(performer: UIKitHapticPerformer())
        let router = Router()
        let dependencies = AppDependencies(container: container, configuration: configuration(for: arguments, iCloudSyncEnabled: settings(for: arguments).iCloudSyncEnabled),
                                           courses: courses, weather: weather, location: location,
                                           haptics: haptics, clock: clock, settings: settings(for: arguments),
                                           photos: photoLoader(for: arguments),
                                           pdf: RoundPDFExporter(renderer: pdfRenderer(for: arguments)),
                                           about: about(for: arguments), courseRatings: courseRatings(for: arguments), cloud: cloudProvider(for: arguments),
                                           failSaves: arguments.failPersistence, failMarqueeOnce: arguments.failMarqueeOnce, router: router)
        // A share interrupted by the app quitting leaves its PDF behind; nothing is kept (RP-EX-03).
        dependencies.pdf.removeLeftovers()
        if let route = arguments.route {
            let player = try? (arguments.routePlayer ?? .first).player(in: dependencies.players)
            let round = try? (arguments.routeRound ?? .latest).round(in: dependencies.rounds)
            if let hole = arguments.hole, let round, let model = try? dependencies.rounds.round(id: round) {
                do {
                    try dependencies.rounds.setCurrentHole(hole, for: model)
                } catch {
                    Logger(subsystem: "MaynardGolf", category: "Launch")
                        .error("-uiTestHole \(hole) wasn't applied: \(String(describing: error), privacy: .public)")
                }
            }
            router.open(routeNamed: route, player: player, round: round)
        }
        return dependencies
    }

    #if DEBUG
    /// In-memory data and silent, deterministic services, for previews (TS-VS-05).
    static func preview(_ fixture: Fixture = .fullHistory) -> AppDependencies {
        let configuration = PersistenceController.Configuration.preview(fixture)
        let container: ModelContainer
        do {
            container = try PersistenceController.makeContainer(configuration)
        } catch {
            // DEBUG previews only: a fixture that can't be built is a programmer error, shown loudly.
            preconditionFailure("Preview store failed for \(fixture): \(error)")
        }
        let clock = FixedClock(now: ModelFixtures.referenceDate)
        return AppDependencies(container: container, configuration: configuration, courses: BundleCourseProvider(),
                               weather: MockWeatherService(behavior: .success(ModelFixtures.weather(.sunny))),
                               location: MockLocationService(answer: .granted, position: Coordinate(latitude: 42.44322, longitude: -71.44873)),
                               haptics: HapticsService(performer: SilentHapticPerformer()), clock: clock, settings: .inMemory(),
                               photos: MockPhotoLoader(), about: .preview,
                               courseDirectory: StaticCourseDirectory(CourseDirectoryEntry.fixtures,
                                                                      excludingNear: Coordinate(latitude: 42.44322, longitude: -71.44873)),
                               courseRatings: MockCourseRatingProvider(behavior: .tees))
    }
    #endif
}

/// Haptics that do nothing (previews).
@MainActor
final class SilentHapticPerformer: HapticPerformer {
    func perform(_ event: HapticEvent) {}
}

extension EnvironmentValues {
    /// The app's dependencies; screens read repositories and services from here to build their view models.
    @Entry var dependencies: AppDependencies?
}

#if DEBUG
extension View {
    /// Gives a preview the in-memory data set and mock services (TS-VS-05).
    func previewDependencies(_ fixture: Fixture = .fullHistory) -> some View {
        let dependencies = AppDependencies.preview(fixture)
        return environment(\.dependencies, dependencies).environment(dependencies.router)
    }
}
#endif
