import MaynardUI
import SwiftUI

/// One outlined side, with its result straddling the top border (RD-PL-05…08).
struct RoundResultTeam: View {
    let team: RoundDetailContent.TeamResult
    let stacksTotal: Bool
    let photo: (RoundDetailContent.PlayerResult) -> UIImage?
    let openPlayer: (UUID) -> Void

    var body: some View {
        VStack(spacing: DSSpacing.sm) {
            HStack(alignment: .top, spacing: DSSpacing.xxs) {
                ForEach(Array(team.players.enumerated()), id: \.element.id) { index, player in
                    RoundResultPlayer(player: player, photo: photo(player), showsScore: team.sharedGross == nil,
                                      openPlayer: openPlayer)
                    if let total = team.sharedGross, !stacksTotal, index == 0 {
                        teamTotal(total).frame(minHeight: 40)
                    }
                }
            }
            if let total = team.sharedGross, stacksTotal {
                teamTotal(total)
            }
        }
        .padding(.horizontal, DSSpacing.xs)
        .padding(.top, DSSpacing.lx)
        .padding(.bottom, DSSpacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay {
            RoundedRectangle(cornerRadius: DSRadius.yardagePanel)
                .strokeBorder(Color.ds.tableHeaderBorder, lineWidth: 1.5)
        }
        .overlay(alignment: .top) {
            if let tag = team.tag {
                MatchTag(text: tag, side: team.id, isShown: false, highlighted: true)
                    .accessibilityIdentifier("roundDetail.matchTag.\(team.id)")
                    .offset(y: -12)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("roundDetail.team.\(team.id)")
    }

    private func teamTotal(_ total: Int) -> some View {
        VStack(spacing: DSSpacing.xxs) {
            Text(verbatim: total.formatted()).dsFont(.holeStat).foregroundStyle(Color.ds.textPrimary)
                .accessibilityIdentifier("roundDetail.teamTotal.\(team.id)")
            if let net = team.sharedNet {
                Text("Net \(net)", comment: "Player result: the total after frozen handicap strokes.")
                    .dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                    .accessibilityIdentifier("roundDetail.teamNet.\(team.id)")
            }
        }
    }

}

#if DEBUG
#Preview("Best ball teams") { roundDetail(.matchBestBallClosedEarly) }
#Preview("Scramble teams") { roundDetail(.matchScramble) }
#Preview("Three versus one") { roundDetail(.matchScrambleThreeVsOne) }
#Preview("Dark team") { roundDetail(.matchScramble).preferredColorScheme(.dark) }
#endif
