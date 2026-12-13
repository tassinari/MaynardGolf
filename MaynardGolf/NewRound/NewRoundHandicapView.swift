import MaynardUI
import SwiftUI

/// New round's Handicap header (NR-HC-01, NR-HC-10): "Handicap" with its switch on the right. It's a table row of
/// its own, so it never moves or redraws while the details below it open and close (#452).
struct NewRoundHandicapHeader: View {
    @Bindable var model: NewRoundViewModel

    var body: some View {
        SectionHeader(Text("Handicap", comment: "New round: the handicap section's title."), alignment: .center) {
            Toggle(isOn: $model.usesHandicaps) {
                Text("Use handicaps", comment: "New round, VoiceOver: the switch that turns handicaps on for the round.")
            }
            .labelsHidden()
            .toggleStyle(.ds)
            .accessibilityIdentifier("newRound.handicap.toggle")
        }
    }
}

/// Everything under the Handicap switch (NR-HC-02…06, #330): the allowance card (stroke and individual match), the
/// share caption (scramble), the tables and Override. Every number comes from `NewRoundViewModel.handicapDetails`
/// (`PlayingHandicaps`); this view only lays them out. It always draws the "on" layout: the table row holding it opens
/// and closes around it (`NewRoundPlayerTableCoordinator`, #452), and off hides the row, never this content (NR-HC-01).
struct NewRoundHandicapDetails: View {
    @Bindable var model: NewRoundViewModel
    /// Opens the Override strokes sheet (NR-OV-03).
    let onOverride: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s) {
            if let section = model.handicapDetails {
                if section.showsAllowance { allowance }
                if section.showsPlayers { players(section) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, DSSpacing.m)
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
