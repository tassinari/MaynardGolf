#if DEBUG
import MaynardUI
import SwiftUI

/// Every Handicap section state on its own, over the shared preview store (TS-VS-01, 05; NR-HC, #330).
@MainActor
private func handicapPreview(_ count: Int, format: RoundFormat = .stroke, team: TeamFormat = .bestBall,
                             threeOnOne: Bool = false, enabled: Bool = true, noIndex: Bool = false,
                             overridden: Bool = false, dark: Bool = false) -> some View {
    let d = AppDependencies.preview(.fullHistory)
    if noIndex {
        _ = try? d.players.create(firstName: "Sam", lastName: "Novak", color: .lake, photoData: nil, startingIndex: nil)
    }
    let model = NewRoundViewModel(dependencies: d)
    model.load()
    if noIndex, let sam = model.players.first(where: { $0.firstName == "Sam" }) { model.toggle(sam.id) }
    if count == 0 { model.selection.forEach { model.toggle($0) } }
    model.players.filter { !model.isSelected($0.id) }.prefix(max(0, count - model.selection.count)).forEach { model.toggle($0.id) }
    model.format = format
    model.teamFormat = team
    if threeOnOne, let last = model.slots.players.last { model.move(last.id, to: 2, side: 0) }
    model.usesHandicaps = enabled
    if overridden, let first = model.selection.first { model.setOverride(.strokes(12), for: first) }
    return ScrollView {
        VStack(alignment: .leading, spacing: 0) {
            NewRoundHandicapHeader(model: model)
            if model.usesHandicaps { NewRoundHandicapDetails(model: model) {} }
        }
        .padding(.horizontal, DSSpacing.gutter).padding(.vertical, DSSpacing.l)
    }
    .background(Color.ds.background.ignoresSafeArea())
    .task { await d.handicaps.start(changes: d.tracker.stream()) }
    .preferredColorScheme(dark ? .dark : .light)
}

#Preview("Off") { handicapPreview(4, enabled: false) }
#Preview("No players yet") { handicapPreview(0) }
#Preview("Stroke, 1 player") { handicapPreview(1) }
#Preview("Stroke, 4 players") { handicapPreview(4) }
#Preview("Match 1v1") { handicapPreview(2, format: .match) }
#Preview("Match 2v1 best ball") { handicapPreview(3, format: .match) }
#Preview("Match 2v2 best ball") { handicapPreview(4, format: .match) }
#Preview("Match 3v1 best ball") { handicapPreview(4, format: .match, threeOnOne: true) }
#Preview("Scramble 2v2") { handicapPreview(4, format: .match, team: .scramble) }
#Preview("Scramble 3v1") { handicapPreview(4, format: .match, team: .scramble, threeOnOne: true) }
#Preview("Scramble 2v1") { handicapPreview(3, format: .match, team: .scramble) }
#Preview("A player with no index") { handicapPreview(2, format: .match, noIndex: true) }
#Preview("Overridden") { handicapPreview(2, format: .match, overridden: true) }
#Preview("No index, overridden") { handicapPreview(2, format: .match, noIndex: true, overridden: true) }
#Preview("Dark, stroke") { handicapPreview(4, dark: true) }
#Preview("Dark, scramble") { handicapPreview(4, format: .match, team: .scramble, dark: true) }
#endif
