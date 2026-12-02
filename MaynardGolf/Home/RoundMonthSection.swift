//
//  RoundMonthSection.swift
//  MaynardGolf
//

import Foundation
import MaynardUI
import UIKit

/// One month of round rows (HOME-AR-04, PC-PR-02): a "NOVEMBER 2026" header over that month's rounds,
/// newest first. Shared by the Player card's Previous rounds and All rounds.
struct RoundMonthSection: Identifiable, Equatable, Sendable {
    /// The year and month as one number, e.g. 202611 for November 2026.
    let month: Int
    /// "NOVEMBER 2026", in caps.
    let title: String
    let rounds: [RoundSummary]

    var id: Int { month }
}

/// Groups round summaries by month (HOME-AR-04, PC-PR-02, 07). Pure, 100 % unit coverage.
enum RoundMonthGrouping {
    /// The rounds in month sections, newest month first and newest round first within each, whatever order
    /// they came in (a tie on the start is broken by id, so the order is stable).
    static func sections(_ rounds: [RoundSummary], calendar: Calendar = .current, locale: Locale = .current) -> [RoundMonthSection] {
        let sorted = rounds.sorted { ($0.startedAt, $0.id.uuidString) > ($1.startedAt, $1.id.uuidString) }
        let format = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.wide).year()
        var sections: [RoundMonthSection] = []
        for round in sorted {
            let month = calendar.component(.year, from: round.startedAt) * 100 + calendar.component(.month, from: round.startedAt)
            if let last = sections.last, last.month == month {
                sections[sections.count - 1] = RoundMonthSection(month: month, title: last.title, rounds: last.rounds + [round])
            } else {
                sections.append(RoundMonthSection(month: month, title: round.startedAt.formatted(format).uppercased(with: locale), rounds: [round]))
            }
        }
        return sections
    }

    /// How many of the rounds started in `now`'s calendar year (PC-PR-01).
    static func countThisYear(_ rounds: [RoundSummary], now: Date, calendar: Calendar = .current) -> Int {
        let year = calendar.component(.year, from: now)
        return rounds.count { calendar.component(.year, from: $0.startedAt) == year }
    }
}

extension RoundSummary {
    /// Match rows preserve sides and member order; scramble still draws one authoritative score per side (HOME-RR-04).
    /// Only best ball outlines its sides, as on the All rounds artboard; singles and scramble keep the plain wide pair.
    /// A live match with no leader has no side result, so every side gets "All square" and the row shows it once,
    /// shared, instead of no status at all.
    func rowMatchSides(avatar: (UUID, Data?) -> UIImage?) -> [RoundRow.MatchSide] {
        guard matchLine != nil else { return [] }
        let scores = rowScores(avatar: avatar)
        let bestBall = !usesTeamCards && sides.contains { $0.members.count > 1 }
        let level = sides.allSatisfy { $0.result == nil } ? MatchFormatter.sharedTag(.allSquare) : nil
        return sides.map { side in
            let ids = Set(side.members.map(\.playerID))
            return RoundRow.MatchSide(id: side.id,
                                      scores: scores.filter { usesTeamCards ? $0.id == side.cardID : ids.contains($0.id) },
                                      result: side.result ?? level, isOutlined: bestBall)
        }
    }

    /// The round's chips for the shared `RoundRow` (DS-CN-04), in card order (the row orders them by score). `avatar` gives a player's decoded photo
    /// from its owner's `AvatarCache`; it's asked only when the row draws avatars (one or two players), so a three- or
    /// four-player row decodes nothing.
    func rowScores(avatar: (UUID, Data?) -> UIImage?) -> [RoundRow.Score] {
        if usesTeamCards {
            return sides.compactMap { side in
                guard let first = side.members.first, let gross = side.gross, let cardID = side.cardID else { return nil }
                return RoundRow.Score(id: cardID, name: side.name, score: gross, color: first.color.palette,
                                      avatars: side.members.map {
                                          .init(id: $0.playerID, name: $0.firstName, color: $0.color.palette,
                                                photo: avatar($0.playerID, $0.photoData))
                                      })
            }
        }
        let showsAvatars = RoundRow.ChipLayout.forPlayers(players.count) != .tiles
        return players.map {
            RoundRow.Score(id: $0.playerID, name: $0.firstName, score: $0.gross, color: $0.color.palette,
                           photo: showsAvatars ? avatar($0.playerID, $0.photoData) : nil)
        }
    }
}
