import MaynardUI
import SwiftUI

/// A persistent switch row keeps its identity and height while UIKit expands the details below it (#452).
struct NewRoundHandicapHeaderView: View {
    @Bindable var model: NewRoundViewModel

    var body: some View {
        SectionHeader(Text("Handicap", comment: "New round: the handicap section's title.")) {
            Toggle(isOn: $model.usesHandicaps) {
                Text("Use handicaps", comment: "New round, VoiceOver: the switch that turns handicaps on for the round.")
            }
            .labelsHidden()
            .toggleStyle(.ds)
            .accessibilityIdentifier("newRound.handicap.toggle")
        }
    }
}
