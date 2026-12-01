//
//  GolfCoreTests.swift
//  MaynardGolfTests
//

import Foundation
import Testing
@testable import MaynardGolf

/// Reads a GolfCore fixture from the test bundle (`MaynardGolfTests/Fixtures/GolfCore`).
private final class GolfCoreFixtureToken {}

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle(for: GolfCoreFixtureToken.self).url(forResource: name, withExtension: "json"), "\(name).json isn't a test resource")
    return try Data(contentsOf: url)
}

private let pineValley = CourseDirectoryEntry(id: "pv", name: "Pine Valley Golf Club Championship", city: "Clementon", state: "NJ", holes: 18,
                                              coordinate: Coordinate(latitude: 39.7876, longitude: -74.9682))

/// A clock tests move by hand.
final class MovableClock: AppClock, @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
    func advance(days: Double) { now = now.addingTimeInterval(days * 86_400) }
}

/// 20-course-search CS-TS-02: the mapper, the tee filter and the matching, against the fixtures.
struct GolfCoreResponseTests {
    /// The live Pine Valley responses (spike #295): one layout named after the course, five tees, M and F.
    @Test func theLivePineValleyResponses() throws {
        let page = try GolfCoreResponse.searchPage(try fixture("search-pine-valley"))
        #expect(page.courses == [GolfCoreResponse.SearchResult(slug: "pine-valley-golf-club-us", name: "Pine Valley Golf Club", miles: 0.4)])
        let answer = GolfCoreResponse.answer(try GolfCoreResponse.course(try fixture("course-pine-valley")))
        #expect(answer == .rated([RatedLayout(name: nil, tees: [
            RatedTee(name: "Back", gender: .men, rating: 76.6, slope: 155), RatedTee(name: "Regular", gender: .men, rating: 73.6, slope: 153),
            RatedTee(name: "Regular", gender: .women, rating: 80.1, slope: 155), RatedTee(name: "Senior", gender: .women, rating: 77.5, slope: 155),
            RatedTee(name: "Senior", gender: .men, rating: 71.9, slope: 150),
        ])]))
    }

    /// CS-RT-03, 05: several layouts keep their names; a 9-hole layout is dropped; a null gender stays nil.
    @Test func layouts() throws {
        let answer = GolfCoreResponse.answer(try GolfCoreResponse.course(try fixture("course-layouts")))
        guard case .rated(let layouts) = answer else { Issue.record("expected tees"); return }
        #expect(layouts.map(\.name) == ["No. 2", "No. 4"])
        #expect(layouts[0].tees.map(\.gender) == [.men, .men, .women] && layouts[0].tees.map(\.name) == ["Blue", "White", "White"])
        #expect(layouts[1].tees == [RatedTee(name: "Gold", gender: .men, rating: 74.9, slope: 137), RatedTee(name: "Green", gender: nil, rating: 70.2, slope: 126)])
    }

    /// CS-RT-03, CS-FB-01: only a 9-hole layout is no rating; an empty card falls back to the course's hole count.
    @Test func eighteenHoleLayouts() throws {
        #expect(GolfCoreResponse.answer(try GolfCoreResponse.course(try fixture("course-nine-hole"))) == .noRating)
        #expect(GolfCoreResponse.answer(try GolfCoreResponse.course(try fixture("course-empty-card")))
                == .rated([RatedLayout(name: nil, tees: [RatedTee(name: "White", gender: .men, rating: 71.4, slope: 128)])]))
        #expect(GolfCoreResponse.answer(GolfCoreResponse.Course(name: "X", holeCount: 9, layouts: [.init(name: nil, holes: [], tees: [
            .init(name: "White", gender: "M", rating: 35.0, slope: 113)])])) == .noRating)
        #expect(GolfCoreResponse.answer(GolfCoreResponse.Course(name: "X", holeCount: 18, layouts: nil)) == .noRating)
        #expect(GolfCoreResponse.answer(GolfCoreResponse.Course(name: "X", holeCount: 18, layouts: [.init(name: nil, holes: nil, tees: nil)])) == .noRating)
    }

    /// CS-RT-04: missing, out-of-range or two-decimal numbers are left out; unknown fields are ignored.
    @Test func badNumbersAreLeftOut() throws {
        #expect(GolfCoreResponse.answer(try GolfCoreResponse.course(try fixture("course-bad-numbers")))
                == .rated([RatedLayout(name: nil, tees: [RatedTee(name: "Green", gender: .men, rating: 70.6, slope: 124)])]))
        #expect(GolfCoreResponse.ratedTee(.init(name: "  ", gender: "M", rating: 70, slope: 120)) == nil)
        #expect(GolfCoreResponse.ratedTee(.init(name: nil, gender: "M", rating: 70, slope: 120)) == nil)
        #expect(GolfCoreResponse.ratedTee(.init(name: String(repeating: "t", count: 31), gender: "M", rating: 70, slope: 120)) == nil)
        #expect(GolfCoreResponse.ratedTee(.init(name: " Tips ", gender: "X", rating: 70, slope: 120)) == RatedTee(name: "Tips", gender: nil, rating: 70, slope: 120))
    }

    /// CS-RT-05: a layout named after the course, empty or null is the course itself.
    @Test(arguments: [(String?.none, String?.none), ("", nil), ("  ", nil), ("pine valley golf club", nil), ("No. 2", "No. 2"), (" East ", "East")])
    func layoutNames(name: String?, shown: String?) {
        #expect(GolfCoreResponse.layoutName(name, course: "Pine Valley Golf Club") == shown)
    }

    /// CS-TS-02: a changed shape is a typed error, never a crash; error bodies give their code.
    @Test func unreadableAndErrorBodies() throws {
        #expect(throws: CourseRatingFailure.unreadable) { try GolfCoreResponse.searchPage(try fixture("changed-shape")) }
        #expect(throws: CourseRatingFailure.unreadable) { try GolfCoreResponse.course(try fixture("changed-shape")) }
        #expect(GolfCoreResponse.errorCode(try fixture("error-not-found")) == "not_found")
        #expect(GolfCoreResponse.errorCode(try fixture("error-rate-limited")) == "rate_limited")
        #expect(GolfCoreResponse.errorCode(try fixture("error-quota-exceeded")) == "quota_exceeded")
        #expect(GolfCoreResponse.errorCode(try fixture("error-invalid-api-key")) == "invalid_api_key")
        #expect(GolfCoreResponse.errorCode(Data("<html>".utf8)) == nil)
    }

    /// CS-FB-02: each status and code.
    @Test(arguments: [(400, String?.none, CourseRatingFailure.badRequest), (401, "invalid_api_key", .unauthorized), (429, "rate_limited", .rateLimited),
                      (429, nil, .rateLimited), (429, "quota_exceeded", .quotaExceeded), (500, nil, .server(500)), (503, nil, .server(503)), (418, nil, .server(418))])
    func statuses(status: Int, code: String?, failure: CourseRatingFailure) {
        #expect(GolfCoreResponse.failure(status: status, code: code) == failure)
    }

    /// CS-RT-02: the nearest result within 5 miles whose name matches (equal, or one contains the other).
    @Test func matching() throws {
        let page = try GolfCoreResponse.searchPage(try fixture("search-pine-valley"))
        #expect(GolfCoreResponse.match(page, for: pineValley) == "pine-valley-golf-club-us") // OpenGolf's name contains GolfCore's
        #expect(GolfCoreResponse.match(try GolfCoreResponse.searchPage(try fixture("search-too-far")), for: pineValley) == nil)
        #expect(GolfCoreResponse.match(try GolfCoreResponse.searchPage(try fixture("search-empty")), for: pineValley) == nil)
        let named = { (name: String) in CourseDirectoryEntry(id: "x", name: name, city: "", state: "NJ", holes: nil, coordinate: pineValley.coordinate) }
        #expect(GolfCoreResponse.match(page, for: named("Heron Bay Golf Club")) == nil)
        #expect(GolfCoreResponse.match(page, for: named("Pine Valley")) == "pine-valley-golf-club-us") // GolfCore's contains OpenGolf's
        #expect(GolfCoreResponse.match(page, for: named("---")) == nil)
        for (picked, returned) in [("Hill Country Club", "Thornhill Country Club"), ("Brook Golf Club", "Stonebrook Golf Club"),
                                   ("Elm", "Elmwood"), ("Pine Valley", "Pine East Valley"), ("Pine Valley", "---")] {
            let result = GolfCoreResponse.SearchPage(courses: [.init(slug: "wrong", name: returned, miles: 2)])
            #expect(GolfCoreResponse.match(result, for: named(picked)) == nil)
            let reverse = GolfCoreResponse.SearchPage(courses: [.init(slug: "wrong", name: picked, miles: 2)])
            #expect(GolfCoreResponse.match(reverse, for: named(returned)) == nil)
        }
        let two = GolfCoreResponse.SearchPage(courses: [.init(slug: "far", name: "Pine Valley Golf Club", miles: 3.0),
                                                        .init(slug: "near", name: "Pine Valley Golf Club", miles: 0.2),
                                                        .init(slug: "unknown", name: "Pine Valley Golf Club", miles: nil)])
        #expect(GolfCoreResponse.match(two, for: pineValley) == "near")
    }

    /// CS-RT-02, 03: the request URLs.
    @Test func urls() throws {
        let search = try #require(URLComponents(url: GolfCoreResponse.searchURL(for: pineValley), resolvingAgainstBaseURL: false))
        #expect(search.host == "api.golfcore.org" && search.path == "/v1/courses")
        #expect(search.queryItems == [.init(name: "q", value: "Pine Valley Golf Club Championship"), .init(name: "near", value: "39.7876,-74.9682"),
                                      .init(name: "radius", value: "5"), .init(name: "coverage", value: "rated"), .init(name: "limit", value: "5")])
        #expect(GolfCoreResponse.courseURL(slug: "pine-valley-golf-club-us").absoluteString == "https://api.golfcore.org/v1/courses/pine-valley-golf-club-us")
    }
}

/// CS-FB-03: when GolfCore is skipped.
struct GolfCoreBackoffTests {
    private let now = Date(timeIntervalSince1970: 1_795_000_000)

    @Test func unauthorizedSkipsForTheSession() {
        var backoff = GolfCoreBackoff()
        #expect(!backoff.isSkipping(at: now))
        backoff.record(status: 401, code: "invalid_api_key", headers: [:], now: now)
        #expect(backoff.isSkipping(at: now.addingTimeInterval(365 * 86_400)))
    }

    @Test func rateLimitedSkipsUntilRetryAfter() {
        var backoff = GolfCoreBackoff()
        backoff.record(status: 429, code: "rate_limited", headers: ["retry-after": "23"], now: now)
        #expect(backoff.isSkipping(at: now.addingTimeInterval(22)) && !backoff.isSkipping(at: now.addingTimeInterval(23)))
        var noHeader = GolfCoreBackoff()
        noHeader.record(status: 429, code: nil, headers: [:], now: now)
        #expect(noHeader.retryUntil == now.addingTimeInterval(60))
    }

    @Test func quotaSkipsUntilTheReset() {
        let reset = now.addingTimeInterval(5 * 86_400)
        var backoff = GolfCoreBackoff()
        backoff.record(status: 429, code: "quota_exceeded", headers: ["x-ratelimit-reset": "\(Int(reset.timeIntervalSince1970))"], now: now)
        #expect(backoff.quotaUntil == reset && backoff.isSkipping(at: reset.addingTimeInterval(-1)) && !backoff.isSkipping(at: reset))
        var noReset = GolfCoreBackoff()
        noReset.record(status: 429, code: "quota_exceeded", headers: [:], now: now)
        #expect(noReset.quotaUntil == now.addingTimeInterval(86_400))
        var lastOne = GolfCoreBackoff()
        lastOne.record(status: 200, code: nil, headers: ["x-ratelimit-remaining": "0", "x-ratelimit-reset": "\(Int(reset.timeIntervalSince1970))"], now: now)
        #expect(lastOne.quotaUntil == reset)
        var lastOneNoReset = GolfCoreBackoff()
        lastOneNoReset.record(status: 200, code: nil, headers: ["x-ratelimit-remaining": "0"], now: now)
        #expect(lastOneNoReset.quotaUntil == now.addingTimeInterval(86_400))
        // #308's review: a 429 rate_limited that also says the quota is used up waits for the reset, not just Retry-After.
        var both = GolfCoreBackoff()
        both.record(status: 429, code: "rate_limited",
                    headers: ["retry-after": "30", "x-ratelimit-remaining": "0", "x-ratelimit-reset": "\(Int(reset.timeIntervalSince1970))"], now: now)
        #expect(both.isSkipping(at: now.addingTimeInterval(31)) && both.quotaUntil == reset)
        var later = GolfCoreBackoff(quotaUntil: reset.addingTimeInterval(3600))
        later.record(status: 200, code: nil, headers: ["x-ratelimit-remaining": "0", "x-ratelimit-reset": "\(Int(reset.timeIntervalSince1970))"], now: now)
        #expect(later.quotaUntil == reset.addingTimeInterval(3600)) // never shortened
        var plenty = GolfCoreBackoff()
        plenty.record(status: 200, code: nil, headers: ["x-ratelimit-remaining": "412"], now: now)
        #expect(plenty == GolfCoreBackoff())
    }
}

/// A transport that answers from a script and records the requests (CS-TS-03).
private actor ScriptedTransport: HTTPTransport {
    enum Reply { case status(Int, Data, [String: String]), error(Error) }
    private var replies: [Reply]
    private(set) var requests: [URLRequest] = []

    init(_ replies: [Reply]) { self.replies = replies }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        guard !replies.isEmpty else { throw URLError(.badServerResponse) }
        switch replies.removeFirst() {
        case .status(let status, let data, let headers):
            return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/2", headerFields: headers)!)
        case .error(let error):
            throw error
        }
    }
}

private final class MemoryBackoffStore: GolfCoreBackoffStore, @unchecked Sendable {
    var stored: Date?
    func quotaUntil() -> Date? { stored }
    func setQuotaUntil(_ date: Date?) { stored = date }
}

/// CS-TS-03: the live provider over a scripted transport.
struct GolfCoreCourseRatingProviderTests {
    private let clock = MovableClock(Date(timeIntervalSince1970: 1_795_000_000))
    private let store = MemoryBackoffStore()

    private func provider(_ replies: [ScriptedTransport.Reply]) -> (GolfCoreCourseRatingProvider, ScriptedTransport) {
        let transport = ScriptedTransport(replies)
        return (GolfCoreCourseRatingProvider(transport: transport, cache: CourseRatingCache(fileURL: nil, clock: clock), clock: clock,
                                             backoffStore: store), transport)
    }

    private func ok(_ name: String) throws -> ScriptedTransport.Reply { .status(200, try fixture(name), [:]) }

    @Test func searchThenCourseThenCached() async throws {
        let (provider, transport) = provider([try ok("search-pine-valley"), try ok("course-pine-valley")])
        guard case .rated(let layouts) = try await provider.ratings(for: pineValley) else { Issue.record("expected tees"); return }
        #expect(layouts.first?.tees.count == 5)
        let requests = await transport.requests
        #expect(requests.map { $0.url?.path() } == ["/v1/courses", "/v1/courses/pine-valley-golf-club-us"])
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == nil }) // CS-RT-07
        #expect(requests.allSatisfy { $0.timeoutInterval == 10 })
        _ = try await provider.ratings(for: pineValley)
        #expect(await transport.requests.count == 2) // cached: no request (CS-CA-02)
    }

    @Test func noMatchIsNoRatingAndCachedForAWeek() async throws {
        let (provider, transport) = provider([try ok("search-too-far"), try ok("search-too-far")])
        #expect(try await provider.ratings(for: pineValley) == .noRating)
        #expect(try await provider.ratings(for: pineValley) == .noRating)
        #expect(await transport.requests.count == 1)
        clock.advance(days: 7)
        #expect(try await provider.ratings(for: pineValley) == .noRating)
        #expect(await transport.requests.count == 2)
    }

    @Test func aMissingSlugIsNoRating() async throws {
        let (provider, _) = provider([try ok("search-pine-valley"), .status(404, try fixture("error-not-found"), [:])])
        #expect(try await provider.ratings(for: pineValley) == .noRating)
    }

    @Test(arguments: [(400, "", CourseRatingFailure.badRequest), (401, "error-invalid-api-key", .unauthorized), (500, "", .server(500)),
                      (429, "error-rate-limited", .rateLimited), (429, "error-quota-exceeded", .quotaExceeded)])
    func failures(status: Int, body: String, failure: CourseRatingFailure) async throws {
        let (provider, _) = provider([.status(status, body.isEmpty ? Data() : try fixture(body), ["Retry-After": "30"])])
        await #expect(throws: failure) { try await provider.ratings(for: pineValley) }
    }

    @Test func aCourseRequestCanFailToo() async throws {
        let (provider, _) = provider([try ok("search-pine-valley"), .status(503, Data(), [:])])
        await #expect(throws: CourseRatingFailure.server(503)) { try await provider.ratings(for: pineValley) }
    }

    @Test func unauthorizedSkipsLaterLookupsWithoutARequest() async throws {
        let (provider, transport) = provider([.status(401, try fixture("error-invalid-api-key"), [:])])
        await #expect(throws: CourseRatingFailure.unauthorized) { try await provider.ratings(for: pineValley) }
        await #expect(throws: CourseRatingFailure.skipped) { try await provider.ratings(for: pineValley) }
        #expect(await transport.requests.count == 1)
    }

    /// #308's review: a search that says the quota is used up stops the lookup before the second request.
    @Test func aUsedUpQuotaOnTheSearchStopsTheSecondRequest() async throws {
        let reset = clock.now.addingTimeInterval(86_400)
        let (provider, transport) = provider([.status(200, try fixture("search-pine-valley"),
                                                      ["X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "\(Int(reset.timeIntervalSince1970))"]),
                                              try ok("course-pine-valley")])
        await #expect(throws: CourseRatingFailure.skipped) { try await provider.ratings(for: pineValley) }
        #expect(await transport.requests.count == 1)
        #expect(store.stored == reset)
    }

    @Test func theQuotaBackoffIsStoredAcrossLaunches() async throws {
        let reset = clock.now.addingTimeInterval(86_400)
        let (provider, _) = provider([.status(429, try fixture("error-quota-exceeded"), ["X-RateLimit-Reset": "\(Int(reset.timeIntervalSince1970))"])])
        await #expect(throws: CourseRatingFailure.quotaExceeded) { try await provider.ratings(for: pineValley) }
        #expect(store.stored == reset)
        let (relaunched, transport) = self.provider([try ok("search-pine-valley")])
        await #expect(throws: CourseRatingFailure.skipped) { try await relaunched.ratings(for: pineValley) }
        #expect(await transport.requests.isEmpty)
    }

    @Test(arguments: [(URLError.Code.timedOut, CourseRatingFailure.timeout), (.notConnectedToInternet, .offline), (.cannotFindHost, .offline)])
    func networkErrors(code: URLError.Code, failure: CourseRatingFailure) async {
        let (provider, _) = provider([.error(URLError(code))])
        await #expect(throws: failure) { try await provider.ratings(for: pineValley) }
    }

    @Test func otherErrorsAndUnreadableBodies() async throws {
        struct Odd: Error {}
        let (odd, _) = provider([.error(Odd())])
        await #expect(throws: CourseRatingFailure.offline) { try await odd.ratings(for: pineValley) }
        let (garbled, _) = provider([try ok("changed-shape")])
        await #expect(throws: CourseRatingFailure.unreadable) { try await garbled.ratings(for: pineValley) }
        let (garbledCourse, _) = provider([try ok("search-pine-valley"), try ok("changed-shape")])
        await #expect(throws: CourseRatingFailure.unreadable) { try await garbledCourse.ratings(for: pineValley) }
    }

    @Test func theDefaultsBackoffStore() throws {
        let defaults = try #require(UserDefaults(suiteName: "GolfCoreBackoffTests"))
        defaults.removePersistentDomain(forName: "GolfCoreBackoffTests")
        let store = UserDefaultsBackoffStore(defaults: defaults)
        #expect(store.quotaUntil() == nil)
        store.setQuotaUntil(clock.now)
        #expect(UserDefaultsBackoffStore(defaults: defaults).quotaUntil() == clock.now)
        store.setQuotaUntil(nil)
        #expect(store.quotaUntil() == nil)
    }
}

/// CS-CA: the answers kept on the device.
struct CourseRatingCacheTests {
    private let clock = MovableClock(Date(timeIntervalSince1970: 1_795_000_000))
    private let rated = CourseRatingAnswer.rated([RatedLayout(name: nil, tees: [MockCourseRatingProvider.white])])

    private func file() -> URL { FileManager.default.temporaryDirectory.appending(path: "CourseRatingCache-\(UUID()).json") }

    @Test func ratedAnswersLastSixtyDaysAcrossLaunches() async {
        let url = file()
        let cache = CourseRatingCache(fileURL: url, clock: clock)
        #expect(await cache.answer(for: "pv") == nil)
        await cache.store(rated, for: "pv")
        let relaunched = CourseRatingCache(fileURL: url, clock: clock)
        #expect(await relaunched.answer(for: "pv") == rated)
        clock.advance(days: 59.9)
        #expect(await relaunched.answer(for: "pv") == rated)
        clock.advance(days: 0.2)
        #expect(await relaunched.answer(for: "pv") == nil)
    }

    @Test func noRatingLastsAWeek() async {
        let cache = CourseRatingCache(fileURL: nil, clock: clock)
        await cache.store(.noRating, for: "x")
        clock.advance(days: 6.9)
        #expect(await cache.answer(for: "x") == .noRating)
        clock.advance(days: 0.2)
        #expect(await cache.answer(for: "x") == nil)
    }

    @Test func aCorruptFileIsDiscarded() async throws {
        let url = file()
        try Data("not json".utf8).write(to: url)
        let cache = CourseRatingCache(fileURL: url, clock: clock)
        #expect(await cache.answer(for: "pv") == nil)
        #expect(!FileManager.default.fileExists(atPath: url.path()))
        await cache.store(rated, for: "pv")
        #expect(await CourseRatingCache(fileURL: url, clock: clock).answer(for: "pv") == rated)
    }

    @Test func anUnwritableFileKeepsTheAnswerInMemory() async {
        let cache = CourseRatingCache(fileURL: URL(filePath: "/nonexistent-folder/cache.json"), clock: clock)
        await cache.store(rated, for: "pv")
        #expect(await cache.answer(for: "pv") == rated)
        #expect(CourseRatingCache.liveFileURL?.lastPathComponent == "CourseRatingCache.json")
    }
}

/// CS-RT-08: the mock's answers, and the launch argument that picks one.
struct MockCourseRatingProviderTests {
    @Test func everyBehavior() async throws {
        func answer(_ behavior: MockCourseRatingProvider.Behavior) async throws(CourseRatingFailure) -> CourseRatingAnswer {
            try await MockCourseRatingProvider(behavior: behavior, delay: .zero).ratings(for: pineValley)
        }
        #expect(try await answer(.found) == .rated([RatedLayout(name: nil, tees: [MockCourseRatingProvider.white])]))
        #expect(try await answer(.tees) == .rated([RatedLayout(name: nil, tees: MockCourseRatingProvider.boardTees)]))
        #expect(try await answer(.slow) == .rated([RatedLayout(name: nil, tees: MockCourseRatingProvider.boardTees)]))
        guard case .rated(let layouts) = try await answer(.layouts) else { Issue.record("expected layouts"); return }
        #expect(layouts.map(\.name) == ["No. 2", "No. 4"])
        #expect(try await answer(.none) == .noRating)
        await #expect(throws: CourseRatingFailure.rateLimited) { try await answer(.limited) }
        await #expect(throws: CourseRatingFailure.quotaExceeded) { try await answer(.quota) }
        await #expect(throws: CourseRatingFailure.offline) { try await answer(.fail) }
    }

    @MainActor
    @Test func theLaunchArgument() {
        #expect(LaunchArguments(["app", "-uiTestMockCourseRatings", "tees"]).courseRatings == .tees)
        #expect(LaunchArguments(["app", "-uiTestMockCourseRatings", "bogus"]).courseRatings == nil)
        #expect(AppDependencies.courseRatings(for: LaunchArguments(["app"])) == nil) // live
        let mock = AppDependencies.courseRatings(for: LaunchArguments(["app", "-uiTestSeed", "freshInstall"])) as? MockCourseRatingProvider
        #expect(mock?.behavior == .fail) // a UI test never calls GolfCore
        let chosen = AppDependencies.courseRatings(for: LaunchArguments(["app", "-uiTestMockCourseRatings", "none"])) as? MockCourseRatingProvider
        #expect(chosen?.behavior == MockCourseRatingProvider.Behavior.none)
    }
}
