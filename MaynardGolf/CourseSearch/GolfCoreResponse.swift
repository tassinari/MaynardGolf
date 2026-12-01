//
//  GolfCoreResponse.swift
//  MaynardGolf
//

import Foundation

/// GolfCore's JSON as the app reads it (20-course-search CS-RT-02, 03), and the pure rules around it: matching a search
/// result to the picked course, which tees count, what a status means, and when to stop asking. Pure, 100 % unit
/// coverage against the fixtures in `MaynardGolfTests/Fixtures/GolfCore` (CS-TS-02). Unknown fields are ignored; a
/// missing required one is `unreadable`, never a crash.
enum GolfCoreResponse {
    /// `GET /v1/courses`: one page of results (CS-RT-02).
    struct SearchPage: Decodable, Equatable, Sendable {
        let courses: [SearchResult]
    }

    /// A course in a search page. Only what matching needs.
    struct SearchResult: Decodable, Equatable, Sendable {
        let slug: String
        let name: String
        /// Present when the request sent `near`.
        let miles: Double?
    }

    /// `GET /v1/courses/{slug}` (CS-RT-03). Only what the tee sheet needs.
    struct Course: Decodable, Equatable, Sendable {
        let name: String
        let holeCount: Int?
        let layouts: [Layout]?

        enum CodingKeys: String, CodingKey { case name, holeCount = "hole_count", layouts }
    }

    /// A rated routing. GolfCore names a one-course club's layout after the course, or leaves it null (spike #295).
    struct Layout: Decodable, Equatable, Sendable {
        let name: String?
        /// The reference card: its length tells an 18-hole layout (CS-RT-03).
        let holes: [Hole]?
        let tees: [Tee]?
    }

    /// A hole on the reference card; only counted.
    struct Hole: Decodable, Equatable, Sendable {
        init(from decoder: Decoder) throws {}
    }

    /// A tee as GolfCore lists it, before the filter (CS-RT-04).
    struct Tee: Decodable, Equatable, Sendable {
        let name: String?
        let gender: String?
        let rating: Double?
        let slope: Int?
    }

    /// An error body: `{ "error": "rate_limited" }` (CS-FB-02). Branch on the status and the code, never the wording.
    struct ErrorBody: Decodable, Equatable, Sendable {
        let error: String
    }

    /// GolfCore's base URL.
    static let baseURL = URL(string: "https://api.golfcore.org/v1")!
    /// The search radius around the picked course, in miles (CS-RT-02).
    static let radiusMiles = 5.0
    /// Results asked for per search (CS-RT-02).
    static let searchLimit = 5

    static func searchPage(_ data: Data) throws(CourseRatingFailure) -> SearchPage { try decode(data) }
    static func course(_ data: Data) throws(CourseRatingFailure) -> Course { try decode(data) }

    /// The error code in a body, or nil when there isn't one.
    static func errorCode(_ data: Data) -> String? { (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error }

    private static func decode<T: Decodable>(_ data: Data) throws(CourseRatingFailure) -> T {
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw .unreadable }
    }

    /// The search request (CS-RT-02): the picked course's name near its coordinate, rated courses only.
    static func searchURL(for course: CourseDirectoryEntry) -> URL {
        var components = URLComponents(url: baseURL.appending(path: "courses"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "q", value: course.name),
            URLQueryItem(name: "near", value: String(format: "%.4f,%.4f", course.coordinate.latitude, course.coordinate.longitude)),
            URLQueryItem(name: "radius", value: String(Int(radiusMiles))),
            URLQueryItem(name: "coverage", value: "rated"),
            URLQueryItem(name: "limit", value: String(searchLimit)),
        ]
        return components.url!
    }

    /// The ratings request (CS-RT-03).
    static func courseURL(slug: String) -> URL {
        baseURL.appending(path: "courses").appending(path: slug)
    }

    // MARK: Matching (GolfCoreMatch, CS-RT-02)

    /// The slug of the nearest result within `radiusMiles` whose name matches the picked course's: the same words, or
    /// one name's complete word list appearing as a contiguous run in the other's ("Stow Acres" and "Stow Acres Country Club"). Nil: no rating.
    static func match(_ page: SearchPage, for course: CourseDirectoryEntry) -> String? {
        let picked = CourseDirectory.words(course.name)
        let candidates: [(slug: String, miles: Double)] = page.courses.compactMap { result in
            let name = CourseDirectory.words(result.name)
            guard let miles = result.miles, miles <= radiusMiles, !name.isEmpty, !picked.isEmpty,
                  containsRun(picked, in: name) || containsRun(name, in: picked) else { return nil }
            return (result.slug, miles)
        }
        return candidates.min { $0.miles < $1.miles }?.slug
    }

    /// Whether a complete word list occurs contiguously, preserving word boundaries (CS-RT-02).
    private static func containsRun(_ words: [String], in name: [String]) -> Bool {
        guard words.count <= name.count else { return false }
        return (0...(name.count - words.count)).contains { start in
            name[start..<(start + words.count)].elementsEqual(words)
        }
    }

    // MARK: Which tees count (CS-RT-03…05)

    /// The offered layouts: 18-hole layouts (an 18-hole card, or no card and an 18-hole course) with their tees that
    /// have both numbers in the WHS ranges and a usable name. Layouts left with no tee are dropped; none left is
    /// `.noRating` (CS-FB-01).
    static func answer(_ course: Course) -> CourseRatingAnswer {
        let layouts: [RatedLayout] = (course.layouts ?? []).compactMap { layout in
            let holes = layout.holes ?? []
            guard holes.count == 18 || (holes.isEmpty && course.holeCount == 18) else { return nil }
            let tees = (layout.tees ?? []).compactMap(ratedTee)
            return tees.isEmpty ? nil : RatedLayout(name: layoutName(layout.name, course: course.name), tees: tees)
        }
        return layouts.isEmpty ? .noRating : .rated(layouts)
    }

    /// A tee the app can save, or nil (CS-RT-04): a name (DM-OC-09), a rating with at most one decimal in 50.0…85.0 and
    /// a slope in 55…155.
    static func ratedTee(_ tee: Tee) -> RatedTee? {
        guard let rawName = tee.name, let rating = tee.rating, let slope = tee.slope,
              let name = try? OutsideScoreRules.teeName(rawName), !name.isEmpty,
              let rating = try? OutsideScoreRules.courseRating(rating),
              let slope = try? OutsideScoreRules.slope(slope) else { return nil }
        return RatedTee(name: name, gender: tee.gender.flatMap(TeeGender.init(rawValue:)), rating: rating, slope: slope)
    }

    /// A layout's name to show (CS-RT-05): nil when null, empty or the course's own name.
    static func layoutName(_ name: String?, course: String) -> String? {
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              CourseDirectory.normalize(name) != CourseDirectory.normalize(course) else { return nil }
        return name
    }

    // MARK: Statuses and back-off (CS-FB)

    /// A non-200 status as a failure (CS-FB-02). 404 isn't one: it's no rating, and the caller handles it.
    static func failure(status: Int, code: String?) -> CourseRatingFailure {
        switch status {
        case 400: .badRequest
        case 401: .unauthorized
        case 429: code == "quota_exceeded" ? .quotaExceeded : .rateLimited
        default: .server(status)
        }
    }
}

/// When to stop asking GolfCore (CS-FB-03): until `Retry-After` after `rate_limited`, until `X-RateLimit-Reset` after
/// `quota_exceeded` or `X-RateLimit-Remaining: 0`, and for the session after a 401. Pure; the provider keeps one and
/// stores `quotaUntil` on the device so it holds across launches.
struct GolfCoreBackoff: Equatable, Sendable {
    var retryUntil: Date?
    var quotaUntil: Date?
    var unauthorized = false

    /// Whether a lookup at `now` skips GolfCore.
    func isSkipping(at now: Date) -> Bool {
        unauthorized || (retryUntil.map { now < $0 } ?? false) || (quotaUntil.map { now < $0 } ?? false)
    }

    /// Learns from a response: its status, error code and rate-limit headers (`Retry-After` seconds,
    /// `X-RateLimit-Remaining`, `X-RateLimit-Reset` Unix seconds).
    mutating func record(status: Int, code: String?, headers: [String: String], now: Date) {
        let reset = headers["x-ratelimit-reset"].flatMap(Double.init).map { Date(timeIntervalSince1970: $0) }
        let quotaEnd = reset ?? now.addingTimeInterval(24 * 3600)
        switch (status, code) {
        case (401, _):
            unauthorized = true
        case (429, "quota_exceeded"):
            quotaUntil = quotaEnd
        case (429, _):
            retryUntil = now.addingTimeInterval(headers["retry-after"].flatMap(Double.init) ?? 60)
        default:
            break
        }
        // A used-up quota counts on any response, a 429 `rate_limited` too, not only on a 200 (#308's review).
        if headers["x-ratelimit-remaining"].flatMap(Int.init) == 0 { quotaUntil = max(quotaUntil ?? quotaEnd, quotaEnd) }
    }
}
