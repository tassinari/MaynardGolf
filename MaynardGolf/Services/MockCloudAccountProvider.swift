import Observation

/// Deterministic account/import state for previews and UI launch arguments (IC-TS-03).
@MainActor @Observable
final class MockCloudAccountProvider: CloudAccountProvider {
    var status: CloudBackupStatus
    var isImporting: Bool
    var isAwaitingFirstSync: Bool
    init(status: CloudBackupStatus = .on, isImporting: Bool = false, isAwaitingFirstSync: Bool = false) {
        self.status = status
        self.isImporting = isImporting
        self.isAwaitingFirstSync = isAwaitingFirstSync
    }
    func start() async {}
    func refresh() async {}
}

