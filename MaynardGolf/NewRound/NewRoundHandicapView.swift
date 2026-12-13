import MaynardUI
import SwiftUI

/// Standalone section for previews; the native setup table hosts these two parts in separate rows (#452).
struct NewRoundHandicapView: View {
    @Bindable var model: NewRoundViewModel
    let onOverride: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NewRoundHandicapHeaderView(model: model)
            if let section = model.handicapSection, section.mode != .off {
                NewRoundHandicapDetailsView(model: model, onOverride: onOverride)
            }
        }
    }
}
