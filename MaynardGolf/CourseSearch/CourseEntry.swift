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
        /// The tee name saved on the course (DM-OC-09), unique in its layout so no two rows share a saved course
        /// (DM-OC-03): the tee's name, or, when the layout lists the name more than once, the name with its gender
        /// ("White (Women)") or, without a gender that tells it apart, its numbers ("White 70.8/130").
        let savedTeeName: String
        /// "White tees".
        let title: String
        /// "70.8/130", with " · Women" when the gender tells the row apart from another with the same name.
        let detail: String
        let swatch: TeeSwatch

        var id: String { "\(layout ?? "")|\(savedTeeName)" }
    }

    static func sections(_ layouts: [RatedLayout], locale: Locale = .current) -> [Section] {
        layouts.map { layout in
            // Exact duplicates (GolfCore doesn't de-duplicate) are one tee (#310's review).
            var seen = Set<RatedTee>()
            let tees = layout.tees.filter { seen.insert(RatedTee(name: CourseDirectory.normalize($0.name), gender: $0.gender,
                                                                 rating: $0.rating, slope: $0.slope)).inserted }
            let rows = tees.map { tee -> Row in
                let sameName = tees.filter { OutsideScoreRules.sameName(savedName($0.name, suffix: nil, isGender: false),
                                                                      savedName(tee.name, suffix: nil, isGender: false)) }
                let numbers = AddOutsideScoreViewModel.ratingAndSlope(rating: tee.rating, slope: tee.slope, locale: locale)
                // The gender tells the row apart only when no other tee with this name has the same (or no) gender.
                let gender = sameName.count > 1 && tee.gender != nil && sameName.filter({ $0.gender == tee.gender }).count == 1
                    ? tee.gender.map(genderName) : nil
                let suffix: String? = sameName.count == 1 ? nil : gender ?? numbers
                return Row(layout: layout.name, tee: tee, savedTeeName: savedName(tee.name, suffix: suffix, isGender: gender != nil),
                           title: AddOutsideScoreViewModel.tees(tee.name),
                           detail: gender.map { "\(numbers) · \($0)" } ?? numbers, swatch: TeeSwatch(teeName: tee.name))
            }
            return Section(title: layout.name, rows: rows)
        }
    }

    /// The tee name to save: `name`, or with `suffix` ("White (Women)", "White 70.8/130"), within
    /// `OutsideScoreRules.maximumTeeLength` by shortening the name, never the suffix, so it stays unique.
    static func savedName(_ name: String, suffix: String?, isGender: Bool,
                          genderFormat: (String, String) -> String = { base, suffix in
                              String(localized: "\(base) (\(suffix))", comment: "A tee saved for one gender when the course rates it for both, e.g. 'White (Women)'.")
                          }) -> String {
        let limit = OutsideScoreRules.maximumTeeLength
        var base = String(name.prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let suffix else { return base }
        // Budget the actual localized result: translations can change both the gender word and the format.
        func formatted() -> String { isGender ? genderFormat(base, suffix) : "\(base) \(suffix)" }
        var result = formatted()
        while result.count > limit && !base.isEmpty {
            base = String(base.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            result = formatted()
        }
        return result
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
