//
//  Snapshots.swift
//  MaynardGolf
//

import Foundation

/// A `Sendable` copy of a `Player`, for work off the main actor (DM-SN-01, DM-SC-07): handicap
/// calculation, the PDF renderer, previews and the background store. Never stored.
struct PlayerSnapshot: Equatable, Hashable, Sendable, Identifiable {
    let id: UUID
    let firstName: String
    let lastName: String
    let color: PlayerColor
    let photoData: Data?
    /// The starting index entered in Add / Edit player (DM-PL-06, #268).
    let handicapIndex: Double?
    let createdAt: Date
    /// Home display preference, also carried across actors (DM-SN-01).
    let isMarquee: Bool

    /// "Mark Tassinari", trimmed; the first name alone when there's no last name (DM-PL-09).
    var fullName: String {
        [firstName, lastName].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    init(_ player: Player) {
        id = player.id
        firstName = player.firstName
        lastName = player.lastName
        color = player.color
        photoData = player.photoData
        handicapIndex = player.handicapIndex
        createdAt = player.createdAt
        isMarquee = player.isMarquee
    }
}

/// A `Sendable` copy of a `Round` and its cards (DM-SN-01). Never stored.
struct RoundSnapshot: Equatable, Hashable, Sendable, Identifiable {
    /// An authoritative gross card for consumers (DM-SN-04, DM-RD-19). Side names are composed by the
    /// screen's formatter from these player IDs, which preserve card order. Archived empty sides stay stored.
    struct ScoreRow: Equatable, Hashable, Sendable, Identifiable {
        let id: UUID
        let side: Int?
        let playerIDs: [UUID]
        let strokes: [Int?]
        let handicapStrokes: Int?
    }

    /// One card: whose it is, its column and its scores.
    struct Entry: Equatable, Hashable, Sendable, Identifiable {
        let id: UUID
        let playerID: UUID?
        let cardPosition: Int
        let strokes: [Int?]
        let tee: Tee
        let side: Int?
        let handicapIndexUsed: Double?
        let handicapSource: PlayerHandicap.Source
        let courseHandicap: Int?
        let handicapStrokes: Int?
        let strokesOverridden: Bool
        let indexOverridden: Bool

        init(_ entry: RoundEntry) {
            id = entry.id
            playerID = entry.player?.id
            cardPosition = entry.cardPosition
            strokes = entry.strokes
            tee = entry.tee
            side = entry.side
            handicapIndexUsed = entry.handicapIndexUsed
            handicapSource = PlayerHandicap.Source(rawValue: entry.handicapSourceRaw) ?? .none
            courseHandicap = entry.courseHandicap
            handicapStrokes = entry.handicapStrokes
            strokesOverridden = entry.strokesOverridden
            indexOverridden = entry.indexOverridden
        }
    }

    let id: UUID
    let courseID: String
    let holeCount: HoleCount
    let format: RoundFormat
    let effectiveFormat: RoundFormat
    let teamFormat: TeamFormat?
    let usesHandicaps: Bool
    let allowancePercent: Int
    let referenceSide: Int?
    let teams: [TeamSnapshot]
    let startedAt: Date
    let finishedAt: Date?
    let currentHole: Int
    /// Trash membership travels with the round across actors (#224).
    let deletedAt: Date?
    let weather: WeatherSnapshot?
    /// In card order.
    let entries: [Entry]

    init(_ round: Round) {
        id = round.id
        courseID = round.courseID
        holeCount = round.holeCount
        format = round.format
        effectiveFormat = round.effectiveFormat
        teamFormat = round.teamFormat
        usesHandicaps = round.usesHandicaps
        allowancePercent = round.allowancePercent
        referenceSide = round.referenceSide
        teams = round.sortedTeams.map(TeamSnapshot.init)
        startedAt = round.startedAt
        finishedAt = round.finishedAt
        currentHole = round.currentHole
        deletedAt = round.deletedAt
        weather = round.weather
        entries = round.sortedEntries.map(Entry.init)
    }

    var isComplete: Bool { finishedAt != nil }
    /// Storage ownership is frozen even when a side's deletion changes effective display (DM-RE-14).
    var usesTeamCards: Bool { format == .match && teamFormat == .scramble }
    var isScramble: Bool { usesTeamCards && effectiveFormat == .match }
    /// Individual index and performance stats exclude every original scramble, including solo sides and
    /// rounds whose effective display format fell back after player deletion (MP-FMT-09, HC-CA-15, #323).
    var isIndividualScoreEligible: Bool { !usesTeamCards }

    /// One row per entry for individual balls, or per surviving scramble side. A side-less scramble
    /// therefore exposes the surviving team's original gross card as one stroke-style row (DM-RD-19).
    var scoreRows: [ScoreRow] {
        if usesTeamCards {
            return teams.compactMap { team in
                let players = entries.filter { $0.side == team.side }.compactMap(\.playerID)
                guard !players.isEmpty else { return nil }
                return ScoreRow(id: team.id, side: team.side, playerIDs: players,
                                strokes: team.strokes, handicapStrokes: team.handicapStrokes)
            }
        }
        return entries.map { entry in
            ScoreRow(id: entry.id, side: entry.side, playerIDs: [entry.playerID].compactMap(\.self),
                     strokes: entry.strokes, handicapStrokes: entry.handicapStrokes)
        }
    }
    var sharedTee: Tee? {
        let tees = Set(entries.map(\.tee))
        return tees.count == 1 ? tees.first : nil
    }
    /// Shared tee text is derived; individual entries remain authoritative (MP-FMT-05).
    var teeName: String { sharedTee?.localizedName ?? String(localized: "Mixed tees", comment: "A round whose players use different tees.") }

}

/// A `Sendable` copy of an `OutsideCourse` (DM-SN-03, #252). Never stored.
struct OutsideCourseSnapshot: Equatable, Hashable, Sendable, Identifiable {
    let id: UUID
    let name: String
    /// Empty when unknown (DM-OC-09).
    let teeName: String
    /// The 18-hole rating (DM-OC-04).
    let courseRating: Double
    let slope: Int
    let createdAt: Date

    init(_ course: OutsideCourse) {
        id = course.id
        name = course.name
        teeName = course.teeName
        courseRating = course.courseRating
        slope = course.slope
        createdAt = course.createdAt
    }
}

/// A `Sendable` copy of an `OutsideScore` (DM-SN-03, #252), what the handicap calculation reads. Never stored.
struct OutsideScoreSnapshot: Equatable, Hashable, Sendable, Identifiable {
    let id: UUID
    let playerID: UUID?
    /// Nil once the course is gone; the copied name, rating and slope stay (DM-OS-06).
    let courseID: UUID?
    let courseName: String
    /// The course's tee when saved; empty when it had none (DM-OS-06).
    let teeName: String
    let courseRating: Double
    let slope: Int
    let gross: Int
    let holeCount: HoleCount
    let playedOn: Date
    let createdAt: Date

    init(_ score: OutsideScore) {
        id = score.id
        playerID = score.player?.id
        courseID = score.course?.id
        courseName = score.courseName
        teeName = score.teeName
        courseRating = score.courseRating
        slope = score.slope
        gross = score.gross
        holeCount = score.holeCount
        playedOn = score.playedOn
        createdAt = score.createdAt
    }
}

/// The frozen side score and handicap inputs carried across actors (DM-SN-04, DM-TM, #319).
struct TeamSnapshot: Equatable, Hashable, Sendable, Identifiable {
    let id: UUID
    let side: Int
    let strokes: [Int?]
    let handicapStrokes: Int?

    init(_ team: RoundTeam) {
        id = team.id
        side = team.side
        strokes = team.strokes
        handicapStrokes = team.handicapStrokes
    }
}
