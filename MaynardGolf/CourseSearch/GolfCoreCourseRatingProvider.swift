//
//  GolfCoreCourseRatingProvider.swift
//  MaynardGolf
//

import Foundation
import OSLog

/// Sends a request and returns the body and HTTP response; injected so the provider is tested without the network
/// (CS-RT-06, CS-TS-03).
protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// The live transport.
struct URLSessionTransport: HTTPTransport {
    let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

/// Where the provider keeps the quota back-off across launches (CS-FB-03). `UserDefaults` live; in memory in tests.
protocol GolfCoreBackoffStore: Sendable {
    func quotaUntil() -> Date?
    func setQuotaUntil(_ date: Date?)
}

/// `UserDefaults`, which is thread-safe.
struct UserDefaultsBackoffStore: GolfCoreBackoffStore, @unchecked Sendable {
    static let key = "golfCore.quotaUntil"
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func quotaUntil() -> Date? { defaults.object(forKey: Self.key) as? Date }
    func setQuotaUntil(_ date: Date?) { defaults.set(date, forKey: Self.key) }
}

/// The rating lookup's answers, kept on the device to save requests (20-course-search CS-CA): a rated answer for 60
/// days, "no rating" for 7, keyed by OpenGolf id, in one JSON file in Application Support (never CloudKit). Failures
/// aren't kept. A file that can't be read is discarded.
actor CourseRatingCache {
    static let ratedLifetime: TimeInterval = 60 * 86_400
    static let noRatingLifetime: TimeInterval = 7 * 86_400

    private struct Entry: Codable {
        let answer: CourseRatingAnswer
        let savedAt: Date
    }

    private let fileURL: URL?
    private let clock: AppClock
    private var entries: [String: Entry]?
    private let log = Logger(subsystem: "MaynardGolf", category: "CourseSearch")

    /// `fileURL` nil keeps the cache in memory only (UI tests, previews).
    init(fileURL: URL?, clock: AppClock) {
        self.fileURL = fileURL
        self.clock = clock
    }

    /// `CourseRatingCache.json` in Application Support.
    static var liveFileURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "CourseRatingCache.json")
    }

    /// The kept answer for a course, while it's fresh.
    func answer(for id: String) -> CourseRatingAnswer? {
        guard let entry = load()[id] else { return nil }
        let lifetime = entry.answer == .noRating ? Self.noRatingLifetime : Self.ratedLifetime
        return clock.now.timeIntervalSince(entry.savedAt) < lifetime ? entry.answer : nil
    }

    func store(_ answer: CourseRatingAnswer, for id: String) {
        var all = load()
        all[id] = Entry(answer: answer, savedAt: clock.now)
        entries = all
        guard let fileURL else { return }
        do {
            try JSONEncoder().encode(all).write(to: fileURL, options: .atomic)
        } catch {
            log.error("The rating cache couldn't be saved: \(String(describing: error), privacy: .public)")
        }
    }

    private func load() -> [String: Entry] {
        if let entries { return entries }
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { entries = [:]; return [:] }
        guard let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else {
            log.error("The rating cache was unreadable and was discarded")
            try? FileManager.default.removeItem(at: fileURL)
            entries = [:]
            return [:]
        }
        entries = decoded
        return decoded
    }
}

/// The live rating lookup on GolfCore (20-course-search CS-RT, CS-FB): a cached answer, else a search near the picked
/// course and, for the match, its ratings (at most two requests). The only type that knows GolfCore's URLs; the JSON is
/// `GolfCoreResponse`'s. Every failure is typed; the log has the status and error code only (CS-FB-04).
actor GolfCoreCourseRatingProvider: CourseRatingProviding {
    /// Each request's timeout (CS-RT-06).
    static let timeout: TimeInterval = 10

    private let transport: HTTPTransport
    private let cache: CourseRatingCache
    private let clock: AppClock
    private let backoffStore: GolfCoreBackoffStore
    private var backoff: GolfCoreBackoff
    private let log = Logger(subsystem: "MaynardGolf", category: "CourseSearch")

    init(transport: HTTPTransport = URLSessionTransport(), cache: CourseRatingCache, clock: AppClock,
         backoffStore: GolfCoreBackoffStore = UserDefaultsBackoffStore()) {
        self.transport = transport
        self.cache = cache
        self.clock = clock
        self.backoffStore = backoffStore
        backoff = GolfCoreBackoff(quotaUntil: backoffStore.quotaUntil())
    }

    func ratings(for course: CourseDirectoryEntry) async throws(CourseRatingFailure) -> CourseRatingAnswer {
        if let cached = await cache.answer(for: course.id) { return cached }
        let (searchData, searchStatus) = try await get(GolfCoreResponse.searchURL(for: course))
        guard searchStatus == 200 else { throw failure(searchStatus, searchData) }
        guard let slug = GolfCoreResponse.match(try GolfCoreResponse.searchPage(searchData), for: course) else {
            await cache.store(.noRating, for: course.id)
            return .noRating
        }
        let (courseData, courseStatus) = try await get(GolfCoreResponse.courseURL(slug: slug))
        let answer: CourseRatingAnswer
        switch courseStatus {
        case 200: answer = GolfCoreResponse.answer(try GolfCoreResponse.course(courseData))
        case 404: answer = .noRating
        default: throw failure(courseStatus, courseData)
        }
        await cache.store(answer, for: course.id)
        return answer
    }

    /// One GET, recording what its headers say about the limits (CS-FB-03). Network errors become `timeout` or `offline`.
    /// The back-off is checked before **every** request, not only the first: the search's own headers, or another lookup
    /// while this one waited, can say to stop before the second request (#308's review).
    private func get(_ url: URL) async throws(CourseRatingFailure) -> (Data, Int) {
        guard !backoff.isSkipping(at: clock.now) else { throw .skipped }
        var request = URLRequest(url: url, timeoutInterval: Self.timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        // ┌─ API KEY (CS-RT-07) ──────────────────────────────────────────────────────────────────────────────────────┐
        // │ Requests go without a key for now. The owner adds it here by hand, read from the gitignored             │
        // │ Config/Secrets.xcconfig (GOLFCORE_API_KEY) through Info.plist, never committed or logged:               │
        // │   request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")                                │
        // └──────────────────────────────────────────────────────────────────────────────────────────────────────────┘
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch let error as URLError {
            log.error("GolfCore request failed: URLError \(error.code.rawValue, privacy: .public)")
            throw error.code == .timedOut ? .timeout : .offline
        } catch {
            log.error("GolfCore request failed")
            throw .offline
        }
        let headers = Dictionary(response.allHeaderFields.compactMap { key, value in
            (key as? String).map { ($0.lowercased(), "\(value)") }
        }, uniquingKeysWith: { first, _ in first })
        let code = response.statusCode == 200 ? nil : GolfCoreResponse.errorCode(data)
        backoff.record(status: response.statusCode, code: code, headers: headers, now: clock.now)
        if backoff.quotaUntil != backoffStore.quotaUntil() { backoffStore.setQuotaUntil(backoff.quotaUntil) }
        if response.statusCode != 200 {
            log.error("GolfCore answered \(response.statusCode, privacy: .public) \(code ?? "-", privacy: .public)")
        }
        return (data, response.statusCode)
    }

    private func failure(_ status: Int, _ data: Data) -> CourseRatingFailure {
        GolfCoreResponse.failure(status: status, code: GolfCoreResponse.errorCode(data))
    }
}
