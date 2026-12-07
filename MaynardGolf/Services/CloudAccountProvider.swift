import Foundation

/// Injected so previews and tests never query an Apple Account (IC-ST-02).
@MainActor
protocol CloudAccountProvider: AnyObject {
    var status: CloudBackupStatus { get }
    var isImporting: Bool { get }
    func start() async
    func refresh() async
}

