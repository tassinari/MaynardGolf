import MaynardUI
import SwiftUI

/// Expanded contents occupy their own native row. Their layout does not collapse when the switch changes;
/// UIKit removes the entire row in one animation instead (NR-HC-01, #452).
struct NewRoundHandicapDetailsView: View {
    @Bindable var model: NewRoundViewModel
    let onOverride: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s) {
            if let section = model.handicapSection(enabled: true) {
                if section.showsAllowance { allowance }
                if section.showsPlayers { players(section) }
            }
        }
        .disabled(model.isTeeingOff)
        .padding(.top, DSSpacing.s)
    }

    /// The tables, the no-index caption and Override, once a player is picked (NR-HC-02…06, NR-OV-03).
    @ViewBuilder private func players(_ section: NewRoundHandicapSection) -> some View {
        switch section.mode {
        case .scramble:
            ForEach(section.sides) { side in
                Text(verbatim: side.shareCaption)
                    .dsFont(.body).foregroundStyle(Color.ds.textSecondary)
                    .padding(.horizontal, DSSpacing.xxs)
                    .padding(.top, side.id == section.sides.first?.id ? 0 : DSSpacing.s)
                HandicapSideTable(model: model, side: side)
            }
        default:
            HandicapPlayersTable(model: model, rows: section.rows, showsZeroed: section.mode == .match)
        }
        if let caption = section.noIndexCaption {
            Text(verbatim: caption).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                .padding(.horizontal, DSSpacing.xxs)
                .accessibilityIdentifier("newRound.handicap.noIndex")
        }
        Button(action: onOverride) { Text("Override", comment: "New round: opens the Override strokes sheet.") }
            .buttonStyle(.dsTextLink)
            .accessibilityIdentifier("newRound.handicap.override")
    }

    /// "Handicap allowance" with its value, a 0–100 slider and the end labels (NR-HC-03). The view model snaps it to 85.
    private var allowance: some View {
        VStack(spacing: DSSpacing.xs) {
            HStack {
                Text("Handicap allowance", comment: "New round: the label over the allowance slider.")
                    .dsFont(.body).foregroundStyle(Color.ds.textSecondary)
                Spacer()
                Text(verbatim: model.allowanceText).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                    .accessibilityHidden(true)
            }
            // Whole percentages and the 85% detent come from the model; a continuous track omits native step ticks (#396).
            Slider(value: $model.allowance, in: 0...100) {
                Text("Handicap allowance percent", comment: "New round, VoiceOver: the allowance slider.")
            }
            .tint(Color.ds.primaryAction)
            .accessibilityValue(Text(verbatim: model.allowanceText))
            .accessibilityIdentifier("newRound.handicap.allowance")
            HStack {
                Text("0%", comment: "New round: the allowance slider's lower end.")
                Spacer()
                Text("100%", comment: "New round: the allowance slider's upper end.")
            }
            .dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, DSSpacing.l)
        .padding(.top, DSSpacing.m)
        .padding(.bottom, DSSpacing.sm)
        .background(RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous).fill(Color.ds.surfaceCard))
    }
}
