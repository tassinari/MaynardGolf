import MaynardUI
import SwiftUI

/// All players, pushed from an exact slot/side destination (AP-PP, #327). Creation returns the saved
/// player's identity directly, so concurrent imports/creation cannot fill the wrong slot.
struct PickPlayerView: View {
    @State private var model: PickPlayerViewModel
    @State private var creating = false
    @State private var createdPlayerID: UUID?
    let selectedIDs: Set<UUID>
    let choose: (UUID) -> Void
    private let dependencies: AppDependencies
    @Environment(\.dismiss) private var dismiss

    init(dependencies: AppDependencies, selectedIDs: Set<UUID>, choose: @escaping (UUID) -> Void) {
        self.dependencies = dependencies
        self.selectedIDs = selectedIDs
        self.choose = choose
        _model = State(initialValue: PickPlayerViewModel(players: dependencies.players, handicaps: dependencies.handicaps))
    }

    init(model: PickPlayerViewModel, dependencies: AppDependencies, selectedIDs: Set<UUID> = [], choose: @escaping (UUID) -> Void = { _ in }) {
        self.dependencies = dependencies
        self.selectedIDs = selectedIDs
        self.choose = choose
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.l) {
                DSSearchField(Text("Search players"), text: $model.query, identifier: "pickPlayer.search")
                if let error = model.loadError {
                    VStack(spacing: DSSpacing.m) {
                        Text(verbatim: error).dsFont(.body).foregroundStyle(Color.ds.textSecondary)
                        Button(action: model.load) { Text("Try again") }
                            .buttonStyle(.dsTextLink).accessibilityIdentifier("pickPlayer.error.retry")
                    }.frame(maxWidth: .infinity)
                } else if model.hasNoPlayers {
                    VStack(spacing: DSSpacing.m) {
                        Text("No players yet").dsFont(.body).foregroundStyle(Color.ds.textSecondary)
                        Button { creating = true } label: { Text("New player") }.buttonStyle(.dsPrimary())
                    }.frame(maxWidth: .infinity).padding(.vertical, DSSpacing.xxxl)
                        .accessibilityIdentifier("pickPlayer.empty")
                } else if model.rows.isEmpty {
                    Text("No players found").dsFont(.body).foregroundStyle(Color.ds.textSecondary)
                        .frame(maxWidth: .infinity).accessibilityIdentifier("pickPlayer.noResults")
                } else {
                    SectionHeader(Text("All players"))
                    CardContainer {
                        ForEach(model.rows) { player in
                            if player.id != model.rows.first?.id { DSDivider() }
                            PickPlayerRow(player: player, model: model, inRound: selectedIDs.contains(player.id)) {
                                choose(player.id)
                            }
                        }
                    }
                }
            }.padding(DSSpacing.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.ds.background.ignoresSafeArea())
        .dsNavigationBar(Text("Add player")) {
            Button { dismiss() } label: { Text("Round") }
                .buttonStyle(.dsNeutralPill).accessibilityIdentifier("pickPlayer.back")
        } trailing: {
            Button { creating = true } label: { Text("New player") }
                .buttonStyle(.dsTextLink).accessibilityIdentifier("pickPlayer.newPlayer")
        }
        .sheet(isPresented: $creating, onDismiss: finishCreating) {
            PlayerFormSheet(mode: .create, dependencies: dependencies, onSaved: { createdPlayerID = $0 })
        }
        .task { await model.observe() }
    }

    private func finishCreating() {
        guard let id = createdPlayerID else { return }
        createdPlayerID = nil
        choose(id)
    }
}
