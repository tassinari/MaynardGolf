//
//  CourseEntry.swift
//  MaynardGolf
//

import Foundation

/// The tees a golfer picks from when typing a course in (the rating sheet, HS-FC-08; Add course, HS-AC-02): the
/// boards' list. The stored tee name is the color's name in the golfer's language ("White"), shown as "White tees".
enum ManualTee: String, CaseIterable, Identifiable, Sendable {
    case white, blue, yellow, red, black

    var id: Self { self }

    /// The tee's name as saved on the course (DM-OC-09).
    var name: String {
        switch self {
        case .white: String(localized: "White", comment: "A tee color, saved as the course's tee and shown as 'White tees'.")
        case .blue: String(localized: "Blue", comment: "A tee color, saved as the course's tee and shown as 'Blue tees'.")
        case .yellow: String(localized: "Yellow", comment: "A tee color, saved as the course's tee and shown as 'Yellow tees'.")
        case .red: String(localized: "Red", comment: "A tee color, saved as the course's tee and shown as 'Red tees'.")
        case .black: String(localized: "Black", comment: "A tee color, saved as the course's tee and shown as 'Black tees'.")
        }
    }
}

/// A rating and slope typed from the scorecard, with the tee (HS-FC-08, HS-AC-02, 03): parsed and checked against the
/// WHS ranges (DM-OC-04, 05). Pure, 100 %; the rating sheet and Add course share it.
struct ManualCourseEntry: Equatable, Sendable {
    var tee: ManualTee = .white
    /// As typed: "71.2" or "71,2".
    var ratingText = ""
    var slopeText = ""
    /// Set when OK or Save course was tapped, so empty fields say what they need too.
    var showsAllErrors = false

    /// The rating with at most one decimal after a dot or a comma; nil otherwise.
    var rating: Double? {
        let text = ratingText.trimmingCharacters(in: .whitespaces)
        guard text.wholeMatch(of: /\d{2}([.,]\d)?/) != nil else { return nil }
        return Double(text.replacingOccurrences(of: ",", with: "."))
    }

    var slope: Int? { Int(slopeText.trimmingCharacters(in: .whitespaces)) }

    /// "Enter a rating from 50.0 to 85.0." for something invalid, or for nothing once `showsAllErrors`.
    var ratingError: String? {
        guard showsAllErrors || !ratingText.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        if let rating, (try? OutsideScoreRules.courseRating(rating)) != nil { return nil }
        return String(localized: "Enter a rating from 50.0 to 85.0.", comment: "Add course: the course rating isn't valid.")
    }

    /// "Enter a slope from 55 to 155." for something invalid, or for nothing once `showsAllErrors`.
    var slopeError: String? {
        guard showsAllErrors || !slopeText.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        if let slope, OutsideScoreRules.slopeRange.contains(slope) { return nil }
        return String(localized: "Enter a slope from 55 to 155.", comment: "Add course: the slope rating isn't valid.")
    }

    /// Both numbers in range.
    var isValid: Bool {
        guard let rating, let slope else { return false }
        return (try? OutsideScoreRules.courseRating(rating)) != nil && OutsideScoreRules.slopeRange.contains(slope)
    }
}

/// The tee sheet's contents (HS-FC-06): a section per rated layout, a row per tee. Pure, 100 %.
enum TeeSheet {
    /// One layout's tees; `title` is nil for a club with one course.
    struct Section: Equatable, Identifiable, Sendable {
        let title: String?
        let rows: [Row]
        var id: String { title ?? "" }
    }

    /// One tee as listed and as it would be saved.
    struct Row: Equatable, Identifiable, Sendable {
        let layout: String?
        let tee: RatedTee
        /// The tee name saved on the course (DM-OC-09): the tee's name, with "(Men)" or "(Women)" when the layout rates
        /// the same name for both, so the two stay two courses (DM-OC-03).
        let savedTeeName: String
        /// "White tees".
        let title: String
        /// "70.8/130", with " · Women" when the layout rates the same name for both.
        let detail: String
        let swatch: TeeSwatch

        var id: String { "\(layout ?? "")|\(savedTeeName)|\(tee.rating)|\(tee.slope)" }
    }

    static func sections(_ layouts: [RatedLayout], locale: Locale = .current) -> [Section] {
        layouts.map { layout in
            // Tee names this layout rates for both men and women.
            let forBoth = Set(Dictionary(grouping: layout.tees, by: { CourseDirectory.normalize($0.name) })
                .filter { Set($0.value.compactMap(\.gender)).count > 1 }.keys)
            let rows = layout.tees.map { tee -> Row in
                let both = forBoth.contains(CourseDirectory.normalize(tee.name))
                let gender = both ? tee.gender.map(genderName) : nil
                let numbers = AddOutsideScoreViewModel.ratingAndSlope(rating: tee.rating, slope: tee.slope, locale: locale)
                let saved = gender.map { String(localized: "\(tee.name) (\($0))", comment: "A tee saved for one gender when the course rates it for both, e.g. 'White (Women)'.") } ?? tee.name
                return Row(layout: layout.name, tee: tee, savedTeeName: String(saved.prefix(OutsideScoreRules.maximumTeeLength)),
                           title: AddOutsideScoreViewModel.tees(tee.name),
                           detail: gender.map { "\(numbers) · \($0)" } ?? numbers, swatch: TeeSwatch(teeName: tee.name))
            }
            return Section(title: layout.name, rows: rows)
        }
    }

    static func genderName(_ gender: TeeGender) -> String {
        switch gender {
        case .men: String(localized: "Men", comment: "Tee sheet: a tee rated for men, when the course rates the same tee for women too.")
        case .women: String(localized: "Women", comment: "Tee sheet: a tee rated for women, when the course rates the same tee for men too.")
        }
    }

    /// The course name to save (CS-RT-05, DM-OC-02): the picked course's name, with the layout's after it when the club
    /// has several, trimmed to 60 characters at a word boundary.
    static func courseName(_ course: String, layout: String?) -> String {
        let full = [course, layout].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
        return trimmed(full)
    }

    /// `name` cut to `OutsideScoreRules.maximumNameLength` at the last space before the limit (or at the limit with
    /// no space).
    static func trimmed(_ name: String) -> String {
        let limit = OutsideScoreRules.maximumNameLength
        guard name.count > limit else { return name }
        let cut = name.prefix(limit + 1)
        guard let space = cut.lastIndex(of: " "), space > cut.startIndex else { return String(name.prefix(limit)) }
        return String(cut[..<space]).trimmingCharacters(in: .whitespaces)
    }
}

/// A tee's color dot on the tee sheet (HS-FC-06), from the first color word in its name ("Blue/White" is blue; "Gold"
/// shows yellow). A name without one ("Championship") gets the neutral outlined dot. Pure, 100 %.
enum TeeSwatch: Equatable, Sendable {
    case white, blue, yellow, red, black, green, neutral

    init(teeName: String) {
        let colors: [String: TeeSwatch] = ["white": .white, "blue": .blue, "yellow": .yellow, "gold": .yellow, "red": .red,
                                            "black": .black, "green": .green]
        self = CourseDirectory.words(teeName).lazy.compactMap { colors[$0] }.first ?? .neutral
    }
}
