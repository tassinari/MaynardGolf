import MaynardUI
import SwiftUI

/// The non-reorderable Handicap section follows the player cards (NR-HC).
struct NewRoundSetupFooter: View {
    @Bindable var model: NewRoundViewModel
    let override: () -> Void

    var body: some View {
        NewRoundHandicapView(model: model, onOverride: override)
            .disabled(model.isTeeingOff)
            .padding(.vertical, DSSpacing.xxxl)
    }
}
