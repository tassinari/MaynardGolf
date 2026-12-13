//
//  Containers.swift
//  MaynardUI
//

import SwiftUI
import UIKit

/// A white card on a soft shadow, with no border (DS-CN-01, DS-SH-04). Rows inside separate themselves
/// with `DSDivider`.
public struct CardContainer<Content: View>: View {
    private let radius: CGFloat
    private let horizontalPadding: CGFloat
    private let content: Content

    public init(radius: CGFloat = DSRadius.listCard, horizontalPadding: CGFloat = DSSpacing.ml, @ViewBuilder content: () -> Content) {
        self.radius = radius
        self.horizontalPadding = horizontalPadding
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, horizontalPadding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.ds.surfaceCard))
            .dsCardElevation(cornerRadius: radius)
    }
}

/// A white card on a soft shadow with even padding on every side (DS-CN-16): the Player card's profile,
/// histogram and handicap cards (PC-HDR-01, PC-HI-01, PC-HC-01). `CardContainer` is for rows that run to
/// the card's top and bottom edges; this one is for content that sits inside a margin.
public struct ContentCard<Content: View>: View {
    private let padding: CGFloat
    private let spacing: CGFloat
    private let content: Content

    public init(padding: CGFloat = DSSpacing.l, spacing: CGFloat = DSSpacing.m, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.summaryCard, style: .continuous)
        VStack(alignment: .leading, spacing: spacing) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(shape.fill(Color.ds.surfaceCard))
            .dsCardElevation(cornerRadius: DSRadius.summaryCard)
    }
}

/// The Hairline between rows in a card (DS-CN-01).
public struct DSDivider: View {
    public init() {}

    public var body: some View {
        Rectangle().fill(Color.ds.divider).frame(height: 1).accessibilityHidden(true)
    }
}

/// A caps section title with an optional "· N OF M" count and a trailing action (DS-CN-02).
public struct SectionHeader<Trailing: View>: View {
    private let title: Text
    private let count: (Int, Int)?
    private let alignment: VerticalAlignment
    private let trailing: Trailing

    /// `alignment` lines the trailing content up with the title: on its baseline for text, `.center` for a control
    /// without one, such as a switch, which would otherwise hang below the title (#452).
    public init(_ title: Text, count: (Int, Int)? = nil, alignment: VerticalAlignment = .firstTextBaseline,
                @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.count = count
        self.alignment = alignment
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: alignment, spacing: DSSpacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                title.dsFont(.section).foregroundStyle(Color.ds.textPrimary)
                if let count {
                    Text(verbatim: DisplayFormatting.countSubtitle(count.0, of: count.1))
                        .dsFont(.label).foregroundStyle(Color.ds.textSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: DSSpacing.s)
            trailing
        }
        .padding(.horizontal, DSSpacing.xxs)
    }
}

public extension SectionHeader where Trailing == EmptyView {
    init(_ title: Text, count: (Int, Int)? = nil) {
        self.init(title, count: count) { EmptyView() }
    }
}

/// A player's row: avatar, name, optional subtitle, trailing HCP and an optional chevron or checkbox
/// (DS-CN-03). Height 62–64.
public struct PlayerRow: View {
    public enum Accessory: Sendable, Equatable {
        case none, chevron
        case checkbox(isOn: Bool)
    }

    private let name: String
    private let color: PlayerPalette
    private let photo: UIImage?
    private let subtitle: String?
    private let handicapIndex: Double?
    private let showsHandicap: Bool
    private let accessory: Accessory
    @ScaledMetric(relativeTo: .body) private var chevronSize: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var checkboxSize: CGFloat = 26

    public init(name: String, color: PlayerPalette, photo: UIImage? = nil, subtitle: String? = nil,
                handicapIndex: Double? = nil, showsHandicap: Bool = true, accessory: Accessory = .none) {
        self.name = name
        self.color = color
        self.photo = photo
        self.subtitle = subtitle
        self.handicapIndex = handicapIndex
        self.showsHandicap = showsHandicap
        self.accessory = accessory
    }

    public var body: some View {
        HStack(spacing: DSSpacing.m) {
            PlayerAvatar(name: name, color: color, photo: photo, size: .s).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                if let subtitle {
                    Text(verbatim: subtitle).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                }
            }
            Spacer(minLength: DSSpacing.s)
            if showsHandicap {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(verbatim: Self.handicapLabel).dsFont(.labelSmall).foregroundStyle(Color.ds.textSecondary)
                    Text(verbatim: DisplayFormatting.handicapIndex(handicapIndex)).dsFont(.bodyEmphasized).dsNumeric()
                        .foregroundStyle(Color.ds.textPrimary)
                }
            }
            switch accessory {
            case .none: EmptyView()
            case .chevron:
                Image(systemName: "chevron.right").font(.system(size: chevronSize, weight: .semibold))
                    .foregroundStyle(Color.ds.textTertiary).accessibilityHidden(true)
            case .checkbox(let isOn):
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: checkboxSize))
                    .foregroundStyle(isOn ? Color.ds.primaryAction : Color.ds.toggleOff)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 62)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(Self.isSelected(accessory) ? .isSelected : [])
    }

    /// "HCP" over the index.
    public nonisolated static var handicapLabel: String {
        String(localized: "HCP", bundle: Bundle.maynardUI, comment: "Short label over a player's handicap index, shown in caps.")
    }

    nonisolated static func isSelected(_ accessory: Accessory) -> Bool {
        if case .checkbox(isOn: true) = accessory { return true }
        return false
    }
}

/// A round's row (DS-CN-04): the date ("Nov 8") with the meta ("18 holes · Blue") or IN PROGRESS on the right, the
/// score chips under it in the layout `ChipLayout` picks for the player count, and a chevron. The chips run from the
/// lowest gross on the left to the highest (`ordered`), with no highlight on any of them. No course name (every row
/// is a Maynard round), weather or to-par. Hide the disclosure for read-only Trash rows (#224). Callers give the row
/// its accessibility label.
public struct RoundRow: View {
    /// One player's chip on the row.
    public struct Score: Identifiable, Sendable {
        public let id: UUID
        public let name: String
        public let score: Int
        /// The avatar's color on the wide layout.
        public let color: PlayerPalette
        /// The avatar's decoded photo on the wide layout; nil shows the initial.
        public let photo: UIImage?
        public let avatars: [PlayerAvatarStack.Member]

        /// `id` stays stable across renders: a player id or authoritative team-card id.
        public init(id: UUID, name: String, score: Int, color: PlayerPalette = .moss, photo: UIImage? = nil,
                    avatars: [PlayerAvatarStack.Member] = []) {
            self.id = id
            self.name = name
            self.score = score
            self.color = color
            self.photo = photo
            self.avatars = avatars
        }
    }

    /// How the chips are laid out, by player count (the All rounds — variation board, iPhone C): two kinds.
    public enum ChipLayout: Sendable, Equatable {
        /// One or two players: wide chips with the avatar, each half the row (stacked at accessibility sizes).
        case wide
        /// Three or four players: small name-over-score tiles on one line (wrapping at accessibility sizes).
        case tiles

        public nonisolated static func forPlayers(_ count: Int) -> ChipLayout {
            count == 1 || count == 2 ? .wide : .tiles
        }
    }

    /// A match side keeps its members together in setup order and owns one result chip.
    public struct MatchSide: Identifiable {
        public let id: Int
        public let scores: [Score]
        public let result: String?
        /// Real members determine history box widths, including a scramble's single authoritative score (#385).
        var memberCount: Int { scores.reduce(0) { $0 + max(1, $1.avatars.count) } }

        public init(id: Int, scores: [Score], result: String?) {
            self.id = id
            self.scores = scores
            self.result = result
        }
    }

    private let matchSides: [MatchSide]
    private let date: Date
    private let meta: String
    private let scores: [Score]
    private let matchLine: String?
    private let matchIdentifier: String
    private let resultIdentifier: (String) -> String
    private let isInProgress: Bool
    private let showsChevron: Bool
    @ScaledMetric(relativeTo: .body) private var chevronSize: CGFloat = 14
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(date: Date, meta: String, scores: [Score], isInProgress: Bool = false, showsChevron: Bool = true,
                matchLine: String? = nil, matchIdentifier: String = "", matchSides: [MatchSide] = [],
                resultIdentifier: @escaping (String) -> String = { _ in "" }) {
        self.matchSides = matchSides
        self.resultIdentifier = resultIdentifier
        self.date = date
        self.meta = meta
        self.scores = scores
        self.matchLine = matchLine
        self.matchIdentifier = matchIdentifier
        self.isInProgress = isInProgress
        self.showsChevron = showsChevron
    }

    /// The chips left to right: lowest gross first; equal scores keep the order they were given (round order).
    public nonisolated static func ordered(_ scores: [Score]) -> [Score] {
        scores.enumerated().sorted { ($0.element.score, $0.offset) < ($1.element.score, $1.offset) }.map(\.element)
    }

    public var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.m) {
            VStack(alignment: .leading, spacing: DSSpacing.s) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) { dateText; Spacer(minLength: DSSpacing.s); metaText }
                    VStack(alignment: .leading, spacing: 2) { dateText; metaText }
                }
                if let matchLine, matchSides.isEmpty {
                    Text(verbatim: matchLine).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                        .accessibilityIdentifier(matchIdentifier)
                }
                if matchSides.isEmpty {
                    chipRow(Self.ordered(scores))
                } else {
                    RoundMatchChips(sides: matchSides, usesTiles: ChipLayout.forPlayers(matchSides.reduce(0) { $0 + $1.memberCount }) == .tiles,
                                    resultIdentifier: resultIdentifier)
                }
            }
            if showsChevron {
                Image(systemName: "chevron.right").font(.system(size: chevronSize, weight: .semibold))
                    .foregroundStyle(Color.ds.textTertiary).accessibilityHidden(true)
            }
        }
        .padding(.vertical, DSSpacing.ml)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Tiles: one row of equal chips up to 70 pt; at accessibility sizes they take their names' full width and wrap,
    /// so no name is cut off (DS-TY-06). Wide: each chip half the row, so a lone player's chip leaves the other half
    /// empty; stacked full width at accessibility sizes or when a name wouldn't fit in its half.
    @ViewBuilder private func chipRow(_ ordered: [Score]) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        switch ChipLayout.forPlayers(ordered.count) {
        case .wide:
            let stacked = VStack(spacing: DSSpacing.xs) { chips(ordered, style: .wide) }
            if large {
                stacked
            } else {
                // Half the row each when the names fit; otherwise stacked, so a long name isn't cut off (DS-TY-06).
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DSSpacing.xs) {
                        chips(ordered, style: .wide)
                        if ordered.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
                    }
                    stacked
                }
            }
        case .tiles:
            if large {
                FlowLayout(spacing: DSSpacing.xs) { chips(ordered, style: .tileFitting) }
            } else {
                HStack(spacing: DSSpacing.xs) { chips(ordered, style: .tile); Spacer(minLength: 0) }
            }
        }
    }

    private func chips(_ ordered: [Score], style: PlayerScoreChip.Style) -> some View {
        ForEach(ordered) {
            PlayerScoreChip(name: $0.name, score: $0.score, style: style, color: $0.color, photo: $0.photo, avatars: $0.avatars)
        }
    }

    private var dateText: some View {
        HStack(spacing: DSSpacing.xs) {
            Text(verbatim: DisplayFormatting.roundDate(date)).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
            if !matchSides.isEmpty {
                Text("Match", bundle: Bundle.maynardUI, comment: "Round row format chip for match play.")
                    .dsFont(.caption).foregroundStyle(Color.ds.primaryAction)
                    .padding(.horizontal, DSSpacing.xs)
                    .background(Capsule().fill(Color.ds.primaryAction.opacity(0.12)))
                    .accessibilityIdentifier(matchIdentifier)
            }
        }
    }

    @ViewBuilder private var metaText: some View {
        if isInProgress { StatusPill(.inProgress) }
        else { Text(verbatim: meta).dsFont(.caption).foregroundStyle(Color.ds.textSecondary) }
    }
}

/// A `surfaceRaised` (Gray 100) tile with a big number and a caption (DS-CN-06); `content` replaces the number in the
/// variant that hosts a compact segmented control.
public struct StatTile<Content: View>: View {
    private let caption: Text
    private let content: Content
    private let readsAsOne: Bool

    /// A tile hosting a control: its parts stay separate, so VoiceOver can operate the control.
    public init(caption: Text, @ViewBuilder content: () -> Content) {
        self.caption = caption
        self.content = content()
        self.readsAsOne = false
    }

    init(caption: Text, readsAsOne: Bool, content: Content) {
        self.caption = caption
        self.content = content
        self.readsAsOne = readsAsOne
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            content
            caption.dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DSSpacing.m)
        .background(RoundedRectangle(cornerRadius: DSRadius.card, style: .continuous).fill(Color.ds.surfaceRaised))
        .accessibilityElement(children: readsAsOne ? .combine : .contain)
    }
}

/// The big number on a `StatTile` (SF Pro 700 28, tabular).
public struct StatValue: View {
    let value: String

    public var body: some View {
        Text(verbatim: value).dsFont(.title).dsNumeric().foregroundStyle(Color.ds.textPrimary)
    }
}

public extension StatTile where Content == StatValue {
    /// A tile with a big number and a caption, read as one element ("84.2, Avg score").
    init(value: String, caption: Text) {
        self.init(caption: caption, readsAsOne: true, content: StatValue(value: value))
    }
}

/// The empty state, on the system's `ContentUnavailableView` (DS-CN-07).
public struct EmptyStateView<Actions: View>: View {
    private let title: Text
    private let systemImage: String
    private let message: Text
    private let actions: Actions

    public init(_ title: Text, systemImage: String, message: Text, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.systemImage = systemImage
        self.message = message
        self.actions = actions()
    }

    public var body: some View {
        ContentUnavailableView {
            Label { title.foregroundStyle(Color.ds.textPrimary) } icon: {
                Image(systemName: systemImage).foregroundStyle(Color.ds.textSecondary)
            }
        } description: {
            message.foregroundStyle(Color.ds.textSecondary)
        } actions: {
            actions
        }
    }
}

public extension EmptyStateView where Actions == EmptyView {
    init(_ title: Text, systemImage: String, message: Text) {
        self.init(title, systemImage: systemImage, message: message) { EmptyView() }
    }
}

/// Lays children out in rows that wrap (the score chips on `RoundRow`).
public struct FlowLayout: Layout {
    public var spacing: CGFloat

    public init(spacing: CGFloat = DSSpacing.xs) { self.spacing = spacing }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = Self.rows(for: subviews.map { $0.sizeThatFits(.unspecified) }, width: proposal.width ?? .infinity, spacing: spacing)
        return rows.size
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = Self.rows(for: subviews.map { $0.sizeThatFits(.unspecified) }, width: bounds.width, spacing: spacing)
        for (index, origin) in rows.origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    /// Where each item goes, wrapping when the next one wouldn't fit, and the total size. Pure, so it's tested.
    public nonisolated static func rows(for sizes: [CGSize], width: CGFloat, spacing: CGFloat) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for size in sizes {
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (origins, CGSize(width: widest, height: sizes.isEmpty ? 0 : y + rowHeight))
    }
}
