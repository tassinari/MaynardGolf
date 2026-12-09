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
    @ObservationIgnored private let accountStatus: (@MainActor () async throws -> CKAccountStatus)?
    @ObservationIgnored private var container: CKContainer?
    @ObservationIgnored private let notifications: NotificationCenter?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var refreshGeneration = 0
    @ObservationIgnored private let log = Logger(subsystem: "MaynardGolf", category: "iCloud")

    init(isEnabled: Bool = true, notifications: NotificationCenter? = .default,
         accountStatus: (@MainActor () async throws -> CKAccountStatus)? = nil) {
        self.isEnabled = isEnabled
        self.notifications = notifications
        self.accountStatus = accountStatus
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

    isolated deinit {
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
        await refresh()
    }

    /// A new account must not inherit the previous account's quota/error or active-event state.
    func accountChanged() async {
        failure = nil
        active = []
        imports = []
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
