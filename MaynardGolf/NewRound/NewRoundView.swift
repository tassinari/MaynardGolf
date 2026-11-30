import MaynardUI
import SwiftUI

/// Fairway C setup: format, ordered player cards, conditional team format, holes, the Handicap section and sticky
/// Tee off (NR-FMT/PLY/TM/TEE/CTA, #326; NR-HC, #330). The cover owns its picker navigation independently of Home.
struct NewRoundView: View {
    @State private var model: NewRoundViewModel
    @State private var path: [PlayerSlots.Destination] = []
    /// The Override strokes sheet (NR-OV-03); overrides live in the model, so they outlast the sheet.
    @State private var showsOverride = false
    private let dependencies: AppDependencies
    @Environment(Router.self) private var router

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        _model = State(initialValue: NewRoundViewModel(dependencies: dependencies))
    }

    init(model: NewRoundViewModel, dependencies: AppDependencies) {
        self.dependencies = dependencies
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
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
                    NewRoundSlotsView(model: model) { path.append($0) }
                    if model.showsTeamFormat {
                        VStack(alignment: .leading, spacing: DSSpacing.m) {
                            SectionHeader(Text("Team format"))
                            DSSegmented(Text("Team format"), selection: $model.teamFormat,
                                        options: [(.bestBall, Text("Best ball")), (.scramble, Text("Scramble"))],
                                        identifier: "newRound.teamFormat",
                                        optionIdentifiers: ["newRound.teamFormat.bestBall", "newRound.teamFormat.scramble"])
                        }
                    }
                    VStack(alignment: .leading, spacing: DSSpacing.m) {
                        SectionHeader(Text("Holes"))
                        DSSegmented(Text("Holes to play"), selection: $model.holeCount,
                                    options: [(.nine, Text("9 holes")), (.eighteen, Text("18 holes"))], identifier: "newRound.holes")
                    }
                    NewRoundHandicapView(model: model) { showsOverride = true }
                }
                .disabled(model.isTeeingOff)
                .padding(.horizontal, DSSpacing.gutter).padding(.vertical, DSSpacing.l)
            }
            .background(Color.ds.background.ignoresSafeArea())
            .dsNavigationBar(Text("New round")) {
                Button { router.dismissSheet() } label: { Text("Cancel") }
                    .buttonStyle(.dsNeutralPill).disabled(model.isTeeingOff).accessibilityIdentifier("newRound.cancel")
            }
            .dsStickyBottomCTA {
                Button(action: teeOff) { Text(verbatim: model.teeOffTitle) }
                    .buttonStyle(.dsPrimary(height: .large, fullWidth: true, isLoading: model.isTeeingOff))
                    .disabled(!model.canTeeOff).accessibilityIdentifier("newRound.teeOff")
            }
            .navigationDestination(for: PlayerSlots.Destination.self) { destination in
                PickPlayerView(dependencies: dependencies, selectedIDs: Set(model.selection)) { id in
                    model.load()
                    if model.select(id, for: destination) { path.removeLast() }
                }
            }
        }
        .alert(model.saveError ?? "", isPresented: Binding(get: { model.saveError != nil }, set: { if !$0 { model.saveError = nil } })) {
            Button(role: .cancel) {} label: { Text("OK") }.accessibilityIdentifier("newRound.saveError.ok")
        }
        .sheet(isPresented: $showsOverride) { OverrideStrokesSheet(setup: model) }
        .task { await model.observe() }
    }

    private func teeOff() {
        Task {
            guard let round = await model.teeOff() else { return }
            router.dismissSheet()
            router.push(.holePlay(round))
        }
    }
}

#if DEBUG
@MainActor
private func previewNewRound(_ count: Int, format: RoundFormat = .stroke, team: TeamFormat = .bestBall,
                             sideCount: Int? = nil, dark: Bool = false) -> some View {
    let dependencies = AppDependencies.preview(.fullHistory)
    let model = NewRoundViewModel(dependencies: dependencies)
    model.load()
    model.players.prefix(count).forEach { model.toggle($0.id) }
    model.format = format
    model.teamFormat = team
    if let sideCount, sideCount == 3, let player = model.slots.players.last {
        model.move(player.id, to: 2, side: 0)
    }
    return NewRoundView(model: model, dependencies: dependencies)
        .environment(dependencies.router).environment(\.dependencies, dependencies)
        .preferredColorScheme(dark ? .dark : .light)
}
#Preview("Stroke empty") { previewNewRound(0) }
#Preview("Stroke one / marquee-style slot") { previewNewRound(1) }
#Preview("Stroke four") { previewNewRound(4) }
#Preview("Match 1v1") { previewNewRound(2, format: .match) }
#Preview("Match 2v1") { previewNewRound(3, format: .match) }
#Preview("Match 2v2 best ball") { previewNewRound(4, format: .match) }
#Preview("Match 2v2 scramble") { previewNewRound(4, format: .match, team: .scramble) }
#Preview("Match 3v1 scramble") { previewNewRound(4, format: .match, team: .scramble, sideCount: 3) }
#Preview("Dark") { previewNewRound(4, format: .match, dark: true) }
#endif
