import CryptoKit
import Darwin
import Foundation
import Observation
import SwiftData

nonisolated struct SyncFolderMeta: Codable, Sendable, Equatable {
    static let currentSyncVersion = 1

    let syncVersion: Int
    let encrypted: Bool
    let saltBase64: String?
    let keyCheckTokenBase64: String?
    let iterations: Int
    let updatedAt: Date
}

nonisolated struct SyncTombstoneDTO: Codable, Sendable, Equatable {
    let uuid: UUID
    let deletedAt: Date
    let deviceName: String?
}

nonisolated struct SyncStateStore: Codable, Sendable {
    var lastSyncedHashes: [String: String] = [:]
    var lastSyncedAt: Date?
    var recentConflicts: [SyncConflictInfo] = []
}

@Observable
@MainActor
final class FolderSyncEngine {
    private enum Keys {
        static let enabled = "folderSync.enabled"
        static let encrypted = "folderSync.encrypted"
        static let folderPath = "folderSync.folderPath"
        static let folderBookmark = "folderSync.folderBookmark"
    }

    private nonisolated static let metaFilename = "meta.json"
    private static let docsDirectoryName = "docs"
    private static let tombstonesDirectoryName = "tombstones"
    private static let plainExtension = "inkdoc"
    private static let encryptedExtension = "inkenc"
    private static let keyCheckPlaintext = Data("INKIES-SYNC-KEYCHECK-V1".utf8)
    private static let tombstoneRetentionDays: TimeInterval = 90 * 86_400

    private let userDefaults: UserDefaults
    private let stateFileURL: URL
    private let deviceName: String
    private let kdfIterations: Int
    private let useKeychain: Bool

    private var inMemoryPassphrase: String?
    private var syncState = SyncStateStore()
    private var isSyncInProgress = false
    private var pendingResync = false
    private var localPushTask: Task<Void, Never>?
    private var remoteDebounceTask: Task<Void, Never>?
    private var periodicSweepTask: Task<Void, Never>?
    private var directoryWatchers: [DispatchSourceFileSystemObject] = []
    private var watcherDescriptors: [Int32] = []
    private weak var observedContainer: ModelContainer?

    var isEnabled: Bool {
        didSet { userDefaults.set(isEnabled, forKey: Keys.enabled) }
    }

    var isEncrypted: Bool {
        didSet { userDefaults.set(isEncrypted, forKey: Keys.encrypted) }
    }

    var folderPath: String
    var status: SyncStatus = .disabled
    var recentConflicts: [SyncConflictInfo] = []
    var pendingDownloadCount: Int = 0
    var hasSavedPassphrase: Bool

    init(
        userDefaults: UserDefaults = .standard,
        stateFileURL: URL? = nil,
        deviceName: String? = nil,
        kdfIterations: Int = CryptoEnvelope.defaultIterations,
        useKeychain: Bool = true
    ) {
        self.userDefaults = userDefaults
        self.kdfIterations = kdfIterations
        self.useKeychain = useKeychain
        self.deviceName = deviceName ?? Host.current().localizedName ?? ProcessInfo.processInfo.hostName

        if let stateFileURL {
            self.stateFileURL = stateFileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.stateFileURL = appSupport
                .appendingPathComponent("inkies", isDirectory: true)
                .appendingPathComponent("sync-state.json", isDirectory: false)
        }

        self.isEnabled = userDefaults.bool(forKey: Keys.enabled)
        self.isEncrypted = userDefaults.bool(forKey: Keys.encrypted)
        self.folderPath = userDefaults.string(forKey: Keys.folderPath) ?? ""
        self.hasSavedPassphrase = useKeychain ? LibraryKeychainStore.hasPassphrase(for: .syncPassphrase) : false

        loadSyncState()
        self.recentConflicts = syncState.recentConflicts
        self.status = isEnabled && !folderPath.isEmpty ? .idle(lastSynced: syncState.lastSyncedAt) : .disabled
    }

    var lastSyncedAt: Date? {
        syncState.lastSyncedAt
    }

    // MARK: - Folder Inspection & Setup

    nonisolated static func inspectSyncFolder(at directoryURL: URL) throws -> SyncFolderMeta? {
        let metaURL = directoryURL.appendingPathComponent(metaFilename, isDirectory: false)
        guard FileManager.default.fileExists(atPath: metaURL.path) else {
            return nil
        }
        let data = try coordinatedRead(at: metaURL)
        return try LibraryArchiveService.makeDecoder().decode(SyncFolderMeta.self, from: data)
    }

    func configureFolder(
        _ directoryURL: URL,
        encrypted: Bool,
        passphrase: String?,
        context: ModelContext
    ) throws {
        let existingMeta = try Self.inspectSyncFolder(at: directoryURL)

        if let existingMeta {
            if existingMeta.encrypted {
                let effectivePassphrase = passphrase ?? resolvedPassphrase()
                guard let effectivePassphrase, !effectivePassphrase.isEmpty else {
                    throw LibraryError.passphraseRequired
                }
                _ = try verifyAndDeriveKey(meta: existingMeta, passphrase: effectivePassphrase)
                try savePassphrase(effectivePassphrase)
                isEncrypted = true
            } else {
                isEncrypted = false
                if encrypted {
                    guard let passphrase, !passphrase.isEmpty else {
                        throw LibraryError.passphraseRequired
                    }
                    try savePassphrase(passphrase)
                }
            }
        } else {
            if encrypted {
                guard let passphrase, !passphrase.isEmpty else {
                    throw LibraryError.passphraseRequired
                }
                try savePassphrase(passphrase)
                try initializeSyncFolder(at: directoryURL, encrypted: true, passphrase: passphrase)
            } else {
                try initializeSyncFolder(at: directoryURL, encrypted: false, passphrase: nil)
            }
            isEncrypted = encrypted
        }

        if useKeychain {
            LibraryBookmarkStore.saveFolder(directoryURL, pathKey: Keys.folderPath, bookmarkKey: Keys.folderBookmark)
        } else {
            userDefaults.set(directoryURL.path, forKey: Keys.folderPath)
        }
        folderPath = directoryURL.path
        isEnabled = true

        if let existingMeta, !existingMeta.encrypted, encrypted, let passphrase {
            try migrateFolderEncryption(at: directoryURL, toEncrypted: true, passphrase: passphrase)
            isEncrypted = true
        }

        try syncNow(context: context)
        if let container = observedContainer {
            startWatching(modelContainer: container)
        }
    }

    func setEnabled(_ enabled: Bool, context: ModelContext) throws {
        if !enabled {
            isEnabled = false
            status = .disabled
            stopWatching()
            return
        }
        guard !folderPath.isEmpty else {
            throw LibraryError.syncFolderUnavailable
        }
        isEnabled = true
        try syncNow(context: context)
        if let container = observedContainer {
            startWatching(modelContainer: container)
        }
    }

    func setEncryptionMode(encrypted: Bool, passphrase: String?, context: ModelContext) throws {
        guard !folderPath.isEmpty else {
            throw LibraryError.syncFolderUnavailable
        }
        try withResolvedSyncFolder { rootURL in
            if encrypted {
                let effectivePassphrase = passphrase ?? resolvedPassphrase()
                guard let effectivePassphrase, !effectivePassphrase.isEmpty else {
                    throw LibraryError.passphraseRequired
                }
                try savePassphrase(effectivePassphrase)
                try migrateFolderEncryption(at: rootURL, toEncrypted: true, passphrase: effectivePassphrase)
                isEncrypted = true
            } else {
                try migrateFolderEncryption(at: rootURL, toEncrypted: false, passphrase: resolvedPassphrase())
                isEncrypted = false
            }
        }
        if isEnabled {
            try syncNow(context: context)
        }
    }

    func savePassphrase(_ passphrase: String, storeInKeychain: Bool = true) throws {
        guard !passphrase.isEmpty else { throw LibraryError.emptyPassphrase }
        inMemoryPassphrase = passphrase
        if useKeychain && storeInKeychain {
            try LibraryKeychainStore.save(passphrase: passphrase, for: .syncPassphrase)
        }
        hasSavedPassphrase = true
    }

    func clearSavedPassphrase() {
        inMemoryPassphrase = nil
        if useKeychain {
            LibraryKeychainStore.delete(for: .syncPassphrase)
        }
        hasSavedPassphrase = false
    }

    func resolvedPassphrase() -> String? {
        if let inMemoryPassphrase, !inMemoryPassphrase.isEmpty {
            return inMemoryPassphrase
        }
        if useKeychain {
            return LibraryKeychainStore.load(for: .syncPassphrase)
        }
        return nil
    }

    func clearConflicts() {
        recentConflicts = []
        syncState.recentConflicts = []
        saveSyncState()
    }

    func resolvedSyncFolderURL() -> URL? {
        if useKeychain,
           let bookmark = LibraryBookmarkStore.resolveFolder(pathKey: Keys.folderPath, bookmarkKey: Keys.folderBookmark)
        {
            return bookmark.url
        }
        guard !folderPath.isEmpty else { return nil }
        return URL(fileURLWithPath: folderPath, isDirectory: true)
    }

    // MARK: - Watching & Scheduling

    func startWatching(modelContainer: ModelContainer) {
        observedContainer = modelContainer
        stopWatching()
        guard isEnabled, let rootURL = resolvedSyncFolderURL() else {
            status = .disabled
            return
        }

        let docsURL = rootURL.appendingPathComponent(Self.docsDirectoryName, isDirectory: true)
        let tombstonesURL = rootURL.appendingPathComponent(Self.tombstonesDirectoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: tombstonesURL, withIntermediateDirectories: true)

        for target in [rootURL, docsURL, tombstonesURL] {
            attachDirectoryWatcher(at: target, modelContainer: modelContainer)
        }

        periodicSweepTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self, self.isEnabled else { break }
                _ = try? self.syncNow(context: modelContainer.mainContext)
            }
        }
    }

    func stopWatching() {
        localPushTask?.cancel()
        localPushTask = nil
        remoteDebounceTask?.cancel()
        remoteDebounceTask = nil
        periodicSweepTask?.cancel()
        periodicSweepTask = nil

        for source in directoryWatchers {
            source.cancel()
        }
        directoryWatchers.removeAll()
        watcherDescriptors.removeAll()
    }

    func scheduleLocalChangeSync(modelContainer: ModelContainer? = nil) {
        guard isEnabled else { return }
        let container = modelContainer ?? observedContainer
        guard let container else { return }

        localPushTask?.cancel()
        localPushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, self.isEnabled else { return }
            _ = try? self.syncNow(context: container.mainContext)
        }
    }

    func triggerSyncIfEnabled(context: ModelContext) {
        guard isEnabled, !folderPath.isEmpty else { return }
        _ = try? syncNow(context: context)
    }

    // MARK: - Core Three-Way Per-Document Sync

    func syncNow(context: ModelContext) throws {
        guard isEnabled, !folderPath.isEmpty else {
            status = .disabled
            return
        }
        if isSyncInProgress {
            pendingResync = true
            return
        }

        isSyncInProgress = true
        status = .syncing
        defer {
            isSyncInProgress = false
            if pendingResync {
                pendingResync = false
                scheduleLocalChangeSync()
            }
        }

        do {
            try withResolvedSyncFolder { rootURL in
                let docsURL = rootURL.appendingPathComponent(Self.docsDirectoryName, isDirectory: true)
                let tombstonesURL = rootURL.appendingPathComponent(Self.tombstonesDirectoryName, isDirectory: true)
                try FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
                try FileManager.default.createDirectory(at: tombstonesURL, withIntermediateDirectories: true)

                let meta: SyncFolderMeta
                if let existing = try Self.inspectSyncFolder(at: rootURL) {
                    meta = existing
                } else {
                    try initializeSyncFolder(at: rootURL, encrypted: isEncrypted, passphrase: resolvedPassphrase())
                    guard let created = try Self.inspectSyncFolder(at: rootURL) else {
                        throw LibraryError.syncFolderUnavailable
                    }
                    meta = created
                }

                isEncrypted = meta.encrypted

                let derivedCrypto: (key: SymmetricKey, salt: Data, iterations: Int)?
                if meta.encrypted {
                    guard let passphrase = resolvedPassphrase(), !passphrase.isEmpty else {
                        throw LibraryError.passphraseRequired
                    }
                    derivedCrypto = try verifyAndDeriveKey(meta: meta, passphrase: passphrase)
                } else {
                    derivedCrypto = nil
                }

                let localItems = try context.fetch(FetchDescriptor<Item>())
                var didBackfill = false
                for item in localItems {
                    if item.ensureMetadataBackfilled() {
                        didBackfill = true
                    }
                }
                if didBackfill {
                    try context.save()
                }

                let localTombstones = try context.fetch(FetchDescriptor<DeletedDocumentTombstone>())
                var localByUUID: [UUID: Item] = [:]
                for item in localItems where localByUUID[item.uuid] == nil {
                    localByUUID[item.uuid] = item
                }
                var localTombstoneByUUID: [UUID: DeletedDocumentTombstone] = [:]
                for tomb in localTombstones {
                    if let existing = localTombstoneByUUID[tomb.uuid] {
                        if tomb.deletedAt > existing.deletedAt {
                            localTombstoneByUUID[tomb.uuid] = tomb
                        }
                    } else {
                        localTombstoneByUUID[tomb.uuid] = tomb
                    }
                }

                let remoteScan = try scanRemoteDirectory(
                    docsURL: docsURL,
                    tombstonesURL: tombstonesURL,
                    encrypted: meta.encrypted,
                    crypto: derivedCrypto
                )
                pendingDownloadCount = remoteScan.pendingDownloadUUIDs.count

                var allUUIDs = Set(localByUUID.keys)
                allUUIDs.formUnion(remoteScan.docs.keys)
                allUUIDs.formUnion(localTombstoneByUUID.keys)
                allUUIDs.formUnion(remoteScan.tombstones.keys)

                var didMutateLocalContext = false
                var newConflictItemsToPush: [Item] = []

                for uuid in allUUIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
                    if remoteScan.pendingDownloadUUIDs.contains(uuid) {
                        continue
                    }

                    let uuidKey = uuid.uuidString
                    let baselineHash = syncState.lastSyncedHashes[uuidKey]
                    let localItem = localByUUID[uuid]
                    let remoteDoc = remoteScan.docs[uuid]
                    let localTomb = localTombstoneByUUID[uuid]
                    let remoteTomb = remoteScan.tombstones[uuid]

                    // 1. Remote tombstone without a newer remote doc
                    if let remoteTomb, remoteDoc == nil || remoteDoc!.updatedAt <= remoteTomb.deletedAt {
                        if let localItem {
                            if let baselineHash, localItem.contentHash == baselineHash {
                                context.delete(localItem)
                                syncState.lastSyncedHashes.removeValue(forKey: uuidKey)
                                didMutateLocalContext = true
                            } else {
                                // Local edit wins over remote deletion
                                try removeRemoteTombstone(uuid: uuid, in: tombstonesURL)
                                try writeRemoteDocument(
                                    makeDTO(from: localItem),
                                    in: docsURL,
                                    encrypted: meta.encrypted,
                                    crypto: derivedCrypto
                                )
                                syncState.lastSyncedHashes[uuidKey] = localItem.contentHash
                            }
                        } else {
                            syncState.lastSyncedHashes.removeValue(forKey: uuidKey)
                        }
                        continue
                    }

                    // 2. Local tombstone without local item
                    if let localTomb, localItem == nil {
                        if let remoteDoc {
                            if let baselineHash, remoteDoc.contentHash == baselineHash {
                                try removeRemoteDocument(uuid: uuid, in: docsURL)
                                try writeRemoteTombstone(
                                    SyncTombstoneDTO(
                                        uuid: uuid,
                                        deletedAt: localTomb.deletedAt,
                                        deviceName: deviceName
                                    ),
                                    in: tombstonesURL
                                )
                                syncState.lastSyncedHashes.removeValue(forKey: uuidKey)
                            } else {
                                // Remote edit wins over local deletion
                                let pulled = makeItem(from: remoteDoc)
                                context.insert(pulled)
                                context.delete(localTomb)
                                syncState.lastSyncedHashes[uuidKey] = pulled.contentHash
                                didMutateLocalContext = true
                            }
                        } else {
                            if remoteTomb == nil {
                                try writeRemoteTombstone(
                                    SyncTombstoneDTO(
                                        uuid: uuid,
                                        deletedAt: localTomb.deletedAt,
                                        deviceName: deviceName
                                    ),
                                    in: tombstonesURL
                                )
                            }
                            syncState.lastSyncedHashes.removeValue(forKey: uuidKey)
                        }
                        continue
                    }

                    // 3. Both local and remote document exist
                    if let localItem, let remoteDoc {
                        let localHash = localItem.contentHash
                        let remoteHash = remoteDoc.contentHash

                        if localHash == remoteHash {
                            syncState.lastSyncedHashes[uuidKey] = localHash
                        } else if localHash == baselineHash {
                            // Only remote changed -> pull
                            localItem.title = remoteDoc.title
                            localItem.content = remoteDoc.content
                            localItem.timestamp = remoteDoc.updatedAt
                            localItem.contentHash = remoteHash
                            syncState.lastSyncedHashes[uuidKey] = remoteHash
                            didMutateLocalContext = true
                        } else if remoteHash == baselineHash {
                            // Only local changed -> push
                            try writeRemoteDocument(
                                makeDTO(from: localItem),
                                in: docsURL,
                                encrypted: meta.encrypted,
                                crypto: derivedCrypto
                            )
                            syncState.lastSyncedHashes[uuidKey] = localHash
                        } else {
                            // Both changed -> deterministic convergence by (updatedAt, contentHash)
                            let localWins = isLocalWinner(localItem: localItem, remoteDoc: remoteDoc)
                            let stamp = formatConflictTimestamp(Date())

                            if localWins {
                                let sourceDevice = remoteDoc.deviceName ?? String(localized: "Other Device")
                                let conflictTitle = "\(remoteDoc.title) (\(String(localized: "Conflict on \(sourceDevice) \(stamp)")))"
                                let conflictCopy = Item(
                                    timestamp: Date(),
                                    title: conflictTitle,
                                    content: remoteDoc.content,
                                    uuid: UUID(),
                                    createdAt: Date()
                                )
                                context.insert(conflictCopy)
                                newConflictItemsToPush.append(conflictCopy)

                                try writeRemoteDocument(
                                    makeDTO(from: localItem),
                                    in: docsURL,
                                    encrypted: meta.encrypted,
                                    crypto: derivedCrypto
                                )
                                syncState.lastSyncedHashes[uuidKey] = localHash
                                recordConflict(
                                    originalUUID: uuid,
                                    conflictCopyUUID: conflictCopy.uuid,
                                    originalTitle: localItem.title,
                                    conflictCopyTitle: conflictTitle,
                                    remoteDeviceName: remoteDoc.deviceName
                                )
                            } else {
                                let conflictTitle = "\(localItem.title) (\(String(localized: "Conflict on \(deviceName) \(stamp)")))"
                                let conflictCopy = Item(
                                    timestamp: Date(),
                                    title: conflictTitle,
                                    content: localItem.content,
                                    uuid: UUID(),
                                    createdAt: Date()
                                )
                                context.insert(conflictCopy)
                                newConflictItemsToPush.append(conflictCopy)

                                localItem.title = remoteDoc.title
                                localItem.content = remoteDoc.content
                                localItem.timestamp = remoteDoc.updatedAt
                                localItem.contentHash = remoteHash
                                syncState.lastSyncedHashes[uuidKey] = remoteHash
                                recordConflict(
                                    originalUUID: uuid,
                                    conflictCopyUUID: conflictCopy.uuid,
                                    originalTitle: remoteDoc.title,
                                    conflictCopyTitle: conflictTitle,
                                    remoteDeviceName: remoteDoc.deviceName
                                )
                            }
                            didMutateLocalContext = true
                        }
                        continue
                    }

                    // 4. Only local exists -> push
                    if let localItem {
                        try writeRemoteDocument(
                            makeDTO(from: localItem),
                            in: docsURL,
                            encrypted: meta.encrypted,
                            crypto: derivedCrypto
                        )
                        syncState.lastSyncedHashes[uuidKey] = localItem.contentHash
                        continue
                    }

                    // 5. Only remote exists -> pull
                    if let remoteDoc {
                        let pulled = makeItem(from: remoteDoc)
                        context.insert(pulled)
                        syncState.lastSyncedHashes[uuidKey] = pulled.contentHash
                        didMutateLocalContext = true
                    }
                }

                // Immediately push newly generated conflict copies so peers converge in one cycle
                for conflictItem in newConflictItemsToPush {
                    try writeRemoteDocument(
                        makeDTO(from: conflictItem),
                        in: docsURL,
                        encrypted: meta.encrypted,
                        crypto: derivedCrypto
                    )
                    syncState.lastSyncedHashes[conflictItem.uuid.uuidString] = conflictItem.contentHash
                }

                // Prune expired tombstones (> 90 days)
                let cutoff = Date().addingTimeInterval(-Self.tombstoneRetentionDays)
                for tomb in localTombstones where tomb.deletedAt < cutoff {
                    context.delete(tomb)
                    didMutateLocalContext = true
                }
                for (uuid, tomb) in remoteScan.tombstones where tomb.deletedAt < cutoff {
                    try? removeRemoteTombstone(uuid: uuid, in: tombstonesURL)
                }

                if didMutateLocalContext {
                    try context.save()
                }

                let now = Date()
                syncState.lastSyncedAt = now
                syncState.recentConflicts = recentConflicts
                saveSyncState()
                status = .idle(lastSynced: now)
            }
        } catch {
            status = .error(error.localizedDescription)
            throw error
        }
    }

    // MARK: - Folder Initialization & Encryption Migration

    private func initializeSyncFolder(at rootURL: URL, encrypted: Bool, passphrase: String?) throws {
        let docsURL = rootURL.appendingPathComponent(Self.docsDirectoryName, isDirectory: true)
        let tombstonesURL = rootURL.appendingPathComponent(Self.tombstonesDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tombstonesURL, withIntermediateDirectories: true)

        let meta: SyncFolderMeta
        if encrypted {
            guard let passphrase, !passphrase.isEmpty else { throw LibraryError.passphraseRequired }
            let salt = try CryptoEnvelope.randomSalt()
            let key = try CryptoEnvelope.deriveKey(passphrase: passphrase, salt: salt, iterations: kdfIterations)
            let token = try CryptoEnvelope.seal(
                plaintext: Self.keyCheckPlaintext,
                key: key,
                salt: salt,
                payloadKind: .keyCheck,
                iterations: kdfIterations
            )
            meta = SyncFolderMeta(
                syncVersion: SyncFolderMeta.currentSyncVersion,
                encrypted: true,
                saltBase64: salt.base64EncodedString(),
                keyCheckTokenBase64: token.base64EncodedString(),
                iterations: kdfIterations,
                updatedAt: Date()
            )
        } else {
            meta = SyncFolderMeta(
                syncVersion: SyncFolderMeta.currentSyncVersion,
                encrypted: false,
                saltBase64: nil,
                keyCheckTokenBase64: nil,
                iterations: kdfIterations,
                updatedAt: Date()
            )
        }

        let metaData = try LibraryArchiveService.makeEncoder().encode(meta)
        let metaURL = rootURL.appendingPathComponent(Self.metaFilename, isDirectory: false)
        try Self.coordinatedWrite(metaData, to: metaURL)
    }

    private func migrateFolderEncryption(
        at rootURL: URL,
        toEncrypted: Bool,
        passphrase: String?
    ) throws {
        let docsURL = rootURL.appendingPathComponent(Self.docsDirectoryName, isDirectory: true)
        let tombstonesURL = rootURL.appendingPathComponent(Self.tombstonesDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tombstonesURL, withIntermediateDirectories: true)

        let oldMeta = try Self.inspectSyncFolder(at: rootURL)
        let oldCrypto: (key: SymmetricKey, salt: Data, iterations: Int)?
        if let oldMeta, oldMeta.encrypted {
            guard let currentPass = resolvedPassphrase() ?? passphrase, !currentPass.isEmpty else {
                throw LibraryError.passphraseRequired
            }
            oldCrypto = try verifyAndDeriveKey(meta: oldMeta, passphrase: currentPass)
        } else {
            oldCrypto = nil
        }

        let existingScan = try scanRemoteDirectory(
            docsURL: docsURL,
            tombstonesURL: tombstonesURL,
            encrypted: oldMeta?.encrypted ?? false,
            crypto: oldCrypto
        )

        let newMeta: SyncFolderMeta
        let newCrypto: (key: SymmetricKey, salt: Data, iterations: Int)?
        if toEncrypted {
            guard let passphrase, !passphrase.isEmpty else { throw LibraryError.passphraseRequired }
            let salt = try CryptoEnvelope.randomSalt()
            let key = try CryptoEnvelope.deriveKey(passphrase: passphrase, salt: salt, iterations: kdfIterations)
            let token = try CryptoEnvelope.seal(
                plaintext: Self.keyCheckPlaintext,
                key: key,
                salt: salt,
                payloadKind: .keyCheck,
                iterations: kdfIterations
            )
            newMeta = SyncFolderMeta(
                syncVersion: SyncFolderMeta.currentSyncVersion,
                encrypted: true,
                saltBase64: salt.base64EncodedString(),
                keyCheckTokenBase64: token.base64EncodedString(),
                iterations: kdfIterations,
                updatedAt: Date()
            )
            newCrypto = (key, salt, kdfIterations)
        } else {
            newMeta = SyncFolderMeta(
                syncVersion: SyncFolderMeta.currentSyncVersion,
                encrypted: false,
                saltBase64: nil,
                keyCheckTokenBase64: nil,
                iterations: kdfIterations,
                updatedAt: Date()
            )
            newCrypto = nil
        }

        for (_, doc) in existingScan.docs {
            try writeRemoteDocument(doc, in: docsURL, encrypted: toEncrypted, crypto: newCrypto)
        }

        let metaData = try LibraryArchiveService.makeEncoder().encode(newMeta)
        let metaURL = rootURL.appendingPathComponent(Self.metaFilename, isDirectory: false)
        try Self.coordinatedWrite(metaData, to: metaURL)

        let obsoleteExtension = toEncrypted ? Self.plainExtension : Self.encryptedExtension
        if let entries = try? FileManager.default.contentsOfDirectory(at: docsURL, includingPropertiesForKeys: nil) {
            for file in entries where file.pathExtension.lowercased() == obsoleteExtension {
                try? Self.coordinatedRemove(at: file)
            }
        }
    }

    // MARK: - Remote File I/O & Ubiquity Handling

    private struct RemoteScanResult {
        var docs: [UUID: LibraryDocumentDTO] = [:]
        var tombstones: [UUID: SyncTombstoneDTO] = [:]
        var pendingDownloadUUIDs: Set<UUID> = []
    }

    private func scanRemoteDirectory(
        docsURL: URL,
        tombstonesURL: URL,
        encrypted: Bool,
        crypto: (key: SymmetricKey, salt: Data, iterations: Int)?
    ) throws -> RemoteScanResult {
        var result = RemoteScanResult()
        let fileManager = FileManager.default
        let expectedExt = encrypted ? Self.encryptedExtension : Self.plainExtension
        let decoder = LibraryArchiveService.makeDecoder()

        let docEntries = (try? fileManager.contentsOfDirectory(
            at: docsURL,
            includingPropertiesForKeys: [.ubiquitousItemDownloadingStatusKey],
            options: []
        )) ?? []

        for url in docEntries {
            let filename = url.lastPathComponent
            if filename.hasPrefix(".tmp-") || filename == ".DS_Store" { continue }

            // Handle iCloud Drive placeholder files (.UUID.inkdoc.icloud)
            if filename.hasSuffix(".icloud") {
                if let uuid = extractUUIDFromPlaceholder(filename) {
                    result.pendingDownloadUUIDs.insert(uuid)
                    try? fileManager.startDownloadingUbiquitousItem(at: url)
                }
                continue
            }

            guard url.pathExtension.lowercased() == expectedExt,
                  let uuid = UUID(uuidString: url.deletingPathExtension().lastPathComponent)
            else { continue }

            if isUbiquitousItemPendingDownload(url) {
                result.pendingDownloadUUIDs.insert(uuid)
                try? fileManager.startDownloadingUbiquitousItem(at: url)
                continue
            }

            let rawData = try Self.coordinatedRead(at: url)
            let jsonData: Data
            if encrypted {
                guard let crypto else { throw LibraryError.passphraseRequired }
                let opened = try CryptoEnvelope.open(data: rawData, key: crypto.key)
                guard opened.header.payloadKind == .document else { throw LibraryError.invalidFormat }
                jsonData = opened.plaintext
            } else {
                jsonData = rawData
            }

            let dto = try decoder.decode(LibraryDocumentDTO.self, from: jsonData)
            let verifiedHash = Item.computeContentHash(title: dto.title, content: dto.content)
            result.docs[dto.uuid] = LibraryDocumentDTO(
                uuid: dto.uuid,
                title: dto.title,
                content: dto.content,
                createdAt: dto.createdAt,
                updatedAt: dto.updatedAt,
                contentHash: verifiedHash,
                deviceName: dto.deviceName
            )
        }

        let tombEntries = (try? fileManager.contentsOfDirectory(
            at: tombstonesURL,
            includingPropertiesForKeys: [.ubiquitousItemDownloadingStatusKey],
            options: []
        )) ?? []

        for url in tombEntries {
            let filename = url.lastPathComponent
            if filename.hasPrefix(".tmp-") || filename == ".DS_Store" { continue }
            if filename.hasSuffix(".icloud") {
                if let uuid = extractUUIDFromPlaceholder(filename) {
                    result.pendingDownloadUUIDs.insert(uuid)
                    try? fileManager.startDownloadingUbiquitousItem(at: url)
                }
                continue
            }
            guard url.pathExtension.lowercased() == "json" else { continue }
            if isUbiquitousItemPendingDownload(url) {
                if let uuid = UUID(uuidString: url.deletingPathExtension().lastPathComponent) {
                    result.pendingDownloadUUIDs.insert(uuid)
                }
                try? fileManager.startDownloadingUbiquitousItem(at: url)
                continue
            }
            if let data = try? Self.coordinatedRead(at: url),
               let tomb = try? decoder.decode(SyncTombstoneDTO.self, from: data)
            {
                result.tombstones[tomb.uuid] = tomb
            }
        }

        return result
    }

    private func writeRemoteDocument(
        _ dto: LibraryDocumentDTO,
        in docsURL: URL,
        encrypted: Bool,
        crypto: (key: SymmetricKey, salt: Data, iterations: Int)?
    ) throws {
        let jsonData = try LibraryArchiveService.makeEncoder().encode(dto)
        let ext = encrypted ? Self.encryptedExtension : Self.plainExtension
        let fileURL = docsURL.appendingPathComponent("\(dto.uuid.uuidString).\(ext)", isDirectory: false)

        let payload: Data
        if encrypted {
            guard let crypto else { throw LibraryError.passphraseRequired }
            payload = try CryptoEnvelope.seal(
                plaintext: jsonData,
                key: crypto.key,
                salt: crypto.salt,
                payloadKind: .document,
                iterations: crypto.iterations
            )
        } else {
            payload = jsonData
        }
        try Self.coordinatedWrite(payload, to: fileURL)
    }

    private func removeRemoteDocument(uuid: UUID, in docsURL: URL) throws {
        for ext in [Self.plainExtension, Self.encryptedExtension] {
            let url = docsURL.appendingPathComponent("\(uuid.uuidString).\(ext)", isDirectory: false)
            if FileManager.default.fileExists(atPath: url.path) {
                try Self.coordinatedRemove(at: url)
            }
        }
    }

    private func writeRemoteTombstone(_ tombstone: SyncTombstoneDTO, in tombstonesURL: URL) throws {
        let data = try LibraryArchiveService.makeEncoder().encode(tombstone)
        let url = tombstonesURL.appendingPathComponent("\(tombstone.uuid.uuidString).json", isDirectory: false)
        try Self.coordinatedWrite(data, to: url)
    }

    private func removeRemoteTombstone(uuid: UUID, in tombstonesURL: URL) throws {
        let url = tombstonesURL.appendingPathComponent("\(uuid.uuidString).json", isDirectory: false)
        if FileManager.default.fileExists(atPath: url.path) {
            try Self.coordinatedRemove(at: url)
        }
    }

    // MARK: - Helpers

    private func verifyAndDeriveKey(
        meta: SyncFolderMeta,
        passphrase: String
    ) throws -> (key: SymmetricKey, salt: Data, iterations: Int) {
        guard let saltBase64 = meta.saltBase64,
              let salt = Data(base64Encoded: saltBase64),
              !salt.isEmpty
        else {
            throw LibraryError.invalidFormat
        }
        let key = try CryptoEnvelope.deriveKey(passphrase: passphrase, salt: salt, iterations: meta.iterations)
        if let tokenBase64 = meta.keyCheckTokenBase64,
           let tokenData = Data(base64Encoded: tokenBase64)
        {
            let opened = try CryptoEnvelope.open(data: tokenData, key: key)
            guard opened.header.payloadKind == .keyCheck, opened.plaintext == Self.keyCheckPlaintext else {
                throw LibraryError.wrongPassphraseOrCorrupted
            }
        }
        return (key, salt, meta.iterations)
    }

    private func makeDTO(from item: Item) -> LibraryDocumentDTO {
        LibraryDocumentDTO(
            uuid: item.uuid,
            title: item.title,
            content: item.content,
            createdAt: item.createdAt,
            updatedAt: item.timestamp,
            contentHash: item.contentHash,
            deviceName: deviceName
        )
    }

    private func makeItem(from dto: LibraryDocumentDTO) -> Item {
        Item(
            timestamp: dto.updatedAt,
            title: dto.title,
            content: dto.content,
            uuid: dto.uuid,
            createdAt: dto.createdAt
        )
    }

    private func isLocalWinner(localItem: Item, remoteDoc: LibraryDocumentDTO) -> Bool {
        if localItem.timestamp != remoteDoc.updatedAt {
            return localItem.timestamp > remoteDoc.updatedAt
        }
        return localItem.contentHash >= remoteDoc.contentHash
    }

    private func recordConflict(
        originalUUID: UUID,
        conflictCopyUUID: UUID,
        originalTitle: String,
        conflictCopyTitle: String,
        remoteDeviceName: String?
    ) {
        let info = SyncConflictInfo(
            id: UUID(),
            originalUUID: originalUUID,
            conflictCopyUUID: conflictCopyUUID,
            originalTitle: originalTitle,
            conflictCopyTitle: conflictCopyTitle,
            detectedAt: Date(),
            remoteDeviceName: remoteDeviceName
        )
        recentConflicts.insert(info, at: 0)
        if recentConflicts.count > 30 {
            recentConflicts = Array(recentConflicts.prefix(30))
        }
    }

    private func formatConflictTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    private func isUbiquitousItemPendingDownload(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]),
              let status = values.ubiquitousItemDownloadingStatus
        else {
            return false
        }
        return status == .notDownloaded
    }

    private func extractUUIDFromPlaceholder(_ filename: String) -> UUID? {
        var trimmed = filename
        if trimmed.hasPrefix(".") { trimmed.removeFirst() }
        if trimmed.hasSuffix(".icloud") { trimmed.removeLast(".icloud".count) }
        let stem = (trimmed as NSString).deletingPathExtension
        return UUID(uuidString: stem)
    }

    private func attachDirectoryWatcher(at url: URL, modelContainer: ModelContainer) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        watcherDescriptors.append(fd)

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .extend],
            queue: DispatchQueue.main
        )
        source.setEventHandler { [weak self] in
            guard let self, self.isEnabled, !self.isSyncInProgress else { return }
            self.remoteDebounceTask?.cancel()
            self.remoteDebounceTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1200))
                guard !Task.isCancelled, let self, self.isEnabled else { return }
                _ = try? self.syncNow(context: modelContainer.mainContext)
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        directoryWatchers.append(source)
    }

    private func withResolvedSyncFolder<T>(_ body: (URL) throws -> T) throws -> T {
        if useKeychain,
           let bookmark = LibraryBookmarkStore.resolveFolder(pathKey: Keys.folderPath, bookmarkKey: Keys.folderBookmark)
        {
            return try LibraryBookmarkStore.withAccessedFolder(bookmark, body)
        }
        guard !folderPath.isEmpty else {
            throw LibraryError.syncFolderUnavailable
        }
        return try body(URL(fileURLWithPath: folderPath, isDirectory: true))
    }

    private func loadSyncState() {
        guard let data = try? Data(contentsOf: stateFileURL),
              let decoded = try? LibraryArchiveService.makeDecoder().decode(SyncStateStore.self, from: data)
        else {
            syncState = SyncStateStore()
            return
        }
        syncState = decoded
    }

    private func saveSyncState() {
        let parent = stateFileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        if let data = try? LibraryArchiveService.makeEncoder().encode(syncState) {
            try? data.write(to: stateFileURL, options: .atomic)
        }
    }

    // MARK: - NSFileCoordinator Atomic Primitives

    private nonisolated static func coordinatedRead(at url: URL) throws -> Data {
        var coordinatorError: NSError?
        var readResult: Result<Data, Error>?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinatorError) { coordinatedURL in
            readResult = Result { try Data(contentsOf: coordinatedURL) }
        }
        if let coordinatorError {
            throw LibraryError.ioFailure(coordinatorError.localizedDescription)
        }
        guard let readResult else {
            throw LibraryError.ioFailure(url.path)
        }
        switch readResult {
        case .success(let data):
            return data
        case .failure(let error):
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }

    private nonisolated static func coordinatedWrite(_ data: Data, to destinationURL: URL) throws {
        var coordinatorError: NSError?
        var writeError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: destinationURL, options: [.forReplacing], error: &coordinatorError) { coordinatedURL in
            let dir = coordinatedURL.deletingLastPathComponent()
            let tempURL = dir.appendingPathComponent(".tmp-\(UUID().uuidString)", isDirectory: false)
            do {
                try data.write(to: tempURL, options: .atomic)
                if FileManager.default.fileExists(atPath: coordinatedURL.path) {
                    _ = try FileManager.default.replaceItemAt(coordinatedURL, withItemAt: tempURL)
                } else {
                    try FileManager.default.moveItem(at: tempURL, to: coordinatedURL)
                }
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                writeError = error
            }
        }
        if let coordinatorError {
            throw LibraryError.ioFailure(coordinatorError.localizedDescription)
        }
        if let writeError {
            throw LibraryError.ioFailure(writeError.localizedDescription)
        }
    }

    private nonisolated static func coordinatedRemove(at url: URL) throws {
        var coordinatorError: NSError?
        var removeError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: [.forDeleting], error: &coordinatorError) { coordinatedURL in
            do {
                if FileManager.default.fileExists(atPath: coordinatedURL.path) {
                    try FileManager.default.removeItem(at: coordinatedURL)
                }
            } catch {
                removeError = error
            }
        }
        if let coordinatorError {
            throw LibraryError.ioFailure(coordinatorError.localizedDescription)
        }
        if let removeError {
            throw LibraryError.ioFailure(removeError.localizedDescription)
        }
    }
}
