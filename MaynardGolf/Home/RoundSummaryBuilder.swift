//
//  RoundSummaryBuilder.swift
//  MaynardGolf
//

import Foundation

/// One round as Home's cards and rows show it (HOME-VM-05): the players' gross totals and to-par so far,
/// the hole being played, frozen net scores and derived match results (#340).
/// Shared with All rounds and the Player card's Previous rounds; stroke never has a winner.
struct RoundSummary: Equatable, Sendable, Identifiable {
    /// One player's score in the round, in card order.
    struct PlayerScore: Equatable, Sendable, Identifiable {
        /// The card's id.
        let id: UUID
        let playerID: UUID
        let firstName: String
        let color: PlayerColor
        let photoData: Data?
        /// Strokes on the holes played so far.
        let gross: Int
        /// Strokes against par on the holes played so far (DM-RE-07).
        let toPar: Int
        /// Frozen net total when handicaps are enabled (RC-CT-02, RD-PL-08).
        var net: Int? = nil
    }

    let id: UUID
    let startedAt: Date
    let holeCount: HoleCount
    let tee: Tee?
    let isComplete: Bool
    /// The first hole not every player has scored; nil once the round is finished (HOME-IPR-02).
    let currentHole: Int?
    let players: [PlayerScore]
    /// "Blue": the tee's name, from the course data (HOME-RR-03).
    let teeName: String
    /// "18 holes · Blue" (HOME-RR-03).
    let meta: String
    var sides: [RoundSideSummary] = []
    var usesTeamCards = false
    /// Match result/state on history rows; nil for stroke.
    var matchLine: String? = nil
    /// Home's live state, retained after close-out until all scores are entered.
    var liveMatchLine: String? = nil
    /// Round detail format/handicap/result line (RD-HDR-MP).
    var formatLine: String? = nil

    /// "Hole 3 of 9", the resume card’s accessibility value (HOME-IPR-02); nil for a finished round.
    var holeProgress: String? {
        currentHole.map { String(localized: "Hole \($0) of \(holeCount.rawValue)", comment: "In-progress card: the hole being played and the round's hole count, e.g. 'Hole 3 of 9'.") }
    }

    /// Consecutive holes completed by every score owner; resume still uses the first incomplete hole (#395).
    /// Before any hole is complete it names the hole being played ("On 1") rather than "Through 0" (#435).
    var throughProgress: String? {
        currentHole.map { hole in
            hole > 1
                ? String(localized: "Through \(hole - 1)", comment: "In-progress card: holes completed by every score owner, e.g. Through 7.")
                : String(localized: "On \(hole)", comment: "In-progress card: no hole is complete yet, so it names the hole being played, e.g. On 1.")
        }
    }

    /// What VoiceOver reads for a round row (HOME-RR-05): "November 8, Maynard Golf Club, 18 holes, Blue
    /// tees. Mark 77, Scottie 75."
    func accessibilityLabel(courseName: String, locale: Locale = .current, calendar: Calendar = .current) -> String {
        let day = startedAt.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.wide).day())
        let scores = usesTeamCards ? sides.compactMap { side -> String? in
            guard !side.members.isEmpty, let gross = side.gross else { return nil }
            return "\(side.name) \(gross)"
        } : players.map {
            String(localized: "\($0.firstName) \($0.gross)", comment: "Round row, VoiceOver: one player's gross score, e.g. 'Mark 77'.")
        }
        let list = scores.formatted(.list(type: .and, width: .narrow).locale(locale))
        let round = tee == nil ? String(localized: "\(day), \(courseName), \(holeCount.rawValue) holes, Mixed tees.",
                                           comment: "Round row: date, course and hole count when players used different tees.") : String(localized: "\(day), \(courseName), \(holeCount.rawValue) holes, \(teeName) tees.",
                           comment: "Round row, VoiceOver: date, course, hole count and tee, e.g. 'November 8, Maynard Golf Club, 18 holes, Blue tees.'")
        let label = list.isEmpty ? round : "\(round) \(list)."
        return matchLine.map { "\(label) \($0)." } ?? label
    }
}

/// Builds `RoundSummary`s from value snapshots (HOME-VM-05). Pure, 100 % unit coverage.
enum RoundSummaryBuilder {
    /// The summary of `round`. Cards whose player isn't in `players` are left out (only possible for a
    /// moment while a deletion syncs, DM-PL-08). Round detail requests abbreviated tied status text;
    /// Home and history keep the full live wording.
    static func summary(of round: RoundSnapshot, players: [PlayerSnapshot], course: Course, abbreviatesAllSquare: Bool = false) -> RoundSummary {
        let pars = RoundHoleBuilder.pars(course: course, holeCount: round.holeCount)
        let card = ScorecardModel(round: round, players: players, course: course, highlightsCurrentHole: false)
        let byID = Dictionary(players.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let scores: [RoundSummary.PlayerScore] = round.entries.compactMap { entry in
            guard let playerID = entry.playerID, let player = byID[playerID] else { return nil }
            return RoundSummary.PlayerScore(id: entry.id, playerID: playerID, firstName: player.firstName, color: player.color,
                                            photoData: player.photoData, gross: entry.strokes.compactMap(\.self).reduce(0, +),
                                            toPar: RoundEntry.toPar(entry.strokes, pars: pars),
                                            net: round.usesHandicaps ? card.columns.first { $0.id == entry.id }?.netTotals.total : nil)
        }
        // The course's tee name, or the tee's own ("Blue") from the same `tee.name.…` catalog keys.
        let teeName = round.teeName
        let match = card.match
        let sides: [RoundSideSummary] = match != nil || round.usesTeamCards ? [0, 1].compactMap { side in
            let ids = Set(card.columns.filter { $0.side == side }.map(\.playerID))
            let members = scores.filter { ids.contains($0.playerID) }
            guard !members.isEmpty else { return nil }
            let tag = match.flatMap { MatchFormatter.sideTag($0.state, for: side == 0 ? .a : .b) }
            let shared = match.flatMap { $0.isFinal ? MatchFormatter.sharedTag($0.state) : nil }
            return RoundSideSummary(id: side, members: members,
                                    cardID: round.usesTeamCards ? card.scoreColumns.first { $0.side == side }?.id : nil,
                                    gross: round.usesTeamCards ? card.scoreColumns.first { $0.side == side }?.totals.total ?? 0 : nil,
                                    net: round.usesTeamCards && round.usesHandicaps ? card.scoreColumns.first { $0.side == side }?.netTotals.total : nil,
                                    result: tag ?? shared, isWinner: match?.isFinal == true && tag != nil,
                                    rowResult: match.flatMap { MatchFormatter.historyTag($0.state, for: side == 0 ? .a : .b) })
        } : []
        let a = sides.first { $0.id == 0 }?.members.map(\.firstName) ?? []
        let b = sides.first { $0.id == 1 }?.members.map(\.firstName) ?? []
        let liveLine = match.map { MatchFormatter.liveLine($0, sideA: a, sideB: b, abbreviatesAllSquare: abbreviatesAllSquare) }
        let formatLine: String?
        if let liveLine {
            let team: String? = switch round.teamFormat {
            case .bestBall: String(localized: "Best ball")
            case .scramble: String(localized: "Scramble")
            case nil: nil
            }
            formatLine = [String(localized: "Match"), team, liveLine].compactMap { $0 }.joined(separator: " · ")
        } else if round.usesTeamCards {
            // A deleted opposing side does not turn scramble shares into a stroke allowance.
            formatLine = String(localized: "Scramble")
        } else if round.usesHandicaps {
            formatLine = String(localized: "Stroke · Net · \(round.allowancePercent) %", comment: "Round detail: stroke format with net scoring and the frozen handicap allowance.")
        } else { formatLine = nil }
        return RoundSummary(id: round.id, startedAt: round.startedAt, holeCount: round.holeCount, tee: round.sharedTee,
                            isComplete: round.isComplete,
                            currentHole: round.isComplete ? nil : currentHole(round.scoreRows.map(\.strokes), holeCount: round.holeCount),
                            players: scores, teeName: teeName,
                            meta: String(localized: "\(round.holeCount.rawValue) holes · \(teeName)",
                                         comment: "Round row meta: hole count and tee, e.g. '18 holes · Blue'."),
                            sides: sides, usesTeamCards: round.usesTeamCards,
                            matchLine: match.map { MatchFormatter.rowLine($0, sideA: a, sideB: b) },
                            liveMatchLine: liveLine, formatLine: formatLine)
    }

    /// The first hole where not every card has a score (HOME-IPR-02); the last hole when all are scored;
    /// hole 1 with no cards.
    static func currentHole(_ cards: [[Int?]], holeCount: HoleCount) -> Int {
        guard !cards.isEmpty else { return 1 }
        let first = (0..<holeCount.rawValue).first { hole in cards.contains { !$0.indices.contains(hole) || $0[hole] == nil } }
        return (first ?? holeCount.rawValue - 1) + 1
    }
}
