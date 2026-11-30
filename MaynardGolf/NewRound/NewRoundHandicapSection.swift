import Foundation

/// Arranges shared PlayingHandicaps results for the three setup tables (NR-HC-02…05).
/// Arithmetic stays in PlayingHandicaps; the screen receives ordered rows and side totals.
struct NewRoundHandicapSection: Equatable, Sendable {
    /// Off has no rows or allowance control; singles use the individual match columns (NR-HC-02).
    enum Mode: Equatable, Sendable { case off, stroke, match, scramble }

    /// One scramble side, retaining card order and a single team/zeroed result (NR-HC-05).
    struct Side: Equatable, Sendable, Identifiable {
        let id: PlayingHandicaps.Side
        let rows: [PlayingHandicaps.PlayerResult]
        let team: PlayingHandicaps.TeamResult

        var shareCaption: String {
            switch rows.count {
            case 1: String(localized: "Full handicap", comment: "Scramble share rule for a solo side.")
            case 2: String(localized: "Team handicap = 35% low + 15% high", comment: "Two-player scramble share rule.")
            default: String(localized: "Team handicap = 20% low + 15% middle + 10% high", comment: "Three-player scramble share rule.")
            }
        }
    }

    let mode: Mode
    let rows: [PlayingHandicaps.PlayerResult]
    let sides: [Side]
    var showsAllowance: Bool { mode == .stroke || mode == .match }
    /// The tables and Override need a player: with none picked yet they'd be an empty header and an empty sheet.
    var showsPlayers: Bool { !rows.isEmpty }
    /// Only players still getting no strokes: a Strokes override gives a player without an index strokes (NR-HC-06).
    var noIndexCaption: String? {
        rows.contains { $0.hasNoIndex && $0.override == nil }
            ? String(localized: "Players without an index get no strokes. Use Override to set them.", comment: "New round: explains missing handicap indexes.") : nil
    }

    init(enabled: Bool, format: RoundFormat, calculation: PlayingHandicaps) {
        mode = !enabled ? .off : !calculation.teams.isEmpty ? .scramble : format == .stroke ? .stroke : .match
        rows = enabled ? calculation.players : []
        sides = enabled ? calculation.teams.map { team in
            Side(id: team.side, rows: calculation.players.filter { $0.side == team.side }, team: team)
        } : []
    }
}
