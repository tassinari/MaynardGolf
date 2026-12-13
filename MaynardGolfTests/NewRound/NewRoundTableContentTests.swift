import Foundation
import SwiftUI
import UIKit
import Testing
@testable import MaynardGolf

/// Native final-row indices must preserve player identity, tees and side constraints (NR-PLY/TM).
struct NewRoundTableContentTests {
    @Test(arguments: [false, true])
    func nativeFinalIndicesPreservePlayerIdentityAndTee(match: Bool) throws {
        let ids = (0..<4).map { _ in UUID() }
        var slots = PlayerSlots()
        for (index, id) in ids.enumerated() { _ = slots.add(id, tee: index == 0 ? .blue : .white, to: .slot(index)) }
        if match { slots.setFormat(.match) }
        let table = NewRoundTableContent(slots: slots)
        let destinationSection = match ? 1 : 0
        let destinationRow = match ? 2 : 3
        let move = try #require(table.move(fromRow: 0, section: 0, toRow: destinationRow, destinationSection: destinationSection))
        #expect({ slots.move(move.id, to: move.index, side: move.side) }())
        #expect(slots.players.last?.id == ids[0])
        #expect(slots.players.last?.tee == .blue)
        #expect(slots.players.last?.side == (match ? 1 : nil))
        let moved = NewRoundTableContent(slots: slots)
        let reverse = try #require(moved.move(fromRow: match ? 2 : 3, section: destinationSection, toRow: 0, destinationSection: 0))
        #expect({ slots.move(reverse.id, to: reverse.index, side: reverse.side) }())
        #expect(slots.players.map(\.id) == ids)
    }

    @Test func holesAndAddRowsAreNotPlayers() throws {
        let first = UUID(), last = UUID()
        var slots = PlayerSlots()
        _ = slots.add(first, tee: .red, to: .slot(0))
        _ = slots.add(last, tee: .blue, to: .slot(3))
        let table = NewRoundTableContent(slots: slots)
        #expect(table.move(fromRow: 1, section: 0, toRow: 0, destinationSection: 0) == nil)
        let move = try #require(table.move(fromRow: 3, section: 0, toRow: 1, destinationSection: 0))
        #expect(move.index == 1)
        #expect({ slots.move(move.id, to: move.index, side: move.side) }())
        #expect(slots.players.map(\.id) == [first, last])
        #expect(table.row(section: 2, row: 0) == nil)
        #expect(table.row(section: 0, row: 5) == nil)
        #expect(table.move(fromRow: 0, section: 0, toRow: -1, destinationSection: 0) == nil)
        #expect(table.move(fromRow: 0, section: 0, toRow: 0, destinationSection: 2) == nil)
    }

    @Test func invalidTeamDestinationIsRefusedBeforeUIKitMoves() {
        let ids = (0..<4).map { _ in UUID() }
        var slots = PlayerSlots(format: .match)
        for (index, id) in ids.enumerated() { _ = slots.add(id, tee: .white, to: .side(index < 3 ? 0 : 1)) }
        let table = NewRoundTableContent(slots: slots)
        #expect(table.move(fromRow: 0, section: 1, toRow: 0, destinationSection: 0) == nil)
        #expect(table.move(fromRow: 0, section: 0, toRow: 1, destinationSection: 1) != nil)
        #expect(table.slots == slots)
    }

    @Test func nativeRowCountsRemainConsistentUntilReload() {
        var slots = PlayerSlots(format: .match)
        let first = UUID(), second = UUID(), third = UUID()
        _ = slots.add(first, tee: .white, to: .side(0))
        _ = slots.add(second, tee: .white, to: .side(0))
        _ = slots.add(third, tee: .white, to: .side(1))
        var table = NewRoundTableContent(slots: slots)
        table.relocate(fromRow: 0, section: 0, toRow: 1, destinationSection: 1)
        #expect(table.sections.map(\.count) == [2, 3])
        #expect(table.row(section: 1, row: 1) == .player(.init(id: first, tee: .white, side: 0)))
    }

    /// NR-HC-01, #452: the switch and player cells survive expansion; only the details row changes.
    @Test(arguments: [0, 1, 2, 3, 4]) @MainActor
    func handicapExpansionKeepsExistingCells(playerCount: Int) async throws {
        let (model, coordinator, table) = makeHandicapTable(playerCount: playerCount)
        #expect(model.selection.count == playerCount)
        let footer = IndexPath(row: 0, section: coordinator.content.sections.count)
        let headerCell = try #require(table.cellForRow(at: footer))
        let playerCell = try #require(table.cellForRow(at: IndexPath(row: 0, section: 0)))
        for enabled in [true, false, true, false] {
            model.usesHandicaps = enabled
            coordinator.refreshIfIdle(table)
            try await settle(coordinator)
            #expect(coordinator.showsHandicapDetails == enabled)
            #expect(table.numberOfRows(inSection: footer.section) == (enabled ? 2 : 1))
            #expect(table.cellForRow(at: footer) === headerCell)
            #expect(table.cellForRow(at: IndexPath(row: 0, section: 0)) === playerCell)
        }
    }

    /// #452: queued switches and a format change must settle on the latest model without stale row counts.
    @Test @MainActor func rapidHandicapChangesUseTheLatestState() async throws {
        let (model, coordinator, table) = makeHandicapTable()
        model.usesHandicaps = true
        coordinator.refreshIfIdle(table)
        model.usesHandicaps = false
        coordinator.refreshIfIdle(table)
        try await settle(coordinator)
        #expect(!coordinator.showsHandicapDetails)
        #expect(table.numberOfRows(inSection: coordinator.content.sections.count) == 1)
        model.usesHandicaps = true
        coordinator.refreshIfIdle(table)
        model.format = .match
        coordinator.refreshIfIdle(table)
        try await settle(coordinator)
        #expect(coordinator.content.slots.format == .match)
        #expect(table.numberOfSections == 3)
        #expect(table.numberOfRows(inSection: 2) == 2)
    }

    @MainActor private func makeHandicapTable(playerCount: Int = 1) -> (NewRoundViewModel, NewRoundPlayerTableCoordinator, UITableView) {
        let model = NewRoundViewModel(dependencies: .preview(.fullHistory))
        model.load()
        model.selection.forEach { model.toggle($0) }
        model.players.prefix(playerCount).forEach { model.toggle($0.id) }
        model.usesHandicaps = false
        let parent = NewRoundPlayerTable(model: model, scrollSafeAreaInsets: .init(),
                                        isReordering: .constant(false), isDragging: .constant(false), pick: { _ in },
                                        header: NewRoundSetupHeader(model: model, isReordering: .constant(false)),
                                        footer: NewRoundSetupFooter(model: model, override: {}))
        let coordinator = NewRoundPlayerTableCoordinator(parent: parent)
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), style: .insetGrouped)
        table.dataSource = coordinator
        table.delegate = coordinator
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 72
        table.reloadData()
        table.layoutIfNeeded()
        return (model, coordinator, table)
    }

    @MainActor private func settle(_ coordinator: NewRoundPlayerTableCoordinator) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while coordinator.isAnimatingHandicap, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!coordinator.isAnimatingHandicap)
    }

}
