import Foundation
import Observation
import SwiftData

nonisolated enum BackupReason: String, Sendable {
    case auto
    case quit
    case manual
    case safety
}

@Observable
@MainActor
final class LibraryBackupManager {
    static let retentionOptions = [10, 20, 50]

    private enum Keys {
        static let enabled = "libraryBackup.enabled"
        static let frequency = "libraryBackup.frequency"
        static let retentionCount = "libraryBackup.retentionCount"
        static let encryptEnabled = "libraryBackup.encryptEnabled"
        static let lastDigest = "libraryBackup.lastDigest"
        static let lastDate = "libraryBackup.lastDate"
        static let customPath = "libraryBackup.customFolderPath"
        static let customBookmark = "libraryBackup.customFolderBookmark"
    }

    private let userDefaults: UserDefaults
    private let defaultDirectoryURL: URL
    private let kdfIterations: Int
    private let useKeychain: Bool
    private var inMemoryPassphrase: String?
    private var schedulerTask: Task<Void, Never>?

    var isAutoBackupEnabled: Bool {
        didSet { userDefaults.set(isAutoBackupEnabled, forKey: Keys.enabled) }
    }

    var frequency: BackupFrequency {
        didSet { userDefaults.set(frequency.rawValue, forKey: Keys.frequency) }
    }

    var retentionCount: Int {
        didSet { userDefaults.set(retentionCount, forKey: Keys.retentionCount) }
    }

    var isEncryptionEnabled: Bool {
        didSet { userDefaults.set(isEncryptionEnabled, forKey: Keys.encryptEnabled) }
    }

    var customFolderPath: String
    var lastBackupDate: Date?
    var lastErrorMessage: String?
    var isBackingUp = false
    var hasSavedPassphrase: Bool

    init(
        userDefaults: UserDefaults = .standard,
        defaultDirectoryURL: URL? = nil,
        kdfIterations: Int = CryptoEnvelope.defaultIterations,
        useKeychain: Bool = true
    ) {
        self.userDefaults = userDefaults
        self.kdfIterations = kdfIterations
        self.useKeychain = useKeychain

        if let defaultDirectoryURL {
            self.defaultDirectoryURL = defaultDirectoryURL.resolvingSymlinksInPath()
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.defaultDirectoryURL = appSupport
                .appendingPathComponent("inkies", isDirectory: true)
                .appendingPathComponent("Backups", isDirectory: true)
                .resolvingSymlinksInPath()
        }

        if userDefaults.object(forKey: Keys.enabled) == nil {
            self.isAutoBackupEnabled = true
        } else {
            self.isAutoBackupEnabled = userDefaults.bool(forKey: Keys.enabled)
        }

        let rawFreq = userDefaults.string(forKey: Keys.frequency)
        self.frequency = rawFreq.flatMap(BackupFrequency.init(rawValue:)) ?? .hourly

        let savedRetention = userDefaults.integer(forKey: Keys.retentionCount)
        self.retentionCount = Self.retentionOptions.contains(savedRetention) ? savedRetention : 20

        self.isEncryptionEnabled = userDefaults.bool(forKey: Keys.encryptEnabled)
        self.customFolderPath = userDefaults.string(forKey: Keys.customPath) ?? ""
        self.lastBackupDate = userDefaults.object(forKey: Keys.lastDate) as? Date
        self.hasSavedPassphrase = useKeychain ? LibraryKeychainStore.hasPassphrase(for: .backupPassphrase) : false
    }

    var effectiveDisplayPath: String {
        customFolderPath.isEmpty ? defaultDirectoryURL.path : customFolderPath
    }

    var isUsingCustomFolder: Bool {
        !customFolderPath.isEmpty
    }

    // MARK: - Configuration

    func setCustomFolder(_ url: URL) {
        if useKeychain {
            LibraryBookmarkStore.saveFolder(url, pathKey: Keys.customPath, bookmarkKey: Keys.customBookmark)
        } else {
            userDefaults.set(url.path, forKey: Keys.customPath)
        }
        customFolderPath = url.path
        lastErrorMessage = nil
    }

    func resetToDefaultFolder() {
        if useKeychain {
            LibraryBookmarkStore.clearFolder(pathKey: Keys.customPath, bookmarkKey: Keys.customBookmark)
        } else {
            userDefaults.removeObject(forKey: Keys.customPath)
        }
        customFolderPath = ""
        lastErrorMessage = nil
    }

    func savePassphrase(_ passphrase: String, storeInKeychain: Bool = true) throws {
        guard !passphrase.isEmpty else { throw LibraryError.emptyPassphrase }
        inMemoryPassphrase = passphrase
        if useKeychain && storeInKeychain {
            try LibraryKeychainStore.save(passphrase: passphrase, for: .backupPassphrase)
        }
        hasSavedPassphrase = true
        lastErrorMessage = nil
    }

    func clearSavedPassphrase() {
        inMemoryPassphrase = nil
        if useKeychain {
            LibraryKeychainStore.delete(for: .backupPassphrase)
        }
        hasSavedPassphrase = false
    }

    func resolvedPassphrase() -> String? {
        if let inMemoryPassphrase, !inMemoryPassphrase.isEmpty {
            return inMemoryPassphrase
        }
        if useKeychain {
            return LibraryKeychainStore.load(for: .backupPassphrase)
        }
        return nil
    }

    // MARK: - Scheduler

    func startScheduler(modelContainer: ModelContainer) {
        schedulerTask?.cancel()
        schedulerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard !Task.isCancelled, let self else { break }
                self.performScheduledBackupIfDue(context: modelContainer.mainContext)
            }
        }
    }

    func stopScheduler() {
        schedulerTask?.cancel()
        schedulerTask = nil
    }

    func performScheduledBackupIfDue(context: ModelContext) {
        guard isAutoBackupEnabled else { return }
        let interval: TimeInterval?
        switch frequency {
        case .onQuitOnly:
            interval = nil
        case .hourly:
            interval = 3600
        case .daily:
            interval = 86_400
        }
        guard let interval else { return }

        if let lastBackupDate, Date().timeIntervalSince(lastBackupDate) < interval {
            return
        }
        _ = try? performBackup(context: context, force: false, reason: .auto)
    }

    // MARK: - Backup Execution

    @discardableResult
    func performBackup(
        context: ModelContext,
        force: Bool,
        reason: BackupReason,
        passphrase: String? = nil
    ) throws -> BackupSnapshotInfo? {
        if !force && !isAutoBackupEnabled {
            return nil
        }

        let items = try context.fetch(FetchDescriptor<Item>())
        if items.isEmpty && !force {
            return nil
        }

        let snapshot = LibraryArchiveService.makeSnapshot(from: items)
        let previousDigest = userDefaults.string(forKey: Keys.lastDigest)

        isBackingUp = true
        defer { isBackingUp = false }

        return try withResolvedBackupDirectory { directoryURL in
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

            if !force, previousDigest == snapshot.libraryDigest, !existingBackupFiles(in: directoryURL).isEmpty {
                return nil
            }

            let shouldEncrypt = isEncryptionEnabled && reason != .safety
                ? true
                : (isEncryptionEnabled && (passphrase ?? resolvedPassphrase()) != nil)

            let filename = makeUniqueBackupFilename(
                in: directoryURL,
                date: snapshot.exportedAt,
                reason: reason,
                encrypted: shouldEncrypt
            )
            let fileURL = directoryURL.appendingPathComponent(filename, isDirectory: false)

            if shouldEncrypt {
                guard let key = passphrase ?? resolvedPassphrase(), !key.isEmpty else {
                    lastErrorMessage = LibraryError.passphraseRequired.localizedDescription
                    throw LibraryError.passphraseRequired
                }
                try LibraryArchiveService.exportEncryptedVault(
                    snapshot: snapshot,
                    passphrase: key,
                    to: fileURL,
                    iterations: kdfIterations
                )
            } else {
                try LibraryArchiveService.exportBackupArchive(snapshot: snapshot, to: fileURL)
            }

            userDefaults.set(snapshot.libraryDigest, forKey: Keys.lastDigest)
            userDefaults.set(snapshot.exportedAt, forKey: Keys.lastDate)
            lastBackupDate = snapshot.exportedAt
            lastErrorMessage = nil

            pruneOldBackups(in: directoryURL)

            let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int64) ?? 0
            return BackupSnapshotInfo(
                url: fileURL,
                createdAt: snapshot.exportedAt,
                fileSize: size,
                isEncrypted: shouldEncrypt,
                documentCount: snapshot.documents.count,
                reason: reason.rawValue
            )
        }
    }

    // MARK: - Listing & Restore

    func listBackups() -> [BackupSnapshotInfo] {
        (try? withResolvedBackupDirectory { directoryURL in
            let files = existingBackupFiles(in: directoryURL)
            return files.compactMap { url -> BackupSnapshotInfo? in
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                let modified = values?.contentModificationDate ?? Date.distantPast
                let size = Int64(values?.fileSize ?? 0)
                let isEncrypted: Bool
                if let handle = try? FileHandle(forReadingFrom: url),
                   let prefix = try? handle.read(upToCount: CryptoEnvelope.magic.count)
                {
                    try? handle.close()
                    isEncrypted = CryptoEnvelope.isEncryptedData(prefix)
                } else {
                    isEncrypted = url.pathExtension.lowercased() == "inkiesvault"
                }

                var docCount: Int?
                if !isEncrypted, let snapshot = try? LibraryArchiveService.loadSnapshot(from: url, passphrase: nil) {
                    docCount = snapshot.documents.count
                }

                return BackupSnapshotInfo(
                    url: url,
                    createdAt: modified,
                    fileSize: size,
                    isEncrypted: isEncrypted,
                    documentCount: docCount,
                    reason: parseReason(from: url.lastPathComponent)
                )
            }
            .sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt {
                    return lhs.createdAt > rhs.createdAt
                }
                return lhs.url.lastPathComponent > rhs.url.lastPathComponent
            }
        }) ?? []
    }

    func loadBackup(_ info: BackupSnapshotInfo, passphrase: String? = nil) throws -> LibrarySnapshot {
        try withResolvedBackupDirectory { _ in
            let resolvedKey = passphrase ?? (info.isEncrypted ? resolvedPassphrase() : nil)
            return try LibraryArchiveService.loadSnapshot(from: info.url, passphrase: resolvedKey)
        }
    }

    func deleteBackup(_ info: BackupSnapshotInfo) throws {
        try withResolvedBackupDirectory { _ in
            try FileManager.default.removeItem(at: info.url)
        }
    }

    @discardableResult
    func restoreSingleDocument(
        _ doc: LibraryDocumentDTO,
        into context: ModelContext,
        overwriteExisting: Bool = false
    ) throws -> Item {
        let existingItems = try context.fetch(FetchDescriptor<Item>())
        if let existing = existingItems.first(where: { $0.uuid == doc.uuid }) {
            if overwriteExisting {
                existing.title = doc.title
                existing.content = doc.content
                existing.refreshMetadata()
                try context.save()
                return existing
            } else {
                let copyTitle = "\(doc.title) (\(String(localized: "Restored")))"
                let copy = Item(
                    timestamp: Date(),
                    title: copyTitle,
                    content: doc.content,
                    uuid: UUID(),
                    createdAt: Date()
                )
                context.insert(copy)
                try context.save()
                return copy
            }
        }

        let restored = Item(
            timestamp: Date(),
            title: doc.title,
            content: doc.content,
            uuid: doc.uuid,
            createdAt: doc.createdAt
        )
        context.insert(restored)
        try context.save()
        return restored
    }

    func restoreFullLibrary(
        from snapshot: LibrarySnapshot,
        into context: ModelContext
    ) throws -> LibraryImportResult {
        try LibraryArchiveService.applyImport(
            snapshot: snapshot,
            strategy: .replaceAll,
            in: context,
            preReplaceBackup: {
                _ = try self.performBackup(context: context, force: true, reason: .safety)
            }
        )
    }

    func resolvedBackupDirectoryURL() -> URL {
        if useKeychain,
           let bookmark = LibraryBookmarkStore.resolveFolder(pathKey: Keys.customPath, bookmarkKey: Keys.customBookmark)
        {
            return bookmark.url
        }
        if !customFolderPath.isEmpty {
            return URL(fileURLWithPath: customFolderPath, isDirectory: true)
        }
        return defaultDirectoryURL
    }

    // MARK: - Helpers

    private func withResolvedBackupDirectory<T>(_ body: (URL) throws -> T) throws -> T {
        if useKeychain,
           let bookmark = LibraryBookmarkStore.resolveFolder(pathKey: Keys.customPath, bookmarkKey: Keys.customBookmark)
        {
            return try LibraryBookmarkStore.withAccessedFolder(bookmark, body)
        }
        let target = customFolderPath.isEmpty
            ? defaultDirectoryURL
            : URL(fileURLWithPath: customFolderPath, isDirectory: true)
        return try body(target)
    }

    private func existingBackupFiles(in directoryURL: URL) -> [URL] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return entries
            .filter { url in
                let ext = url.pathExtension.lowercased()
                return ext == "inkiesbackup" || ext == "inkiesvault"
            }
            .map { $0.resolvingSymlinksInPath() }
    }

    private func pruneOldBackups(in directoryURL: URL) {
        let files = existingBackupFiles(in: directoryURL)
            .sorted { lhs, rhs in
                let lDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let rDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if lDate != rDate {
                    return lDate > rDate
                }
                return lhs.lastPathComponent > rhs.lastPathComponent
            }
        guard files.count > retentionCount else { return }
        for stale in files.dropFirst(retentionCount) {
            try? FileManager.default.removeItem(at: stale)
        }
    }

    private func makeUniqueBackupFilename(
        in directoryURL: URL,
        date: Date,
        reason: BackupReason,
        encrypted: Bool
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let stamp = formatter.string(from: date)
        let ext = encrypted ? "inkiesvault" : "inkiesbackup"
        let base = "inkies-backup-\(stamp)-\(reason.rawValue)"
        var candidate = "\(base).\(ext)"
        var counter = 2
        while FileManager.default.fileExists(atPath: directoryURL.appendingPathComponent(candidate).path) {
            candidate = "\(base)-\(counter).\(ext)"
            counter += 1
        }
        return candidate
    }

    private func parseReason(from filename: String) -> String? {
        let stem = (filename as NSString).deletingPathExtension
        for reason in [BackupReason.auto, .quit, .manual, .safety] {
            if stem.hasSuffix("-\(reason.rawValue)") {
                return reason.rawValue
            }
        }
        return nil
    }
}
