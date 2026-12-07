import Observation

/// Deterministic account/import state for previews and UI launch arguments (IC-TS-03).
@MainActor @Observable
final class MockCloudAccountProvider: CloudAccountProvider {
    var status: CloudBackupStatus
    var isImporting: Bool
    init(status: CloudBackupStatus = .on, isImporting: Bool = false) {
        self.status = status
        self.isImporting = isImporting
    }
    func start() async {}
    func refresh() async {}
}

