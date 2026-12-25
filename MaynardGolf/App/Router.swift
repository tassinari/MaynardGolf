//
//  Router.swift
//  MaynardGolf
//

import Foundation
import Observation

/// A pushed screen (#18). Ids are the models' `id` UUIDs, so routes are `Hashable` and survive reloads.
enum Destination: Hashable, Sendable {
    case settings
    case marqueePlayer
    case allPlayers
    case allRounds
    case deletedRounds
    case playerCard(UUID)
    /// A player's handicap and the rounds behind it, from the Player card (HS, #253).
    case handicap(UUID)
    /// Add score for a player, from Handicap (HS-AS).
    case addOutsideScore(UUID)
    /// Find course, from Add score's + Add (HS-FC, #301).
    case findCourse
    /// Add course, entered by hand, from Find course's Add manually (HS-AC).
    case addOutsideCourse
    case roundDetail(UUID, isCompletion: Bool = false)
    case holePlay(UUID)
    /// Hole play editing a completed round, from Round detail › Edit (HP-ED, RD-ED-01).
    case editRound(UUID)
    case scorecard(UUID)
}

/// A screen presented as a sheet.
enum SheetRoute: Hashable, Identifiable, Sendable {
    case newRound
    case addPlayer
    case editPlayer(UUID)
    case localRules

    var id: Self { self }

    /// New round (HOME-HDR-04) covers the whole screen; the rest are sheets.
    var isFullScreen: Bool {
        switch self {
        case .newRound: true
        case .addPlayer, .editPlayer, .localRules: false
        }
    }
}

/// The app's navigation state (#18): one stack plus at most one sheet, presented by the screen on top (#240). View models ask the router to
/// navigate; views bind to it. Pure state, unit-tested without UI.
@Observable
@MainActor
final class Router {
    var path: [Destination] = []
    var sheet: SheetRoute?

    init(path: [Destination] = [], sheet: SheetRoute? = nil) {
        self.path = path
        self.sheet = sheet
    }

    func push(_ destination: Destination) { path.append(destination) }

    func pop() {
        if !path.isEmpty { truncate(to: path.count - 1) }
    }

    func popToRoot() { truncate(to: 0) }

    /// Closes `destination` and everything pushed above it, back to the screen it was opened from. Does
    /// nothing when it isn't on the stack, so calling it twice (a deleted player's form and card both
    /// noticing, PC-TOP-03) pops once.
    func close(_ destination: Destination) {
        if let index = path.lastIndex(of: destination) { truncate(to: index) }
    }

    /// Pops back to the first `count` screens. Every pop comes through here, so a sheet goes with the screen
    /// that presented it: the screen on top presents it (#240), so left set it would reopen on the screen below.
    /// Full-screen covers belong to the root and stay, and a pop that removes nothing changes nothing.
    private func truncate(to count: Int) {
        guard count < path.count else { return }
        path.removeSubrange(count...)
        if sheet?.isFullScreen == false { sheet = nil }
    }

    /// Shows a sheet, replacing any sheet already shown.
    func present(_ route: SheetRoute) { sheet = route }

    func dismissSheet() { sheet = nil }

    /// Replaces the playing stack with the finished round's detail (RC-BH-01, #459).
    /// Closing it returns Home, so the completed Hole play screen cannot be resumed.
    func showCompletedRound(_ round: UUID) {
        sheet = nil
        path = [.roundDetail(round, isCompletion: true)]
    }

    /// Where a `-uiTestRoute` name leads (#18 smoke test). Model routes use the given ids.
    func open(routeNamed name: String, player: UUID?, round: UUID?) {
        switch name {
        case "settings": push(.settings)
        case "marqueePlayer": push(.marqueePlayer)
        case "allPlayers": push(.allPlayers)
        case "allRounds": push(.allRounds)
        case "deletedRounds": push(.allRounds); push(.deletedRounds)
        case "playerCard": if let player { push(.playerCard(player)) }
        case "handicap": if let player { push(.playerCard(player)); push(.handicap(player)) }
        case "addOutsideScore": if let player { push(.playerCard(player)); push(.handicap(player)); push(.addOutsideScore(player)) }
        case "findCourse": if let player { push(.playerCard(player)); push(.handicap(player)); push(.addOutsideScore(player)); push(.findCourse) }
        case "roundDetail": if let round { push(.roundDetail(round)) }
        case "holePlay": if let round { push(.holePlay(round)) }
        case "editRound": if let round { push(.editRound(round)) }
        case "scorecard": if let round { push(.scorecard(round)) }
        case "newRound": present(.newRound)
        case "addPlayer": present(.addPlayer)
        case "editPlayer": if let player { present(.editPlayer(player)) }
        case "localRules": present(.localRules)
        case "completedRound": if let round { showCompletedRound(round) }
        default: break
        }
    }
}
