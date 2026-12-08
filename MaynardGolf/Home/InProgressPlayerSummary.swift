import MaynardUI
import SwiftUI

/// Count-aware player layout: solo row, two/three horizontal cells, four vertical cells (HOME-IPR-03).
struct InProgressPlayerSummary: View {
    let player: RoundSummary.PlayerScore
    let photo: UIImage?
    let count: Int
    let showToPar: Bool
    var progress: String? = nil
    var isMatchSide = false

    var body: some View {
        let layout = count == 4 ? AnyLayout(VStackLayout(spacing: DSSpacing.xs))
            : AnyLayout(HStackLayout(spacing: count == 1 ? DSSpacing.m : DSSpacing.s))
        layout {
            PlayerAvatar(name: player.firstName, color: player.color.palette, photo: photo,
                         size: count <= 2 ? .roundResult : count == 3 ? .s : isMatchSide ? .m : .l)
            if count == 1 {
                Text(verbatim: player.firstName).dsFont(.bodyEmphasized).lineLimit(1)
                Spacer(minLength: 0)
            }
            VStack(alignment: count == 1 ? .trailing : count == 4 ? .center : .leading, spacing: DSSpacing.xxs) {
                if count != 1 {
                    Text(verbatim: player.firstName).dsFont(.linkCompact).lineLimit(1).minimumScaleFactor(0.8)
                }
                if showToPar {
                    ToParText(value: player.toPar, style: count == 1 ? .holeStat : .chipScoreWide)
                } else {
                    Text(verbatim: player.gross.formatted()).dsFont(count == 1 ? .holeStat : .chipScoreWide)
                        .foregroundStyle(Color.ds.textSecondary)
                }
                if let progress {
                    Text(verbatim: progress).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textSecondary)
                        .accessibilityIdentifier("home.inProgressCard.hole")
                }
            }
        }
        .foregroundStyle(Color.ds.textPrimary)
        .frame(maxWidth: .infinity)
    }
}

#if DEBUG
#Preview("Solo") { InProgressRoundCard(round: .preview(players: 1), showToPar: true).padding() }
#Preview("Three") { InProgressRoundCard(round: .preview(players: 3), showToPar: true).padding() }
#Preview("Four Dark") { InProgressRoundCard(round: .preview(players: 4), showToPar: false).padding().preferredColorScheme(.dark) }
#endif
