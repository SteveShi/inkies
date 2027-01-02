import CryptoKit
import Foundation
import SwiftData

nonisolated enum LibraryArchiveService {
    static let manifestFilename = "manifest.json"
    private static let maxFilenameLength = 120

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    @MainActor
    static func makeSnapshot(from items: [Item], appVersion: String? = nil) -> LibrarySnapshot {
        for item in items {
            item.ensureMetadataBackfilled()
        }
        let documents = items
            .sorted { $0.timestamp > $1.timestamp }
            .map { item in
                LibraryDocumentDTO(
                    uuid: item.uuid,
                    title: item.title,
                    content: item.content,
                    createdAt: item.createdAt,
                    updatedAt: item.timestamp,
                    contentHash: item.contentHash,
                    deviceName: nil
                )
            }
        let version = appVersion
            ?? (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
            ?? "0"
        return LibrarySnapshot(
            schemaVersion: LibrarySnapshot.currentSchemaVersion,
            appVersion: version,
            exportedAt: Date(),
            libraryDigest: LibrarySnapshot.computeLibraryDigest(documents: documents),
            documents: documents
        )
    }

    static func sanitizeFilename(_ rawTitle: String) -> String {
        let cleaned = rawTitle.unicodeScalars
            .filter { scalar in
                if scalar == "/" || scalar == ":" || scalar == "\\" { return false }
                return !CharacterSet.controlCharacters.contains(scalar)
            }
            .reduce(into: "") { $0.unicodeScalars.append($1) }
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "Untitled" : cleaned
        return String(base.prefix(maxFilenameLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Export

    static func exportPlainFolder(snapshot: LibrarySnapshot, to directoryURL: URL) throws {
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }

        var usedNames = Set<String>()
        var entries: [LibraryFolderManifest.Entry] = []

        for doc in snapshot.documents.sorted(by: { $0.uuid.uuidString < $1.uuid.uuidString }) {
            let base = sanitizeFilename(doc.title)
            var candidate = "\(base).ink"
            var suffix = 2
            while usedNames.contains(candidate.lowercased()) {
                candidate = "\(base) (\(suffix)).ink"
                suffix += 1
            }
            usedNames.insert(candidate.lowercased())

            let fileURL = directoryURL.appendingPathComponent(candidate, isDirectory: false)
            try writeAtomically(Data(doc.content.utf8), to: fileURL)
            entries.append(
                LibraryFolderManifest.Entry(
                    uuid: doc.uuid,
                    title: doc.title,
                    filename: candidate,
                    createdAt: doc.createdAt,
                    updatedAt: doc.updatedAt,
                    contentHash: doc.contentHash
                )
            )
        }

        let manifest = LibraryFolderManifest(
            schemaVersion: LibrarySnapshot.currentSchemaVersion,
            exportedAt: snapshot.exportedAt,
            entries: entries
        )
        let manifestURL = directoryURL.appendingPathComponent(manifestFilename, isDirectory: false)
        try writeAtomically(try makeEncoder().encode(manifest), to: manifestURL)
    }

    static func exportBackupArchive(snapshot: LibrarySnapshot, to fileURL: URL) throws {
        let json: Data
        do {
            json = try makeEncoder().encode(snapshot)
        } catch {
            throw LibraryError.invalidFormat
        }
        let compressed = try CryptoEnvelope.compress(json)
        try writeAtomically(compressed, to: fileURL)
    }

    static func exportEncryptedVault(
        snapshot: LibrarySnapshot,
        passphrase: String,
        to fileURL: URL,
        iterations: Int = CryptoEnvelope.defaultIterations
    ) throws {
        guard !passphrase.isEmpty else { throw LibraryError.emptyPassphrase }
        let json: Data
        do {
            json = try makeEncoder().encode(snapshot)
        } catch {
            throw LibraryError.invalidFormat
        }
        let sealed = try CryptoEnvelope.seal(
            plaintext: json,
            passphrase: passphrase,
            payloadKind: .library,
            iterations: iterations
        )
        try writeAtomically(sealed, to: fileURL)
    }

    // MARK: - Import

    static func inspectImportSource(at url: URL) throws -> LibraryImportInspection {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw LibraryError.ioFailure(url.path)
        }

        if isDirectory.boolValue {
            let count = try countInkFiles(in: url)
            return LibraryImportInspection(
                url: url,
                kind: .plainFolder(fileCount: count),
                requiresPassphrase: false
            )
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }

        if CryptoEnvelope.isEncryptedData(data) {
            return LibraryImportInspection(url: url, kind: .encryptedVault, requiresPassphrase: true)
        }
        return LibraryImportInspection(url: url, kind: .backupArchive, requiresPassphrase: false)
    }

    static func loadSnapshot(from url: URL, passphrase: String?) throws -> LibrarySnapshot {
        let inspection = try inspectImportSource(at: url)
        switch inspection.kind {
        case .plainFolder:
            return try loadPlainFolder(at: url)
        case .backupArchive:
            return try loadArchive(at: url)
        case .encryptedVault:
            guard let passphrase, !passphrase.isEmpty else { throw LibraryError.passphraseRequired }
            return try loadEncryptedVault(at: url, passphrase: passphrase)
        }
    }

    // MARK: - Import Application

    @MainActor
    static func applyImport(
        snapshot: LibrarySnapshot,
        strategy: LibraryImportStrategy,
        in context: ModelContext,
        preReplaceBackup: (() throws -> Void)? = nil
    ) throws -> LibraryImportResult {
        let existingItems = try context.fetch(FetchDescriptor<Item>())

        switch strategy {
        case .replaceAll:
            try preReplaceBackup?()
            let incomingUUIDs = Set(snapshot.documents.map(\.uuid))
            let now = Date()
            for item in existingItems where !incomingUUIDs.contains(item.uuid) {
                context.insert(
                    DeletedDocumentTombstone(
                        uuid: item.uuid,
                        deletedAt: now,
                        lastKnownTitle: item.title
                    )
                )
            }
            for item in existingItems {
                context.delete(item)
            }
            for doc in snapshot.documents {
                context.insert(makeItem(from: doc, uuid: doc.uuid))
            }
            try context.save()
            return LibraryImportResult(
                addedCount: snapshot.documents.count,
                updatedCount: 0,
                conflictCopyCount: 0,
                skippedUnchangedCount: 0,
                includeWarnings: collectIncludeWarnings(
                    renamedOriginals: [],
                    allDocuments: snapshot.documents
                )
            )

        case .smartMerge:
            var existingByUUID: [UUID: Item] = [:]
            for item in existingItems where existingByUUID[item.uuid] == nil {
                existingByUUID[item.uuid] = item
            }
            var added = 0
            var skipped = 0
            var conflicts = 0
            var renamedOriginals: [(originalTitle: String, copyTitle: String)] = []
            var mergedDocuments = snapshot.documents

            for doc in snapshot.documents {
                if let existing = existingByUUID[doc.uuid] {
                    let localHash = existing.contentHash.isEmpty
                        ? Item.computeContentHash(title: existing.title, content: existing.content)
                        : existing.contentHash
                    if localHash == doc.contentHash {
                        skipped += 1
                        continue
                    }
                    let conflictTitle = "\(doc.title) (\(String(localized: "Imported")))"
                    let copy = Item(
                        timestamp: Date(),
                        title: conflictTitle,
                        content: doc.content,
                        uuid: UUID(),
                        createdAt: Date()
                    )
                    context.insert(copy)
                    conflicts += 1
                    renamedOriginals.append((existing.title, conflictTitle))
                    mergedDocuments.append(
                        LibraryDocumentDTO(
                            uuid: copy.uuid,
                            title: conflictTitle,
                            content: doc.content,
                            createdAt: copy.createdAt,
                            updatedAt: copy.timestamp,
                            contentHash: copy.contentHash,
                            deviceName: doc.deviceName
                        )
                    )
                } else {
                    context.insert(makeItem(from: doc, uuid: doc.uuid))
                    added += 1
                }
            }
            try context.save()

            let localDocuments = existingItems.map { item in
                LibraryDocumentDTO(
                    uuid: item.uuid,
                    title: item.title,
                    content: item.content,
                    createdAt: item.createdAt,
                    updatedAt: item.timestamp,
                    contentHash: item.contentHash,
                    deviceName: nil
                )
            }
            return LibraryImportResult(
                addedCount: added,
                updatedCount: 0,
                conflictCopyCount: conflicts,
                skippedUnchangedCount: skipped,
                includeWarnings: collectIncludeWarnings(
                    renamedOriginals: renamedOriginals,
                    allDocuments: localDocuments + mergedDocuments
                )
            )

        case .importAsCopies:
            for doc in snapshot.documents {
                context.insert(makeItem(from: doc, uuid: UUID()))
            }
            try context.save()
            let localDocuments = existingItems.map { item in
                LibraryDocumentDTO(
                    uuid: item.uuid,
                    title: item.title,
                    content: item.content,
                    createdAt: item.createdAt,
                    updatedAt: item.timestamp,
                    contentHash: item.contentHash,
                    deviceName: nil
                )
            }
            return LibraryImportResult(
                addedCount: snapshot.documents.count,
                updatedCount: 0,
                conflictCopyCount: 0,
                skippedUnchangedCount: 0,
                includeWarnings: collectIncludeWarnings(
                    renamedOriginals: [],
                    allDocuments: localDocuments + snapshot.documents
                )
            )
        }
    }

    // MARK: - Helpers

    @MainActor
    private static func makeItem(from doc: LibraryDocumentDTO, uuid: UUID) -> Item {
        Item(
            timestamp: doc.updatedAt,
            title: doc.title,
            content: doc.content,
            uuid: uuid,
            createdAt: doc.createdAt
        )
    }

    private static func collectIncludeWarnings(
        renamedOriginals: [(originalTitle: String, copyTitle: String)],
        allDocuments: [LibraryDocumentDTO]
    ) -> [String] {
        guard !renamedOriginals.isEmpty else { return [] }
        let pattern = #"(?m)^\s*INCLUDE\s+(.+?)\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }

        var referencedNames = Set<String>()
        for doc in allDocuments {
            let range = NSRange(doc.content.startIndex..., in: doc.content)
            for match in regex.matches(in: doc.content, options: [], range: range) {
                guard let nameRange = Range(match.range(at: 1), in: doc.content) else { continue }
                let raw = String(doc.content[nameRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                let normalized = raw.lowercased().hasSuffix(".ink") ? String(raw.dropLast(4)) : raw
                referencedNames.insert(normalized.lowercased())
            }
        }

        return renamedOriginals.compactMap { original, copy in
            guard referencedNames.contains(original.lowercased()) else { return nil }
            return String(
                localized: "\"\(original)\" is referenced by INCLUDE statements, but the conflicting copy was imported as \"\(copy)\". Update the INCLUDE statements if needed."
            )
        }
    }

    private static func writeAtomically(_ data: Data, to url: URL) throws {
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }

    private static func countInkFiles(in directoryURL: URL) throws -> Int {
        do {
            let entries = try FileManager.default.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            return entries.filter { $0.pathExtension.lowercased() == "ink" }.count
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }

    private static func loadPlainFolder(at directoryURL: URL) throws -> LibrarySnapshot {
        let manifestURL = directoryURL.appendingPathComponent(manifestFilename, isDirectory: false)
        var documents: [LibraryDocumentDTO] = []

        if let manifestData = try? Data(contentsOf: manifestURL) {
            guard let manifest = try? makeDecoder().decode(LibraryFolderManifest.self, from: manifestData) else {
                throw LibraryError.invalidFormat
            }
            guard manifest.schemaVersion <= LibrarySnapshot.currentSchemaVersion else {
                throw LibraryError.unsupportedVersion(manifest.schemaVersion)
            }
            for entry in manifest.entries {
                let fileURL = directoryURL.appendingPathComponent(entry.filename, isDirectory: false)
                let content = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
                let hash = Item.computeContentHash(title: entry.title, content: content)
                documents.append(
                    LibraryDocumentDTO(
                        uuid: entry.uuid,
                        title: entry.title,
                        content: content,
                        createdAt: entry.createdAt,
                        updatedAt: entry.updatedAt,
                        contentHash: hash,
                        deviceName: nil
                    )
                )
            }
        } else {
            let entries = try FileManager.default.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: [.contentModificationDateKey, .creationDateKey],
                options: [.skipsHiddenFiles]
            )
            for fileURL in entries where fileURL.pathExtension.lowercased() == "ink" {
                let content = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
                let title = fileURL.deletingPathExtension().lastPathComponent
                let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .creationDateKey])
                let updatedAt = values?.contentModificationDate ?? Date()
                let createdAt = values?.creationDate ?? updatedAt
                documents.append(
                    LibraryDocumentDTO(
                        uuid: deterministicUUID(for: title),
                        title: title,
                        content: content,
                        createdAt: createdAt,
                        updatedAt: updatedAt,
                        contentHash: Item.computeContentHash(title: title, content: content),
                        deviceName: nil
                    )
                )
            }
        }

        return buildSnapshot(documents: documents)
    }

    private static func loadArchive(at url: URL) throws -> LibrarySnapshot {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }

        if CryptoEnvelope.isEncryptedData(data) {
            throw LibraryError.passphraseRequired
        }

        let json: Data
        if data.first == UInt8(ascii: "{") {
            json = data
        } else {
            json = try CryptoEnvelope.decompress(data)
        }
        return try decodeSnapshot(from: json)
    }

    private static func loadEncryptedVault(at url: URL, passphrase: String) throws -> LibrarySnapshot {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
        let opened = try CryptoEnvelope.open(data: data, passphrase: passphrase)
        guard opened.header.payloadKind == .library else {
            throw LibraryError.invalidFormat
        }
        return try decodeSnapshot(from: opened.plaintext)
    }

    private static func decodeSnapshot(from json: Data) throws -> LibrarySnapshot {
        let snapshot: LibrarySnapshot
        do {
            snapshot = try makeDecoder().decode(LibrarySnapshot.self, from: json)
        } catch {
            throw LibraryError.invalidFormat
        }
        guard snapshot.schemaVersion <= LibrarySnapshot.currentSchemaVersion else {
            throw LibraryError.unsupportedVersion(snapshot.schemaVersion)
        }
        return snapshot
    }

    private static func buildSnapshot(documents: [LibraryDocumentDTO]) -> LibrarySnapshot {
        let sorted = documents.sorted { $0.updatedAt > $1.updatedAt }
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0"
        return LibrarySnapshot(
            schemaVersion: LibrarySnapshot.currentSchemaVersion,
            appVersion: version,
            exportedAt: Date(),
            libraryDigest: LibrarySnapshot.computeLibraryDigest(documents: sorted),
            documents: sorted
        )
    }

    private static func deterministicUUID(for seed: String) -> UUID {
        let digest = Array(SHA256.hash(data: Data(seed.utf8)))
        let bytes: uuid_t = (
            digest[0], digest[1], digest[2], digest[3],
            digest[4], digest[5], digest[6], digest[7],
            digest[8], digest[9], digest[10], digest[11],
            digest[12], digest[13], digest[14], digest[15]
        )
        return UUID(uuid: bytes)
    }
}
