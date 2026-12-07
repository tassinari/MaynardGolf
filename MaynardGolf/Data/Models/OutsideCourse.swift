//
//  OutsideCourse.swift
//  MaynardGolf
//

import Foundation
import SwiftData

extension MaynardSchemaV1 {
    /// One tee of a course other than Maynard Golf Club, saved so scores played there count toward the handicap
    /// (12-data-model §3.4, #252, #296). "Pine Valley Golf Club, White tees" and "…, Blue tees" are two courses.
    /// Shared by every player, synced like the rest of the user's data, and kept until the user deletes it.
    ///
    /// CloudKit-compatible (DM-SC-08): every stored property has a default, the relationship is optional with
    /// an inverse, and nothing is unique-constrained. `OutsideScoreRepository` keeps name and tee unique when
    /// adding (DM-OC-03); a sync conflict can still bring in two the same, and both stay.
    @Model
    final class OutsideCourse: SyncRecord {
        /// App-level identity (DM-OC-01); not unique-constrained, for CloudKit.
        var id: UUID = UUID()
        /// Last local write, from the repository clock; nil for pre-sync records (IC-DM-06/07).
        var modifiedAt: Date?
        /// Persisted tie-breaker shared across devices; nil on older development records (IC-DM-06).
        var syncRecordID: UUID?
        /// Trimmed, 1–60 characters (DM-OC-02).
        var name: String = ""
        /// The tee played, as named on the scorecard or by GolfCore ("White", "Championship"), trimmed, at most
        /// 30 characters; empty when unknown (DM-OC-09). Shown as "{tee} tees".
        var teeName: String = ""
        /// The 18-hole course rating, 50.0 … 85.0 with one decimal (DM-OC-04).
        var courseRating: Double = 72.0
        /// The slope rating, 55 … 155 (DM-OC-05).
        var slope: Int = OutsideScoreRules.standardSlope
        /// Set on insert; breaks ties in ordering (DM-OC-06).
        var createdAt: Date = Date.now
        /// Scores posted here (DM-OC-07). Deleting the course leaves them, with the name, rating and slope they
        /// copied (DM-OS-06).
        @Relationship(deleteRule: .nullify, inverse: \OutsideScore.course)
        var scores: [OutsideScore]? = []

        init(id: UUID = UUID(), name: String, teeName: String = "", courseRating: Double, slope: Int, createdAt: Date = .now) {
            self.id = id
            self.syncRecordID = UUID()
            self.name = name
            self.teeName = teeName
            self.courseRating = courseRating
            self.slope = slope
            self.createdAt = createdAt
        }
    }
}
