import AppKit
import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import inkies

@Suite("Library Export, Crypto, Backup & Folder Sync Integration Tests")
@MainActor
struct LibraryIntegrationTests {
    private static let testIterations = 10_000

    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkies-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([Item.self, DeletedDocumentTombstone.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeIsolatedDefaults() -> UserDefaults {
        let suiteName = "inkies.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    // MARK: - 1. CryptoEnvelope Tests

    @Test("CryptoEnvelope round-trip, wrong passphrase rejection, and tamper detection")
    func cryptoEnvelopeSecurity() throws {
        let plaintext = Data("Hello Inkies 你好世界 🖋️".utf8)
        let sealed = try CryptoEnvelope.seal(
            plaintext: plaintext,
            passphrase: "correct-horse-battery-staple",
            payloadKind: .library,
            iterations: Self.testIterations
        )

        #expect(CryptoEnvelope.isEncryptedData(sealed))
        let header = try CryptoEnvelope.inspectHeader(from: sealed)
        #expect(header.version == 1)
        #expect(header.payloadKind == .library)
        #expect(header.iterations == Self.testIterations)

        let opened = try CryptoEnvelope.open(data: sealed, passphrase: "correct-horse-battery-staple")
        #expect(opened.plaintext == plaintext)

        #expect(throws: LibraryError.self) {
            _ = try CryptoEnvelope.open(data: sealed, passphrase: "wrong-passphrase")
        }

        // Flip 1 bit in ciphertext
        var tamperedCiphertext = sealed
        tamperedCiphertext[tamperedCiphertext.count - 1] ^= 0x01
        #expect(throws: LibraryError.self) {
            _ = try CryptoEnvelope.open(data: tamperedCiphertext, passphrase: "correct-horse-battery-staple")
        }

        // Flip 1 byte in header JSON (AAD binding check)
        var tamperedHeader = sealed
        if let kindRange = tamperedHeader.range(of: Data("library".utf8)) {
            tamperedHeader.replaceSubrange(kindRange, with: Data("Library".utf8))
            #expect(throws: LibraryError.self) {
                _ = try CryptoEnvelope.open(data: tamperedHeader, passphrase: "correct-horse-battery-staple")
            }
        }
    }

    // MARK: - 2. Plain Folder, Backup Archive, Encrypted Vault & Merge Semantics

    @Test("Plain folder export/import handles duplicate titles, Chinese titles, and raw folders")
    func plainFolderExportAndImport() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let doc1 = Item(title: "第一章/开端", content: "INCLUDE 角色\n你好，世界。")
        let doc2 = Item(title: "第一章/开端", content: "另一个重名剧本")
        let doc3 = Item(title: "角色", content: "=== hero ===\n勇敢的旅人")
        context.insert(doc1)
        context.insert(doc2)
        context.insert(doc3)
        try context.save()

        let snapshot = LibraryArchiveService.makeSnapshot(from: [doc1, doc2, doc3])
        let exportDir = tempDir.appendingPathComponent("ExportedPlain", isDirectory: true)
        try LibraryArchiveService.exportPlainFolder(snapshot: snapshot, to: exportDir)

        let inspection = try LibraryArchiveService.inspectImportSource(at: exportDir)
        #expect(!inspection.requiresPassphrase)
        #expect(inspection.kind == .plainFolder(fileCount: 3))

        let reloaded = try LibraryArchiveService.loadSnapshot(from: exportDir, passphrase: nil)
        #expect(reloaded.documents.count == 3)
        #expect(Set(reloaded.documents.map(\.uuid)) == Set([doc1.uuid, doc2.uuid, doc3.uuid]))

        // Raw folder without manifest.json
        try FileManager.default.removeItem(at: exportDir.appendingPathComponent(LibraryArchiveService.manifestFilename))
        let rawLoaded = try LibraryArchiveService.loadSnapshot(from: exportDir, passphrase: nil)
        #expect(rawLoaded.documents.count == 3)
    }

    @Test("Smart merge preserves local edits, creates conflict copies, and warns on INCLUDE references")
    func smartMergeAndIncludeWarnings() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sharedUUID = UUID()
        let unchangedUUID = UUID()

        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let mainStory = Item(title: "Main", content: "INCLUDE SharedScene\n-> start", uuid: unchangedUUID)
        let sharedLocal = Item(title: "SharedScene", content: "Local version", uuid: sharedUUID)
        context.insert(mainStory)
        context.insert(sharedLocal)
        try context.save()

        let incomingDocs = [
            LibraryDocumentDTO(
                uuid: unchangedUUID,
                title: mainStory.title,
                content: mainStory.content,
                createdAt: mainStory.createdAt,
                updatedAt: mainStory.timestamp,
                contentHash: mainStory.contentHash,
                deviceName: nil
            ),
            LibraryDocumentDTO(
                uuid: sharedUUID,
                title: "SharedScene",
                content: "Incoming modified version",
                createdAt: Date(),
                updatedAt: Date(),
                contentHash: Item.computeContentHash(title: "SharedScene", content: "Incoming modified version"),
                deviceName: nil
            ),
            LibraryDocumentDTO(
                uuid: UUID(),
                title: "BrandNew",
                content: "Brand new story",
                createdAt: Date(),
                updatedAt: Date(),
                contentHash: Item.computeContentHash(title: "BrandNew", content: "Brand new story"),
                deviceName: nil
            ),
        ]
        let incomingSnapshot = LibrarySnapshot(
            schemaVersion: 1,
            appVersion: "2.0.3",
            exportedAt: Date(),
            libraryDigest: LibrarySnapshot.computeLibraryDigest(documents: incomingDocs),
            documents: incomingDocs
        )

        let vaultURL = tempDir.appendingPathComponent("library.inkiesvault")
        try LibraryArchiveService.exportEncryptedVault(
            snapshot: incomingSnapshot,
            passphrase: "vault-secret",
            to: vaultURL,
            iterations: Self.testIterations
        )

        let loadedVault = try LibraryArchiveService.loadSnapshot(from: vaultURL, passphrase: "vault-secret")
        let result = try LibraryArchiveService.applyImport(
            snapshot: loadedVault,
            strategy: .smartMerge,
            in: context
        )

        #expect(result.addedCount == 1)
        #expect(result.skippedUnchangedCount == 1)
        #expect(result.conflictCopyCount == 1)
        #expect(!result.includeWarnings.isEmpty)

        let allItems = try context.fetch(FetchDescriptor<Item>())
        #expect(allItems.count == 4)
        #expect(allItems.first(where: { $0.uuid == sharedUUID })?.content == "Local version")
    }

    // MARK: - 3. Rolling Backups & Restore

    @Test("LibraryBackupManager deduplicates snapshots, enforces retention, and restores encrypted backups")
    func rollingBackupsAndRestore() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let story = Item(title: "Chapter 1", content: "Initial draft")
        context.insert(story)
        try context.save()

        let manager = LibraryBackupManager(
            userDefaults: makeIsolatedDefaults(),
            defaultDirectoryURL: tempDir.appendingPathComponent("Backups", isDirectory: true),
            kdfIterations: Self.testIterations,
            useKeychain: false
        )
        manager.retentionCount = 2

        // First auto backup creates file
        let first = try manager.performBackup(context: context, force: false, reason: .auto)
        #expect(first != nil)

        // Second auto backup without edits deduplicates (skips)
        let skipped = try manager.performBackup(context: context, force: false, reason: .auto)
        #expect(skipped == nil)

        // Enable encryption & make two more changes -> retention trims to 2
        try manager.savePassphrase("backup-secret", storeInKeychain: false)
        manager.isEncryptionEnabled = true

        story.content = "Draft 2"
        story.refreshMetadata(now: Date().addingTimeInterval(2))
        try context.save()
        let second = try manager.performBackup(context: context, force: false, reason: .auto)
        #expect(second?.isEncrypted == true)

        story.content = "Draft 3"
        story.refreshMetadata(now: Date().addingTimeInterval(4))
        try context.save()
        let third = try manager.performBackup(context: context, force: false, reason: .auto)
        #expect(third != nil)

        let listed = manager.listBackups()
        #expect(listed.count == 2)

        // Restore full library from Draft 2 snapshot -> safety backup created + Draft 2 restored
        guard let draft2Info = listed.first(where: { $0.url == second?.url }) else {
            Issue.record("Expected Draft 2 backup to remain in retention window")
            return
        }
        let draft2Snapshot = try manager.loadBackup(draft2Info, passphrase: "backup-secret")
        let restoreResult = try manager.restoreFullLibrary(from: draft2Snapshot, into: context)
        #expect(restoreResult.addedCount == 1)

        let currentItems = try context.fetch(FetchDescriptor<Item>())
        #expect(currentItems.count == 1)
        #expect(currentItems.first?.content == "Draft 2")
    }

    // MARK: - 4. Two-Device Folder Sync E2E

    @Test("FolderSyncEngine converges independent edits, concurrent conflicts, tombstones, and encryption")
    func twoDeviceFolderSyncE2E() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let syncDir = tempDir.appendingPathComponent("SharedSyncFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: syncDir, withIntermediateDirectories: true)

        let containerA = try makeInMemoryContainer()
        let containerB = try makeInMemoryContainer()

        let engineA = FolderSyncEngine(
            userDefaults: makeIsolatedDefaults(),
            stateFileURL: tempDir.appendingPathComponent("state-A.json"),
            deviceName: "MacBook-A",
            kdfIterations: Self.testIterations,
            useKeychain: false
        )
        let engineB = FolderSyncEngine(
            userDefaults: makeIsolatedDefaults(),
            stateFileURL: tempDir.appendingPathComponent("state-B.json"),
            deviceName: "MacStudio-B",
            kdfIterations: Self.testIterations,
            useKeychain: false
        )

        // Device A starts with encrypted sync and 2 stories
        let sharedUUID = UUID()
        let deleteUUID = UUID()
        let itemA1 = Item(timestamp: Date(timeIntervalSince1970: 1000), title: "Shared", content: "v1", uuid: sharedUUID)
        let itemA2 = Item(timestamp: Date(timeIntervalSince1970: 1000), title: "ToDelete", content: "bye", uuid: deleteUUID)
        containerA.mainContext.insert(itemA1)
        containerA.mainContext.insert(itemA2)
        try containerA.mainContext.save()

        try engineA.configureFolder(syncDir, encrypted: true, passphrase: "sync-pass-123", context: containerA.mainContext)

        // Verify zero plaintext leaks on disk in docs/
        let docsDir = syncDir.appendingPathComponent("docs", isDirectory: true)
        let diskFiles = try FileManager.default.contentsOfDirectory(at: docsDir, includingPropertiesForKeys: nil)
        #expect(diskFiles.count == 2)
        for file in diskFiles {
            #expect(file.pathExtension == "inkenc")
            let raw = try Data(contentsOf: file)
            #expect(CryptoEnvelope.isEncryptedData(raw))
            #expect(raw.range(of: Data("Shared".utf8)) == nil)
        }

        // Device B with wrong passphrase must fail before pulling
        #expect(throws: LibraryError.self) {
            try engineB.configureFolder(syncDir, encrypted: true, passphrase: "wrong-password", context: containerB.mainContext)
        }

        // Device B connects with correct passphrase and pulls both stories
        try engineB.configureFolder(syncDir, encrypted: true, passphrase: "sync-pass-123", context: containerB.mainContext)
        let bInitial = try containerB.mainContext.fetch(FetchDescriptor<Item>())
        #expect(bInitial.count == 2)

        // Concurrent offline edits on same UUID + deletion of deleteUUID on A
        itemA1.content = "Edit from A"
        itemA1.refreshMetadata(now: Date(timeIntervalSince1970: 2000))
        containerA.mainContext.insert(DeletedDocumentTombstone(uuid: deleteUUID, deletedAt: Date(timeIntervalSince1970: 2000), lastKnownTitle: "ToDelete"))
        containerA.mainContext.delete(itemA2)
        try containerA.mainContext.save()

        let itemB1 = bInitial.first(where: { $0.uuid == sharedUUID })!
        itemB1.content = "Newer edit from B"
        itemB1.refreshMetadata(now: Date(timeIntervalSince1970: 3000))
        try containerB.mainContext.save()

        // Sync A -> B -> A so both converge completely
        try engineA.syncNow(context: containerA.mainContext)
        try engineB.syncNow(context: containerB.mainContext)
        try engineA.syncNow(context: containerA.mainContext)

        let finalA = try containerA.mainContext.fetch(FetchDescriptor<Item>())
        let finalB = try containerB.mainContext.fetch(FetchDescriptor<Item>())

        // deleteUUID is gone on both; sharedUUID has B's newer text; A's losing text preserved as conflict copy on both!
        #expect(finalA.first(where: { $0.uuid == deleteUUID }) == nil)
        #expect(finalB.first(where: { $0.uuid == deleteUUID }) == nil)
        #expect(finalA.first(where: { $0.uuid == sharedUUID })?.content == "Newer edit from B")
        #expect(finalB.first(where: { $0.uuid == sharedUUID })?.content == "Newer edit from B")
        #expect(finalA.count == 2)
        #expect(finalB.count == 2)
        #expect(finalA.contains(where: { $0.content == "Edit from A" }))
        #expect(finalB.contains(where: { $0.content == "Edit from A" }))
    }

    // MARK: - 5. UI Layout Smoke & Optional Snapshot Check

    @Test("LibrarySettingsTab and LibraryExportSheet render cleanly at macOS Settings dimensions")
    func uiLayoutSmokeRender() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let container = try makeInMemoryContainer()
        let context = container.mainContext
        context.insert(Item(title: "The Intercept", content: "=== start ===\nHello!"))
        context.insert(Item(title: "Chapter 2", content: "Second story"))
        try context.save()

        let backup = LibraryBackupManager(
            userDefaults: makeIsolatedDefaults(),
            defaultDirectoryURL: tempDir.appendingPathComponent("Backups", isDirectory: true),
            kdfIterations: Self.testIterations,
            useKeychain: false
        )
        let sync = FolderSyncEngine(
            userDefaults: makeIsolatedDefaults(),
            stateFileURL: tempDir.appendingPathComponent("sync-state.json"),
            deviceName: "PreviewMac",
            kdfIterations: Self.testIterations,
            useKeychain: false
        )

        let settingsView = LibrarySettingsTab()
            .environment(backup)
            .environment(sync)
            .modelContainer(container)
            .frame(width: 580, height: 560)

        let settingsPNG = renderViewToPNG(settingsView, size: NSSize(width: 580, height: 560))
        #expect(settingsPNG != nil && (settingsPNG?.count ?? 0) > 1000)

        let items = try context.fetch(FetchDescriptor<Item>())
        let exportView = LibraryExportSheet(items: items)
        let exportPNG = renderViewToPNG(exportView, size: NSSize(width: 470, height: 390))
        #expect(exportPNG != nil && (exportPNG?.count ?? 0) > 1000)

        if let outDir = ProcessInfo.processInfo.environment["INKIES_CAPTURE_UI_DIR"], !outDir.isEmpty {
            let dirURL = URL(fileURLWithPath: outDir, isDirectory: true)
            try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            if let settingsPNG {
                try? settingsPNG.write(to: dirURL.appendingPathComponent("library-settings.png"))
            }
            if let exportPNG {
                try? exportPNG.write(to: dirURL.appendingPathComponent("library-export.png"))
            }
        }
    }

    private func renderViewToPNG<V: View>(_ view: V, size: NSSize) -> Data? {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            return nil
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }
}
