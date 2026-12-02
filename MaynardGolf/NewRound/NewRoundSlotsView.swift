import SwiftUI

/// One native table owns the screen's scrolling and all player rows, including both match sides.
struct NewRoundSlotsView: View {
    @Bindable var model: NewRoundViewModel
    let scrollSafeAreaInsets: EdgeInsets
    let pick: (PlayerSlots.Destination) -> Void
    let override: () -> Void
    @State private var isReordering = false
    @State private var isDragging = false

    var body: some View {
        NewRoundPlayerTable(model: model, scrollSafeAreaInsets: scrollSafeAreaInsets, isReordering: $isReordering, isDragging: $isDragging, pick: pick,
                            header: NewRoundSetupHeader(model: model, isReordering: $isReordering),
                            footer: NewRoundSetupFooter(model: model, override: override))
    }
}
