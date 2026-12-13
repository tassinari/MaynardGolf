import Foundation

/// Injected so previews and tests never query an Apple Account (IC-ST-02).
@MainActor
protocol CloudAccountProvider: AnyObject {
    var status: CloudBackupStatus { get }
    var isImporting: Bool { get }
    /// True on a device that has never finished an iCloud import, while sync may still bring data: the account is
    /// available or not yet known and this launch's first import hasn't ended (or, if none started, the wait hasn't
    /// timed out). Once false it stays false for the launch. Home shows "Syncing iCloud…" instead of its empty state meanwhile (IC-BH-03, #447).
    var isAwaitingFirstSync: Bool { get }
    func start() async
    func refresh() async
}

