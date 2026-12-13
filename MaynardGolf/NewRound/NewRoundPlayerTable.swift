import MaynardUI
import SwiftUI
import UIKit

/// UIKit supplies reorder controls, previews, insertion gaps, scrolling and swipe actions on iOS 26+.
struct NewRoundPlayerTable: UIViewControllerRepresentable {
    let model: NewRoundViewModel
    let scrollSafeAreaInsets: EdgeInsets
    @Binding var isReordering: Bool
    @Binding var isDragging: Bool
    let pick: (PlayerSlots.Destination) -> Void
    let header: NewRoundSetupHeader
    let footer: NewRoundSetupFooter

    func makeCoordinator() -> NewRoundPlayerTableCoordinator {
        NewRoundPlayerTableCoordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> NewRoundPlayerTableController {
        let controller = NewRoundPlayerTableController(header: header, scrollSafeAreaInsets: scrollSafeAreaInsets)
        let table = controller.tableView!
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.dragDelegate = context.coordinator
        table.dropDelegate = context.coordinator
        table.dragInteractionEnabled = true
        table.backgroundColor = UIColor(Color.ds.background)
        table.contentInsetAdjustmentBehavior = .always
        table.separatorColor = UIColor(Color.ds.divider)
        table.sectionHeaderTopPadding = 0
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 72
        table.selfSizingInvalidation = .enabledIncludingConstraints
        table.cellLayoutMarginsFollowReadableWidth = false
        table.accessibilityIdentifier = "newRound.players.table"
        table.reloadData()
        return controller
    }

    func updateUIViewController(_ controller: NewRoundPlayerTableController, context: Context) {
        let coordinator = context.coordinator
        let table = controller.tableView!
        coordinator.parent = self
        // Keep observation dependencies on every update, even when native movement defers UIKit mutations.
        _ = model.isTeeingOff
        _ = model.slots
        _ = model.loadError
        _ = model.players
        _ = model.handicapSection
        _ = model.marqueePlayerID
        // A hosting-header replacement during a native move can cancel UIKit's transaction.
        // Rows observe tee visibility directly; defer controller changes until the session settles.
        if coordinator.isAnimatingHandicap || coordinator.hasActiveDragSession || table.hasActiveDrag || table.hasActiveDrop || table.hasUncommittedUpdates {
            coordinator.refreshIfIdle(table)
            return
        }
        table.isUserInteractionEnabled = !model.isTeeingOff
        controller.header.rootView = header
        controller.scrollSafeAreaInsets = scrollSafeAreaInsets
        controller.view.setNeedsLayout()
        coordinator.refreshIfIdle(table)
        // Hosted rows observe the model themselves. Value-only changes (for example dragging
        // the allowance slider) must not replace their cells and interrupt active controls.
        if table.isEditing != isReordering { table.setEditing(isReordering, animated: true) }
    }
}
