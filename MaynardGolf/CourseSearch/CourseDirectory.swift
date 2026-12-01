//
//  CourseDirectory.swift
//  MaynardGolf
//

import Foundation

/// One course from the course list on the device (20-course-search CS-DIR-02): what Find course shows and what the
/// rating lookup needs to find it on GolfCore (CS-RT-01). From OpenGolf, so it has no rating or slope.
struct CourseDirectoryEntry: Equatable, Hashable, Sendable, Identifiable {
    /// The OpenGolf id, 32 hex digits: the rating cache's key (CS-CA-01).
    let id: String
    let name: String
    /// Empty for a few courses OpenGolf has no city for.
    let city: String
    /// The two-letter state.
    let state: String
    /// OpenGolf's hole count; unreliable, so only informational (spike #295).
    let holes: Int?
    let coordinate: Coordinate

    /// "Hudson, MA", or "MA" without a city (HS-FC-03).
    var place: String { city.isEmpty ? state : "\(city), \(state)" }
}

/// Why the bundled course list couldn't be read (CS-SR-05).
enum CourseDirectoryError: Error, Equatable {
    /// Not raw DEFLATE, or not UTF-8.
    case unreadable
    /// The header names another format than `CourseDirectory.format`.
    case unknownFormat(String)
}

/// The course list and its search (20-course-search CS-SR, #297): every course's name and city words in one array of
/// normalized tokens, sorted, searched by binary search. Pure, 100 % unit coverage (CS-SR-04).
///
/// The spike (#295) measured this on the full list: built in about 90 ms, the worst query (a single common word, 10,000
/// matches) under 3 ms, so no trie is needed. Each course's words are precomputed, and only the top `limit` are kept.
struct CourseDirectory: Sendable {
    /// The resource format `tools/make-course-directory.py` writes (CS-DIR-02).
    static let format = "MaynardGolf course directory 1"
    /// Results per search (CS-SR-02).
    static let limit = 20
    /// Typed characters before anything is listed (CS-SR-02).
    static let minimumQueryLength = 2
    /// Courses this close to the player come first in each tier, when location is already allowed (CS-SR-03).
    static let nearbyMiles = 50.0
    /// Courses this close to the home course are left out: Maynard rounds already count (CS-DIR-04).
    static let homeExclusionMetres = 1_000.0

    /// A word of a course's name or city, and where it is: 0 the name's first word, 1 another word of the name, 2 only
    /// in the city. A one-word search ranks from this alone (CS-SR-03), with no string work per course.
    private struct Token: Sendable {
        let word: String
        let course: Int32
        let kind: UInt8
    }

    let entries: [CourseDirectoryEntry]
    private let nameWords: [[String]]
    private let cityWords: [[String]]
    /// Each course's place in A–Z order (name, then city), so ranking compares integers, not strings.
    private let alphabetical: [Int32]
    private let tokens: [Token]

    /// The list without the courses within `homeExclusionMetres` of `home` (the course data's coordinate, X-16).
    init(entries: [CourseDirectoryEntry], excludingNear home: Coordinate? = nil) {
        let kept = home.map { home in
            entries.filter { YardageCalculator.yards(from: $0.coordinate, to: home) * YardageCalculator.metresPerYard > Self.homeExclusionMetres }
        } ?? entries
        self.entries = kept
        nameWords = kept.map { Self.words($0.name) }
        cityWords = kept.map { Self.words($0.city) }
        // Normalized once, then sorted: normalizing inside the comparison would repeat it n log n times.
        let keys = kept.map { (Self.normalize($0.name), Self.normalize($0.city)) }
        var alphabetical = [Int32](repeating: 0, count: kept.count)
        for (rank, index) in kept.indices.sorted(by: { keys[$0] < keys[$1] }).enumerated() { alphabetical[index] = Int32(rank) }
        self.alphabetical = alphabetical
        var tokens: [Token] = []
        tokens.reserveCapacity(kept.count * 6)
        for index in kept.indices {
            var kinds: [String: UInt8] = [:]
            for (position, word) in nameWords[index].enumerated() { kinds[word] = min(kinds[word] ?? 2, position == 0 ? 0 : 1) }
            for word in cityWords[index] where kinds[word] == nil { kinds[word] = 2 }
            for (word, kind) in kinds { tokens.append(Token(word: word, course: Int32(index), kind: kind)) }
        }
        self.tokens = tokens.sorted { $0.word < $1.word }
    }

    /// Lowercased, without straight or curly apostrophes or diacritics ("Émerald" → "emerald").
    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
            .replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
    }

    /// The words of `text`, normalized: runs of letters and digits, with apostrophes removed and other punctuation separating ("St. Andrews" → st, andrews).
    static func words(_ text: String) -> [String] {
        normalize(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Up to `limit` courses for `query` (CS-SR-01…03): every typed word starts a word of the name or the city.
    /// Ranked (1) the name starts with the typed words, (2) every typed word starts a word of the name, (3) a word
    /// matched only the city; with `near` (location already allowed), courses within `nearbyMiles` first in each
    /// tier; then A–Z by name, then city.
    func search(_ query: String, near: Coordinate? = nil, limit: Int = CourseDirectory.limit) -> [CourseDirectoryEntry] {
        let typed = Self.words(query)
        guard query.trimmingCharacters(in: .whitespacesAndNewlines).count >= Self.minimumQueryLength, !typed.isEmpty else { return [] }
        // Seed with the typed word that has the fewest matches.
        let ranges = typed.map(range)
        let seed = ranges.dropFirst().reduce(ranges[0]) { $1.count < $0.count ? $1 : $0 } // `typed` isn't empty
        // Each matched course's tier: from the tokens for one word; else by checking every word against the course.
        var tiers = [UInt8](repeating: .max, count: entries.count)
        var matched: [Int] = []
        for position in seed {
            let token = tokens[position], index = Int(token.course)
            if tiers[index] == .max { matched.append(index) }
            if typed.count == 1 {
                tiers[index] = min(tiers[index], token.kind)
            } else if tiers[index] == .max {
                tiers[index] = tier(typed, index: index).map(UInt8.init) ?? .max - 1
            }
        }
        // tier, then nearby, then A–Z, packed into one integer per course so the sort compares integers.
        var ranked: [(key: Int, index: Int)] = []
        ranked.reserveCapacity(matched.count)
        for index in matched where tiers[index] < .max - 1 {
            let isNear = near.map { YardageCalculator.yards(from: entries[index].coordinate, to: $0) / 1_760 <= Self.nearbyMiles } ?? false
            ranked.append(((Int(tiers[index]) * 2 + (isNear ? 0 : 1)) << 32 | Int(alphabetical[index]), index))
        }
        ranked.sort { $0.key < $1.key }
        return ranked.prefix(limit).map { entries[$0.index] }
    }

    /// 0: the name starts with the typed words; 1: every typed word starts a name word; 2: one matched only the
    /// city; nil: a typed word starts no word of either.
    private func tier(_ typed: [String], index: Int) -> Int? {
        let name = nameWords[index], city = cityWords[index]
        var cityOnly = false
        for word in typed where !name.contains(where: { $0.hasPrefix(word) }) {
            guard city.contains(where: { $0.hasPrefix(word) }) else { return nil }
            cityOnly = true
        }
        if cityOnly { return 2 }
        // The typed words, in order, are the name's first words, the last one possibly unfinished.
        let leading = name.count >= typed.count
            && zip(typed.dropLast(), name).allSatisfy { $0 == $1 }
            && name[typed.count - 1].hasPrefix(typed[typed.count - 1])
        return leading ? 0 : 1
    }

    /// The tokens starting with `prefix`: binary search for the first, then forward while they match.
    private func range(_ prefix: String) -> Range<Int> {
        var low = 0, high = tokens.count
        while low < high {
            let middle = (low + high) / 2
            if tokens[middle].word < prefix { low = middle + 1 } else { high = middle }
        }
        var end = low
        while end < tokens.count, tokens[end].word.hasPrefix(prefix) { end += 1 }
        return low..<end
    }

    /// The courses in a resource's text (CS-DIR-02): a `#` header naming `format`, then one tab-separated course per
    /// line. A line that doesn't have the seven fields, or whose coordinates aren't numbers, is skipped.
    static func parse(_ text: String) throws(CourseDirectoryError) -> [CourseDirectoryEntry] {
        var lines = ArraySlice(text.split(separator: "\n"))
        guard let header = lines.popFirst(), header.hasPrefix("#") else { throw .unknownFormat("") }
        let format = String(header.dropFirst().prefix { $0 != "\t" })
        guard format == Self.format else { throw .unknownFormat(format) }
        return lines.compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 7, let latitude = Double(fields[5]), let longitude = Double(fields[6]) else { return nil }
            return CourseDirectoryEntry(id: String(fields[0]), name: String(fields[1]), city: String(fields[2]), state: String(fields[3]),
                                        holes: Int(fields[4]), coordinate: Coordinate(latitude: latitude, longitude: longitude))
        }
    }

    /// The courses in a bundled resource: raw DEFLATE of the text (CS-DIR-02).
    static func decode(_ resource: Data) throws(CourseDirectoryError) -> [CourseDirectoryEntry] {
        guard let inflated = try? (resource as NSData).decompressed(using: .zlib) as Data,
              let text = String(data: inflated, encoding: .utf8) else { throw .unreadable }
        return try parse(text)
    }
}
