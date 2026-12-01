import MaynardUI
import SwiftUI

/// Non-reorderable team format, holes and handicap controls below the players (NR-TM-02, NR-HC).
struct NewRoundSetupFooter: View {
    @Bindable var model: NewRoundViewModel
    let override: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxxl) {
            if model.showsTeamFormat {
                VStack(alignment: .leading, spacing: DSSpacing.m) {
                    SectionHeader(Text("Team format"))
                    DSSegmented(Text("Team format"), selection: $model.teamFormat,
                                options: [(.bestBall, Text("Best ball")), (.scramble, Text("Scramble"))],
                                identifier: "newRound.teamFormat",
                                optionIdentifiers: ["newRound.teamFormat.bestBall", "newRound.teamFormat.scramble"])
                }
            }
            VStack(alignment: .leading, spacing: DSSpacing.m) {
                SectionHeader(Text("Holes"))
                DSSegmented(Text("Holes to play"), selection: $model.holeCount,
                            options: [(.nine, Text("9 holes")), (.eighteen, Text("18 holes"))], identifier: "newRound.holes")
            }
            NewRoundHandicapView(model: model, onOverride: override)
        }
        .disabled(model.isTeeingOff)
        .padding(.vertical, DSSpacing.xxxl)
    }
}
