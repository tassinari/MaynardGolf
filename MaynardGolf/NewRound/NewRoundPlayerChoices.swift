import MaynardUI
import SwiftUI

/// Basic destination picker for the slot screen; #327 supplies search, creation and read boundaries.
struct NewRoundPlayerChoices: View {
    let model: NewRoundViewModel
    let choose: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            CardContainer {
                ForEach(model.players) { player in
                    Button { choose(player.id) } label: {
                        PlayerRow(name: player.firstName, color: player.color.palette, photo: model.avatar(for: player),
                                  subtitle: model.handicapCaption(for: player.id), showsHandicap: false,
                                  accessory: .none)
                    }
                    .buttonStyle(.plain).disabled(model.isSelected(player.id))
                    .accessibilityValue(Text(verbatim: model.handicap(for: player.id).accessibilityNote ?? ""))
                    .accessibilityIdentifier("pickPlayer.row.\(player.id)")
                }
            }.padding(DSSpacing.gutter)
        }
        .background(Color.ds.background)
        .dsNavigationBar(Text("Add player")) {
            Button { dismiss() } label: { Text("Round") }.buttonStyle(.dsNeutralPill).accessibilityIdentifier("pickPlayer.back")
        }
    }
}
