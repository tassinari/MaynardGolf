import MaynardUI
import SwiftUI

/// Ordered outlined match sides with an attached leader chip and authoritative scramble totals (HOME-IPR-MP).
struct InProgressMatchSides: View {
    let round: RoundSummary
    let showToPar: Bool
    let avatar: (UUID, Data?) -> UIImage?

    var body: some View {
        VStack(spacing: DSSpacing.l) {
            if let shared = round.sides.first?.rowResult,
               round.sides.allSatisfy({ $0.rowResult == shared }) {
                MatchTag(text: shared, side: nil, isShown: false, highlighted: true, usesCardColors: true)
            }
            RoundResultTeamsLayout(weights: round.sides.map { CGFloat(max(2, $0.members.count)) }, spacing: DSSpacing.sm) {
                ForEach(round.sides) { side in
                    VStack(spacing: DSSpacing.xs) {
                        HStack(alignment: .center, spacing: DSSpacing.xs) {
                            ForEach(side.members) { player in
                                if round.usesTeamCards {
                                    VStack(spacing: DSSpacing.xs) {
                                        PlayerAvatar(name: player.firstName, color: player.color.palette,
                                                     photo: avatar(player.playerID, player.photoData), size: .m)
                                        Text(verbatim: player.firstName).dsFont(.linkCompact).lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                } else {
                                    InProgressPlayerSummary(player: player, photo: avatar(player.playerID, player.photoData),
                                                            count: round.players.count == 2 ? 2 : 4, showToPar: showToPar, isMatchSide: true)
                                }
                            }
                        }
                        if let gross = side.gross {
                            Text(verbatim: gross.formatted()).dsFont(.chipScoreWide).foregroundStyle(Color.ds.textSecondary)
                        }
                    }
                    .padding(.horizontal, DSSpacing.xs)
                    .padding(.top, DSSpacing.xl)
                    .padding(.bottom, DSSpacing.sm)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .overlay {
                        RoundedRectangle(cornerRadius: DSRadius.yardagePanel)
                            .strokeBorder(Color.ds.tableHeaderBorder, lineWidth: 1.5)
                    }
                    .overlay(alignment: .top) {
                        if let tag = side.rowResult, round.sides.contains(where: { $0.rowResult != tag }) {
                            MatchTag(text: tag, side: side.id, isShown: false, highlighted: true, usesCardColors: true).offset(y: -12)
                        }
                    }
                }
            }
        }
        .padding(.top, DSSpacing.xxs)
    }
}

#if DEBUG
@MainActor
private func matchProgressPreview(_ fixture: Fixture) -> some View {
    let dependencies = AppDependencies.preview(fixture)
    return HomeView(model: HomeViewModel(dependencies: dependencies))
        .environment(\.dependencies, dependencies).environment(dependencies.router)
}
#Preview("Live singles") { matchProgressPreview(.matchClosedEarly) }
#Preview("Best ball") { matchProgressPreview(.matchBestBallAllSquare) }
#Preview("Scramble Dark") { matchProgressPreview(.matchScramble).preferredColorScheme(.dark) }
#endif
