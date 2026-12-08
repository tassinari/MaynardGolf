//
//  InProgressRoundCard.swift
//  MaynardGolf
//

import MaynardUI
import SwiftUI

/// The card that resumes a round in progress (HOME-IPR-01…05): status/format/hole-count badges, count-aware
/// player cells, outlined match sides and progress through completed holes (#395). The whole card is the
/// button; `InProgressCardRow` handles the tap, lays the ✕ over the top right (the pill's row leaves room for
/// it) and adds the swipe and long-press menu.
struct InProgressRoundCard: View {
    let round: RoundSummary
    /// Settings › Show to-par scores (HOME-IPR-04).
    let showToPar: Bool
    /// A player's photo for the avatar, decoded once by the view model (`HomeViewModel.avatar(for:photo:)`).
    var avatar: (UUID, Data?) -> UIImage? = { _, _ in nil }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.lx) {
            HStack(spacing: DSSpacing.s) {
                StatusPill(.inProgress)
                if round.liveMatchLine != nil {
                    Text("Match", comment: "In-progress card: match play format badge.")
                        .dsFont(.caption).bold().foregroundStyle(Color.ds.link)
                        .padding(.horizontal, DSSpacing.m).padding(.vertical, DSSpacing.xs)
                        .background(Capsule().fill(Color.ds.link.opacity(0.1)))
                }
                Text(verbatim: round.holeCount.rawValue.formatted()).dsFont(.label).bold()
                    .padding(.horizontal, DSSpacing.m).padding(.vertical, DSSpacing.xs)
                    .background(Capsule().fill(Color.ds.surfaceRaised))
            }
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .padding(.trailing, Self.discardButtonRoom)

            if !round.sides.isEmpty {
                InProgressMatchSides(round: round, showToPar: showToPar, avatar: avatar)
                    .accessibilityIdentifier("home.inProgress.match")
            } else {
                HStack(alignment: .center, spacing: DSSpacing.s) {
                    ForEach(round.players) { player in
                        InProgressPlayerSummary(player: player, photo: avatar(player.playerID, player.photoData),
                                                count: round.players.count, showToPar: showToPar,
                                                progress: round.players.count == 1 ? round.throughProgress : nil)
                    }
                }
            }
            if round.players.count != 1 || !round.sides.isEmpty {
                Text(verbatim: round.throughProgress ?? "")
                    .dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textSecondary)
                    .accessibilityIdentifier("home.inProgressCard.hole")
            }
        }
        .padding(DSSpacing.xl)
        .background(RoundedRectangle(cornerRadius: DSRadius.roundCard).fill(Color.ds.surfaceCard))
        .dsCardElevation(cornerRadius: DSRadius.roundCard)
        .contentShape(RoundedRectangle(cornerRadius: DSRadius.roundCard))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Resume round in progress", comment: "In-progress card's accessibility label."))
        .accessibilityValue(Text(verbatim: [round.holeProgress, round.liveMatchLine].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
    }

    /// Room the top row keeps clear for the separate discard button (HOME-IPR-02).
    static let discardButtonRoom: CGFloat = 40
}

#if DEBUG
extension RoundSummary {
    /// A round in progress with the shared fixture's players (Mark, Scottie, Tiger, Phil), for previews
    /// of every player count and length (TS-VS-05).
    static func preview(players count: Int, holeCount: HoleCount = .nine, hole: Int = 5) -> RoundSummary {
        let people: [(String, PlayerColor, Int, Int)] = [("Mark", .lake, 18, 2), ("Scottie", .sand, 14, -2),
                                                         ("Tiger", .flag, 16, 0), ("Phil", .fairway, 19, 3)]
        return RoundSummary(id: UUID(), startedAt: ModelFixtures.referenceDate, holeCount: holeCount, tee: .blue,
                            isComplete: false, currentHole: hole,
                            players: people.prefix(count).map {
                                PlayerScore(id: UUID(), playerID: UUID(), firstName: $0.0, color: $0.1, photoData: nil,
                                            gross: $0.2, toPar: $0.3)
                            },
                            teeName: Tee.blue.localizedName,
                            meta: String(localized: "\(holeCount.rawValue) holes · \(Tee.blue.localizedName)"))
    }
}

@MainActor
private func card(_ round: RoundSummary, showToPar: Bool = true) -> some View {
    ScrollView { InProgressRoundCard(round: round, showToPar: showToPar).padding(DSSpacing.gutter) }
        .background(Color.ds.background)
}

#Preview("1 player, 9 holes") { card(.preview(players: 1)) }
#Preview("2 players") { card(.preview(players: 2)) }
#Preview("3 players") { card(.preview(players: 3)) }
#Preview("4 players, 18 holes") { card(.preview(players: 4, holeCount: .eighteen, hole: 12)) }
#Preview("Show to-par off (gross)") { card(.preview(players: 4), showToPar: false) }
#Preview("4 players, Dark, AX3") {
    card(.preview(players: 4))
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
#endif
