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
        let footer = parent.footer
        if row == 1 {
            let cell = tableView.dequeueReusableCell(withIdentifier: "handicapDetails") as? NewRoundHandicapDetailsCell
                ?? NewRoundHandicapDetailsCell(style: .default, reuseIdentifier: "handicapDetails")
            hideSeparator(cell)
            cell.show(footer.details, in: tableView.next as? UIViewController)
            cell.drawer.isHidden = !showsHandicapDetails
            cell.drawer.alpha = 1
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "setup") ?? UITableViewCell(style: .default, reuseIdentifier: "setup")
        cell.selectionStyle = .none
        cell.backgroundConfiguration = .clear()
        cell.showsReorderControl = false
        hideSeparator(cell)
        cell.accessibilityIdentifier = "newRound.setup.footer"
        cell.contentConfiguration = UIHostingConfiguration { footer }.margins(.all, 0)
        return cell
    }

    /// One section to the eye: no separator between the switch and its details.
    private func hideSeparator(_ cell: UITableViewCell) {
        cell.separatorInset = UIEdgeInsets(top: 0, left: .greatestFiniteMagnitude, bottom: 0, right: 0)
    }

    /// Closed details take no height; open, they size themselves like every other row.
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        indexPath == handicapDetailsRow && !showsHandicapDetails ? 0 : UITableView.automaticDimension
    }

    /// Opens or closes the Handicap details when the switch changes (NR-HC-01, #452). The header row never changes,
    /// so the switch stays put. The details row grows from or shrinks to zero in one native table animation, which
    /// also eases the scroll position when the table gets shorter; its content stays at full size, pinned to the
    /// top (`NewRoundHandicapDetailsCell`), while the row's edge reveals or covers it, fading as it goes. A second
    /// tap mid-animation turns it around from where it is. Reduce Motion opens and closes at once.
    func syncHandicapDetails(_ table: UITableView) {
        let opens = parent.model.usesHandicaps
        guard opens != showsHandicapDetails else { return }
        showsHandicapDetails = opens
        let details = (table.cellForRow(at: handicapDetailsRow) as? NewRoundHandicapDetailsCell)?.drawer
        guard table.window != nil, !UIAccessibility.isReduceMotionEnabled, let details else {
            details?.isHidden = !opens
            details?.alpha = 1
            UIView.performWithoutAnimation { table.performBatchUpdates(nil) }
            return
        }
        if details.isHidden {
            details.alpha = 0
            details.isHidden = false
        }
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction]) {
            details.alpha = opens ? 1 : 0
        }
        table.performBatchUpdates(nil) { [weak self] _ in
            // Closed content leaves the accessibility tree, unless a second tap reopened it meanwhile.
            guard let self, !self.showsHandicapDetails else { return }
            details.isHidden = true
        }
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

    /// The space under the Handicap section while it's closed. Open, the details row carries the same space itself.
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        section == handicapSection && !showsHandicapDetails ? DSSpacing.xxxl : .leastNormalMagnitude
    }
}

/// The Handicap details' row (NR-HC-01, #452). Its content is pinned to the top at full height and the row clips it,
/// so a row animating between zero and full height uncovers or covers content that never moves. A cell's own
/// `contentConfiguration` can't do this: it re-centers its content in whatever height the row has, which slid the
/// details out from behind the switch.
final class NewRoundHandicapDetailsCell: UITableViewCell {
    /// Clips the content to the row and is what hides and fades. Not the cell's `contentView`: hiding that didn't
    /// last, and UI tests kept finding the closed details.
    let drawer = UIView()
    private var host: UIHostingController<AnyView>?
    /// The content's full height, whatever height the row has.
    private var contentHeight: NSLayoutConstraint?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundConfiguration = .clear()
        showsReorderControl = false
        accessibilityIdentifier = "newRound.handicap.details"
        drawer.clipsToBounds = true
        drawer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(drawer)
        NSLayoutConstraint.activate([
            drawer.topAnchor.constraint(equalTo: contentView.topAnchor),
            drawer.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            drawer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            drawer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Shows `content`, reusing the view already there; `parent` is the table's controller. Content that changes height
    /// by itself, such as another format's tables, asks the table to size the row again.
    func show(_ content: some View, in parent: UIViewController?) {
        let root = AnyView(content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { [weak self] height in
                guard let self, self.contentHeight?.constant != height else { return }
                self.contentHeight?.constant = height
                self.invalidateIntrinsicContentSize()
            })
        if let host {
            host.rootView = root
            return
        }
        let host = UIHostingController(rootView: root)
        // The table owns the scroll insets; near a screen edge the safe area would add to the row's height.
        host.safeAreaRegions = []
        let view: UIView = host.view
        view.backgroundColor = .clear
        view.translatesAutoresizingMaskIntoConstraints = false
        parent?.addChild(host)
        drawer.addSubview(view)
        let height = view.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: drawer.topAnchor),
            view.leadingAnchor.constraint(equalTo: drawer.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: drawer.trailingAnchor),
            height
        ])
        if let parent { host.didMove(toParent: parent) }
        self.host = host
        contentHeight = height
    }

    /// Measures the content each time the table sizes the row: it can change while the row is closed (players picked
    /// before the switch is turned on), and a remembered height opened the row too short.
    override func systemLayoutSizeFitting(_ targetSize: CGSize, withHorizontalFittingPriority horizontal: UILayoutPriority,
                                          verticalFittingPriority vertical: UILayoutPriority) -> CGSize {
        guard let host, let contentHeight else { return CGSize(width: targetSize.width, height: 0) }
        contentHeight.constant = host.sizeThatFits(in: CGSize(width: targetSize.width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: targetSize.width, height: contentHeight.constant)
    }
}
