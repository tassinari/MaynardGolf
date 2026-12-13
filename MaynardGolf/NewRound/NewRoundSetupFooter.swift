import MaynardUI
import SwiftUI

/// Persistent Handicap heading/switch below the player cards; details occupy the next native row (NR-HC-01, #452).
struct NewRoundSetupFooter: View {
    @Bindable var model: NewRoundViewModel
    let override: () -> Void

    var body: some View {
        NewRoundHandicapHeaderView(model: model)
            .disabled(model.isTeeingOff)
            .padding(.top, DSSpacing.xxxl)
    }
}
