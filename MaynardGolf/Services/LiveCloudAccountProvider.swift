import CloudKit
import CoreData
import Foundation
import Observation
import OSLog

/// Observes Core Data's SwiftData mirroring events without interrupting play (IC-ER-01).
@MainActor @Observable
final class LiveCloudAccountProvider: CloudAccountProvider {
    private let isEnabled: Bool
    private var account = CKAccountStatus.couldNotDetermine
    private var failure: CloudBackupStatus?
    private var active: Set<UUID> = []
    private var imports: Set<UUID> = []
    /// The first-sync wait is over for this launch (IC-BH-03, #447). Never reset: a late import, or signing in after
    /// launch, must not take the empty state away again; Home's "Restoring from iCloud…" line covers those.
    private var firstSyncWaitEnded = false
    /// `firstSyncTimeout` has passed since `start()`, so the wait lasts only while an import is running.
    @ObservationIgnored private var firstSyncTimedOut = false
    @ObservationIgnored private let settings: SettingsStore?
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
    /// Ends the wait after `firstSyncTimeout`; readable so tests can await it instead of guessing when it has run.
    @ObservationIgnored private(set) var timeoutTask: Task<Void, Never>?
    @ObservationIgnored private let accountStatus: (@MainActor () async throws -> CKAccountStatus)?
    @ObservationIgnored private var container: CKContainer?
    @ObservationIgnored private let notifications: NotificationCenter?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var refreshGeneration = 0
    @ObservationIgnored private let log = Logger(subsystem: "MaynardGolf", category: "iCloud")

    /// How long Home waits for the first import to start before showing its empty state (IC-BH-03, #447).
    static let firstSyncTimeout = Duration.seconds(15)

    /// `settings` remembers a successful import across launches (nil: never remembered, as in most tests); `sleep`
    /// times the first-sync wait, injected so tests don't wait on a real clock.
    init(isEnabled: Bool = true, notifications: NotificationCenter? = .default,
         accountStatus: (@MainActor () async throws -> CKAccountStatus)? = nil, settings: SettingsStore? = nil,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.isEnabled = isEnabled
        self.notifications = notifications
        self.accountStatus = accountStatus
        self.settings = settings
        self.sleep = sleep
    }

    var status: CloudBackupStatus {
        if !isEnabled { return .off }
        if account == .noAccount { return .signedOut }
        if account == .restricted { return .syncError }
        if let failure { return failure }
        if !active.isEmpty { return .syncing }
        return account == .available ? .on : .syncError
    }
    var isImporting: Bool { !imports.isEmpty }
    var isAwaitingFirstSync: Bool {
        isEnabled && settings?.hasCompletedInitialICloudImport != true && !firstSyncWaitEnded
    }

    /// Ends the wait once the timeout has passed with no import running; a running import is waited for however long
    /// it takes. Called whenever either changes.
    private func endFirstSyncWaitIfIdle() {
        if firstSyncTimedOut && imports.isEmpty { firstSyncWaitEnded = true }
    }

    isolated deinit {
        timeoutTask?.cancel()
        for observer in observers { notifications?.removeObserver(observer) }
    }

    /// Registers once; account changes and foreground refreshes keep the existing local store.
    func start() async {
        guard isEnabled else { return }
        if observers.isEmpty, let notifications {
            observers.append(notifications.addObserver(forName: .CKAccountChanged, object: nil, queue: nil) { [weak self] _ in
                Task { @MainActor [weak self] in await self?.accountChanged() }
            })
            observers.append(notifications.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: nil) { [weak self] note in
                guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event else { return }
                let id = event.identifier
                let importing = event.type == .import
                let ended = event.endDate != nil
                let succeeded = event.succeeded
                let failure = event.error.map { Self.isQuotaError($0 as NSError) ? CloudBackupStatus.storageFull : .syncError }
                Task { @MainActor [weak self] in
                    self?.receive(id: id, importing: importing, ended: ended, succeeded: succeeded, failure: failure)
                }
            })
        }
        if timeoutTask == nil {
            timeoutTask = Task { [weak self, sleep] in
                do { try await sleep(Self.firstSyncTimeout) } catch { return }
                self?.firstSyncTimedOut = true
                self?.endFirstSyncWaitIfIdle()
            }
        }
        await refresh()
    }

    /// A new account must not inherit the previous account's quota/error or active-event state.
    func accountChanged() async {
        failure = nil
        active = []
        imports = []
        endFirstSyncWaitIfIdle()
        await refresh()
    }

    /// A late answer to an older request cannot overwrite a newer account refresh.
    func refresh() async {
        guard isEnabled else { return }
        refreshGeneration += 1
        let generation = refreshGeneration
        do {
            let answer = try await readAccountStatus()
            guard generation == refreshGeneration else { return }
            account = answer
            if answer != .available { active = []; imports = [] }
            switch answer {
            case .noAccount, .restricted, .temporarilyUnavailable: firstSyncWaitEnded = true // nothing to wait for
            default: endFirstSyncWaitIfIdle()
            }
        } catch {
            guard generation == refreshGeneration else { return }
            account = .couldNotDetermine
            log.error("Could not read the iCloud account status")
        }
    }

    /// Retains one live container for account-change notifications; injected lookups never create one.
    private func readAccountStatus() async throws -> CKAccountStatus {
        if let accountStatus { return try await accountStatus() }
        let live = container ?? CKContainer(identifier: PersistenceController.cloudContainerID)
        container = live
        return try await live.accountStatus()
    }

    /// Sendable event fields are extracted on the notification's thread; observation stays on MainActor.
    func receive(id: UUID, importing: Bool, ended: Bool, succeeded: Bool, failure: CloudBackupStatus?) {
        if ended {
            active.remove(id)
            imports.remove(id)
            if importing {
                firstSyncWaitEnded = true
                if failure == nil && succeeded { settings?.hasCompletedInitialICloudImport = true }
            }
            if let failure {
                self.failure = failure
                log.error("iCloud sync failed; local data remains available")
            } else if succeeded {
                self.failure = nil
            }
        } else {
            active.insert(id)
            if importing { imports.insert(id) }
        }
    }

    /// CloudKit may wrap quota errors inside a partial failure or a Core Data underlying error.
    nonisolated static func isQuotaError(_ error: NSError) -> Bool {
        if error.domain == CKErrorDomain && error.code == CKError.quotaExceeded.rawValue { return true }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError, isQuotaError(underlying) { return true }
        if let partial = error.userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: NSError] {
            return partial.values.contains(where: isQuotaError)
        }
        return false
    }
}
