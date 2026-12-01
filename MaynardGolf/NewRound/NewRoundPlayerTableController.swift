import SwiftUI
import UIKit

/// A single native scrolling surface lets UIKit coordinate reordering and edge autoscrolling.
final class NewRoundPlayerTableController: UITableViewController {
    let header: UIHostingController<NewRoundSetupHeader>

    init(header: NewRoundSetupHeader) {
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
}
