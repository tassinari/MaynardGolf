import MaynardUI
import SwiftUI

/// A caps column title on a Handicap table's Gray 50 header row (NR-HC-02). The name column fills the remaining width;
/// number columns get a fixed, Dynamic-Type-scaled width so header and rows line up on any screen (X-19).
private struct HandicapColumnTitle: View {
    let title: Text
    /// Nil for the name column, which fills the remaining width.
    let width: CGFloat?

    var body: some View {
        title.dsFont(.label).textCase(.uppercase).foregroundStyle(Color.ds.textSecondary)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: width ?? .infinity, alignment: width == nil ? .leading : .center)
            .frame(width: width)
    }
}

/// The white card a Handicap table sits on: the 36 pt header row, a hairline, then the rows (NR-HC-02).
private struct HandicapTableCard<Header: View, Content: View>: View {
    let headerSpacing: CGFloat
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: headerSpacing) { header }
                .padding(.horizontal, DSSpacing.l)
                .frame(height: 36)
                .background(Color.ds.tableStripe)
            DSDivider()
            content
        }
        .background(Color.ds.surfaceCard)
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous))
    }
}

/// A number cell: centered, semibold, tabular (NR-HC-02).
private struct HandicapNumber: View {
    let text: String
    let width: CGFloat

    var body: some View {
        Text(verbatim: text).dsFont(.bodyEmphasized).dsNumeric().foregroundStyle(Color.ds.textPrimary)
            .frame(width: width)
    }
}

private enum HandicapTitles {
    static var name: Text { Text("Name", comment: "New round handicap table: the name column, shown in caps.") }
    static var hcp: Text { Text("HCP", comment: "New round handicap table: the index column, shown in caps.") }
    static var strokes: Text { Text("Strokes", comment: "New round handicap table: the strokes column, shown in caps.") }
    static var zeroed: Text { Text("Zeroed", comment: "New round handicap table: strokes off the low player or side, shown in caps.") }
    static var team: Text { Text("Team", comment: "New round scramble table: the side's handicap column, shown in caps.") }
}

/// Stroke (Name · HCP · Strokes) and individual match (… · Zeroed) tables, 48 pt rows in card order (NR-HC-02).
struct HandicapPlayersTable: View {
    let model: NewRoundViewModel
    let rows: [PlayingHandicaps.PlayerResult]
    let showsZeroed: Bool
    @ScaledMetric(relativeTo: .body) private var number: CGFloat = 64

    var body: some View {
        HandicapTableCard(headerSpacing: DSSpacing.s) {
            HandicapColumnTitle(title: HandicapTitles.name, width: nil)
            HandicapColumnTitle(title: HandicapTitles.hcp, width: number)
            HandicapColumnTitle(title: HandicapTitles.strokes, width: number)
            if showsZeroed { HandicapColumnTitle(title: HandicapTitles.zeroed, width: number) }
        } content: {
            ForEach(Array(rows.enumerated()), id: \.element.id) { offset, row in
                if offset > 0 { DSDivider() }
                HStack(spacing: DSSpacing.s) {
                    Text(verbatim: model.firstName(for: row.id)).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    HandicapNumber(text: model.indexText(for: row.id), width: number)
                    HandicapNumber(text: row.strokes.formatted(), width: number)
                        .accessibilityIdentifier("newRound.handicap.row.\(row.id).strokes")
                    if showsZeroed, let zeroed = row.zeroed {
                        HandicapNumber(text: zeroed.formatted(), width: number)
                            .accessibilityIdentifier("newRound.handicap.row.\(row.id).zeroed")
                    }
                }
                .padding(.horizontal, DSSpacing.l)
                .frame(height: 48)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("newRound.handicap.row.\(row.id)")
            }
        }
    }
}

/// One scramble side's table (NR-HC-05): Name (first name over "HCP {index}") · Strokes (the player's share), with
/// the side's Team and Zeroed once, vertically centered across its rows behind hairlines.
struct HandicapSideTable: View {
    let model: NewRoundViewModel
    let side: NewRoundHandicapSection.Side
    @ScaledMetric(relativeTo: .body) private var number: CGFloat = 64

    private var sideName: String { side.id == .a ? "a" : "b" }

    var body: some View {
        // Header gaps match the rows: an 8 pt gap before Strokes, then the 1 pt hairlines before Team and Zeroed.
        HandicapTableCard(headerSpacing: 0) {
            HandicapColumnTitle(title: HandicapTitles.name, width: nil)
            HandicapColumnTitle(title: HandicapTitles.strokes, width: number).padding(.leading, DSSpacing.s)
            HandicapColumnTitle(title: HandicapTitles.team, width: number).padding(.leading, 1)
            HandicapColumnTitle(title: HandicapTitles.zeroed, width: number).padding(.leading, 1)
        } content: {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(side.rows.enumerated()), id: \.element.id) { offset, row in
                        if offset > 0 { DSDivider() }
                        HStack(spacing: DSSpacing.s) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: model.firstName(for: row.id)).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                                Text(verbatim: model.handicapCaption(for: row.id)).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                            }
                            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            HandicapNumber(text: row.strokes.formatted(), width: number)
                                .accessibilityIdentifier("newRound.handicap.row.\(row.id).strokes")
                        }
                        .padding(.leading, DSSpacing.l)
                        .frame(minHeight: 56)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("newRound.handicap.row.\(row.id)")
                    }
                }
                Rectangle().fill(Color.ds.divider).frame(width: 1).accessibilityHidden(true)
                HandicapNumber(text: side.team.strokes.formatted(), width: number)
                    .frame(maxHeight: .infinity)
                    .accessibilityIdentifier("newRound.handicap.side.\(sideName).team")
                Rectangle().fill(Color.ds.divider).frame(width: 1).accessibilityHidden(true)
                HandicapNumber(text: side.team.zeroed.formatted(), width: number)
                    .frame(maxHeight: .infinity)
                    .accessibilityIdentifier("newRound.handicap.side.\(sideName).zeroed")
            }
            .padding(.trailing, DSSpacing.l)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
