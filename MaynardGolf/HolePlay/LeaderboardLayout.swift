//
//  LeaderboardLayout.swift
//  MaynardGolf
//

import Foundation

/// The bottom card's layout and score-entry rules by player count (07-hole-play §1.5, #184). Pure, 100 % unit
/// coverage (HP-DT-04).
enum LeaderboardLayout: Equatable, Sendable {
    /// One player: one card with the photo, total, full name and hole score (HP-LB-02).
    case one
    /// Two players: two cards side by side, each its own tap target (HP-LB-03).
    case two
    /// Three or four players: a 4-column grid that opens the Players page (HP-LB-04).
    case grid
    /// Match singles use two cards; best ball uses compact side cards opening Players; scramble has one score row per side.
    case matchSingles, matchPlayers, scramble

    init(playerCount: Int, format: RoundFormat, usesTeamCards: Bool) {
        if usesTeamCards && format == .match { self = .scramble }
        else if format == .match { self = playerCount <= 2 ? .matchSingles : .matchPlayers }
        else { self.init(playerCount: playerCount) }
    }

    var isMatch: Bool { self == .matchSingles || self == .matchPlayers || self == .scramble }

    init(playerCount: Int) {
        switch playerCount {
        case ...1: self = .one
        case 2: self = .two
        default: self = .grid
        }
    }

    /// Whether the panel has a Players page: only with 3–4 players. Without one, Enter score closes the panel
    /// instead of going back to it (HP-ES-02).
    var hasPlayersPage: Bool { self == .grid || self == .matchPlayers }

    /// What a tap on a player's card opens (HP-LB-07): that player's Enter score with 1–2 players, the Players
    /// page with 3–4.
    func tapTarget(card: UUID) -> BoardDestination {
        hasPlayersPage ? .players : .enterScore(card)
    }

    /// After saving, 1–2 player boards collapse to the leaderboard (#225, HP-ES-07). With 3–4 players,
    /// return to Players only while someone is unscored; otherwise collapse too (HP-PS-06).
    func pageAfterSave(nextUnscored: UUID?) -> BoardDestination {
        guard hasPlayersPage, nextUnscored != nil else { return .collapsed }
        return .players
    }
}

/// A player's running total on the bottom card (HP-LB-06, HP-DT-04).
enum LeaderboardTotal: Equatable, Sendable {
    /// No scores yet in the round: "E", whatever the to-par setting.
    case even
    /// Strokes against par on the holes scored (Settings › Show to-par scores on).
    case toPar(Int)
    /// Strokes on the holes scored (the setting off).
    case gross(Int)

    /// The total for a card's `strokes` (nil = not played) against the round's `pars`.
    init(strokes: [Int?], pars: [Int], showToPar: Bool) {
        guard strokes.contains(where: { $0 != nil }) else {
            self = .even
            return
        }
        self = showToPar ? .toPar(RoundEntry.toPar(strokes, pars: pars)) : .gross(strokes.compactMap(\.self).reduce(0, +))
    }
}
