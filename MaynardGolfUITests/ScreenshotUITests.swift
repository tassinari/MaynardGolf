//
//  ScreenshotUITests.swift
//  MaynardGolfUITests
//

import UniformTypeIdentifiers
import XCTest

/// The App Store screenshot runner (#400, testing-standards TS-SS). `scripts/screenshots.sh` runs it with the shots to
/// take in the environment; each shot is a fresh launch, and its screenshot is kept as an attachment named
/// `<NN>-<type>-<appearance>` that the script copies out of the result bundle. Without the environment (a plain
/// `build.sh test-ui`) it takes one smoke shot, so the runner can't rot between releases (TS-SS-07).
///
/// | Variable (`TEST_RUNNER_` prefix from xcodebuild) | Meaning |
/// |---|---|
/// | `SCREENSHOT_TYPES` | Comma-separated `ScreenshotType` names, in output order. |
/// | `SCREENSHOT_APPEARANCES` | `light`, `dark` or `light,dark` (default `light`). |
/// | `SCREENSHOT_STORE` | Absolute path of a store file (`-screenshotStore`); without it the `appStore` seed. |
final class ScreenshotUITests: MaynardUITestCase {
    /// Every screen the runner can shoot (TS-SS-02). The raw name is what `--types` takes; `hole<N>` is Hole play on
    /// hole N of the round in progress. New screens are added here, with how to reach and recognize them.
    enum ScreenshotType: Equatable, CustomStringConvertible {
        case homeScreen
        case hole(Int)
        case scoreEntry
        case courseMap
        case scorecard
        case roundDetail
        case playerCard
        case handicap
        case newRound
        case allRounds
        case allPlayers
        case settings

        /// Every type, with `hole4` standing for `hole<N>`; the order `--list` prints.
        static let examples: [ScreenshotType] = [.homeScreen, .hole(4), .scoreEntry, .courseMap, .scorecard, .roundDetail,
                                                 .playerCard, .handicap, .newRound, .allRounds, .allPlayers, .settings]

        /// The hole Enter score and Course map open on: the `appStore` round in progress stands on it.
        static let entryHole = 4

        init?(_ name: String) {
            if name.hasPrefix("hole") {
                guard let number = Int(name.dropFirst(4)), (1...18).contains(number) else { return nil }
                self = .hole(number)
                return
            }
            guard let found = Self.examples.first(where: { $0.description == name }) else { return nil }
            self = found
        }

        var description: String {
            switch self {
            case .homeScreen: "homeScreen"
            case .hole(let number): "hole\(number)"
            case .scoreEntry: "scoreEntry"
            case .courseMap: "courseMap"
            case .scorecard: "scorecard"
            case .roundDetail: "roundDetail"
            case .playerCard: "playerCard"
            case .handicap: "handicap"
            case .newRound: "newRound"
            case .allRounds: "allRounds"
            case .allPlayers: "allPlayers"
            case .settings: "settings"
            }
        }

        /// The `-uiTestRoute` the shot opens, and the selectors and hole it passes (`RouteSelector` in the app).
        var launchFlags: [String] {
            switch self {
            case .homeScreen: []
            case .hole(let number): Self.holePlay(on: number)
            case .scoreEntry, .courseMap: Self.holePlay(on: Self.entryHole)
            case .scorecard: ["-uiTestRoute", "scorecard", "-uiTestRouteRound", "latestMatch"]
            case .roundDetail: ["-uiTestRoute", "roundDetail", "-uiTestRouteRound", "latestMatch"]
            case .playerCard: ["-uiTestRoute", "playerCard", "-uiTestRoutePlayer", "marquee"]
            case .handicap: ["-uiTestRoute", "handicap", "-uiTestRoutePlayer", "marquee"]
            case .newRound: ["-uiTestRoute", "newRound"]
            case .allRounds: ["-uiTestRoute", "allRounds"]
            case .allPlayers: ["-uiTestRoute", "allPlayers"]
            case .settings: ["-uiTestRoute", "settings"]
            }
        }

        private static func holePlay(on hole: Int) -> [String] {
            ["-uiTestRoute", "holePlay", "-uiTestRouteRound", "inProgress", "-uiTestHole", "\(hole)", "-uiTestMockLocation", "granted"]
        }

        /// The identifier that shows the screen is up.
        var readyIdentifier: String {
            switch self {
            case .homeScreen: "home.hero.title"
            case .hole: "hole.leaderboard"
            case .scoreEntry: "score.sheet"
            case .courseMap: "hole.overview.exit"
            case .scorecard: "scorecard.table"
            case .roundDetail: "roundDetail.scorecard"
            case .playerCard: "playerCard.latestScores"
            case .handicap: "handicap.screen"
            case .newRound: "newRound.teeOff"
            case .allRounds: "screen.allRounds"
            case .allPlayers: "screen.allPlayers"
            case .settings: "screen.settings"
            }
        }
    }

    /// What the script asked for, read from the runner's environment.
    struct Request {
        var types: [ScreenshotType]
        var appearances: [Appearance]
        var store: String?
        /// False for the smoke run: its attachment is dropped when it passes.
        var keep: Bool

        init(environment: [String: String]) throws {
            let names = environment["SCREENSHOT_TYPES"].map { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
            keep = names != nil
            types = try (names ?? ["homeScreen"]).map { name in
                guard let type = ScreenshotType(name) else {
                    throw RequestError("Unknown screenshot type \"\(name)\". Known: \(ScreenshotType.examples.map(\.description).joined(separator: ", ")) (hole1…hole18)")
                }
                return type
            }
            appearances = try (environment["SCREENSHOT_APPEARANCES"] ?? "light").split(separator: ",").map { name in
                guard let appearance = Appearance(rawValue: String(name)) else { throw RequestError("Unknown appearance \"\(name)\"") }
                return appearance
            }
            store = environment["SCREENSHOT_STORE"].flatMap { $0.isEmpty ? nil : $0 }
        }
    }

    struct RequestError: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    /// Takes every requested shot in order; the first screen that doesn't come up fails the run (TS-SS-05).
    func testScreenshots() throws {
        let request = try Request(environment: ProcessInfo.processInfo.environment)
        var number = 0
        for type in request.types {
            for appearance in request.appearances {
                number += 1
                try XCTContext.runActivity(named: "\(type) (\(appearance.rawValue))") { _ in
                    try shoot(type, appearance: appearance, store: request.store,
                              name: String(format: "%02d-%@-%@", number, type.description, appearance.rawValue), keep: request.keep)
                }
            }
        }
    }

    private func shoot(_ type: ScreenshotType, appearance: Appearance, store: String?, name: String, keep: Bool) throws {
        var options = Options(seed: .appStore, fixedDate: "2026-06-01T15:00:00Z", weather: "success", appearance: appearance,
                              flags: type.launchFlags)
        if let store { options.flags += ["-screenshotStore", store] }
        launch(options)
        try open(type)
        let ready = element(type.readyIdentifier)
        guard ready.waitForExistence(timeout: 10) else {
            throw RequestError("\(type): \(type.readyIdentifier) never appeared")
        }
        // Let springs, the map's fly-in and image loads finish before the shot (TS-SS-06).
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(data: try Self.opaquePNG(XCUIScreen.main.screenshot().image), uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = keep ? .keepAlways : .deleteOnSuccess
        add(attachment)
    }

    /// The screenshot as a PNG without an alpha channel, at its full pixel size: App Store Connect refuses images
    /// with transparency (TS-SS-04).
    /// `UIGraphicsImageRenderer.pngData` writes RGBA even when `opaque` is set, so this draws into an RGB context
    /// with no alpha (`noneSkipLast`) and encodes that with ImageIO, which writes an RGB PNG.
    static func opaquePNG(_ image: UIImage) throws -> Data {
        guard let source = image.cgImage,
              let context = CGContext(data: nil, width: source.width, height: source.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw RequestError("couldn't flatten the screenshot") }
        context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
        let data = NSMutableData()
        guard let opaque = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw RequestError("couldn't encode the screenshot") }
        CGImageDestinationAddImage(destination, opaque, nil)
        guard CGImageDestinationFinalize(destination) else { throw RequestError("couldn't encode the screenshot") }
        return data as Data
    }

    /// The interactions a shot needs after launch (TS-SS-03): found by identifier, never by text.
    private func open(_ type: ScreenshotType) throws {
        switch type {
        case .hole(let number):
            try waitForHole(number)
            try waitForMap()
        case .scoreEntry:
            try waitForHole(ScreenshotType.entryHole)
            let card = elements(prefix: "hole.leaderboard.").firstMatch
            guard card.waitForExistence(timeout: timeout) else { throw RequestError("scoreEntry: no leaderboard card") }
            card.tap()
            // One or two players open their entry directly; three or four open Players first (HP-LB-07).
            if !element("score.sheet").waitForExistence(timeout: 1.5) {
                let row = elements(prefix: "players.enterScore.").firstMatch
                guard row.waitForExistence(timeout: timeout) else { throw RequestError("scoreEntry: Players didn't open") }
                row.tap()
            }
        case .courseMap:
            try waitForHole(ScreenshotType.entryHole)
            try waitForMap()
            element("hole.courseMap").tap()
        case .playerCard:
            assertExists("screen.playerCard")
        default:
            break
        }
    }

    private func waitForHole(_ hole: Int) throws {
        let card = element("hole.infoCard")
        let shown = NSPredicate(format: "label BEGINSWITH %@", "Hole \(hole),")
        guard XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: card)], timeout: 10) == .completed else {
            throw RequestError("Hole play didn't open on hole \(hole) (is there a round in progress with that hole?)")
        }
    }

    /// The Course map button turns on once the hole's image has loaded.
    private func waitForMap() throws {
        let button = element("hole.courseMap")
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND isEnabled == true"), object: button)
        guard XCTWaiter.wait(for: [enabled], timeout: 10) == .completed else { throw RequestError("The hole map never loaded") }
    }
}
