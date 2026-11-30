import MaynardUI
import SwiftUI

/// Format selection and load-error recovery above the native player rows (NR-FMT-01).
struct NewRoundSetupHeader: View {
    @Bindable var model: NewRoundViewModel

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
        }
        .disabled(model.isTeeingOff)
    }
}
