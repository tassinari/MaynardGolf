import Foundation

/// A validated, frozen tee-off value (MP-FMT-01…08, DM-RD-13, #319). No SwiftData or live player objects.
/// Build once from the manager's current indexes; persistence copies these outputs without recalculating.
struct RoundSetup: Equatable, Sendable {
    /// A selected player in final card order, with their own tee and optional match side.
    struct Player: Equatable, Sendable {
        let id: UUID
        var tee: Tee
        var side: Int? = nil
        var handicap: PlayerHandicap = .none
    }

    /// The per-player handicap snapshot, including provenance and override kind (MP-HC-01/11/12).
    struct Entry: Equatable, Sendable {
        let playerID: UUID
        let tee: Tee
        let side: Int?
        let index: Double?
        let source: PlayerHandicap.Source
        let courseHandicap: Int?
        let handicapStrokes: Int?
        let strokesOverridden: Bool
        let indexOverridden: Bool
    }

    /// A scramble side, including a solo side; the effective value is already zeroed (MP-HC-08).
    struct Team: Equatable, Sendable {
        let side: Int
        let handicapStrokes: Int?
    }

    let courseID: String
    let holeCount: HoleCount
    let format: RoundFormat
    let teamFormat: TeamFormat?
    let usesHandicaps: Bool
    let allowancePercent: Int
    let referenceSide: Int?
    let entries: [Entry]
    let teams: [Team]

    init(players: [Player], course: Course, holeCount: HoleCount = .nine, format: RoundFormat = .stroke,
         teamFormat: TeamFormat? = nil, usesHandicaps: Bool = false, allowancePercent: Int = 85,
         overrides: PlayingHandicaps.Overrides = .init(), marqueePlayerID: UUID? = nil) throws {
        guard (1...4).contains(players.count) else { throw RoundError.playerCount(players.count) }
        guard Set(players.map(\.id)).count == players.count else { throw RoundError.duplicatePlayer }
        guard (0...100).contains(allowancePercent) else { throw RoundError.allowance }
        if format == .stroke {
            guard players.allSatisfy({ $0.side == nil }) else { throw RoundError.sides }
            guard teamFormat == nil else { throw RoundError.teamFormat }
        } else {
            guard players.allSatisfy({ $0.side == 0 || $0.side == 1 }),
                  (1...3).contains(players.filter { $0.side == 0 }.count),
                  (1...3).contains(players.filter { $0.side == 1 }.count) else { throw RoundError.sides }
            guard (players.count > 2) == (teamFormat != nil) else { throw RoundError.teamFormat }
        }
        let inputs = try players.map { player -> PlayingHandicaps.Player in
            guard let tee = course.tee(player.tee) else { throw RoundError.missingTee(player.tee) }
            return .init(id: player.id, handicap: player.handicap, tee: tee, side: player.side == 1 ? .b : .a)
        }
        let calculated = PlayingHandicaps(players: inputs, course: course, holeCount: holeCount,
                                          format: format == .stroke ? .stroke : .match,
                                          teamFormat: teamFormat == .scramble ? .scramble : .bestBall,
                                          allowance: allowancePercent, handicapsEnabled: usesHandicaps, overrides: overrides)
        self.courseID = course.id
        self.holeCount = holeCount
        self.format = format
        self.teamFormat = teamFormat
        self.usesHandicaps = usesHandicaps
        self.allowancePercent = allowancePercent
        referenceSide = players.first { $0.id == marqueePlayerID }?.side ?? players[0].side
        entries = zip(players, calculated.players).map { player, value in
            let strokesOverridden: Bool = if case .strokes = value.override { true } else { false }
            let indexOverridden: Bool = if case .index = value.override { true } else { false }
            return Entry(playerID: player.id, tee: player.tee, side: player.side, index: value.indexUsed,
                         source: value.source, courseHandicap: value.courseHandicap, handicapStrokes: value.handicapStrokes,
                         strokesOverridden: strokesOverridden, indexOverridden: indexOverridden)
        }
        teams = calculated.teams.map { Team(side: $0.side == .a ? 0 : 1, handicapStrokes: $0.handicapStrokes) }
    }
}
