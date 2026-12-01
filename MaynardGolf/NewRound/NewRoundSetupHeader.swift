import MaynardUI
import SwiftUI

/// Format selection, load-error recovery and the Players reorder toggle (NR-FMT-01, NR-PLY-01).
struct NewRoundSetupHeader: View {
    @Bindable var model: NewRoundViewModel
    @Binding var isReordering: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxxl) {
            if let error = model.loadError {
                HStack {
                    Text(verbatim: error).dsFont(.body).foregroundStyle(Color.ds.textSecondary)
                        .accessibilityIdentifier("newRound.error")
                    Button(action: model.load) { Text("Try again") }
                        .buttonStyle(.dsTextLink).accessibilityIdentifier("newRound.error.retry")
                }
            }
            VStack(alignment: .leading, spacing: DSSpacing.m) {
                SectionHeader(Text("Format"))
                DSSegmented(Text("Format"), selection: $model.format,
                            options: [(.stroke, Text("Stroke")), (.match, Text("Match"))],
                            identifier: "newRound.format", optionIdentifiers: ["newRound.format.stroke", "newRound.format.match"])
            }
            SectionHeader(Text("Players"), count: (model.selection.count, 4)) {
                Button {
                    isReordering.toggle()
                } label: {
                    if isReordering { Text("Done") }
                    else { Text("Reorder") }
                }
                .buttonStyle(.dsTextLink)
                .disabled(!isReordering && model.selection.isEmpty)
                .accessibilityIdentifier("newRound.reorder")
            }
        }
        .disabled(model.isTeeingOff)
        .padding(.horizontal, DSSpacing.gutter)
        .padding(.top, DSSpacing.l)
        .padding(.bottom, DSSpacing.m)
    }
}

#if DEBUG
#Preview("Format and Players") {
    let d = AppDependencies.preview(.marquee)
    let model = NewRoundViewModel(dependencies: d)
    model.load()
    return NewRoundSetupHeader(model: model, isReordering: .constant(false))
}
#Preview("Done after last player disappears") {
    let d = AppDependencies.preview(.noRound)
    return NewRoundSetupHeader(model: NewRoundViewModel(dependencies: d), isReordering: .constant(true))
}
#Preview("Reordering / Dark") {
    let d = AppDependencies.preview(.marquee)
    let model = NewRoundViewModel(dependencies: d)
    model.load()
    return NewRoundSetupHeader(model: model, isReordering: .constant(true)).preferredColorScheme(.dark)
}
#endif
