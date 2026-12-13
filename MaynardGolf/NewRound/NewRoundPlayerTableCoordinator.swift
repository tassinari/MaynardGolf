import MaynardUI
import SwiftUI
import UIKit

/// Adapts native table interactions to PlayerSlots while preserving its team limits (NR-PLY, NR-TM-01).
@MainActor
final class NewRoundPlayerTableCoordinator: NSObject, UITableViewDataSource, UITableViewDelegate,
    UITableViewDragDelegate, UITableViewDropDelegate {
    var parent: NewRoundPlayerTable
    var content: NewRoundTableContent
    private var refreshScheduled = false
    /// Whether the Handicap details row is open. It follows `usesHandicaps`, but only through
    /// `syncHandicapDetails`, so the row's height changes inside one table animation (NR-HC-01, #452).
    private(set) var showsHandicapDetails: Bool
    /// A picture of the details while they close: the live content is laid out at the row's final (zero) height
    /// as soon as the animation starts, so the closing row clips this instead (#452).
    private var closingDetails: UIView?
    /// Only a confirmed session enters drag state; an abandoned lift must not block refreshes.
    private(set) var hasActiveDragSession = false

    init(parent: NewRoundPlayerTable) {
        self.parent = parent
        content = NewRoundTableContent(slots: parent.model.slots)
        showsHandicapDetails = parent.model.usesHandicaps
    }

    /// The Handicap section after the player sections: the header with its switch, then the details.
    private var handicapSection: Int { content.sections.count }
    private var handicapDetailsRow: IndexPath { IndexPath(row: 1, section: handicapSection) }

    func numberOfSections(in tableView: UITableView) -> Int { content.sections.count + 1 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == handicapSection ? 2 : content.sections[section].count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == handicapSection { return handicapCell(tableView, row: indexPath.row) }
        let cell = tableView.dequeueReusableCell(withIdentifier: "player") ?? UITableViewCell(style: .default, reuseIdentifier: "player")
        cell.selectionStyle = .none
        var background = UIBackgroundConfiguration.listCell()
        background.backgroundColor = UIColor(Color.ds.surfaceCard)
        cell.backgroundConfiguration = background
        cell.showsReorderControl = true
        cell.configurationUpdateHandler = nil
        switch content.row(section: indexPath.section, row: indexPath.row) {
        case .player(let player):
            let index = content.slots.positions.firstIndex { $0?.id == player.id } ?? 0
            cell.accessibilityIdentifier = "newRound.slot.\(index)"
            let model = parent.model, isDragging = parent.$isDragging
            // Reorder mode comes from the cell's own configuration state, which UIKit updates and redraws whenever
            // edit mode changes. A captured SwiftUI binding updated the row's accessibility tree on Done but left its
            // pixels stale until the cell was touched (NR-TEE-03). A swiped row is editing too while Remove shows,
            // but swipe isn't Reorder, so it keeps its tees.
            cell.configurationUpdateHandler = { cell, state in
                cell.contentConfiguration = UIHostingConfiguration {
                    NewRoundSlotRow(model: model, card: player, index: index,
                                    isReordering: state.isEditing && !state.isSwiped, isDragging: isDragging)
                        .accessibilityIdentifier(player.side.map { "newRound.side.\($0 == 0 ? "a" : "b").player.\(player.id)" } ?? "newRound.player.\(player.id)")
                }.margins(.horizontal, DSSpacing.ml).margins(.vertical, 0)
            }
        case .add(let destination):
            switch destination {
            case .slot(let index): cell.accessibilityIdentifier = "newRound.slot.\(index)"
            case .side(let side): cell.accessibilityIdentifier = "newRound.side.\(side == 0 ? "a" : "b").add"
            }
            cell.contentConfiguration = UIHostingConfiguration {
                NewRoundAddPlayerRow(destination: destination, pick: parent.pick)
            }.margins(.horizontal, DSSpacing.ml).margins(.vertical, 0)
        case nil: break
        }
        return cell
    }

    /// The Handicap header row, or the details row under it, which is open or closed (NR-HC-01, #452).
    private func handicapCell(_ tableView: UITableView, row: Int) -> UITableViewCell {
        let isDetails = row == 1
        let identifier = isDetails ? "handicapDetails" : "setup"
        let cell = tableView.dequeueReusableCell(withIdentifier: identifier) ?? UITableViewCell(style: .default, reuseIdentifier: identifier)
        cell.selectionStyle = .none
        cell.backgroundConfiguration = .clear()
        cell.showsReorderControl = false
        // One section to the eye: no separator between the switch and its details.
        cell.separatorInset = UIEdgeInsets(top: 0, left: .greatestFiniteMagnitude, bottom: 0, right: 0)
        let footer = parent.footer
        if isDetails {
            cell.accessibilityIdentifier = "newRound.handicap.details"
            // A closing or zero-height row must not draw past its edge, and hidden content leaves the
            // accessibility tree, so UI tests see the details only while they're open.
            cell.clipsToBounds = true
            cell.contentConfiguration = UIHostingConfiguration { footer.details }.margins(.all, 0)
            cell.contentView.isHidden = !showsHandicapDetails
            cell.contentView.alpha = 1
            if closingDetails?.superview === cell { removeClosingDetails() }
        } else {
            cell.accessibilityIdentifier = "newRound.setup.footer"
            cell.contentConfiguration = UIHostingConfiguration { footer }.margins(.all, 0)
        }
        return cell
    }

    /// Closed details take no height; open, they size themselves like every other row.
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        indexPath == handicapDetailsRow && !showsHandicapDetails ? 0 : UITableView.automaticDimension
    }

    /// Opens or closes the Handicap details when the switch changes (NR-HC-01, #452). The header row never changes,
    /// so the switch stays put. The details row grows from or shrinks to zero in one native table animation, which
    /// also eases the scroll position when the table gets shorter; its content stays laid out at full size and
    /// pinned to the top while the row's edge reveals or covers it, fading as it goes. The content never changes
    /// height on the switch itself (`handicapDetails`), so nothing resizes twice. A second tap mid-animation
    /// turns it around from where it is. Reduce Motion opens and closes at once.
    func syncHandicapDetails(_ table: UITableView) {
        let opens = parent.model.usesHandicaps
        guard opens != showsHandicapDetails else { return }
        showsHandicapDetails = opens
        removeClosingDetails()
        guard table.window != nil, !UIAccessibility.isReduceMotionEnabled,
              let cell = table.cellForRow(at: handicapDetailsRow) else {
            if let cell = table.cellForRow(at: handicapDetailsRow) { cell.contentView.isHidden = !opens }
            UIView.performWithoutAnimation { table.performBatchUpdates(nil) }
            return
        }
        let live = cell.contentView
        if opens {
            live.alpha = 0
            live.isHidden = false
        } else if let picture = live.snapshotView(afterScreenUpdates: false) {
            picture.frame = live.frame
            picture.autoresizingMask = [] // stays full height, pinned to the top, while the row shrinks
            picture.isUserInteractionEnabled = false
            cell.addSubview(picture)
            closingDetails = picture
            live.isHidden = true
        } else {
            live.isHidden = true
        }
        let picture = closingDetails
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction]) {
            if opens { live.alpha = 1 } else { picture?.alpha = 0 }
        }
        table.performBatchUpdates(nil) { [weak self] _ in
            guard let self, let picture, self.closingDetails === picture else { return }
            self.removeClosingDetails()
        }
    }

    private func removeClosingDetails() {
        closingDetails?.removeFromSuperview()
        closingDetails = nil
    }

    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool {
        guard !parent.model.isTeeingOff else { return false }
        if case .player = content.row(section: indexPath.section, row: indexPath.row) { return true }
        return false
    }

    func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        if case .player = content.row(section: indexPath.section, row: indexPath.row) { return true }
        return false
    }

    func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool { false }

    func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle { .none }

    func tableView(_ tableView: UITableView, targetIndexPathForMoveFromRowAt source: IndexPath,
                   toProposedIndexPath proposed: IndexPath) -> IndexPath {
        validDestination(from: source, proposed: proposed) ?? source
    }

    private func validDestination(from source: IndexPath, proposed: IndexPath) -> IndexPath? {
        guard !parent.model.isTeeingOff,
              content.sections.indices.contains(proposed.section) else { return nil }
        // The Add player row is a destination boundary, never a movable row.
        let maximum = max(0, content.sections[proposed.section].count - (source.section == proposed.section ? 1 : 0))
        let destination = IndexPath(row: min(proposed.row, maximum), section: proposed.section)
        guard content.move(fromRow: source.row, section: source.section,
                           toRow: destination.row, destinationSection: destination.section) != nil else { return nil }
        return destination
    }

    func tableView(_ tableView: UITableView, moveRowAt source: IndexPath, to destination: IndexPath) {
        if let move = content.move(fromRow: source.row, section: source.section,
                                   toRow: destination.row, destinationSection: destination.section) {
            _ = parent.model.move(move.id, to: move.index, side: move.side)
            content.relocate(fromRow: source.row, section: source.section,
                             toRow: destination.row, destinationSection: destination.section)
        }
        // Match Add rows and stroke holes may change after a move. UIKit first completes its
        // own move transaction, then we render the authoritative model on the next run loop.
        refreshAfterInteraction(tableView)
    }

    /// Keep index paths stable through drag/drop settling and UIKit's move transaction.
    /// Handle moves also use this path, even when UIKit creates no drag session.
    func refreshIfIdle(_ table: UITableView) {
        guard !hasActiveDragSession, !table.hasActiveDrag, !table.hasActiveDrop, !table.hasUncommittedUpdates else {
            refreshAfterInteraction(table)
            return
        }
        let updated = NewRoundTableContent(slots: parent.model.slots)
        guard content != updated else {
            syncHandicapDetails(table)
            return
        }
        content = updated
        // A reload builds every row afresh, so the details row simply takes the switch's state.
        showsHandicapDetails = parent.model.usesHandicaps
        removeClosingDetails()
        table.reloadData()
    }

    private func refreshAfterInteraction(_ table: UITableView) {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(16)) { [weak self, weak table] in
            guard let self else { return }
            self.refreshScheduled = false
            guard let table else { return }
            if !self.hasActiveDragSession, !table.hasActiveDrag, !table.hasActiveDrop, !table.hasUncommittedUpdates,
               self.parent.isDragging {
                self.parent.isDragging = false
            }
            self.refreshIfIdle(table)
        }
    }

    func tableView(_ tableView: UITableView, itemsForBeginning session: any UIDragSession,
                   at indexPath: IndexPath) -> [UIDragItem] {
        guard !parent.model.isTeeingOff,
              case .player(let player) = content.row(section: indexPath.section, row: indexPath.row) else { return [] }
        let item = UIDragItem(itemProvider: NSItemProvider(object: player.id.uuidString as NSString))
        item.localObject = player.id
        session.localContext = self
        return [item]
    }

    func tableView(_ tableView: UITableView, dragSessionWillBegin session: any UIDragSession) {
        hasActiveDragSession = true
        parent.isDragging = true
    }

    func tableView(_ tableView: UITableView, dragSessionAllowsMoveOperation session: any UIDragSession) -> Bool { true }

    func tableView(_ tableView: UITableView, dragSessionIsRestrictedToDraggingApplication session: any UIDragSession) -> Bool { true }

    func tableView(_ tableView: UITableView, canHandle session: any UIDropSession) -> Bool {
        guard let owner = session.localDragSession?.localContext as? NewRoundPlayerTableCoordinator else { return false }
        return owner === self && session.items.count == 1
    }

    func tableView(_ tableView: UITableView, dropSessionDidUpdate session: any UIDropSession,
                   withDestinationIndexPath destination: IndexPath?) -> UITableViewDropProposal {
        guard let destination, let id = session.items.first?.localObject as? UUID,
              let source = sourceIndexPath(for: id), validDestination(from: source, proposed: destination) != nil else {
            return UITableViewDropProposal(operation: .forbidden)
        }
        return UITableViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
    }

    func tableView(_ tableView: UITableView, performDropWith coordinator: any UITableViewDropCoordinator) {
        // Local single-row moves use tableView(_:moveRowAt:to:), as documented by UIKit.
    }

    func tableView(_ tableView: UITableView, dragSessionDidEnd session: any UIDragSession) {
        hasActiveDragSession = false
        refreshAfterInteraction(tableView)
    }

    private func sourceIndexPath(for id: UUID) -> IndexPath? {
        for (section, rows) in content.sections.enumerated() {
            for (row, item) in rows.enumerated() {
                if case .player(let player) = item, player.id == id { return IndexPath(row: row, section: section) }
            }
        }
        return nil
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard !parent.model.isTeeingOff,
              case .player(let player) = content.row(section: indexPath.section, row: indexPath.row) else { return nil }
        let remove = UIContextualAction(style: .destructive, title: String(localized: "Remove")) { [weak self, weak tableView] _, _, completion in
            self?.parent.model.remove(player.id)
            completion(true)
            if let tableView { self?.refreshAfterInteraction(tableView) }
        }
        return UISwipeActionsConfiguration(actions: [remove])
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard content.slots.format == .match, section < content.sections.count else { return nil }
        let configuration = UIHostingConfiguration {
            if section == 1 {
                HStack {
                    DSDivider()
                    // An inverse pair, so the label flips with its fill in Dark (#438).
                    Text("VS").dsFont(.caption).foregroundStyle(Color.ds.onInverseFill)
                        .padding(.horizontal, DSSpacing.m).padding(.vertical, DSSpacing.xs)
                        .background(Capsule().fill(Color.ds.inverseFill))
                    DSDivider()
                }
                .accessibilityIdentifier("newRound.vs")
            }
        }.margins(.all, 0)
        let header = configuration.makeContentView()
        return header
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        content.slots.format == .match && section == 1 ? 52 : .leastNormalMagnitude
    }

    /// The space under the Handicap section, the same whether its details are open or closed.
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        section == handicapSection ? DSSpacing.xxxl : .leastNormalMagnitude
    }
}
