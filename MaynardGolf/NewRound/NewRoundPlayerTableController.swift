import SwiftUI
import UIKit

/// A single native scrolling surface lets UIKit coordinate reordering and edge autoscrolling.
final class NewRoundPlayerTableController: UITableViewController {
    let header: UIHostingController<NewRoundSetupHeader>

    /// SwiftUI's custom bars add safe-area space that UIKit's automatic insets do not include.
    var scrollSafeAreaInsets: EdgeInsets
    private var didSetInitialInsets = false

    init(header: NewRoundSetupHeader, scrollSafeAreaInsets: EdgeInsets) {
        self.scrollSafeAreaInsets = scrollSafeAreaInsets
        self.header = UIHostingController(rootView: header)
        super.init(style: .insetGrouped)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        // UIKit owns the scroll insets; the hosted header must not apply them again.
        header.safeAreaRegions = []
        header.sizingOptions = .intrinsicContentSize
        addChild(header)
        header.view.backgroundColor = .clear
        tableView.tableHeaderView = header.view
        header.didMove(toParent: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBarInsets()
        // Table headers use frames. Measure outside SwiftUI's layout pass, so
        // hosted rows and controls can update their own view graphs without reentrancy.
        let width = tableView.bounds.width
        guard width > 0 else { return }
        let proposal = CGSize(width: width, height: .greatestFiniteMagnitude)
        let headerHeight = header.sizeThatFits(in: proposal).height.rounded(.up)
        if header.view.frame.size != CGSize(width: width, height: headerHeight) {
            header.view.frame = CGRect(x: 0, y: 0, width: width, height: headerHeight)
            tableView.tableHeaderView = header.view
        }
    }

    /// Keep the table edge-to-edge while the first and last controls clear the custom bars (NR-NAV-03).
    private func updateBarInsets() {
        let insets = UIEdgeInsets(top: max(0, scrollSafeAreaInsets.top - view.safeAreaInsets.top), left: 0,
                                  bottom: max(0, scrollSafeAreaInsets.bottom - view.safeAreaInsets.bottom), right: 0)
        guard !didSetInitialInsets || tableView.contentInset != insets else { return }
        let wasAtTop = !didSetInitialInsets || tableView.contentOffset.y <= -tableView.adjustedContentInset.top + 0.5
        tableView.contentInset = insets
        tableView.verticalScrollIndicatorInsets = insets
        if wasAtTop { tableView.contentOffset.y = -tableView.adjustedContentInset.top }
        didSetInitialInsets = true
    }
}
