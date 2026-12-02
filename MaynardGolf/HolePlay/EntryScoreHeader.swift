import MaynardUI
import SwiftUI

/// Entry identity with received-stroke dots beside the name and a hole-only subtitle (HP-ES-HC-01).
struct EntryScoreHeader: View {
    let model: HolePlayViewModel
    let card: HolePlayViewModel.Card
    let handicap: ScoreEntryHandicap?
    let namespace: Namespace.ID
    let floatsAvatars: Bool
    let isShown: Bool

    var body: some View {
        HStack(spacing: DSSpacing.m) {
            if model.usesTeamCards {
                TeamEntryAvatars(model: model, members: card.members)
                    .accessibilityIdentifier(isShown ? "score.teamAvatars" : "")
            } else if floatsAvatars {
                AvatarSpotView(model: model, card: card, spot: .header, namespace: namespace, drawsAvatar: false)
            } else {
                BoardAvatar(model: model, card: card, spot: .header)
                    .accessibilityIdentifier(isShown ? "score.playerAvatar" : "")
            }
            VStack(alignment: .leading, spacing: 2) {
                HandicapName(strokes: handicap?.dotCount ?? 0,
                             nameIdentifier: isShown ? "score.playerName" : "",
                             dotsIdentifier: isShown ? "enterScore.strokeDots" : "") {
                    if model.usesTeamCards {
                        Text(verbatim: card.firstName).dsFont(.section).foregroundStyle(Color.ds.onImagery).lineLimit(2)
                    } else { BoardName(name: card.firstName, spot: .header) }
                }
                if model.hole != nil {
                    Text(verbatim: model.holeSubtitle)
                        .dsFont(.label).foregroundStyle(Color.ds.onImagerySecondary)
                        .accessibilityIdentifier(isShown ? "score.holeSubtitle" : "")
                }
            }
            Spacer(minLength: DSSpacing.s)
            CircleIconButton(model.leaderboardLayout.hasPlayersPage ? Text("Back to players") : Text("Close"),
                             systemImage: model.leaderboardLayout.hasPlayersPage ? "chevron.left" : "chevron.down", onGlass: true,
                             action: model.leaderboardLayout.hasPlayersPage ? model.backToPlayers : model.closeBoard)
                .accessibilityIdentifier(model.leaderboardLayout.hasPlayersPage ? "score.back" : "score.close")
        }
    }
}
