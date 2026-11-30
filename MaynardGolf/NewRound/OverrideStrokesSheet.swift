import MaynardUI
import SwiftUI

/// The Override strokes sheet over New round (NR-OV-01…05, #331), as the board "New round — override strokes sheet"
/// draws it: a title with Done, the message, a row per player in card order with a strokes stepper (or, after
/// Change by Index, an index field), then Reset to calculated and the mode link. Changes apply as they're made.
struct OverrideStrokesSheet: View {
    @State private var model: OverrideStrokesViewModel
    @FocusState private var focusedIndex: UUID?
    @Environment(\.dismiss) private var dismiss

    init(setup: NewRoundViewModel) {
        self.init(model: OverrideStrokesViewModel(setup: setup))
    }

    /// A prepared model, for previews in index mode.
    init(model: OverrideStrokesViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                Text("Set the strokes each player gets, instead of the handicap calculation.",
                     comment: "Override strokes sheet: the message under the title.")
                    .dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, DSSpacing.s)
                ForEach(Array(model.rows.enumerated()), id: \.element.id) { offset, row in
                    if offset > 0 { DSDivider() }
                    OverrideStrokesRow(model: model, row: row, focusedIndex: $focusedIndex)
                }
                footer.padding(.top, DSSpacing.s)
            }
            .padding(.horizontal, DSSpacing.xl)
            .padding(.bottom, DSSpacing.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // Leaving a field ends its edit: an invalid entry typed next returns to what it holds now (NR-OV-05).
        .onChange(of: focusedIndex) { old, _ in if let old { model.endEditing(old) } }
        .background(Color.ds.surfaceCard)
        .toolbar {
            // The decimal pad has no "+": a ± key over it while an index field is focused (AP-HC-02).
            ToolbarItemGroup(placement: .keyboard) {
                Button { if let focusedIndex { model.togglePlus(for: focusedIndex) } } label: {
                    Text(verbatim: "+/−").dsNumeric()
                }
                .accessibilityLabel(Text("Plus handicap", comment: "Add / Edit player: the key over the number pad that adds or removes the + of a plus handicap."))
                .accessibilityIdentifier("overrideStrokes.plus")
                Spacer()
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.ds.surfaceCard)
        .accessibilityIdentifier("overrideStrokes.sheet")
    }

    private var header: some View {
        ZStack {
            Text("Override strokes", comment: "Override strokes sheet: its title.")
                .dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Spacer()
                Button { dismiss() } label: { Text("Done", comment: "Override strokes sheet: closes it; changes already apply.") }
                    .buttonStyle(.dsTextLink)
                    .accessibilityIdentifier("overrideStrokes.done")
            }
        }
        .frame(minHeight: DSTouchTarget.minimum)
        .padding(.top, DSSpacing.xl)
    }

    private var footer: some View {
        HStack {
            Button(action: model.reset) { Text("Reset to calculated", comment: "Override strokes sheet: clears every override.") }
                .buttonStyle(.dsTextLink)
                .accessibilityIdentifier("overrideStrokes.reset")
            Spacer(minLength: DSSpacing.m)
            Button {
                focusedIndex = nil
                model.toggleMode()
            } label: { Text(verbatim: model.modeToggleTitle) }
                .buttonStyle(.dsTextLink)
                .accessibilityIdentifier("overrideStrokes.mode")
        }
    }
}

/// One player in the Override strokes sheet: first name over "HCP {index}", the stepper or index field, and the
/// strokes the main table will show (NR-OV-02/03).
private struct OverrideStrokesRow: View {
    @Bindable var model: OverrideStrokesViewModel
    let row: OverrideStrokesViewModel.Row
    var focusedIndex: FocusState<UUID?>.Binding

    var body: some View {
        VStack(alignment: .trailing, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: row.firstName).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
                    Text(verbatim: row.handicapCaption).dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                switch model.mode {
                case .strokes: stepper
                case .index: indexField
                }
                Text(verbatim: row.strokes.formatted())
                    .dsFont(.chipNumeral).foregroundStyle(Color.ds.textPrimary)
                    .frame(minWidth: 34, alignment: .trailing)
                    .accessibilityIdentifier("overrideStrokes.row.\(row.id).strokes")
            }
            if let error = row.indexError, model.mode == .index {
                Text(verbatim: error).dsFont(.caption).foregroundStyle(Color.ds.underPar)
                    .accessibilityIdentifier("overrideStrokes.row.\(row.id).error")
            }
        }
        .padding(.vertical, DSSpacing.m)
        .frame(minHeight: 64)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overrideStrokes.row.\(row.id)")
    }

    /// − | + on a gray track, as the board draws the system stepper's look.
    private var stepper: some View {
        HStack(spacing: 0) {
            stepButton(systemImage: "minus", enabled: row.canDecrement, identifier: "decrement",
                       label: Text("Decrease strokes", comment: "Override strokes sheet, VoiceOver: one fewer stroke for the player.")) {
                model.decrement(row.id)
            }
            Rectangle().fill(Color.ds.divider).frame(width: 1, height: 18).accessibilityHidden(true)
            stepButton(systemImage: "plus", enabled: row.canIncrement, identifier: "increment",
                       label: Text("Increase strokes", comment: "Override strokes sheet, VoiceOver: one more stroke for the player.")) {
                model.increment(row.id)
            }
        }
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.ds.segmentTrack))
    }

    private func stepButton(systemImage: String, enabled: Bool, identifier: String, label: Text,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .fontWeight(.semibold)
                .foregroundStyle(enabled ? Color.ds.textPrimary : Color.ds.textTertiary)
                .frame(width: 47, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier("overrideStrokes.row.\(row.id).\(identifier)")
    }

    /// A decimal field for the index, −10.0…54.0 with one decimal and the ± key (AP-HC-02).
    private var indexField: some View {
        TextField(text: $model[indexTextFor: row.id], prompt: Text(verbatim: "—")) {
            Text("Handicap index", comment: "Override strokes sheet, VoiceOver: the field for a player's index this round.")
        }
        .keyboardType(.decimalPad)
        .focused(focusedIndex, equals: row.id)
        .multilineTextAlignment(.trailing)
        .dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
        .padding(.horizontal, DSSpacing.sm)
        .frame(width: 94, height: 36)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.ds.segmentTrack))
        .accessibilityIdentifier("overrideStrokes.row.\(row.id).index")
    }
}

#if DEBUG
/// The sheet over a New round with handicaps on, in the given mode (TS-VS-01).
@MainActor
private func overridePreview(count: Int = 2, format: RoundFormat = .match, team: TeamFormat = .bestBall,
                             index: Bool = false, invalidIndex: Bool = false, overridden: Bool = false,
                             dark: Bool = false) -> some View {
    let d = AppDependencies.preview(.fullHistory)
    let setup = NewRoundViewModel(dependencies: d)
    setup.load()
    setup.players.prefix(count).forEach { setup.toggle($0.id) }
    setup.format = format
    setup.teamFormat = team
    setup.usesHandicaps = true
    if overridden, let first = setup.selection.first { setup.setOverride(.strokes(12), for: first) }
    let sheet = OverrideStrokesViewModel(setup: setup)
    if index { sheet.toggleMode() }
    if invalidIndex, let first = setup.selection.first { sheet.setIndexText("60", for: first) }
    return Color.ds.background.ignoresSafeArea()
        .sheet(isPresented: .constant(true)) { OverrideStrokesSheet(model: sheet) }
        .task { await d.handicaps.start(changes: d.tracker.stream()) }
        .preferredColorScheme(dark ? .dark : .light)
}

#Preview("Strokes") { overridePreview() }
#Preview("Strokes, overridden") { overridePreview(overridden: true) }
#Preview("Strokes, four in scramble") { overridePreview(count: 4, team: .scramble) }
#Preview("Index") { overridePreview(index: true) }
#Preview("Index, invalid") { overridePreview(index: true, invalidIndex: true) }
#Preview("Dark") { overridePreview(overridden: true, dark: true) }
#Preview("Dark, index") { overridePreview(index: true, invalidIndex: true, dark: true) }
#endif
