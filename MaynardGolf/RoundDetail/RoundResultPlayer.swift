import MaynardUI
import SwiftUI

/// A tappable header member; only individual score owners show individual totals (RD-PL-02/04/06).
struct RoundResultPlayer: View {
    let player: RoundDetailContent.PlayerResult
    let photo: UIImage?
    let showsScore: Bool
    var showsToPar = false
    let openPlayer: (UUID) -> Void

    var body: some View {
        Button { openPlayer(player.playerID) } label: {
            VStack(spacing: DSSpacing.xxs) {
                PlayerAvatar(name: player.firstName, color: player.color.palette, photo: photo, size: .s)
                Text(verbatim: player.firstName).dsFont(.caption).fontWeight(.semibold)
                    .foregroundStyle(Color.ds.textPrimary).lineLimit(1)
                if showsScore {
                    Text(verbatim: player.gross.formatted()).dsFont(.holeStat).foregroundStyle(Color.ds.textPrimary)
                    if let net = player.net {
                        Text("Net \(net)", comment: "Player result: the total after frozen handicap strokes.")
                            .dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                            .accessibilityIdentifier("roundDetail.net.\(player.playerID)")
                    }
                    if showsToPar { ToParText(value: player.toPar, style: .caption) }
                }
            }
            .frame(maxWidth: .infinity, minHeight: DSTouchTarget.minimum)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("roundDetail.player.\(player.playerID)")
    }
}

#if DEBUG
#Preview("Individual results") { roundDetail(.twoPlayers) }
#Preview("Scramble members") { roundDetail(.matchScramble) }
#Preview("Dark members") { roundDetail(.matchBestBall).preferredColorScheme(.dark) }
#endif
