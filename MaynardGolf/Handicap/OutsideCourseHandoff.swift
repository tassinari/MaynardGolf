//
//  OutsideCourseHandoff.swift
//  MaynardGolf
//

import Foundation

/// Carries the course a golfer just saved or picked back to Add score, which selects it (19-handicap-screen HS-AS-04,
/// #300). Find course's tee and rating sheets and Add course hand it over before popping; Add score takes it when it
/// shows again. On `AppDependencies.courseHandoff`.
///
/// *Why not watch the store:* picking a tee that's already saved (HS-FC-06) saves nothing, so Add score would see no
/// change; and a screen can't pass a value back through the router's `Destination` stack.
@MainActor
final class OutsideCourseHandoff {
    private(set) var courseID: UUID?

    /// Leaves `id` for Add score to select.
    func hand(_ id: UUID) { courseID = id }

    /// The course left for Add score, once: taking it clears it.
    func take() -> UUID? {
        defer { courseID = nil }
        return courseID
    }
}
