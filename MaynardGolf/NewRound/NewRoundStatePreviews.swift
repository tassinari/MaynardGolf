#if DEBUG
import MaynardUI
import SwiftUI

/// Deterministic service boundaries for the screen's loading/save states (TS-VS-05, NR-DT-04).
private struct NewRoundPreviewCourses: CourseProvider {
    func course(id: String) throws -> Course { throw CourseError.missingFile(id) }
}

/// Keeps the saving preview visible without network calls (NR-CTA-04, TS-VS-05).
private struct NewRoundPreviewWeather: WeatherProviding {
    func currentWeather(at coordinate: Coordinate) async throws -> WeatherSnapshot {
        try await Task.sleep(for: .seconds(3600))
        throw CancellationError()
    }
}

@MainActor
private func statePreview(loadError: Bool = false, saving: Bool = false) -> some View {
    let d = AppDependencies.preview(.marquee)
    let model = NewRoundViewModel(players: d.players, rounds: d.rounds,
                                  courses: loadError ? NewRoundPreviewCourses() : d.courses,
                                  settings: d.settings, weather: NewRoundPreviewWeather(), handicaps: d.handicaps,
                                  weatherTimeout: .seconds(3600))
    model.load()
    if !loadError && !saving { model.saveError = String(localized: "The round couldn't be started. Try again.") }
    return NewRoundView(model: model, dependencies: d)
        .environment(d.router).environment(\.dependencies, d)
        .task { if saving { _ = await model.teeOff() } }
}

#Preview("New round — saving") { statePreview(saving: true) }
#Preview("New round — save error") { statePreview() }
#Preview("New round — load error") { statePreview(loadError: true) }
#Preview("New round — marquee") {
    let d = AppDependencies.preview(.marquee)
    return NewRoundView(dependencies: d).environment(d.router).environment(\.dependencies, d)
}
#endif
