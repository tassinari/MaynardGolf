//
//  MaynardGolfApp.swift
//  MaynardGolf
//

import MaynardUI
import SwiftUI

/// App entry point: builds the `AppModel` from the launch arguments and shows the shell (#18).
@main
struct MaynardGolfApp: App {
    @State private var model = AppModel.live(arguments: .forAppLaunch())
    /// Owns the orientation controller: portrait everywhere but the Scorecard (SC-BH-05).
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    private let arguments = LaunchArguments.forAppLaunch()

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if arguments.catalog {
                    ComponentCatalogView(startAt: arguments.catalogSection.flatMap(ComponentCatalogView.Group.init(rawValue:)))
                } else {
                    shell
                }
                #else
                shell
                #endif
            }
            .uiTestOverrides(arguments)
            .environment(delegate.orientation)
        }
    }

    private var shell: some View {
        RootView(model: model)
            .task { if case .loading = model.state { model.load() } }
    }
}
