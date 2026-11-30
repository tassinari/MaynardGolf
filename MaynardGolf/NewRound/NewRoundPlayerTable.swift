import MaynardUI
import SwiftUI
import UIKit

/// UIKit supplies reorder controls, previews, insertion gaps, scrolling and swipe actions on iOS 26+.
struct NewRoundPlayerTable: UIViewControllerRepresentable {
    let model: NewRoundViewModel
    let isReordering: Bool
    let pick: (PlayerSlots.Destination) -> Void
    let header: AnyView
    let footer: AnyView

    func makeCoordinator() -> NewRoundPlayerTableCoordinator {
        NewRoundPlayerTableCoordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> NewRoundPlayerTableController {
        let controller = NewRoundPlayerTableController()
        let table = controller.tableView!
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.dragDelegate = context.coordinator
        table.dropDelegate = context.coordinator
        table.dragInteractionEnabled = true
        table.backgroundColor = UIColor(Color.ds.background)
        table.contentInsetAdjustmentBehavior = .never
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
        table.isUserInteractionEnabled = !model.isTeeingOff
        controller.header.rootView = header
        controller.view.setNeedsLayout()
        // Read observable state here, including tees and captions hosted inside UIKit cells.
        let content = NewRoundTableContent(slots: model.slots)
        _ = model.loadError
        _ = model.players
        _ = model.handicapSection
        _ = model.marqueePlayerID
        // Never reload cells under an active drag; retain its source index paths.
        if !table.hasActiveDrag && !table.hasActiveDrop && !table.hasUncommittedUpdates,
           coordinator.content != content {
            coordinator.content = content
            table.reloadData()
        }
        // Hosted rows observe the model themselves. Value-only changes (for example dragging
        // the allowance slider) must not replace their cells and interrupt active controls.
        if table.isEditing != isReordering { table.setEditing(isReordering, animated: true) }
    }
}
