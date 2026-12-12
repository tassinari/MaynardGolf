#if DEBUG
import MaynardUI
import SwiftUI

/// Deterministic service boundaries for the screen's loading/save states (TS-VS-05, NR-DT-04).
private struct NewRoundPreviewCourses: CourseProvider {
    func course(id: String) throws -> Course { throw CourseError.missingFile(id) }
}

@MainActor
private func statePreview(loadError: Bool = false, saving: Bool = false) -> some View {
    let d = AppDependencies.preview(.marquee)
    let model = NewRoundViewModel(players: d.players, rounds: d.rounds,
                                  courses: loadError ? NewRoundPreviewCourses() : d.courses,
                                  settings: d.settings, weather: d.weather, handicaps: d.handicaps)
    model.load()
    if !loadError && !saving { model.saveError = String(localized: "The round couldn't be started. Try again.") }
    return NewRoundView(model: model, dependencies: d)
        .environment(d.router).environment(\.dependencies, d)
        .task { if saving { _ = model.teeOff() } }
}

#Preview("New round — saving") { statePreview(saving: true) }
#Preview("New round — save error") { statePreview() }
#Preview("New round — load error") { statePreview(loadError: true) }
#Preview("New round — marquee") {
    let d = AppDependencies.preview(.marquee)
    return NewRoundView(dependencies: d).environment(d.router).environment(\.dependencies, d)
}
#endif
