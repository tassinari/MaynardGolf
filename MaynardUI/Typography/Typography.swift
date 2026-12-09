//
//  Typography.swift
//  MaynardUI
//

import SwiftUI
import UIKit

/// The type styles (00-design-system §4). All are the system font, SF Pro (DS-TY-01): the system picks
/// SF Pro Display or Text from the size. Each style scales with Dynamic Type relative to the nearest text
/// style (DS-TY-02). Apply with `.dsFont(.title)`, which follows the environment's Dynamic Type size, so
/// previews and UI tests can set it.
public enum DSTextStyle: String, CaseIterable, Sendable {
    /// Display 72, bold: "Hole 7".
    case display
    /// Title XL 44, bold: the Home hero.
    case titleXL
    /// Numeral 40, semibold, tabular: "148 · 162 · 175".
    case numeral
    /// Title 28, bold: sheet titles.
    case title
    /// Section 22, bold, sentence case with −0.015 em tracking: "Players".
    case section
    /// Label 13, semibold, caps with +0.04 em tracking: "TO PIN".
    case label
    /// Label 11, semibold caps: small chips and captions over imagery.
    case labelSmall
    /// Body 16, regular: running text, rows, buttons.
    case body
    /// Body 16, semibold: emphasized rows and button titles.
    case bodyEmphasized
    /// Caption 13, regular: secondary text.
    case caption
    /// Chip numeral 24, bold, tabular: the value on `YardageChip` (DS-CH-01). Caps at XXXL (X-07).
    case chipNumeral
    /// Score numeral 16, bold, tabular: the score on `PlayerScoreChip` (DS-CH-08). Caps at XXXL (X-07).
    case scoreNumeral
    /// Card name 20, semibold: the player's name on `PlayerSummaryCard` (DS-CN-13).
    case cardName
    /// Date day 22, bold, tabular: the day number on `RoundRow` (DS-CN-04). Caps at XXXL (X-07).
    case dateDay
    /// Hole stat 26, bold, tabular: "PAR 4" on `HoleInfoCard` and the `YardagePanel` numbers. Caps at XXXL.
    case holeStat
    /// Hole yards 21, semibold, tabular: "380 YDS" on `HoleInfoCard`. Caps at XXXL.
    case holeYards
    /// Hole handicap 17, semibold, tabular: "HCP 7" on `HoleInfoCard`. Caps at XXXL.
    case holeHandicap
    /// Label 10, semibold caps with +0.04 em tracking: "TO PIN" on `YardagePanel` (SL-YD-02).
    case labelMicro
    /// Chip score 18, bold, tabular: the gross on `PlayerScoreChip` (DS-CH-08). Caps at XXXL.
    case chipScore
    /// Wide chip score 20, bold, tabular: the gross on a two-player `RoundRow`'s wide `PlayerScoreChip` (DS-CH-08). Caps at XXXL.
    case chipScoreWide
    /// Hole numeral 34, bold, tabular: the hole number on the Player card's Scores by Hole (PC-SH-02). Caps at XXXL.
    case holeNumeral
    /// Profile name 22, semibold: the full name on the Player card's profile card (PC-HDR-03).
    case profileName
    /// Compact link 14, semibold: a text button in a card header, "Show 9 holes" (DS-BT-08, PC-LS-01).
    case linkCompact
    /// History result badge 12, bold, +0.04 em tracking: "1 UP", "3&2", "Half" (#389).
    case historyMatchResult
    /// Solo Round detail gross total, 48 pt bold and tabular (RD-PL-02).
    case roundTotal
    /// Settings artboard: 18 pt bold section title, 16 pt medium row, 12 pt hint and 13 pt bold author.
    case settingsSection, settingsLabel, settingsHint, settingsFooter

    /// Point size at the default (Large) content size.
    public var size: CGFloat {
        switch self {
        case .settingsSection: 18
        case .settingsLabel: 16
        case .settingsHint: 12
        case .settingsFooter: 13
        case .roundTotal: 48
        case .display: 72
        case .titleXL: 44
        case .numeral: 40
        case .title: 28
        case .section: 22
        case .label, .caption: 13
        case .labelSmall: 11
        case .body, .bodyEmphasized, .scoreNumeral: 16
        case .chipNumeral: 24
        case .cardName: 20
        case .dateDay: 22
        case .holeStat: 26
        case .holeYards: 21
        case .holeHandicap: 17
        case .labelMicro: 10
        case .holeNumeral: 34
        case .chipScore: 18
        case .chipScoreWide: 20
        case .profileName: 22
        case .linkCompact: 14
        case .historyMatchResult: 12
        }
    }

    public var weight: Font.Weight {
        switch self {
        case .settingsSection, .settingsFooter, .roundTotal, .display, .titleXL, .title, .section, .chipNumeral, .scoreNumeral, .dateDay, .holeStat, .holeNumeral, .chipScore, .chipScoreWide, .historyMatchResult: .bold
        case .numeral, .label, .labelSmall, .bodyEmphasized, .cardName, .holeYards, .holeHandicap, .labelMicro, .profileName, .linkCompact: .semibold
        case .settingsLabel: .medium
        case .settingsHint, .body, .caption: .regular
        }
    }

    /// The text style it scales with.
    public var relativeTo: UIFont.TextStyle {
        switch self {
        case .roundTotal, .display, .titleXL: .largeTitle
        case .numeral, .title, .holeNumeral: .title1
        case .chipNumeral, .cardName, .chipScoreWide: .title3
        case .dateDay, .holeStat, .profileName: .title2
        case .linkCompact: .subheadline
        case .holeYards: .title3
        case .holeHandicap: .headline
        case .labelMicro: .caption2
        case .settingsSection, .section: .title2
        case .settingsHint, .settingsFooter, .label, .labelSmall, .caption, .historyMatchResult: .caption1
        case .settingsLabel, .body, .bodyEmphasized, .scoreNumeral, .chipScore: .body
        }
    }

    /// Letter-spacing in em, nil for the styles that keep the font's own: the caps labels open up a little
    /// (DS-TY-03) and section titles tighten, as SF Pro Display headings do (DS-TY-07).
    public var tracking: CGFloat? {
        switch self {
        case .section, .settingsSection: -0.015
        case .settingsFooter: 0.02
        case .label, .labelSmall, .labelMicro, .historyMatchResult: 0.04
        default: nil
        }
    }

    /// Whether the style sets its text in caps: only the small labels (DS-TY-03). Source strings stay in
    /// sentence case.
    public var isCaps: Bool {
        [.label, .labelSmall, .labelMicro].contains(self)
    }

    /// Whether the style is a tabular numeral.
    public var isNumeral: Bool {
        [.roundTotal, .numeral, .chipNumeral, .scoreNumeral, .dateDay, .holeStat, .holeYards, .holeHandicap, .holeNumeral, .chipScore, .chipScoreWide].contains(self)
    }

    /// The largest content size the style grows to: numerals stop at XXXL (X-07), so big score and
    /// yardage figures don't push the layout apart; everything else grows to AX5.
    public var maximumCategory: UIContentSizeCategory {
        isNumeral ? .extraExtraExtraLarge : .accessibilityExtraExtraExtraLarge
    }

    /// The size at a Dynamic Type content size (UIFontMetrics, so it matches system scaling), capped at
    /// `maximumCategory`.
    public func scaledSize(for category: UIContentSizeCategory) -> CGFloat {
        let capped = category > maximumCategory ? maximumCategory : category
        return UIFontMetrics(forTextStyle: relativeTo)
            .scaledValue(for: size, compatibleWith: UITraitCollection(preferredContentSizeCategory: capped))
    }

    /// The font at a content size.
    public func font(for category: UIContentSizeCategory = .large) -> Font {
        .system(size: scaledSize(for: category), weight: weight)
    }
}

public extension UIContentSizeCategory {
    /// The UIKit category for a SwiftUI Dynamic Type size.
    init(_ size: DynamicTypeSize) {
        switch size {
        case .xSmall: self = .extraSmall
        case .small: self = .small
        case .medium: self = .medium
        case .large: self = .large
        case .xLarge: self = .extraLarge
        case .xxLarge: self = .extraExtraLarge
        case .xxxLarge: self = .extraExtraExtraLarge
        case .accessibility1: self = .accessibilityMedium
        case .accessibility2: self = .accessibilityLarge
        case .accessibility3: self = .accessibilityExtraLarge
        case .accessibility4: self = .accessibilityExtraExtraLarge
        case .accessibility5: self = .accessibilityExtraExtraExtraLarge
        @unknown default: self = .large
        }
    }
}

/// Caps with tracking scaled to the label's Dynamic Type size.
struct DSLabelModifier: ViewModifier {
    let tracking: CGFloat
    let style: DSTextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.textCase(.uppercase)
            .tracking(DSTextStyle.trackingPoints(em: tracking, style: style, category: UIContentSizeCategory(dynamicTypeSize)))
    }
}

extension DSTextStyle {
    /// Letter-spacing in points for an em value at a content size.
    static func trackingPoints(em: CGFloat, style: DSTextStyle, category: UIContentSizeCategory) -> CGFloat {
        em * style.scaledSize(for: category)
    }
}

/// Applies a style at the environment's Dynamic Type size; label styles also get caps, and labels and
/// section titles their tracking.
struct DSFontModifier: ViewModifier {
    let style: DSTextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let size = style.scaledSize(for: UIContentSizeCategory(dynamicTypeSize))
        let styled = content.font(.system(size: size, weight: style.weight))
        if style.isCaps, let tracking = style.tracking {
            styled.textCase(.uppercase).tracking(tracking * size)
        } else if let tracking = style.tracking {
            styled.tracking(tracking * size)
        } else if style.isNumeral {
            styled.monospacedDigit()
        } else {
            styled
        }
    }
}

public extension View {
    /// Sets a design-system type style (DS-TY-02).
    func dsFont(_ style: DSTextStyle) -> some View {
        modifier(DSFontModifier(style: style))
    }

    /// Uppercase with letter-spacing in em, for caps labels; source strings stay sentence case (DS-TY-03).
    /// The spacing follows Dynamic Type with the label size, like `.dsFont(.label)`.
    func dsLabel(tracking: CGFloat = 0.04, style: DSTextStyle = .label) -> some View {
        modifier(DSLabelModifier(tracking: tracking, style: style))
    }

    /// Tabular figures, so scores and yardages line up and don't jump (DS-TY-04).
    func dsNumeric() -> some View {
        monospacedDigit()
    }
}
