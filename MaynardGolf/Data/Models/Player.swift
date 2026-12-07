//
//  Player.swift
//  MaynardGolf
//

import Foundation
import SwiftData

extension MaynardSchemaV1 {
    /// A golfer (12-data-model §3.1).
    ///
    /// CloudKit-compatible (DM-SC-08): every stored property has a default, relationships are
    /// optional with an inverse, and `id` isn't unique-constrained (duplicates are merged after sync).
    @Model
    final class Player: SyncRecord {
        #Index<Player>([\.firstName])

        /// App-level identity (DM-PL-01); not unique-constrained, for CloudKit.
        var id: UUID = UUID()
        /// Last local write, from the repository clock; nil for pre-sync records (IC-DM-06/07).
        var modifiedAt: Date?
        /// Persisted tie-breaker shared across devices; nil on older development records (IC-DM-06).
        var syncRecordID: UUID?
        /// Trimmed, 1–30 characters (DM-PL-02). Change it through `rename(first:last:)`.
        var firstName: String = ""
        /// 0–30 characters; empty, not nil (DM-PL-03).
        var lastName: String = ""
        /// `PlayerColor` raw value (DM-PL-04), so it works in predicates and sorts. Use `color`.
        var colorRaw: String = PlayerColor.lake.rawValue
        /// The cropped square photo as JPEG, at most 1024 × 1024 px (DM-PL-05). Nil = no photo.
        @Attribute(.externalStorage) var photoData: Data?
        /// The starting index entered in Add / Edit player (DM-PL-06, #268); plus handicaps are negative. It seeds the
        /// handicap and stands in for it until the player has 3 usable rounds (HC-SRC-01). Nil = not entered. Change it through `setHandicapIndex(_:)`.
        private(set) var handicapIndex: Double?
        /// Home's featured player; changed atomically through the repository (DM-PL-11…14).
        var isMarquee: Bool = false
        /// Set on insert; breaks ties in ordering (DM-PL-07).
        var createdAt: Date = Date.now
        /// This player's cards in every round (DM-PL-08). Deleting the player deletes them.
        @Relationship(deleteRule: .cascade, inverse: \RoundEntry.player)
        var entries: [RoundEntry]? = []
        /// Scores this player posted from outside courses (DM-PL-15, #252). Deleting the player deletes them;
        /// `ModelDeletion` deletes them explicitly, because rolling back a cascaded delete crashes SwiftData.
        @Relationship(deleteRule: .cascade, inverse: \OutsideScore.player)
        var outsideScores: [OutsideScore]? = []

        init(id: UUID = UUID(), firstName: String, lastName: String = "", color: PlayerColor = .lake,
             photoData: Data? = nil, createdAt: Date = .now) {
            self.id = id
            self.syncRecordID = UUID()
            self.firstName = firstName
            self.lastName = lastName
            self.colorRaw = color.rawValue
            self.photoData = photoData
            self.createdAt = createdAt
        }

        /// The player's color; an unknown stored value reads as `.lake` (DM-EN-05).
        var color: PlayerColor {
            get { PlayerColor(storedValue: colorRaw) }
            set { colorRaw = newValue.rawValue }
        }

        /// "First Last", or just the first name when there's no last name (DM-PL-09).
        var fullName: String {
            [firstName, lastName].map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }

        /// Whether a starting index was entered (DM-PL-09).
        var hasStartingIndex: Bool { handicapIndex != nil }

        /// Sets both names after trimming; the first name must be 1–30 characters, the last 0–30 (DM-PL-02, 03).
        func rename(first: String, last: String) throws {
            let first = first.trimmingCharacters(in: .whitespacesAndNewlines)
            let last = last.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...30).contains(first.count), last.count <= 30 else { throw PlayerError.invalidName }
            firstName = first
            lastName = last
        }

        /// Sets the starting index, or clears it with nil (DM-PL-10). It must be −10.0 … 54.0 with at most
        /// one decimal; anything else throws `PlayerError.invalidHandicapIndex` and changes nothing.
        func setHandicapIndex(_ value: Double?) throws {
            guard let value else {
                handicapIndex = nil
                return
            }
            handicapIndex = try Self.validatedHandicapIndex(value)
        }

        /// The index as stored: −10.0 … 54.0 with at most one decimal, rounded to exactly one.
        static func validatedHandicapIndex(_ value: Double) throws -> Double {
            let tenths = (value * 10).rounded()
            guard value.isFinite, (-100...540).contains(tenths), abs(value * 10 - tenths) < 1e-6 else {
                throw PlayerError.invalidHandicapIndex
            }
            return tenths == 0 ? 0 : tenths / 10 // never −0.0, which could display as a plus handicap
        }

        /// Parses an index as typed by a golfer (DM-PL-06): one or two digits with an optional single
        /// decimal after a dot or a comma (a comma-decimal keyboard), and an optional sign. "+2.1" is a plus
        /// handicap, stored as −2.1. Anything else ("1e1", "0x1A", "1.25") throws `PlayerError.invalidHandicapIndex`.
        static func parseHandicapIndex(_ text: String) throws -> Double {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard trimmed.wholeMatch(of: /[+-]?\d{1,2}([.,]\d)?/) != nil,
                  let number = Double(trimmed.dropFirst(trimmed.first == "+" ? 1 : 0).replacingOccurrences(of: ",", with: ".")) else {
                throw PlayerError.invalidHandicapIndex
            }
            return try validatedHandicapIndex(trimmed.first == "+" ? -number : number)
        }
    }
}
