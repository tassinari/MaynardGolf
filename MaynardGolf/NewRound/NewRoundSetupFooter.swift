import MaynardUI
import SwiftUI

/// The non-reorderable Handicap section after the player cards (NR-HC): two table rows, the header with its switch
/// (`body`) and the details under it (`details`), which the table opens and closes in one animation (#452).
struct NewRoundSetupFooter: View {
    @Bindable var model: NewRoundViewModel
    let override: () -> Void

    var body: some View {
        NewRoundHandicapHeader(model: model)
            .disabled(model.isTeeingOff)
            .padding(.top, DSSpacing.xxxl)
    }

    /// The second row: the allowance, tables and Override. It carries the space below it, because the table rounds the
    /// last row's corners and would cut into "Override" at the row's edge.
    var details: some View {
        NewRoundHandicapDetails(model: model, onOverride: override)
            .disabled(model.isTeeingOff)
            .padding(.bottom, DSSpacing.xxxl)
    }
}
