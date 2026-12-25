import Foundation

/// An ordered match side or surviving authoritative scramble card (HOME-RR-04, RD-PL-05…08, #340).
struct RoundSideSummary: Equatable, Sendable, Identifiable {
    let id: Int
    let members: [RoundSummary.PlayerScore]
    /// Stable authoritative team-card identity for scramble history chips.
    let cardID: UUID?
    /// Only scramble owns a shared score; best ball keeps individual gross totals.
    let gross: Int?
    let net: Int?
    let result: String?
    let isWinner: Bool
    /// History uses spaced UP margins and the artboard's compact tie label (#389).
    var rowResult: String? = nil

    var name: String { MatchFormatter.sideName(members.map(\.firstName)) }
}
