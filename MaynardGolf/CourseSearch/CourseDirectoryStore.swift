//
//  CourseDirectoryStore.swift
//  MaynardGolf
//

import Foundation
import OSLog

/// Searches the course list on the device (20-course-search CS-SR-05). On `AppDependencies.courseDirectory`; tests and
/// previews inject `StaticCourseDirectory` with a small fixture list.
protocol CourseDirectorySearching: Sendable {
    /// Up to 20 courses for `query`, ranked (CS-SR-01…03); `near` only when location is already allowed.
    func search(_ query: String, near: Coordinate?) async throws -> [CourseDirectoryEntry]
    /// Builds the index ahead of the first keystroke (Find course calls it when it opens).
    func prepare() async throws
}

/// The bundled course list (CS-DIR-02, CS-SR-05): inflated, parsed and indexed once, off the main actor, on first use.
/// The list changes only with app releases (CS-DIR-03); there's no download.
actor BundleCourseDirectory: CourseDirectorySearching {
    /// The resource `tools/make-course-directory.py` writes.
    static let resourceName = "CourseDirectory.tsv"
    static let resourceExtension = "deflate"

    private let bundle: Bundle
    private let home: Coordinate?
    private var directory: CourseDirectory?
    private let log = Logger(subsystem: "MaynardGolf", category: "CourseSearch")

    /// `home` is the course data's coordinate (X-16): courses there are left out (CS-DIR-04).
    init(bundle: Bundle = .main, home: Coordinate?) {
        self.bundle = bundle
        self.home = home
    }

    func search(_ query: String, near: Coordinate?) async throws -> [CourseDirectoryEntry] {
        try loaded().search(query, near: near)
    }

    func prepare() async throws {
        _ = try loaded()
    }

    private func loaded() throws -> CourseDirectory {
        if let directory { return directory }
        guard let url = bundle.url(forResource: Self.resourceName, withExtension: Self.resourceExtension) else {
            log.error("The course list isn't in the app bundle")
            throw CourseDirectoryError.unreadable
        }
        do {
            let directory = CourseDirectory(entries: try CourseDirectory.decode(Data(contentsOf: url)), excludingNear: home)
            self.directory = directory
            return directory
        } catch {
            log.error("The course list couldn't be read: \(String(describing: error), privacy: .public)")
            throw error
        }
    }
}

/// An in-memory course list, for tests and previews (TS-VS-05): no bundle, no file.
struct StaticCourseDirectory: CourseDirectorySearching {
    let directory: CourseDirectory

    init(_ entries: [CourseDirectoryEntry], excludingNear home: Coordinate? = nil) {
        directory = CourseDirectory(entries: entries, excludingNear: home)
    }

    func search(_ query: String, near: Coordinate?) async throws -> [CourseDirectoryEntry] {
        directory.search(query, near: near)
    }

    func prepare() async throws {}
}

#if DEBUG
extension CourseDirectoryEntry {
    /// A small list for tests and previews, shaped like the board's results: three "Pine" courses, a city match
    /// (Hudson), a diacritic, and Maynard next to the home course (left out when excluded).
    static let fixtures: [CourseDirectoryEntry] = [
        .init(id: "a1", name: "Pine Needles Lodge & Golf Club", city: "Southern Pines", state: "NC", holes: 18, coordinate: Coordinate(latitude: 35.1694, longitude: -79.4062)),
        .init(id: "a2", name: "Pine Valley Golf Club", city: "Pine Valley", state: "NJ", holes: 18, coordinate: Coordinate(latitude: 39.7920, longitude: -74.9722)),
        .init(id: "a3", name: "Pinehurst Resort No. 2", city: "Pinehurst", state: "NC", holes: 18, coordinate: Coordinate(latitude: 35.1951, longitude: -79.4695)),
        .init(id: "a4", name: "Cedar Ridge Golf Course", city: "Hudson", state: "MA", holes: 18, coordinate: Coordinate(latitude: 42.3912, longitude: -71.5662)),
        .init(id: "a5", name: "Heron Bay Golf Club", city: "Coral Springs", state: "FL", holes: 18, coordinate: Coordinate(latitude: 26.3040, longitude: -80.2643)),
        .init(id: "a6", name: "Stow Acres Country Club", city: "Stow", state: "MA", holes: 36, coordinate: Coordinate(latitude: 42.4185, longitude: -71.5233)),
        .init(id: "a7", name: "Ève Golf Links", city: "", state: "VT", holes: nil, coordinate: Coordinate(latitude: 44.2601, longitude: -72.5754)),
        .init(id: "a9", name: "St. Mary's", city: "Boston", state: "MA", holes: 18, coordinate: Coordinate(latitude: 42.36, longitude: -71.06)),
        .init(id: "a10", name: "O'Neill", city: "Boston", state: "MA", holes: 18, coordinate: Coordinate(latitude: 42.36, longitude: -71.06)),
        .init(id: "a8", name: "Maynard Golf Course", city: "Maynard", state: "MA", holes: 9, coordinate: Coordinate(latitude: 42.44322, longitude: -71.44873)),
    ]
}
#endif
