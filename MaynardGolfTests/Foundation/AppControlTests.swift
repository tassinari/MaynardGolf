//
//  AppControlTests.swift
//  MaynardGolfTests
//

import Foundation
import OSLog
import Testing
@testable import MaynardGolf

/// #420, X-23: the website's feature switches default to off, and weather follows `weatherData`.
struct AppControlTests {
    // MARK: Decoding

    @Test(arguments: [
        (#"{"weatherData": true}"#, true),
        (#"{"weatherData": false}"#, false),
        (#"{}"#, false),                          // missing key
        (#"{"weatherData": "yes"}"#, false),      // wrong type
        (#"{"weatherData": 1}"#, false),
        (#"{"other": true, "weatherData": true}"#, true),
        ("not json", false),
        ("", false),
        (#"[true]"#, false),
    ])
    func decodesAndDefaultsOff(json: String, expected: Bool) {
        #expect(AppControl.decode(Data(json.utf8)).weatherData == expected)
    }

    @Test func offIsAllOff() {
        #expect(AppControl.off == AppControl(weatherData: false))
    }

    // MARK: Remote read

    @Test func readsTheFileOnceWithoutTheCache() async throws {
        let transport = AppControlTransport(.answer(200, #"{"weatherData": true}"#))
        let remote = RemoteAppControl(url: RemoteAppControl.liveURL, transport: transport, timeout: 3)
        #expect(await remote.current() == AppControl(weatherData: true))
        #expect(await remote.current() == AppControl(weatherData: true))
        let requests = await transport.requests
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.url == URL(string: "https://maynardgolf.tassinari.org/appcontrol.json"))
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
        #expect(request.timeoutInterval == 3)
    }

    @Test(arguments: [AppControlTransport.Behavior.answer(404, "<html>Not found</html>"),
                      .answer(500, #"{"weatherData": true}"#),
                      .answer(200, "garbage"),
                      .failure])
    func anyFailureIsOff(behavior: AppControlTransport.Behavior) async {
        let remote = RemoteAppControl(transport: AppControlTransport(behavior))
        #expect(await remote.current() == .off)
    }

    @Test func startReadsAheadOfTheFirstCaller() async {
        let transport = AppControlTransport(.answer(200, #"{"weatherData": true}"#))
        let remote = RemoteAppControl(transport: transport)
        remote.start()
        #expect(await remote.current().weatherData)
        #expect(await transport.requests.count == 1)
    }

    // MARK: Switched weather

    @Test func weatherOffNeverCallsWeatherKit() async {
        let base = CountingWeather()
        let weather = SwitchedWeatherService(base: base, control: StaticAppControl(control: .off))
        await #expect(throws: SwitchedWeatherService.Disabled.self) {
            try await weather.currentWeather(at: Coordinate(latitude: 42, longitude: -71))
        }
        #expect(await weather.attributionPage() == nil)
        #expect(await base.calls == 0)
    }

    @Test func weatherOnPassesThrough() async throws {
        let base = CountingWeather()
        let weather = SwitchedWeatherService(base: base, control: StaticAppControl(control: AppControl(weatherData: true)))
        let snapshot = try await weather.currentWeather(at: Coordinate(latitude: 42, longitude: -71))
        #expect(snapshot == CountingWeather.snapshot)
        #expect(await weather.attributionPage() == CountingWeather.attribution)
        #expect(await base.calls == 2)
    }

    /// With the switch off, tee off saves the round with no weather (NR-CTA-04, DM-RD-08).
    @MainActor
    @Test func teeOffWithWeatherOffSavesNoWeather() async {
        let weather = SwitchedWeatherService(base: MockWeatherService(behavior: .success(CountingWeather.snapshot)),
                                             control: StaticAppControl(control: .off))
        let log = Logger(subsystem: "MaynardGolfTests", category: "AppControl")
        let snapshot = await NewRoundViewModel.weather(from: weather, at: Coordinate(latitude: 42, longitude: -71),
                                                       timeout: .seconds(1), log: log)
        #expect(snapshot == nil)
    }

    // MARK: Launch

    @Test(arguments: [([String](), true), (["-uiTestAppControl", "on"], true), (["-uiTestAppControl", "off"], false),
                      (["-uiTestAppControl", "maybe"], true)])
    @MainActor
    func uiTestsGetAFixedAnswer(extra: [String], weatherOn: Bool) async {
        let arguments = LaunchArguments(["app", "-uiTestSeed", "freshInstall"] + extra)
        let control = AppDependencies.appControl(for: arguments)
        #expect(control is StaticAppControl)
        #expect(await control.current().weatherData == weatherOn)
    }

    @Test func parsesTheLaunchArgument() {
        #expect(LaunchArguments(["app", "-uiTestAppControl", "off"]).appControl == .off)
        #expect(LaunchArguments(["app", "-uiTestAppControl", "on"]).appControl == .on)
        #expect(LaunchArguments(["app"]).appControl == nil)
    }
}

/// Answers every request the same way and records it.
actor AppControlTransport: HTTPTransport {
    enum Behavior: Sendable, CustomTestStringConvertible {
        case answer(Int, String)
        case failure

        var testDescription: String {
            switch self {
            case .answer(let status, let body): "HTTP \(status) \(body)"
            case .failure: "network failure"
            }
        }
    }

    let behavior: Behavior
    private(set) var requests: [URLRequest] = []

    init(_ behavior: Behavior) { self.behavior = behavior }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        switch behavior {
        case .answer(let status, let body):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        case .failure:
            throw URLError(.notConnectedToInternet)
        }
    }
}

/// Counts every call, to prove the switch keeps WeatherKit from being called.
private actor CountingWeather: WeatherProviding {
    static let snapshot = WeatherSnapshot(condition: .sunny, temperatureF: 70, capturedAt: Date(timeIntervalSince1970: 0))
    static let attribution = URL(string: "https://example.com/attribution")

    private(set) var calls = 0

    func currentWeather(at coordinate: Coordinate) async throws -> WeatherSnapshot {
        calls += 1
        return Self.snapshot
    }

    func attributionPage() async -> URL? {
        calls += 1
        return Self.attribution
    }
}
