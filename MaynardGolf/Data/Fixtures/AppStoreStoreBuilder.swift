//
//  AppStoreStoreBuilder.swift
//  MaynardGolf
//

#if DEBUG
import Foundation
import SwiftData
import UIKit

/// The data in `appstore/appstore.store` (#400): the store `scripts/screenshots.sh` shows by default. Four golfers
/// (Mark Tassinari, Scottie, Phil, Tiger; Mark is the marquee golfer), 25 finished rounds over five months before
/// `ModelFixtures.referenceDate` (9 and 18 holes, stroke play, singles and best-ball matches with handicaps) and a
/// best-ball match in progress on hole 4, so the Hole play and Enter score shots still have a round to show. Mark
/// also has one low round posted from another course, Stow Acres, which his Handicap screen lists as counting.
///
/// The scores are made, not random: each golfer gets a skill level (strokes over par per 18 holes) that
/// `skillLevels` searches for until the real `HandicapCalculator` gives their target index (Mark 21.0, Phil 3.0,
/// Scottie 1.0, Tiger 10.0), and `card` spreads a round's strokes over the holes, harder holes getting more.
/// Starting indexes stay empty, so the calculated index is the one every screen shows (HC-SRC-02).
/// `scripts/make-appstore-store.sh` writes the file through `AppStoreStoreWriter` in the unit tests.
@MainActor
enum AppStoreStoreBuilder {
    /// One golfer: name, color, tee and the index the rounds must produce. Everyone plays the white tees, so the
    /// round headers name one tee rather than "Mixed tees".
    struct Golfer: Sendable {
        let first: String
        let last: String
        let color: PlayerColor
        let tee: Tee
        let targetIndex: Double
        /// How many strokes a round swings either way around the golfer's level, over 18 holes.
        let spread: Double
        /// The base name of the golfer's photo in `appstore/avatars/` (`mark.jpg`, …).
        let avatar: String
    }

    /// The golfers in creation order; the first is the marquee golfer.
    static let golfers: [Golfer] = [
        Golfer(first: "Mark", last: "Tassinari", color: .lake, tee: .white, targetIndex: 21.0, spread: 5, avatar: "mark"),
        Golfer(first: "Scottie", last: "", color: .fairway, tee: .white, targetIndex: 1.0, spread: 2.5, avatar: "scottie"),
        Golfer(first: "Phil", last: "", color: .flag, tee: .white, targetIndex: 3.0, spread: 3, avatar: "phil"),
        Golfer(first: "Tiger", last: "", color: .sand, tee: .white, targetIndex: 10.0, spread: 4, avatar: "tiger"),
    ]

    /// How far a golfer's calculated index may land from their target.
    nonisolated static let tolerance = 0.3
    /// How many finished rounds there are.
    nonisolated static let finishedRounds = 25

    /// What one round is.
    struct Plan: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case stroke, singles, bestBall }
        /// 0 is the oldest round.
        let number: Int
        let kind: Kind
        let holeCount: HoleCount
        /// Golfer indexes in card order; in a match the first half is side 0.
        let members: [Int]
        let startedAt: Date
        let weather: WeatherKind
        let temperatureF: Int
    }

    /// The finished rounds, oldest first: every sixth day back from three days before the reference date, teeing off
    /// between 8 AM and 1 PM in Massachusetts (the reference date is 11 AM there). Counted
    /// back from the newest, the kinds repeat best ball, stroke (all four), singles, stroke (three) and stroke (all
    /// four), so the newest finished round is a best-ball match for Round detail and the Scorecard, played from
    /// `comebackCards`. The first three
    /// are 18 holes, so nobody's first 9-hole round is scored without an index (HC-CA-11); after that every third.
    static let plans: [Plan] = (0..<finishedRounds).map { number in
        let fromNewest = finishedRounds - 1 - number
        let holeCount: HoleCount = number < 3 || (number % 3 == 0 && fromNewest != 0) ? .eighteen : .nine
        let kind: Plan.Kind
        let members: [Int]
        switch fromNewest % 5 {
        case 0:
            kind = .bestBall
            members = [[0, 3, 1, 2], [0, 1, 2, 3], [0, 2, 1, 3]][(fromNewest / 5) % 3]
        case 2:
            kind = .singles
            members = [[0, 3], [1, 2], [0, 2], [3, 1], [0, 1]][(fromNewest / 5) % 5]
        case 3:
            kind = .stroke
            members = [0, 1, 2, 3].filter { $0 != 1 + (fromNewest / 5) % 3 }
        default:
            kind = .stroke
            members = [0, 1, 2, 3]
        }
        let kinds: [WeatherKind] = [.sunny, .partlyCloudy, .sunny, .cloudy, .windy, .sunny, .partlyCloudy]
        return Plan(number: number, kind: kind, holeCount: holeCount, members: members,
                    startedAt: ModelFixtures.daysAgo(fromNewest * 6 + 3, hour: [-3, -1, 2, -2][number % 4]),
                    weather: kinds[number % kinds.count], temperatureF: 52 + (number * 7) % 30)
    }

    /// Today's round: a 9-hole best-ball match, Mark and Tiger against Scottie and Phil, scored through hole 3.
    static let inProgress = Plan(number: finishedRounds, kind: .bestBall, holeCount: .nine, members: [0, 3, 1, 2],
                                 startedAt: ModelFixtures.daysAgo(0, hour: -1), weather: .sunny, temperatureF: 72)
    /// The holes today's round has scores for.
    nonisolated static let inProgressThrough = 3

    /// The newest finished round's scores, by golfer: the best-ball match Round detail and the Scorecard show,
    /// which Mark and Tiger win 1 UP after coming from behind. Net best ball with their frozen strokes (Mark 9,
    /// Tiger 4 on holes 1, 4, 5 and 8, Phil 1 on hole 1, Scottie 0), Mark and Tiger's margin runs AS, 1 DN, 2 DN,
    /// 2 DN, 1 DN, 1 DN, AS, AS, then 1 UP on the 9th. Each hole's result holds if a re-tune moves anyone's strokes
    /// by one: a hole where that stroke would land is decided by a player it doesn't touch.
    nonisolated static let comebackCards: [Int: [Int]] = [
        0: [6, 7, 5, 5, 4, 5, 4, 5, 4], // Mark
        1: [4, 4, 3, 3, 4, 3, 4, 4, 4], // Scottie
        2: [6, 5, 2, 4, 5, 4, 5, 5, 4], // Phil
        3: [5, 6, 4, 4, 5, 3, 5, 6, 5], // Tiger
    ]

    /// `golfer`'s scores in `plan`: the scripted comeback for the newest finished round, otherwise `card` at `level`.
    static func strokes(golfer: Int, plan: Plan, level: Double, holes: [RoundHole]) -> [Int] {
        if plan.number == finishedRounds - 1, let scripted = comebackCards[golfer] { return scripted }
        return card(golfer: golfer, spread: golfers[golfer].spread, level: level, round: plan.number, holes: holes)
    }

    /// A score posted from an outside course (HC-CA-12, #252): no hole scores, only the gross and the course's values.
    struct OutsideRound: Sendable {
        let golfer: Int
        let courseName: String
        let teeName: String
        let courseRating: Double
        let slope: Int
        let gross: Int
        let holeCount: HoleCount
        /// Days before `ModelFixtures.referenceDate` it was played.
        let daysAgo: Int

        /// The day it counts as played, stored as the repository stores a day (DM-OS-04): 12:00 UTC.
        var playedOn: Date {
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = .gmt
            return OutsideScoreRules.storedDay(ModelFixtures.daysAgo(daysAgo), calendar: utc)
        }

        /// Its 18-hole differential as the calculator works it out (HC-CA-12).
        var differential: Double { 113 / Double(slope) * (Double(gross) - courseRating) }
    }

    /// Mark's low round away from Maynard: 88 at Stow Acres (North) from the white tees, rating 70.7 and slope 127
    /// (the published scorecard), a differential of 15.4, his best by far, so it counts toward his 21.0. It's 17 days
    /// before the reference date, among his newest 20.
    static let outsideRounds = [
        OutsideRound(golfer: 0, courseName: "Stow Acres (North)", teeName: "White", courseRating: 70.7, slope: 127,
                     gross: 88, holeCount: .eighteen, daysAgo: 17),
    ]

    // MARK: Scores

    /// A deterministic number in 0..<1 for three integers (SplitMix64), so the data is the same on every run.
    nonisolated static func unit(_ a: Int, _ b: Int, _ c: Int) -> Double {
        var z = UInt64(bitPattern: Int64(a &* 73_856_093 ^ b &* 19_349_663 ^ c &* 83_492_791)) &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(UInt64(1) << 53)
    }

    /// One golfer's scores for one round at `level` strokes over par per 18 holes. The round swings by up to
    /// `spread` either way; each hole gets its share, more on harder holes, plus a little noise, and the fractions
    /// are carried from hole to hole so the total stays put. Every score is between a birdie and par + 5.
    nonisolated static func card(golfer: Int, spread: Double, level: Double, round: Int, holes: [RoundHole]) -> [Int] {
        let total = level + (unit(golfer, round, 1) * 2 - 1) * spread
        let perHole = total / 18
        let count = Double(holes.count)
        var carried = unit(golfer, round, 2)
        return holes.enumerated().map { offset, hole in
            let difficulty = ((count + 1) / 2 - Double(hole.handicap)) / count
            let expected = perHole + 0.8 * difficulty + (unit(golfer, round, 10 + offset) - 0.5) * 1.1
            let before = carried.rounded(.down)
            carried += expected
            let over = Int(carried.rounded(.down) - before)
            return min(max(hole.par + over, max(hole.par - 1, 2)), min(hole.par + 5, 12))
        }
    }

    /// Every golfer's level, chosen so the calculator gives their target index: the level whose index is nearest
    /// the target, searched in half-stroke steps from −8 to 45, then in steps of 0.05 around the best of those.
    static func skillLevels(course: Course) -> [Double] {
        var levels: [Double] = []
        for golfer in golfers.indices {
            var best = (level: 0.0, miss: Double.infinity)
            let coarse = (-16...90).map { Double($0) * 0.5 }
            for pass in 0..<2 {
                let candidates = pass == 0 ? coarse : (-10...10).map { best.level + Double($0) * 0.05 }
                for level in candidates {
                    guard let index = index(golfer: golfer, levels: [golfer: level], course: course) else { continue }
                    let miss = abs(index - golfers[golfer].targetIndex)
                    if miss < best.miss { best = (level, miss) }
                }
            }
            levels.append(best.level)
        }
        return levels
    }

    /// The calculated index `golfer`'s finished rounds give at `levels` (nil with fewer than three).
    static func index(golfer: Int, levels: [Int: Double], course: Course) -> Double? {
        HandicapCalculator(course: course).handicap(startingIndex: nil, rounds: handicapRounds(golfer: golfer, levels: levels, course: course)).index
    }

    /// `golfer`'s finished rounds and outside scores as the calculator reads them (the same values
    /// `HandicapRound.rounds` and `HandicapRound.outside` make from the store), oldest first.
    static func handicapRounds(golfer: Int, levels: [Int: Double], course: Course) -> [HandicapRound] {
        let outside = outsideRounds.enumerated().filter { $0.element.golfer == golfer }.map { number, score in
            HandicapRound(id: UUID(uuidString: String(format: "00000000-0000-0001-%04X-%012X", golfer, number))!,
                          date: score.playedOn, holeCount: score.holeCount, tee: nil, strokes: [], isComplete: true,
                          outside: .init(gross: score.gross, courseName: score.courseName, courseRating: score.courseRating,
                                         slope: score.slope))
        }
        return (maynardRounds(golfer: golfer, levels: levels, course: course) + outside).sorted { $0.date < $1.date }
    }

    /// `golfer`'s finished Maynard rounds as the calculator reads them.
    private static func maynardRounds(golfer: Int, levels: [Int: Double], course: Course) -> [HandicapRound] {
        plans.filter { $0.members.contains(golfer) }.map { plan in
            let holes = RoundHoleBuilder.holes(course: course, holeCount: plan.holeCount)
            let strokes = strokes(golfer: golfer, plan: plan, level: levels[golfer] ?? 0, holes: holes)
            return HandicapRound(id: UUID(uuidString: String(format: "00000000-0000-0000-%04X-%012X", golfer, plan.number))!,
                                 date: plan.startedAt, holeCount: plan.holeCount, tee: golfers[golfer].tee, strokes: strokes,
                                 isComplete: true)
        }
    }

    // MARK: Writing

    /// Inserts the golfers and rounds into `context` and saves. `photos` are stored photo data (`avatarData`) by
    /// golfer index; a golfer without one shows initials.
    static func populate(_ context: ModelContext, photos: [Int: Data] = [:]) throws {
        let course = try BundleCourseProvider().course(id: AppDependencies.courseID)
        let calculator = HandicapCalculator(course: course)
        let levels = skillLevels(course: course)
        let levelsByGolfer = Dictionary(uniqueKeysWithValues: levels.enumerated().map { ($0.offset, $0.element) })
        let history = golfers.indices.map { handicapRounds(golfer: $0, levels: levelsByGolfer, course: course) }
        let players = golfers.enumerated().map { index, golfer in
            let player = ModelFixtures.player(golfer.first, golfer.last, color: golfer.color, in: context,
                                              createdAt: ModelFixtures.daysAgo(200 - index), isMarquee: index == 0)
            player.photoData = photos[index]
            return player
        }

        for plan in plans + [inProgress] {
            // A match freezes each golfer's index from the rounds before it, as New round would (MP-HC-02).
            let inputs = plan.members.enumerated().map { position, golfer -> RoundSetup.Player in
                let side: Int? = plan.kind == .stroke ? nil : (position < plan.members.count / 2 ? 0 : 1)
                let before = calculator.calculatedIndex(rounds: history[golfer], upTo: plan.startedAt.addingTimeInterval(-60))
                let handicap = before.map { PlayerHandicap(index: $0, source: .calculated, roundsUsed: 0) }
                    ?? PlayerHandicap(index: golfers[golfer].targetIndex, source: .starting, roundsUsed: 0)
                return RoundSetup.Player(id: players[golfer].id, tee: golfers[golfer].tee, side: side, handicap: handicap)
            }
            let setup = try RoundSetup(players: inputs, course: course, holeCount: plan.holeCount,
                                       format: plan.kind == .stroke ? .stroke : .match,
                                       teamFormat: plan.kind == .bestBall ? .bestBall : nil,
                                       usesHandicaps: plan.kind != .stroke, marqueePlayerID: players[0].id)
            let round = try Round.start(in: context, setup: setup, startedAt: plan.startedAt,
                                        weather: ModelFixtures.weather(plan.weather, temperatureF: plan.temperatureF, at: plan.startedAt))
            let holes = RoundHoleBuilder.holes(course: course, holeCount: plan.holeCount)
            let through = plan == inProgress ? inProgressThrough : plan.holeCount.rawValue
            for entry in round.sortedEntries {
                let golfer = plan.members[entry.cardPosition]
                let strokes = strokes(golfer: golfer, plan: plan, level: levels[golfer], holes: holes)
                for hole in 1...through {
                    try entry.setStrokes(strokes[hole - 1], forHole: hole, at: plan.startedAt.addingTimeInterval(Double(hole) * 840))
                }
            }
            round.currentHole = plan == inProgress ? inProgressThrough + 1 : plan.holeCount.rawValue
        }
        for score in outsideRounds {
            let outsideCourse = ModelFixtures.outsideCourse(score.courseName, tee: score.teeName, rating: score.courseRating,
                                                            slope: score.slope, in: context,
                                                            createdAt: ModelFixtures.daysAgo(score.daysAgo))
            ModelFixtures.outsideScore(score.gross, holeCount: score.holeCount, for: players[score.golfer], at: outsideCourse,
                                       playedOn: ModelFixtures.daysAgo(score.daysAgo), in: context)
        }
        try context.save()
    }

    /// A photo file's data as Add photo stores it (AP-PH-04): the centered square, at most 1024 pixels, as JPEG.
    /// Nil if the data isn't an image.
    static func avatarData(from file: Data) -> Data? {
        guard let image = PhotoEncoder.downsampled(file) else { return nil }
        let size = PhotoEncoder.pixelSize(of: image)
        let side = min(size.width, size.height)
        return PhotoEncoder.squareJPEG(from: image, crop: CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2,
                                                                 width: side, height: side))
    }

    /// The file extensions a photo in `appstore/avatars/` may have, in the order they're looked for.
    nonisolated static let avatarExtensions = ["jpg", "jpeg", "png", "heic"]

    /// Each golfer's photo from `folder` (`mark.jpg`, `scottie.png`, …), encoded with `avatarData`, by golfer index.
    /// A missing or unreadable file is skipped.
    static func photos(in folder: URL) -> [Int: Data] {
        var result: [Int: Data] = [:]
        for (index, golfer) in golfers.enumerated() {
            for ext in avatarExtensions {
                let url = folder.appending(path: "\(golfer.avatar).\(ext)")
                if let file = try? Data(contentsOf: url), let data = avatarData(from: file) {
                    result[index] = data
                    break
                }
            }
        }
        return result
    }
}
#endif
