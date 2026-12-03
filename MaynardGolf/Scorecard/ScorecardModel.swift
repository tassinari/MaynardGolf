//
//  ScorecardModel.swift
//  MaynardGolf
//

import Foundation
import MaynardUI

/// Everything a scorecard table shows, from one round (SC-BH-03): one column per player in card order,
/// the rows (holes, then OUT / IN / TOT), each player's running to-par, the round's par, how many holes
/// everyone has finished and the current hole. A pure transform of value snapshots, so it's tested
/// without a store and reused unchanged by the live Scorecard, Round detail and the PDF (SC-BH-04).
struct ScorecardModel: Equatable, Sendable {
    /// One player's column (SC-PT-02).
    struct Column: Equatable, Sendable, Identifiable {
        /// The card's id (not the player's), so the column keeps a stable identity even if the same player
        /// somehow has two cards.
        let id: UUID
        let playerID: UUID
        let firstName: String
        let color: PlayerColor
        let photoData: Data?
        /// One score per hole of the round, nil = not played.
        let scores: [Int?]
        /// Strokes against par on the holes played so far (the header's `ToParText`).
        let toPar: Int
        /// OUT / IN / TOT; OUT and IN are nil for a 9-hole round, and a sum is nil until it has a score.
        let totals: ScoreFormatter.Totals
        let side: Int?
        let handicapStrokes: Int?
        let members: [PlayerSnapshot]
        let span: Int
        let isTeam: Bool
        let holeStrokes: [Int]
        let netScores: [Int?]
        let netTotals: ScoreFormatter.Totals
        /// Stable UI suffix distinguishes authoritative side cells from individual player cells (SC-PT-MP-02).
        var displayID: String { isTeam ? "side.\(side == 1 ? "b" : "a")" : playerID.uuidString }
    }

    /// One real score cell, shared by the table and print builder (SC-PT-HC-02).
    struct Cell: Equatable, Sendable {
        let gross: Int?
        let net: Int?
        let strokes: Int
        let isWinning: Bool
        var dots: Int { max(0, strokes) }
    }

    /// Display-only columns. A merged side spans its real members' positions, never fabricated cards.
    enum PortraitSlot: Equatable, Sendable, Identifiable {
        case score(UUID, span: Int), match, blank(Int)
        var id: String {
            switch self {
            case .score(let id, _): "score.\(id)"
            case .match: "match"
            case .blank(let n): "blank.\(n)"
            }
        }
        var span: Int { if case .score(_, let span) = self { span } else { 1 } }
    }

    /// A total row's segment; the raw value is its identifier part (`scorecard.total.out.{id}`).
    enum Segment: String, Equatable, Hashable, Sendable {
        case out, `in`, tot, net
    }

    /// A table row, top to bottom in portrait (left to right in landscape).
    enum Row: Equatable, Sendable, Identifiable {
        /// A hole: its number in the round, its par and one score per column.
        case hole(number: Int, par: Int, scores: [Int?], isCurrent: Bool)
        /// A total row: the segment, its par and one sum per column (nil shows "–", SC-PT-06).
        case total(Segment, par: Int, sums: [Int?])

        var id: String {
            switch self {
            case .hole(let number, _, _, _): "hole.\(number)"
            case .total(let segment, _, _): "total.\(segment.rawValue)"
            }
        }
    }

    let holeCount: HoleCount
    /// The round's par: 35 for nine holes, 70 for eighteen at Maynard (SC-HDR-03).
    let par: Int
    /// Holes where every player has a score (SC-HDR-03).
    let thru: Int
    /// The hole being played, highlighted (SC-PT-04, SC-LS-03); nil for a finished round, so Round
    /// detail and the PDF show no highlight.
    let currentHole: Int?
    let startedAt: Date
    let weather: WeatherSnapshot?
    let columns: [Column]
    /// Portrait always reserves four positions; nil is a blank column, never a fake player or score (#204).
    static let playerSlotCount = 4
    /// Display padding shared by live and compact portrait tables; real columns remain unpadded.
    var playerSlots: [Column?] {
        (0..<Self.playerSlotCount).map { columns.indices.contains($0) ? columns[$0] : nil }
    }
    /// Authoritative individual or team cards, in side then card order; never padded.
    let scoreColumns: [Column]
    let displayRows: [Row]
    let usesHandicaps: Bool
    let usesTeamCards: Bool
    let match: MatchScoring?
    let holeNumbers: [Int]
    let holeHandicaps: [Int]

    var portraitSlots: [PortraitSlot] {
        var result: [PortraitSlot] = []
        if match != nil {
            result += scoreColumns.filter { $0.side == 0 }.map { .score($0.id, span: $0.span) }
            result.append(.match)
            result += scoreColumns.filter { $0.side == 1 }.map { .score($0.id, span: $0.span) }
        } else { result = scoreColumns.map { .score($0.id, span: $0.span) } }
        let occupied = scoreColumns.reduce(0) { $0 + $1.span }
        result += (0..<max(Self.playerSlotCount - occupied, 0)).map(PortraitSlot.blank)
        return result
    }

    func handicap(for hole: Int) -> Int? { holeNumbers.firstIndex(of: hole).map { holeHandicaps[$0] } }

    /// Signed net metadata and a net-based contributing winner (SC-PT-HC-02, MP-SC).
    func cell(column id: UUID, hole: Int) -> Cell? {
        guard let column = scoreColumns.first(where: { $0.id == id }), let index = holeNumbers.firstIndex(of: hole) else { return nil }
        let strokes = column.holeStrokes[index]
        var wins = false
        if let match, case .won(let side) = match.holes[index].result, column.side == side.rawValue,
           let net = column.netScores[index] {
            wins = net == scoreColumns.filter { $0.side == side.rawValue }.compactMap { $0.netScores[index] }.min()
        }
        return Cell(gross: column.scores[index], net: usesHandicaps && strokes != 0 ? column.netScores[index] : nil,
                    strokes: strokes, isWinning: wins)
    }

    var referenceName: String {
        guard let match else { return "" }
        return MatchFormatter.sideName(scoreColumns.filter { $0.side == match.referenceSide.rawValue }.flatMap { $0.members.map(\.firstName) })
    }

    /// Numeric direction for semantic colors, independent of localized margin/result text (SC-PT-MP-01).
    func matchMargin(for row: Row) -> Int? {
        guard let match else { return nil }
        switch row {
        case .hole(let number, _, _, _): return holeNumbers.firstIndex(of: number).flatMap { match.holes[$0].margin }
        case .total(let segment, _, _):
            guard segment != .net else { return nil }
            if segment == .tot { return match.margin }
            let end = segment == .out ? min(9, match.holes.count) : match.holes.count
            let start = segment == .out ? 0 : min(9, end)
            guard match.holes[start..<end].contains(where: { $0.result != .undecided }) else { return nil }
            return match.holes.prefix(end).compactMap(\.margin).last
        }
    }

    /// Undecided holes show a dot; holes after close-out are empty. Last-hole totals keep the reference-side direction.
    func matchText(for row: Row) -> String? {
        guard let match else { return nil }
        switch row {
        case .hole(let number, _, _, _):
            guard let index = holeNumbers.firstIndex(of: number) else { return nil }
            if let margin = match.holes[index].margin { return MatchFormatter.scorecard(margin: margin) }
            if match.isFinal, let closed = match.holes.lastIndex(where: { $0.margin != nil }), index > closed { return "" }
            return "·"
        case .total(let segment, _, _):
            if segment == .net { return "" }
            if segment == .tot {
                // A result chip names its winner; this column names the reference side.
                // Keep a last-hole loss DN, just like its running margins and semantic color.
                if case .wonOnLast = match.state { return MatchFormatter.scorecard(margin: match.margin) }
                return MatchFormatter.result(match.state) ?? MatchFormatter.scorecard(margin: match.margin)
            }
            let end = segment == .out ? min(9, match.holes.count) : match.holes.count
            let start = segment == .out ? 0 : min(9, end)
            guard match.holes[start..<end].contains(where: { $0.result != .undecided }),
                  let margin = match.holes.prefix(end).compactMap(\.margin).last else { return "·" }
            return MatchFormatter.scorecard(margin: margin)
        }
    }

    let rows: [Row]

    /// Builds the card. `players` may hold anyone; each card is matched to its player by id. A card whose
    /// player isn't there (only possible for a moment while a deletion syncs, since deleting a player
    /// deletes their cards, DM-PL-08) is left out rather than shown nameless.
    init(round: RoundSnapshot, players: [PlayerSnapshot], course: Course, highlightsCurrentHole: Bool = true) {
        let holes = RoundHoleBuilder.holes(course: course, holeCount: round.holeCount)
        let pars = holes.map(\.par)
        let byID = Dictionary(players.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func column(id: UUID, members: [PlayerSnapshot], scores raw: [Int?], side: Int?, strokes: Int?, span: Int, isTeam: Bool) -> Column? {
            guard let player = members.first else { return nil }
            let scores = Self.normalized(raw, count: holes.count)
            let allocation = StrokeAllocation(grossScores: scores, holes: holes, handicapStrokes: round.usesHandicaps ? strokes : nil)
            return Column(id: id, playerID: player.id, firstName: isTeam ? MatchFormatter.sideName(members.map(\.firstName)) : player.firstName,
                          color: player.color, photoData: player.photoData, scores: scores,
                          toPar: RoundEntry.toPar(scores, pars: pars), totals: ScoreFormatter.totals(scores), side: side, handicapStrokes: round.usesHandicaps ? strokes : nil,
                          members: members, span: span, isTeam: isTeam, holeStrokes: allocation.strokes,
                          netScores: allocation.netScores, netTotals: allocation.totals)
        }
        let columns: [Column] = round.entries.compactMap { entry in
            let members = entry.playerID.flatMap { byID[$0] }.map { [$0] } ?? []
            return column(id: entry.id, members: members, scores: entry.strokes, side: entry.side,
                          strokes: entry.handicapStrokes, span: 1, isTeam: false)
        }
        let scoreColumns: [Column] = round.usesTeamCards ? round.scoreRows.compactMap { row in
            column(id: row.id, members: row.playerIDs.compactMap { byID[$0] }, scores: row.strokes, side: row.side,
                   strokes: row.handicapStrokes, span: row.playerIDs.count, isTeam: true)
        } : (round.effectiveFormat == .match ? columns.filter { $0.side == 0 } + columns.filter { $0.side == 1 } : columns)
        usesHandicaps = round.usesHandicaps
        usesTeamCards = round.usesTeamCards
        self.scoreColumns = scoreColumns
        holeNumbers = holes.map(\.number)
        holeHandicaps = holes.map(\.handicap)
        if round.effectiveFormat == .match {
            // Use each card's already-allocated frozen strokes, never a live player index.
            func cards(_ n: Int) -> [MatchScoring.Card] {
                scoreColumns.filter { $0.side == n }.map { col in
                    .init(grossScores: col.scores, handicapStrokes: col.handicapStrokes)
                }
            }
            match = MatchScoring(sideA: cards(0), sideB: cards(1), holes: holes,
                                 referenceSide: MatchScoring.Side(rawValue: round.referenceSide ?? 0) ?? .a)
        } else { match = nil }
        let current = round.isComplete || !highlightsCurrentHole ? nil : round.currentHole

        holeCount = round.holeCount
        par = pars.reduce(0, +)
        thru = ScoreFormatter.holesThru(scoreColumns.map(\.scores))
        currentHole = current
        startedAt = round.startedAt
        weather = round.weather
        self.columns = columns
        rows = Self.rows(holes: holes, columns: columns, currentHole: current)
        displayRows = Self.rows(holes: holes, columns: scoreColumns, currentHole: current)
            + (round.usesHandicaps ? [.total(.net, par: 0, sums: scoreColumns.map(\.netTotals.total))] : [])
    }

    /// Holes 1–9, OUT, 10–18, IN, TOT for eighteen holes; holes 1–9 and TOT for nine (SC-PT-03, SC-LS-01).
    /// Scores are read by the hole's position in the round, not its number, so course data with odd
    /// numbering can't index past a card.
    private static func rows(holes: [RoundHole], columns: [Column], currentHole: Int?) -> [Row] {
        let holeRows: [Row] = holes.enumerated().map { position, hole in
            .hole(number: hole.number, par: hole.par, scores: columns.map { $0.scores[position] },
                  isCurrent: hole.number == currentHole)
        }
        func parSum(_ part: some Sequence<RoundHole>) -> Int { part.reduce(0) { $0 + $1.par } }
        let total = Row.total(.tot, par: parSum(holes), sums: columns.map(\.totals.total))
        guard holes.count > 9 else { return holeRows + [total] }
        return holeRows.prefix(9)
            + [.total(.out, par: parSum(holes.prefix(9)), sums: columns.map(\.totals.out))]
            + holeRows.dropFirst(9)
            + [.total(.in, par: parSum(holes.dropFirst(9)), sums: columns.map(\.totals.in))]
            + [total]
    }

    /// One score per hole: a card with too few scores is padded with unplayed holes, extra ones dropped,
    /// so a damaged card can't crash the table.
    static func normalized(_ strokes: [Int?], count: Int) -> [Int?] {
        Array((strokes + Array(repeating: nil, count: max(count - strokes.count, 0))).prefix(count))
    }
}
