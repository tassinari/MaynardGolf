import Foundation

/// Account and mirroring state, independent of views (IC-ST-01/02, IC-ER-01/02).
enum CloudBackupStatus: String, CaseIterable, Sendable {
    case off, on, signedOut, storageFull, syncing, syncError

    var title: String {
        switch self {
        case .off: String(localized: "Off", comment: "iCloud sync is disabled on this device.")
        case .on: String(localized: "On", comment: "iCloud backup is enabled.")
        case .signedOut: String(localized: "Signed out of iCloud", comment: "iCloud backup account status.")
        case .storageFull: String(localized: "iCloud storage full", comment: "iCloud backup has no storage available.")
        case .syncing: String(localized: "Syncing…", comment: "iCloud backup is transferring data.")
        case .syncError: String(localized: "Sync error", comment: "iCloud backup will retry after an error.")
        }
    }

    var explanation: String {
        switch self {
        case .off: String(localized: "iCloud Sync is off. Your players and rounds are saved on this device. Enable it in Options to resume syncing after reopening the app.", comment: "Explanation when sync is disabled.")
        case .on: String(localized: "Your players, rounds and photos back up automatically to your private iCloud account.", comment: "iCloud backup explanation.")
        case .signedOut: String(localized: "Sign in to iCloud in Settings to back up your players, rounds and photos. You can keep using the app while signed out.", comment: "iCloud signed-out explanation.")
        case .storageFull: String(localized: "Free up iCloud storage in Settings to resume backup. Your changes are still saved on this device.", comment: "iCloud storage-full explanation.")
        case .syncing: String(localized: "Your iCloud data is syncing in the background. You can keep using the app.", comment: "iCloud syncing explanation.")
        case .syncError: String(localized: "iCloud backup will retry automatically. Check your connection and iCloud account in Settings. Your changes are saved on this device.", comment: "iCloud sync error explanation.")
        }
    }

    var opensExplanation: Bool { self != .on }
}

