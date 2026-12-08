import MaynardUI
import SwiftUI

/// New round's Handicap section under Holes (NR-HC-01…06, #330): the "Handicap" header with its switch, then, while
/// on, the allowance card (stroke and individual match), the share caption (scramble), the tables and Override.
/// Every number comes from `NewRoundViewModel.handicapSection` (`PlayingHandicaps`); this view only lays them out.
struct NewRoundHandicapView: View {
    @Bindable var model: NewRoundViewModel
    /// Opens the Override strokes sheet (NR-OV-03).
    let onOverride: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s) {
            SectionHeader(Text("Handicap", comment: "New round: the handicap section's title.")) {
                Toggle(isOn: $model.usesHandicaps) {
                    Text("Use handicaps", comment: "New round, VoiceOver: the switch that turns handicaps on for the round.")
                }
                .labelsHidden()
                .toggleStyle(.ds)
                .accessibilityIdentifier("newRound.handicap.toggle")
            }
            // Off hides everything below the switch (NR-HC-01; the owner's notes win over the boards' 40 % dim).
            if let section = model.handicapSection, section.mode != .off {
                if section.showsAllowance { allowance }
                if section.showsPlayers { players(section) }
            }
        }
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
