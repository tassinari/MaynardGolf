//
//  AppControl.swift
//  MaynardGolf
//

import Foundation
import OSLog

/// Feature switches the app reads from the website at launch (X-23, #420): `appcontrol.json` beside the support
/// and privacy pages, so a feature can be turned off without an App Store release. Every switch defaults to **off**:
/// a missing key, a file that can't be read or decoded, or no network all leave the feature off.
struct AppControl: Equatable, Sendable, Decodable {
    /// Weather at tee off (NR-CTA-04). Off: WeatherKit is never called and rounds are saved without weather.
    var weatherData: Bool

    /// Everything off: what the app uses until the file is read, and whenever it can't be.
    static let off = AppControl(weatherData: false)

    init(weatherData: Bool) {
        self.weatherData = weatherData
    }

    /// A missing or mistyped key means off, so an old or partly written file can't turn a feature on by accident.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        weatherData = (try? container.decodeIfPresent(Bool.self, forKey: .weatherData)) ?? false
    }

    private enum CodingKeys: String, CodingKey { case weatherData }

    /// The switches in `data`, or `.off` when it isn't a JSON object.
    static func decode(_ data: Data) -> AppControl {
        (try? JSONDecoder().decode(AppControl.self, from: data)) ?? .off
    }
}

/// Where the app's feature switches come from (X-23). Live: the website; tests and previews: a fixed value.
protocol AppControlProviding: Sendable {
    /// The switches for this launch. Never throws: anything that goes wrong answers `.off`.
    func current() async -> AppControl
}

/// A fixed answer, for UI tests (`-uiTestAppControl`), unit tests and previews.
struct StaticAppControl: AppControlProviding {
    let control: AppControl

    func current() async -> AppControl { control }
}

/// Reads `appcontrol.json` from the website once per launch and keeps the answer (X-23). The read starts at launch
/// (`start()`), so by tee off it's normally done; a caller that asks before then waits for the same read.
actor RemoteAppControl: AppControlProviding {
    /// The switches file, served by Firebase Hosting from the repository's `website/` folder.
    static let liveURL = URL(string: "https://maynardgolf.tassinari.org/appcontrol.json")!

    private let url: URL
    private let transport: HTTPTransport
    private let timeout: TimeInterval
    private var load: Task<AppControl, Never>?

    init(url: URL = RemoteAppControl.liveURL, transport: HTTPTransport = URLSessionTransport(), timeout: TimeInterval = 5) {
        self.url = url
        self.transport = transport
        self.timeout = timeout
    }

    /// Starts the read without waiting for it (app launch).
    nonisolated func start() {
        Task { _ = await current() }
    }

    func current() async -> AppControl {
        if let load { return await load.value }
        let task = Task { [url, transport, timeout] in
            await Self.fetch(url: url, transport: transport, timeout: timeout)
        }
        load = task
        return await task.value
    }

    /// One read, never from a cache, so a changed file takes effect at the next launch. Any failure is off.
    static func fetch(url: URL, transport: HTTPTransport, timeout: TimeInterval) async -> AppControl {
        let log = Logger(subsystem: "MaynardGolf", category: "AppControl")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await transport.send(request)
            guard response.statusCode == 200 else {
                log.notice("App control unavailable (HTTP \(response.statusCode)); features stay off")
                return .off
            }
            let control = AppControl.decode(data)
            log.info("App control: weatherData \(control.weatherData)")
            return control
        } catch {
            log.notice("App control unavailable: \(String(describing: error), privacy: .public); features stay off")
            return .off
        }
    }
}

/// Weather behind the `weatherData` switch (X-23, NR-CTA-04): when it's off, WeatherKit is never called, so tee off
/// saves the round without weather and Settings keeps the bundled attribution link.
struct SwitchedWeatherService: WeatherProviding {
    /// Thrown instead of calling WeatherKit while the switch is off.
    struct Disabled: Error {}

    let base: WeatherProviding
    let control: AppControlProviding

    func currentWeather(at coordinate: Coordinate) async throws -> WeatherSnapshot {
        guard await control.current().weatherData else { throw Disabled() }
        return try await base.currentWeather(at: coordinate)
    }

    func attributionPage() async -> URL? {
        guard await control.current().weatherData else { return nil }
        return await base.attributionPage()
    }
}
