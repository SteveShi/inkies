import CryptoKit
import Foundation
import UniformTypeIdentifiers

extension UTType {
    nonisolated static let inkiesBackup = UTType(exportedAs: "listentotherain.inkies.backup", conformingTo: .data)
    nonisolated static let inkiesVault = UTType(exportedAs: "listentotherain.inkies.vault", conformingTo: .data)
}

nonisolated struct LibraryDocumentDTO: Codable, Sendable, Equatable, Identifiable {
    var id: UUID { uuid }

    let uuid: UUID
    let title: String
    let content: String
    let createdAt: Date
    let updatedAt: Date
    let contentHash: String
    let deviceName: String?
}

nonisolated struct LibrarySnapshot: Codable, Sendable, Equatable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let appVersion: String
    let exportedAt: Date
    let libraryDigest: String
    let documents: [LibraryDocumentDTO]

    static func computeLibraryDigest(documents: [LibraryDocumentDTO]) -> String {
        let canonical = documents
            .sorted { $0.uuid.uuidString < $1.uuid.uuidString }
            .map { "\($0.uuid.uuidString):\($0.contentHash)\n" }
            .joined()
        return SHA256.hash(data: Data(canonical.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

nonisolated struct LibraryFolderManifest: Codable, Sendable {
    struct Entry: Codable, Sendable {
        let uuid: UUID
        let title: String
        let filename: String
        let createdAt: Date
        let updatedAt: Date
        let contentHash: String
    }

    let schemaVersion: Int
    let exportedAt: Date
    let entries: [Entry]
}

nonisolated enum LibraryExportFormat: String, CaseIterable, Identifiable, Sendable {
    case plainFolder
    case backupArchive
    case encryptedVault

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .plainFolder:
            return String(localized: "Plain .ink Folder")
        case .backupArchive:
            return String(localized: "Backup Archive (.inkiesbackup)")
        case .encryptedVault:
            return String(localized: "Encrypted Vault (.inkiesvault)")
        }
    }

    var localizedSubtitle: String {
        switch self {
        case .plainFolder:
            return String(localized: "Readable .ink files plus manifest.json for Git and INCLUDE workflows.")
        case .backupArchive:
            return String(localized: "Single compressed file that is easy to copy or archive.")
        case .encryptedVault:
            return String(localized: "AES-256-GCM encrypted single file protected by a passphrase.")
        }
    }

    var defaultFileExtension: String {
        switch self {
        case .plainFolder:
            return ""
        case .backupArchive:
            return "inkiesbackup"
        case .encryptedVault:
            return "inkiesvault"
        }
    }

    var symbolName: String {
        switch self {
        case .plainFolder:
            return "folder"
        case .backupArchive:
            return "shippingbox"
        case .encryptedVault:
            return "lock.doc"
        }
    }
}

nonisolated enum LibraryImportStrategy: String, CaseIterable, Identifiable, Sendable {
    case smartMerge
    case importAsCopies
    case replaceAll

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .smartMerge:
            return String(localized: "Smart Merge")
        case .importAsCopies:
            return String(localized: "Import as Copies")
        case .replaceAll:
            return String(localized: "Replace All")
        }
    }

    var localizedSubtitle: String {
        switch self {
        case .smartMerge:
            return String(localized: "Match documents by ID, skipping unchanged ones and keeping local edits.")
        case .importAsCopies:
            return String(localized: "Add every imported document as a new document.")
        case .replaceAll:
            return String(localized: "Replace the entire library after creating a safety backup.")
        }
    }
}

nonisolated enum LibraryImportSourceKind: Equatable, Sendable {
    case plainFolder(fileCount: Int)
    case backupArchive
    case encryptedVault
}

nonisolated struct LibraryImportInspection: Identifiable, Sendable {
    var id: URL { url }

    let url: URL
    let kind: LibraryImportSourceKind
    let requiresPassphrase: Bool
}

nonisolated struct LibraryImportResult: Sendable {
    let addedCount: Int
    let updatedCount: Int
    let conflictCopyCount: Int
    let skippedUnchangedCount: Int
    let includeWarnings: [String]
}

nonisolated struct BackupSnapshotInfo: Identifiable, Sendable, Equatable, Hashable {
    var id: URL { url }

    let url: URL
    let createdAt: Date
    let fileSize: Int64
    let isEncrypted: Bool
    let documentCount: Int?
    let reason: String?
}

nonisolated enum BackupFrequency: String, CaseIterable, Identifiable, Sendable {
    case onQuitOnly
    case hourly
    case daily

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .onQuitOnly:
            return String(localized: "On Quit Only")
        case .hourly:
            return String(localized: "Hourly")
        case .daily:
            return String(localized: "Daily")
        }
    }
}

nonisolated struct SyncConflictInfo: Codable, Identifiable, Sendable, Equatable {
    let id: UUID
    let originalUUID: UUID
    let conflictCopyUUID: UUID
    let originalTitle: String
    let conflictCopyTitle: String
    let detectedAt: Date
    let remoteDeviceName: String?
}

nonisolated enum SyncStatus: Equatable, Sendable {
    case disabled
    case idle(lastSynced: Date?)
    case syncing
    case error(String)
}

nonisolated enum LibraryError: LocalizedError, Sendable {
    case emptyPassphrase
    case invalidFormat
    case unsupportedVersion(Int)
    case wrongPassphraseOrCorrupted
    case keyDerivationFailed
    case compressionFailed
    case ioFailure(String)
    case emptyLibrary
    case syncFolderUnavailable
    case passphraseRequired

    var errorDescription: String? {
        switch self {
        case .emptyPassphrase:
            return String(localized: "Passphrase cannot be empty.")
        case .invalidFormat:
            return String(localized: "The selected file is not a valid Inkies library export.")
        case .unsupportedVersion(let version):
            return String(localized: "This export uses an unsupported format version (\(version)).")
        case .wrongPassphraseOrCorrupted:
            return String(localized: "The passphrase is incorrect or the file has been corrupted.")
        case .keyDerivationFailed:
            return String(localized: "Failed to derive an encryption key from the passphrase.")
        case .compressionFailed:
            return String(localized: "Failed to compress or decompress the library archive.")
        case .ioFailure(let detail):
            return String(localized: "File operation failed: \(detail)")
        case .emptyLibrary:
            return String(localized: "There are no documents to export.")
        case .syncFolderUnavailable:
            return String(localized: "The sync folder is unavailable. Please choose it again.")
        case .passphraseRequired:
            return String(localized: "A passphrase is required to open this encrypted file.")
        }
    }
}
