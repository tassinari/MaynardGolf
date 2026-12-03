import Foundation

/// Shared, localized match text (MP-TX-01…05, #322). Side names stay in card order; identities determine wins.
enum MatchFormatter {
    /// The reference side's compact live tag, including a true distinction between UP, DN and All square.
    static func tag(margin: Int, locale: Locale = .current) -> String {
        if margin == 0 { return allSquare(abbreviated: false, locale: locale) }
        if margin > 0 { return up(margin, locale: locale) }
        return String(localized: "\(-margin)DN", locale: locale, comment: "Match tag: the reference side is down this many holes.")
    }

    /// Narrow scorecard cells (also used by Round detail and PDF) abbreviate a live tie.
    static func scorecard(margin: Int, locale: Locale = .current) -> String {
        margin == 0 ? allSquare(abbreviated: true, locale: locale) : tag(margin: margin, locale: locale)
    }

    /// No final-result text while the match remains open (MP-TX-03).
    static func result(_ state: MatchScoring.State, locale: Locale = .current) -> String? {
        switch state {
        case let .closed(_, lead, left): closed(lead, left: left, locale: locale)
        case let .wonOnLast(_, lead): up(lead, locale: locale)
        case .halved: String(localized: "Halfed", locale: locale, comment: "Match result: tied after all holes.")
        case .allSquare, .up: nil
        }
    }

    /// Only the leading/winning side receives a chip; ties are shared above both sides.
    static func sideTag(_ state: MatchScoring.State, for side: MatchScoring.Side,
                        locale: Locale = .current) -> String? {
        switch state {
        case .up(let leader, let lead):
            return side == leader ? tag(margin: lead, locale: locale) : nil
        case .closed(let winner, _, _), .wonOnLast(let winner, _):
            return side == winner ? result(state, locale: locale) : nil
        case .allSquare, .halved: return nil
        }
    }

    /// History badges follow All rounds: spaced UP margins, compact Half, and unchanged close-outs (#389).
    static func historyTag(_ state: MatchScoring.State, for side: MatchScoring.Side, locale: Locale = .current) -> String? {
        switch state {
        case .up(let leader, let lead), .wonOnLast(let leader, let lead):
            guard side == leader else { return nil }
            return String(localized: "\(lead) UP", locale: locale, comment: "Round history badge: the leading or winning side's hole margin.")
        case .halved:
            return String(localized: "Half", locale: locale, comment: "Round history badge: a tied match.")
        case .allSquare:
            return sharedTag(state, locale: locale)
        case .closed:
            return sideTag(state, for: side, locale: locale)
        }
    }

    /// Tied match chips belong above both sides in Hole play and Round detail.
    static func sharedTag(_ state: MatchScoring.State, abbreviatesAllSquare: Bool = false, locale: Locale = .current) -> String? {
        switch state {
        case .allSquare:
            return allSquare(abbreviated: abbreviatesAllSquare, locale: locale)
        case .halved: return result(state, locale: locale)
        case .up, .closed, .wonOnLast: return nil
        }
    }

    /// Foundation supplies locale-specific punctuation, including the English compact ampersand (MP-TX-04).
    static func sideName(_ firstNames: [String], locale: Locale = .current) -> String {
        firstNames.formatted(.list(type: .and, width: .short).locale(locale))
    }

    /// Leading-side live text and winner-relative final text, shared by Home and every round row (MP-TX-05).
    static func liveLine(_ match: MatchScoring, sideA: [String], sideB: [String], abbreviatesAllSquare: Bool = false, locale: Locale = .current) -> String {
        func name(_ side: MatchScoring.Side) -> String { sideName(side == .a ? sideA : sideB, locale: locale) }
        switch match.state {
        case .allSquare:
            if abbreviatesAllSquare {
                return String(localized: "AS thru \(match.thru)", locale: locale, comment: "Round detail: all square abbreviated, followed by the decided hole count.")
            }
            return String(localized: "All square thru \(match.thru)", locale: locale, comment: "Live match line when neither side leads.")
        case let .up(side, lead):
            let side = name(side), tag = up(lead, locale: locale)
            return String(localized: "\(side) \(tag) thru \(match.thru)", locale: locale, comment: "Live match line: leading side, UP tag, decided hole count.")
        case let .closed(winner, lead, left):
            return won(name(winner), result: closed(lead, left: left, locale: locale), locale: locale)
        case let .wonOnLast(winner, lead):
            return won(name(winner), result: up(lead, locale: locale), locale: locale)
        case .halved:
            return String(localized: "Match halved", locale: locale, comment: "Final match line for a tie.")
        }
    }

    /// Round rows state the match result without ranking or highlighting score chips (DS-CN-04).
    static func rowLine(_ match: MatchScoring, sideA: [String], sideB: [String], locale: Locale = .current) -> String {
        let text: String
        switch match.state {
        case .halved: return String(localized: "Match: Halfed", locale: locale, comment: "Round row: a final tied match.")
        case .closed(let winner, let lead, let left):
            let name = sideName(winner == .a ? sideA : sideB, locale: locale)
            text = "\(name) \(closed(lead, left: left, locale: locale))"
        case .wonOnLast(let winner, let lead):
            let name = sideName(winner == .a ? sideA : sideB, locale: locale)
            text = "\(name) \(up(lead, locale: locale))"
        case .allSquare, .up:
            text = liveLine(match, sideA: sideA, sideB: sideB, locale: locale)
        }
        return String(localized: "Match: \(text)", locale: locale, comment: "Round row: the winning side/result or live match state.")
    }

    /// Selects the full live wording or the compact notation used on detail/scorecard surfaces.
    private static func allSquare(abbreviated: Bool, locale: Locale) -> String {
        if abbreviated {
            return String(localized: "AS", locale: locale, comment: "All square, abbreviated for scorecard, Round detail and PDF match status.")
        }
        return String(localized: "All square", locale: locale, comment: "Full match status when neither side leads.")
    }

    private static func up(_ lead: Int, locale: Locale) -> String {
        String(localized: "\(lead)UP", locale: locale, comment: "Match tag or result: a lead of this many holes.")
    }

    private static func closed(_ lead: Int, left: Int, locale: Locale) -> String {
        String(localized: "\(lead)&\(left)", locale: locale, comment: "Match close-out result: holes ahead and holes left, e.g. 3&2.")
    }

    private static func won(_ side: String, result: String, locale: Locale) -> String {
        String(localized: "\(side) won \(result)", locale: locale, comment: "Final match line: winning side and result.")
    }
}
