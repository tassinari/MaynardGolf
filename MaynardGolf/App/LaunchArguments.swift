//
//  LaunchArguments.swift
//  MaynardGolf
//

import Foundation

/// UI-test and development launch options (testing-standards TS-UI-02/03, #14). Any `-uiTest…` argument runs the app
/// on an in-memory store, so UI tests never touch the real one. Parsed purely, so it's unit-tested.
///
/// | Argument | Effect |
/// |---|---|
/// | `-uiTestSeed <fixture>` | Start with a named data set (`Fixture`, DM-TS-01). |
/// | `-uiTestFixedDate <ISO 8601>` | Freeze the clock. |
/// | `-uiTestMockWeather success\|fail` | Weather always succeeds (partly cloudy, 68 °F) or fails. |
/// | `-uiTestAppControl on\|off` | The website's feature switches (`AppControl`, X-23) all on (the UI-test default) or all off. No UI test reads the website. |
/// | `-uiTestMockLocation granted\|denied\|approximate` | Location answers the prompt this way; `approximate` grants it with Precise Location off. |
/// | `-uiTestMockPhoto success\|fail` | Add photo skips the system picker and gets a fixed photo, or a load failure (#43). |
/// | `-uiTestMockPDF fail\|slow` | The round PDF always fails (error alert), or takes 1.5 s (share progress) (RP-TS-08). |
/// | `-uiTestFailMarqueeOnce` | First marquee save fails; Retry succeeds (SET-MQ-04). |
/// | `-uiTestFailPersistence` | Every repository save fails (X-11). |
/// | `-uiTestCorruptStore` | The store can't be opened: the error screen shows (DM-SC-05). |
/// | `-uiTestLeftoverStore` | Development leftovers are planted, then cleaned up (DM-MG-02). |
/// | `-uiTestRoute <name>` | Open a screen at launch (`Router.open(routeNamed:)`). |
/// | `-uiTestRoutePlayer <selector>` | The player the route opens: `first` (default), `marquee` or a UUID (`RouteSelector`, #400). |
/// | `-uiTestRouteRound <selector>` | The round the route opens: `latest` (default), `inProgress`, `latestComplete`, `latestMatch` or a UUID. |
/// | `-uiTestHole <n>` | With a round route, make hole `n` the round's current hole first, so Hole play opens on it (#400). |
/// | `-screenshotStore <path>` | Open a copy of this SwiftData store file instead of a seed or the live store, without CloudKit (`ScreenshotStore`, DM-TS-80, #401). A relative path is in the app's Documents folder. Counts as a UI-test launch (mocks, in-memory settings) and wins over `-uiTestSeed`. |
/// | `-uiTestAppearance light\|dark` | Force Light or Dark (TS-UI-06). |
/// | `-uiTestCatalog` | Open the MaynardUI component catalog instead of the app (#2). |
/// | `-uiTestCatalogSection <group>` | With `-uiTestCatalog`, open scrolled to that component group (`ComponentCatalogView.Group` raw value, e.g. `Golf display`), so UI tests don't scroll the long list. |
/// | `-uiTestReduceTransparency` | Force Reduce Transparency for MaynardUI materials (DS-MT-04). |
/// | `-uiTestAutoAdvance` | Start with Settings › Auto-advance holes on (SET-OPT-03); UI tests' settings are otherwise in-memory defaults. |
/// | `-uiTestMockCourseRatings found\|tees\|layouts\|none\|limited\|quota\|fail\|slow` | Find course's rating lookup answers this way (`MockCourseRatingProvider.Behavior`, CS-RT-08). Without it a UI test gets `fail`: no UI test calls GolfCore. |
/// | `-uiTestCloud on\|signedOut\|storageFull\|syncing\|syncError\|importing\|firstSync` | Fake account/import state, always on an in-memory store (IC-TS-03). `firstSync` is a first launch's import still running: Home shows "Syncing iCloud…" (IC-BH-03, #447). |
/// | `-initializeCloudKitSchema` | Debug only: initialize the development CloudKit schema using the real live store. Never combined with UI-test flags; omitted from Release. |
struct LaunchArguments: Equatable, Sendable {
    enum WeatherMock: String, Sendable { case success, fail }
    enum AppControlMock: String, Sendable { case on, off }
    enum LocationMock: String, Sendable { case granted, denied, approximate }
    enum PhotoMock: String, Sendable { case success, fail }
    enum PDFMock: String, Sendable { case fail, slow }
    enum Appearance: String, Sendable { case light, dark }

    /// Explicit debug-only CloudKit schema setup (IC-DM-08).
    var initializeCloudKitSchema = false
    /// IC-TS-03: on, signedOut, storageFull, syncing, syncError or importing.
    var cloud: String?
    var isUITest = false
    #if DEBUG
    var seed: Fixture?
    #endif
    var fixedDate: Date?
    var weather: WeatherMock?
    /// `-uiTestAppControl`: the feature switches a UI test runs with (X-23); nil means on.
    var appControl: AppControlMock?
    var photo: PhotoMock?
    var pdf: PDFMock?
    var location: LocationMock?
    /// Fail the first marquee write only, so UI tests can exercise Retry (SET-MQ-04).
    var failMarqueeOnce = false
    var failPersistence = false
    var corruptStore = false
    var leftoverStore = false
    var route: String?
    /// `-uiTestRoutePlayer`: which player a player route opens (#400).
    var routePlayer: RouteSelector?
    /// `-uiTestRouteRound`: which round a round route opens (#400).
    var routeRound: RouteSelector?
    /// `-uiTestHole`: the hole a round route opens on (#400).
    var hole: Int?
    /// `-screenshotStore`: the store file to open a copy of, as given (DM-TS-80, #401).
    var screenshotStore: String?
    var appearance: Appearance?
    var catalog = false
    /// The catalog group to open at (`-uiTestCatalogSection`); nil, or an unknown name, opens at the top.
    var catalogSection: String?
    var reduceTransparency = false
    /// `-uiTestAutoAdvance`: Auto-advance starts on (HP-NAV-02, HP-OO-06 UI tests).
    var autoAdvance = false
    /// `-uiTestMockCourseRatings`: the rating lookup's mock answer (CS-RT-08).
    var courseRatings: MockCourseRatingProvider.Behavior?

    /// Hosted unit tests must not open a signed-in live store before tests start (IC-TS-05).
    static func forAppLaunch(environment: [String: String] = ProcessInfo.processInfo.environment) -> LaunchArguments {
        #if DEBUG
        if environment["XCTestConfigurationFilePath"] != nil {
            return LaunchArguments(["-uiTestSeed", "freshInstall"])
        }
        #endif
        return LaunchArguments()
    }

    /// Parses the options in Debug builds. In Release every option is ignored, so test hooks can never
    /// touch the live store of a shipping build.
    init(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        #if DEBUG
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        initializeCloudKitSchema = arguments.contains("-initializeCloudKitSchema")
        cloud = value(after: "-uiTestCloud")
        screenshotStore = value(after: "-screenshotStore")
        // A screenshot store gets the UI-test treatment too: mocked services, in-memory settings, no CloudKit.
        isUITest = arguments.contains { $0.hasPrefix("-uiTest") } || screenshotStore != nil
        seed = value(after: "-uiTestSeed").flatMap(Fixture.init(rawValue:))
        fixedDate = value(after: "-uiTestFixedDate").flatMap { try? Date($0, strategy: .iso8601) }
        weather = value(after: "-uiTestMockWeather").flatMap(WeatherMock.init(rawValue:))
        appControl = value(after: "-uiTestAppControl").flatMap(AppControlMock.init(rawValue:))
        photo = value(after: "-uiTestMockPhoto").flatMap(PhotoMock.init(rawValue:))
        pdf = value(after: "-uiTestMockPDF").flatMap(PDFMock.init(rawValue:))
        location = value(after: "-uiTestMockLocation").flatMap(LocationMock.init(rawValue:))
        failMarqueeOnce = arguments.contains("-uiTestFailMarqueeOnce")
        failPersistence = arguments.contains("-uiTestFailPersistence")
        corruptStore = arguments.contains("-uiTestCorruptStore")
        leftoverStore = arguments.contains("-uiTestLeftoverStore")
        route = value(after: "-uiTestRoute")
        routePlayer = value(after: "-uiTestRoutePlayer").flatMap(RouteSelector.init)
        routeRound = value(after: "-uiTestRouteRound").flatMap(RouteSelector.init)
        hole = value(after: "-uiTestHole").flatMap(Int.init)
        appearance = value(after: "-uiTestAppearance").flatMap(Appearance.init(rawValue:))
        catalog = arguments.contains("-uiTestCatalog")
        catalogSection = value(after: "-uiTestCatalogSection")
        reduceTransparency = arguments.contains("-uiTestReduceTransparency")
        autoAdvance = arguments.contains("-uiTestAutoAdvance")
        courseRatings = value(after: "-uiTestMockCourseRatings").flatMap(MockCourseRatingProvider.Behavior.init(rawValue:))
        #endif
    }
}
