import MaynardUI
import SwiftUI
import SwiftData

/// Shared read-only table: authoritative score owners, merged side spans and frozen net/match metadata
/// (SC-PT/LS-HC/MP, RD-SC, #338). Geometry is identical in headers, rows and divider overlays.
struct ScorecardTable: View {
    enum Layout { case portrait, landscape }
    let card: ScorecardModel
    let layout: Layout
    var photo: (ScorecardModel.Column) -> UIImage? = { _ in nil }
    var compact = false
    /// Round detail hides per-hole net annotations while preserving NET totals (#393, RD-SC-03).
    var showsHoleNetScores = true
    @State private var avatars = AvatarCache()

    private static let inset: CGFloat = 8
    private static let holeWidth: CGFloat = 40
    private static let parWidth: CGFloat = 34
    private static let hcpWidth: CGFloat = 28
    /// Retains room for match margins and final results at caption size (SC-PT-MP-01).
    private static let matchWidth: CGFloat = 40

    var body: some View {
        switch layout {
        case .portrait: portrait
        case .landscape: landscape
        }
    }

    private var portrait: some View {
        LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
            Section {
                ForEach(Array(card.displayRows.enumerated()), id: \.element.id) { index, row in
                    portraitRow(row, stripe: index.isMultiple(of: 2))
                }
            } header: { portraitHeader }
        }
        .overlay {
            GeometryReader { proxy in
                ForEach(Self.dividerPositions(tableWidth: proxy.size.width, card: card).indices, id: \.self) { index in
                    let x = Self.dividerPositions(tableWidth: proxy.size.width, card: card)[index]
                    Rectangle().fill(Color.ds.tableHeaderBorder).frame(width: 1, height: proxy.size.height)
                        .position(x: x, y: proxy.size.height / 2)
                }
            }.allowsHitTesting(false).accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("scorecard.table")
    }

    private var portraitHeader: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                Text("Hole").dsFont(.labelSmall).frame(width: Self.holeWidth).accessibilityIdentifier("scorecard.header.hole")
                Text("Par").dsFont(.labelSmall).frame(width: Self.parWidth).accessibilityIdentifier("scorecard.header.par")
                if card.usesHandicaps { Text("HCP").dsFont(.labelSmall).frame(width: Self.hcpWidth) }
                ForEach(card.portraitSlots) { slot in
                    Group {
                        switch slot {
                        case .match: Text("+/−").dsFont(.labelSmall)
                        case .blank: Color.clear.accessibilityHidden(true)
                        case .score(let id, _):
                            if let column = card.scoreColumns.first(where: { $0.id == id }) { columnHeader(column) }
                        }
                    }.frame(width: width(of: slot, tableWidth: proxy.size.width))
                }
            }.padding(.horizontal, Self.inset).frame(maxHeight: .infinity)
        }
        .frame(height: compact ? (card.usesTeamCards ? 44 : 34) : (card.usesTeamCards ? 88 : 76))
        .foregroundStyle(Color.ds.textSecondary).background(compact ? Color.ds.surfaceRaised : Color.ds.surfaceCard)
    }

    private func columnHeader(_ column: ScorecardModel.Column) -> some View {
        VStack(spacing: 2) {
            if !compact { columnAvatars(column, size: .xs) }
            Text(verbatim: column.firstName).dsFont(.caption).fontWeight(.semibold)
                .foregroundStyle(Color.ds.textPrimary).lineLimit(column.isTeam ? 2 : 1)
            if !compact { ToParText(value: column.toPar, style: .caption) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(column.isTeam ? "scorecard.side.\(column.side == 1 ? "b" : "a")" : "scorecard.player.\(column.playerID)")
    }

    private func columnAvatars(_ column: ScorecardModel.Column, size: AvatarSize) -> some View {
        HStack(spacing: column.isTeam ? -8 : 0) {
            if column.isTeam {
                ForEach(column.members) { member in
                    PlayerAvatar(name: member.firstName, color: member.color.palette,
                                 photo: avatars.image(for: member.id, photo: member.photoData), size: size)
                }
            } else { PlayerAvatar(name: column.firstName, color: column.color.palette, photo: photo(column), size: size) }
        }
    }

    private func portraitRow(_ row: ScorecardModel.Row, stripe: Bool) -> some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                Text(verbatim: rowTitle(row)).dsFont(.labelSmall).frame(width: Self.holeWidth)
                    .accessibilityIdentifier(holeNumber(row).map { "scorecard.hole.\($0)" } ?? "")
                Text(verbatim: rowPar(row)).dsFont(.caption).frame(width: Self.parWidth)
                    .accessibilityIdentifier(holeNumber(row).map { "scorecard.par.\($0)" } ?? "")
                if card.usesHandicaps {
                    Text(verbatim: holeNumber(row).flatMap(card.handicap).map(String.init) ?? "").dsFont(.caption)
                        .frame(width: Self.hcpWidth)
                        .accessibilityIdentifier(holeNumber(row).map { "scorecard.hcp.\($0)" } ?? "")
                }
                ForEach(card.portraitSlots) { slot in
                    Group {
                        switch slot {
                        case .blank: Color.clear.accessibilityHidden(true)
                        case .match: matchCell(row)
                        case .score(let id, _):
                            if let column = card.scoreColumns.first(where: { $0.id == id }), let index = card.scoreColumns.firstIndex(where: { $0.id == id }) {
                                dataCell(row, column: column, index: index, markSize: 30)
                            }
                        }
                    }.frame(width: width(of: slot, tableWidth: proxy.size.width), height: proxy.size.height)
                }
            }.padding(.horizontal, Self.inset)
        }
        .frame(height: isTotal(row) ? (compact ? 40 : 42) : (compact ? 38 : 40))
        .foregroundStyle(isTotal(row) ? Color.ds.textOnTotals : Color.ds.textPrimary)
        .background(isTotal(row) ? Color.ds.surfaceTotals : isCurrent(row) ? Color.ds.currentHoleHighlight : stripe ? Color.ds.surfaceCard : Color.ds.tableStripe)
        .overlay(alignment: .top) { DSDivider() }
    }

    private func width(of slot: ScorecardModel.PortraitSlot, tableWidth: CGFloat) -> CGFloat {
        if slot == .match { return Self.matchWidth }
        let fixed = Self.holeWidth + Self.parWidth + (card.usesHandicaps ? Self.hcpWidth : 0) + (card.match != nil ? Self.matchWidth : 0)
        return max(tableWidth - 2 * Self.inset - fixed, 0) * CGFloat(slot.span) / 4
    }

    /// Legacy geometry remains available to existing callers; new geometry adds actual HCP/match/merged boundaries.
    static func portraitDividerPositions(tableWidth: CGFloat) -> [CGFloat] {
        let start = inset + holeWidth + parWidth
        return [inset + holeWidth, start] + (1..<4).map { start + max(tableWidth - 2 * inset - holeWidth - parWidth, 0) * CGFloat($0) / 4 }
    }

    static func dividerPositions(tableWidth: CGFloat, card: ScorecardModel) -> [CGFloat] {
        var x = inset + holeWidth
        var positions = [x]
        x += parWidth; positions.append(x)
        if card.usesHandicaps { x += hcpWidth; positions.append(x) }
        let fixed = holeWidth + parWidth + (card.usesHandicaps ? hcpWidth : 0) + (card.match != nil ? matchWidth : 0)
        let slotWidth = max(tableWidth - 2 * inset - fixed, 0) / 4
        for slot in card.portraitSlots.dropLast() {
            x += slot == .match ? matchWidth : slotWidth * CGFloat(slot.span)
            positions.append(x)
        }
        return positions
    }

    private var landscape: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) { landscapeGrid.frame(minWidth: proxy.size.width) }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }

    private var landscapeGrid: some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                landscapeLabel(Text("Hole"))
                ForEach(card.displayRows) { row in
                    Text(verbatim: rowTitle(row)).dsFont(.labelSmall).frame(minWidth: 32, maxWidth: .infinity, minHeight: 34)
                        .background(isTotal(row) ? Color.ds.totalsBorder : Color.ds.surfaceRaised)
                }
            }
            GridRow {
                landscapeLabel(Text("Par"))
                ForEach(card.displayRows) { row in
                    Text(verbatim: rowPar(row)).dsFont(.caption).frame(maxWidth: .infinity, minHeight: 30)
                        .background(isTotal(row) ? Color.ds.surfaceTotals : Color.ds.tableStripe)
                }
            }
            if card.usesHandicaps {
                GridRow {
                    landscapeLabel(Text("HCP"))
                    ForEach(card.displayRows) { row in
                        Text(verbatim: holeNumber(row).flatMap(card.handicap).map(String.init) ?? "").dsFont(.caption)
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .accessibilityIdentifier(holeNumber(row).map { "scorecard.hcp.\($0)" } ?? "")
                    }
                }.background(Color.ds.tableStripe)
            }
            ForEach(Array(card.scoreColumns.enumerated()), id: \.element.id) { index, column in
                if card.match != nil, column.side == 1, (index == 0 || card.scoreColumns[index - 1].side != 1) {
                    GridRow {
                        landscapeLabel(Text("+/−"))
                        ForEach(card.displayRows) { row in
                            // Capped like the portrait column so match results do not widen a hole.
                            matchCell(row).frame(maxWidth: Self.matchWidth).frame(maxWidth: .infinity, minHeight: 30)
                        }
                    }.accessibilityIdentifier("scorecard.match.row").background(Color.ds.surfaceRaised)
                }
                GridRow {
                    HStack(spacing: DSSpacing.xs) {
                        columnAvatars(column, size: .xxs)
                        Text(verbatim: column.firstName).dsFont(.caption).lineLimit(2)
                    }.frame(width: 112, alignment: .leading).padding(.leading, DSSpacing.s)
                        .accessibilityIdentifier(column.isTeam ? "scorecard.side.\(column.side == 1 ? "b" : "a")" : "scorecard.player.\(column.playerID)")
                    ForEach(card.displayRows) { row in
                        dataCell(row, column: column, index: index, markSize: 30)
                            .frame(minWidth: card.usesHandicaps ? 46 : 32, maxWidth: .infinity, maxHeight: .infinity)
                            .background(isTotal(row) ? Color.ds.surfaceTotals : isCurrent(row) ? Color.ds.currentHoleHighlight : Color.clear)
                    }
                }.frame(height: column.isTeam ? 56 : 46).overlay(alignment: .top) { DSDivider() }
            }
        }.foregroundStyle(Color.ds.textPrimary)
    }

    private func landscapeLabel(_ text: Text) -> some View {
        text.dsFont(.labelSmall).foregroundStyle(Color.ds.textSecondary).frame(width: 112, alignment: .leading).padding(.leading, DSSpacing.s)
    }

    @ViewBuilder private func dataCell(_ row: ScorecardModel.Row, column: ScorecardModel.Column, index: Int, markSize: CGFloat) -> some View {
        switch row {
        case .hole(let number, let par, _, _):
            if let cell = card.cell(column: column.id, hole: number) {
                ScorecardScoreCell(column: column, hole: number, par: par, cell: cell, markSize: markSize, showsNetScore: showsHoleNetScores)
            }
        case .total(let segment, _, let sums):
            Text(verbatim: sums[index].map(String.init) ?? "–").dsFont(.bodyEmphasized).dsNumeric()
                .accessibilityIdentifier(segment == .net ? "scorecard.net.\(column.displayID)" : "scorecard.total.\(segment.rawValue).\(column.displayID)")
        }
    }

    /// The +/− cell uses compact AS/UP/DN notation; longer final results may wrap (SC-PT-MP-01).
    private func matchCell(_ row: ScorecardModel.Row) -> some View {
        let value = card.matchText(for: row) ?? ""
        let margin = card.matchMargin(for: row) ?? 0
        return Text(verbatim: value).dsFont(.caption).monospacedDigit()
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            .foregroundStyle(margin > 0 ? Color.ds.emphasis : margin < 0 ? Color.ds.matchBehind : Color.ds.textPrimary)
            .accessibilityLabel(Text(verbatim: holeNumber(row).map { ScorecardViewModel.matchLabel(hole: $0, reference: card.referenceName, state: value) } ?? value))
            .accessibilityIdentifier(value.isEmpty ? "" : holeNumber(row).map { "scorecard.match.\($0)" } ?? "scorecard.match.\(row.id)")
            .accessibilityHidden(value.isEmpty)
    }

    static func title(_ segment: ScorecardModel.Segment) -> String {
        switch segment {
        case .out: String(localized: "Out")
        case .in: String(localized: "In")
        case .tot: String(localized: "Tot")
        case .net: String(localized: "NET")
        }
    }
    private func holeNumber(_ row: ScorecardModel.Row) -> Int? { if case .hole(let n, _, _, _) = row { n } else { nil } }
    private func isTotal(_ row: ScorecardModel.Row) -> Bool { if case .total = row { true } else { false } }
    private func isCurrent(_ row: ScorecardModel.Row) -> Bool { if case .hole(_, _, _, let value) = row { value } else { false } }
    private func rowTitle(_ row: ScorecardModel.Row) -> String {
        switch row { case .hole(let n, _, _, _): String(n); case .total(let segment, _, _): Self.title(segment) }
    }
    private func rowPar(_ row: ScorecardModel.Row) -> String {
        switch row { case .hole(_, let par, _, _): String(par); case .total(let segment, let par, _): segment == .net ? "" : String(par) }
    }
}
#if DEBUG
/// Fixed snapshot fixtures for the portrait table's occupied and empty positions (#204, TS-VS-05).
@MainActor
private func portraitTablePreview(players count: Int, compact: Bool = false, holes: HoleCount = .nine) -> some View {
    do {
        let container = try PersistenceController.makeContainer(.preview(.freshInstall))
        let context = container.mainContext
        let names = ["Mark", "Scottie", "Tiger", "Phil"]
        let players = (0..<max(count, 1)).map { ModelFixtures.player(names[$0], color: PlayerColor.allCases[$0], in: context) }
        let round = try ModelFixtures.round(players: players, holeCount: holes, weather: ModelFixtures.weather(.sunny),
                                           thru: 5, in: context)
        let model = ScorecardModel(round: RoundSnapshot(round), players: count == 0 ? [] : players.map(PlayerSnapshot.init),
                                   course: try BundleCourseProvider().course(id: AppDependencies.courseID))
        return ScrollView { ScorecardTable(card: model, layout: .portrait, compact: compact) }
            .background(Color.ds.background)
    } catch { preconditionFailure("Scorecard preview failed: \(error)") }
}
#Preview("One player, three blank columns") { portraitTablePreview(players: 1) }
#Preview("Two players, two blank columns") { portraitTablePreview(players: 2) }
#Preview("Three players, one blank column") { portraitTablePreview(players: 3) }
#Preview("Four players") { portraitTablePreview(players: 4) }
#Preview("No resolved players") { portraitTablePreview(players: 0) }
#Preview("Round detail, one player") { portraitTablePreview(players: 1, compact: true) }
#Preview("Round detail, two players") { portraitTablePreview(players: 2, compact: true) }
#Preview("Round detail, three players") { portraitTablePreview(players: 3, compact: true) }
#Preview("Round detail, four players, 18 holes") { portraitTablePreview(players: 4, compact: true, holes: .eighteen) }
#Preview("One player, Dark") { portraitTablePreview(players: 1).preferredColorScheme(.dark) }
#Preview("Round detail, Dark") { portraitTablePreview(players: 1, compact: true).preferredColorScheme(.dark) }
/// Net and merged-side previews share the same frozen fixture data as the screen harness (SC-PT/LS-MP).
@MainActor
private func matchTablePreview(_ seed: Fixture, layout: ScorecardTable.Layout, compact: Bool = false) -> some View {
    do {
        let container = try PersistenceController.makeContainer(.preview(seed))
        let rounds = try container.mainContext.fetch(FetchDescriptor<Round>())
        let round = rounds[0]
        let card = ScorecardModel(round: RoundSnapshot(round), players: round.sortedEntries.compactMap(\.player).map(PlayerSnapshot.init), course: try BundleCourseProvider().course(id: AppDependencies.courseID), highlightsCurrentHole: !compact)
        return ScrollView([.vertical, .horizontal]) { ScorecardTable(card: card, layout: layout, compact: compact).frame(width: layout == .portrait ? 390 : 1000) }.background(Color.ds.background)
    } catch { preconditionFailure("Match preview failed: \(error)") }
}
#Preview("Best ball portrait") { matchTablePreview(.matchBestBall, layout: .portrait) }
#Preview("Scramble 3v1 portrait, Dark") { matchTablePreview(.matchScrambleThreeVsOne, layout: .portrait).preferredColorScheme(.dark) }
#Preview("Best ball landscape", traits: .fixedLayout(width: 900, height: 390)) { matchTablePreview(.matchBestBall, layout: .landscape) }
#Preview("Scramble Round detail") { matchTablePreview(.matchScramble, layout: .portrait, compact: true) }
#endif
