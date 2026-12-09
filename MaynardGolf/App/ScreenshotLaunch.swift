//
//  ScreenshotLaunch.swift
//  MaynardGolf
//

import Foundation

/// Which player or round a `-uiTestRoute` opens (#400): `-uiTestRoutePlayer` and `-uiTestRouteRound` take one of
/// these, so the App Store screenshot runner can name "the marquee golfer" or "the round in progress" without
/// knowing a store's UUIDs. Player selectors: `first`, `marquee`, a UUID. Round selectors: `latest`, `inProgress`,
/// `latestComplete`, `latestMatch`, a UUID. A selector of the wrong kind finds nothing, and the route doesn't open.
enum RouteSelector: Equatable, Sendable {
    case id(UUID)
    /// The first player by creation date: what a route opened before selectors existed.
    case first
    /// The golfer picked in Settings › Marquee player (SET-MQ).
    case marquee
    /// The newest round by tee-off, finished or not: what a route opened before selectors existed.
    case latest
    /// The newest round still being played.
    case inProgress
    /// The most recently finished round.
    case latestComplete
    /// The most recently finished match (21-match-play).
    case latestMatch

    /// Parses a selector name or a UUID; nil for anything else.
    init?(_ text: String) {
        switch text {
        case "first": self = .first
        case "marquee": self = .marquee
        case "latest": self = .latest
        case "inProgress": self = .inProgress
        case "latestComplete": self = .latestComplete
        case "latestMatch": self = .latestMatch
        default:
            guard let id = UUID(uuidString: text) else { return nil }
            self = .id(id)
        }
    }

    /// The player this selector names, or nil (none in the store, or a round selector).
    @MainActor
    func player(in players: PlayerRepository) throws -> UUID? {
        switch self {
        case .id(let id): id
        case .first: try players.allPlayers().first?.id
        case .marquee: try players.allPlayers().first(where: \.isMarquee)?.id
        case .latest, .inProgress, .latestComplete, .latestMatch: nil
        }
    }

    /// The round this selector names, or nil (none in the store, or a player selector).
    @MainActor
    func round(in rounds: RoundRepository) throws -> UUID? {
        switch self {
        case .id(let id): id
        case .latest: try rounds.allRounds(offset: 0, limit: 1).first?.id
        case .inProgress: try rounds.inProgress().first?.id
        case .latestComplete: try rounds.recentCompleted(limit: 1).first?.id
        case .latestMatch: try rounds.recentCompleted(limit: nil).first(where: { $0.format == .match })?.id
        case .first, .marquee: nil
        }
    }
}

/// `-screenshotStore <path>` (12-data-model DM-TS-80…73, #400, #401): a SwiftData store file given at launch, for
/// App Store screenshots and demos with chosen data. Debug only, like every launch option. The app opens a copy in
/// `{tmp}/ScreenshotStore/`, without CloudKit, so the file given is never written (a run can be repeated) and the
/// live store and iCloud are never opened. A file that's missing or won't open shows the store error screen
/// (DM-SC-05); there's no fallback to the live store.
enum ScreenshotStore {
    /// The folder the copy is opened from, emptied on every launch that uses it.
    static func workingFolder(temporary: URL = FileManager.default.temporaryDirectory) -> URL {
        temporary.appending(path: "ScreenshotStore", directoryHint: .isDirectory)
    }

    /// The file `path` names: an absolute path as is (a simulator reads the Mac's disk), a relative one in the app's
    /// Documents folder, where `devicectl device copy to … --destination Documents/<name>` puts it on a phone.
    static func sourceURL(_ path: String, documents: URL = URL.documentsDirectory) -> URL {
        path.hasPrefix("/") ? URL(filePath: path) : documents.appending(path: path)
    }

    /// Core Data's folder for a store's external-storage data: `.MaynardGolf_SUPPORT` for `MaynardGolf.store`.
    static func supportFolderName(for store: URL) -> String {
        ".\(store.deletingPathExtension().lastPathComponent)_SUPPORT"
    }

    /// The copy the app opens for `source`.
    static func workingURL(for source: URL, temporary: URL = FileManager.default.temporaryDirectory) -> URL {
        workingFolder(temporary: temporary).appending(path: source.lastPathComponent)
    }

    /// Copies `source`, its `-wal` / `-shm` siblings and its external-storage folder (`supportFolderName`), when
    /// present, to `workingURL`'s folder, replacing an earlier copy, and returns the copy's URL. Throws a `PersistenceError` naming the file when there's nothing to copy.
    @discardableResult
    static func prepareCopy(of source: URL, temporary: URL = FileManager.default.temporaryDirectory,
                            fileManager: FileManager = .default) throws -> URL {
        guard fileManager.fileExists(atPath: source.path(percentEncoded: false)) else {
            throw PersistenceError(underlying: "No store at \(source.path(percentEncoded: false)) (-screenshotStore)")
        }
        let folder = workingFolder(temporary: temporary)
        try? fileManager.removeItem(at: folder)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = workingURL(for: source, temporary: temporary)
        for suffix in ["", "-wal", "-shm"] {
            let from = URL(filePath: source.path(percentEncoded: false) + suffix)
            guard fileManager.fileExists(atPath: from.path(percentEncoded: false)) else { continue }
            try fileManager.copyItem(at: from, to: URL(filePath: target.path(percentEncoded: false) + suffix))
        }
        // Large `.externalStorage` blobs (player photos) live outside the SQLite file, in this hidden folder.
        let supportName = supportFolderName(for: source)
        let support = source.deletingLastPathComponent().appending(path: supportName, directoryHint: .isDirectory)
        if fileManager.fileExists(atPath: support.path(percentEncoded: false)) {
            try fileManager.copyItem(at: support, to: folder.appending(path: supportName, directoryHint: .isDirectory))
        }
        return target
    }
}
