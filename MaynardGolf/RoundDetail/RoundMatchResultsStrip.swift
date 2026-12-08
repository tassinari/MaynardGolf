import MaynardUI
import SwiftUI

/// Match header groups preserve side order and share one tie chip; a three-member side gets more space (RD-PL-05…08).
struct RoundMatchResultsStrip: View {
    let content: RoundDetailContent
    let photo: (RoundDetailContent.PlayerResult) -> UIImage?
    let openPlayer: (UUID) -> Void

    var body: some View {
        VStack(spacing: DSSpacing.l) {
            if let tag = content.sharedMatchTag {
                MatchTag(text: tag, side: nil, isShown: false, highlighted: true, usesCardColors: content.players.count == 2)
                    .accessibilityIdentifier("roundDetail.matchTag.shared")
            }
            RoundResultTeamsLayout(weights: content.teams.map { CGFloat(max(2, $0.players.count)) }, spacing: DSSpacing.sm) {
                ForEach(content.teams) { team in
                    RoundResultTeam(team: team, stacksTotal: content.stacksTeamTotals,
                                    expandsPlayers: content.players.count == 2 && team.sharedGross == nil,
                                    usesCardColors: content.players.count == 2, photo: photo, openPlayer: openPlayer)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.top, DSSpacing.s)
    }
}

#if DEBUG
#Preview("Best ball result") { roundDetail(.matchBestBallClosedEarly) }
#Preview("Scramble result") { roundDetail(.matchScramble) }
#Preview("Scramble two versus one") { roundDetail(.matchScrambleTwoVsOne) }
#Preview("Three versus one result") { roundDetail(.matchScrambleThreeVsOne) }
#Preview("Singles") { roundDetail(.matchClosedEarly) }
#Preview("Two versus one") { roundDetail(.matchTwoVsOne) }
#Preview("AS") { roundDetail(.matchBestBallAllSquare) }
#Preview("Halved") { roundDetail(.matchHalved) }
#Preview("Dark") { roundDetail(.matchScrambleThreeVsOne).preferredColorScheme(.dark) }
#endif
