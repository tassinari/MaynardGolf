//
//  CourseRatings.swift
//  MaynardGolf
//

import Foundation

/// Who a tee's rating is for: GolfCore rates a tee per gender, so one tee name can appear twice (CS-RT-04).
enum TeeGender: String, Codable, Equatable, Hashable, Sendable {
    case men = "M"
    case women = "F"
}

/// One rated tee the tee sheet offers (HS-FC-06): already filtered to an 18-hole layout and the WHS ranges (CS-RT-03, 04).
struct RatedTee: Codable, Equatable, Hashable, Sendable {
    /// GolfCore's name for it ("White", "Championship"), trimmed; saved as the course's tee (DM-OC-09).
    let name: String
    let gender: TeeGender?
    /// The 18-hole course rating, one decimal, 50.0…85.0.
    let rating: Double
    /// 55…155.
    let slope: Int
}

/// A rated routing at the course with its offered tees (CS-RT-05). `name` is nil for a club with one course.
struct RatedLayout: Codable, Equatable, Hashable, Sendable {
    let name: String?
    let tees: [RatedTee]
}

/// What a lookup found (CS-RT-01): tees to choose from, or nothing usable ("Rating Not Found", CS-FB-01).
enum CourseRatingAnswer: Codable, Equatable, Sendable {
    /// At least one layout, each with at least one tee.
    case rated([RatedLayout])
    case noRating
}

/// Why a lookup failed (CS-FB-02): every case ends in the rating sheet's "Could Not Connect". The cases exist for the
/// back-off (CS-FB-03), the log (CS-FB-04) and the tests.
enum CourseRatingFailure: Error, Equatable, Sendable {
    /// 400: the request was malformed.
    case badRequest
    /// 401: no key, or a bad one. GolfCore is skipped for the session.
    case unauthorized
    /// 429 `rate_limited`: skipped until `Retry-After`.
    case rateLimited
    /// 429 `quota_exceeded`, or `X-RateLimit-Remaining: 0`: skipped until `X-RateLimit-Reset`.
    case quotaExceeded
    /// A 5xx, or another status GolfCore doesn't document.
    case server(Int)
    case timeout
    /// No network, or the host couldn't be reached.
    case offline
    /// A response the mapper can't read.
    case unreadable
    /// GolfCore wasn't asked: a back-off is in force (CS-FB-03).
    case skipped
}

/// Finds the rated tees of a course picked from the list on the device (20-course-search CS-RT-01). On
/// `AppDependencies.courseRatings`; `GolfCoreCourseRatingProvider` is the live one, `MockCourseRatingProvider` the one
/// every test and preview uses (CS-RT-08). Keeping GolfCore behind this protocol keeps a later move to a server, or
/// another source, to one type (CS-PL-02).
protocol CourseRatingProviding: Sendable {
    func ratings(for course: CourseDirectoryEntry) async throws(CourseRatingFailure) -> CourseRatingAnswer
}

/// A lookup with a fixed answer, for tests, previews and `-uiTestMockCourseRatings` (CS-RT-08): no network.
struct MockCourseRatingProvider: CourseRatingProviding {
    /// The answers, named as the launch argument names them.
    enum Behavior: String, Sendable, CaseIterable {
        /// One layout, one tee.
        case found
        /// One layout with the board's five tees, White for men and women.
        case tees
        /// Two layouts.
        case layouts
        /// No rating.
        case none
        /// 429 `rate_limited`.
        case limited
        /// 429 `quota_exceeded`.
        case quota
        /// No network.
        case fail
        /// `tees`, after 1.5 s, so the activity view shows.
        case slow
    }

    let behavior: Behavior
    var delay: Duration = .milliseconds(1_500)

    /// One tee, as the Find course — choose tees board's first row.
    static let white = RatedTee(name: "White", gender: .men, rating: 70.8, slope: 130)
    /// The board's five tees, plus White for women, so the Men / Women rows show (HS-FC-06).
    static let boardTees: [RatedTee] = [
        white, RatedTee(name: "White", gender: .women, rating: 76.1, slope: 137), RatedTee(name: "Blue", gender: .men, rating: 73.0, slope: 136),
        RatedTee(name: "Yellow", gender: .men, rating: 68.9, slope: 124), RatedTee(name: "Red", gender: .women, rating: 67.4, slope: 118),
        RatedTee(name: "Black", gender: .men, rating: 74.6, slope: 141),
    ]

    func ratings(for course: CourseDirectoryEntry) async throws(CourseRatingFailure) -> CourseRatingAnswer {
        switch behavior {
        case .found: return .rated([RatedLayout(name: nil, tees: [Self.white])])
        case .tees: return .rated([RatedLayout(name: nil, tees: Self.boardTees)])
        case .layouts:
            return .rated([RatedLayout(name: "No. 2", tees: [RatedTee(name: "Blue", gender: .men, rating: 76.0, slope: 141), Self.white]),
                           RatedLayout(name: "No. 4", tees: [RatedTee(name: "Gold", gender: .men, rating: 74.9, slope: 137)])])
        case .none: return .noRating
        case .limited: throw .rateLimited
        case .quota: throw .quotaExceeded
        case .fail: throw .offline
        case .slow:
            try? await Task.sleep(for: delay)
            return .rated([RatedLayout(name: nil, tees: Self.boardTees)])
        }
    }
}
