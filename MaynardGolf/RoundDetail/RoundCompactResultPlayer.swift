import MaynardUI
import SwiftUI

/// The horizontal one- and two-player header results from the #395 artboards (RD-PL-01/02).
struct RoundCompactResultPlayer: View {
    let player: RoundDetailContent.PlayerResult
    let photo: UIImage?
    var solo = false
    var showsToPar = true
    let openPlayer: (UUID) -> Void

    var body: some View {
        Button { openPlayer(player.playerID) } label: {
            HStack(spacing: solo ? DSSpacing.m : DSSpacing.ml) {
                if solo {
                    PlayerAvatar(name: player.firstName, color: player.color.palette, photo: photo, size: .leaderboard)
                    Text(verbatim: player.firstName).dsFont(.profileName)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    ToParText(value: player.toPar, style: .bodyEmphasized)
                    Spacer(minLength: 0)
                } else {
                    VStack(spacing: DSSpacing.xs) {
                        PlayerAvatar(name: player.firstName, color: player.color.palette, photo: photo, size: .leaderboard)
                        Text(verbatim: player.firstName).dsFont(.cardName)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                VStack(spacing: DSSpacing.xxs) {
                    Text(verbatim: player.gross.formatted()).dsFont(solo ? .roundTotal : .holeNumeral)
                        .accessibilityIdentifier("roundDetail.gross.\(player.playerID)")
                    if !solo, showsToPar {
                        ToParText(value: player.toPar, style: .bodyEmphasized)
                    }
                }
            }
            .foregroundStyle(Color.ds.textPrimary)
            .frame(maxWidth: .infinity, minHeight: DSTouchTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("roundDetail.player.\(player.playerID)")
    }
}

#if DEBUG
#Preview("Solo result") { roundDetail(.onePlayer) }
#Preview("Two stroke results") { roundDetail(.twoPlayers) }
#Preview("Singles match") { roundDetail(.matchHalved) }
#Preview("Dark") { roundDetail(.twoPlayers).preferredColorScheme(.dark) }
#endif
