//
//  PlaceholderViews.swift
//  MaynardGolf
//

import SwiftUI

/// Stand-in for a pushed screen until its story builds it.
struct DestinationPlaceholderView: View {
    let destination: Destination

    var body: some View {
        Text(title)
            .font(.title)
            .navigationTitle(title)
            .accessibilityIdentifier("screen.\(identifier)")
    }

    var title: LocalizedStringKey {
        switch destination {
        case .settings: "Settings"
        case .marqueePlayer: "Marquee player"
        case .allPlayers: "All players"
        case .allRounds: "All rounds"
        case .deletedRounds: "Deleted rounds"
        case .playerCard: "Player card"
        case .handicap: "Handicap"
        case .addOutsideScore: "Add score"
        case .findCourse: "Find course"
        case .addOutsideCourse: "Add course"
        case .roundDetail: "Round detail"
        case .holePlay, .editRound: "Hole play"
        case .scorecard: "Scorecard"
        }
    }

    var identifier: String {
        switch destination {
        case .settings: "settings"
        case .marqueePlayer: "marqueePlayer"
        case .allPlayers: "allPlayers"
        case .allRounds: "allRounds"
        case .deletedRounds: "deletedRounds"
        case .playerCard: "playerCard"
        case .handicap: "handicap"
        case .addOutsideScore: "addOutsideScore"
        case .findCourse: "findCourse"
        case .addOutsideCourse: "addOutsideCourse"
        case .roundDetail: "roundDetail"
        case .holePlay: "holePlay"
        case .editRound: "editRound"
        case .scorecard: "scorecard"
        }
    }
}

/// Stand-in for a sheet until its story builds it.
struct SheetPlaceholderView: View {
    let route: SheetRoute
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text(title)
                .font(.title)
                .accessibilityIdentifier("screen.\(identifier)")
                .toolbar {
                    Button("Close") { dismiss() }.accessibilityIdentifier("sheet.close")
                }
        }
    }

    var title: LocalizedStringKey {
        switch route {
        case .newRound: "New round"
        case .addPlayer: "Add player"
        case .editPlayer: "Edit player"
        case .localRules: "Local rules"
        case .roundComplete: "Round complete"
        }
    }

    var identifier: String {
        switch route {
        case .newRound: "newRound"
        case .addPlayer: "addPlayer"
        case .editPlayer: "editPlayer"
        case .localRules: "localRules"
        case .roundComplete: "roundComplete"
        }
    }
}

#if DEBUG
#Preview("Destination placeholder") {
    NavigationStack { DestinationPlaceholderView(destination: .settings) }
}

#Preview("Sheet placeholder") {
    SheetPlaceholderView(route: .localRules)
}
#endif
