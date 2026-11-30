import MaynardUI
import SwiftUI

/// One native table owns the screen's scrolling and all player rows, including both match sides.
struct NewRoundSlotsView: View {
    @Bindable var model: NewRoundViewModel
    let pick: (PlayerSlots.Destination) -> Void
    let header: AnyView
    let footer: AnyView
    @State private var isReordering = false

    var body: some View {
        NewRoundPlayerTable(model: model, isReordering: isReordering, pick: pick, header: AnyView(
            VStack(alignment: .leading, spacing: DSSpacing.xxxl) {
                header
                SectionHeader(Text("Players"), count: (model.selection.count, 4)) {
                    Button {
                        isReordering.toggle()
                    } label: {
                        if isReordering { Text("Done") }
                        else { Text("Reorder") }
                    }
                    .buttonStyle(.dsTextLink)
                    .disabled(model.selection.isEmpty)
                    .accessibilityIdentifier("newRound.reorder")
                }
            }
            .padding(.horizontal, DSSpacing.gutter)
            .padding(.top, DSSpacing.l)
            .padding(.bottom, DSSpacing.m)
        ), footer: footer)
    }
}
