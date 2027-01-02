import AppKit
import SwiftData
import SwiftUI

struct BackupRestoreSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(LibraryBackupManager.self) private var backupManager
    @Environment(FolderSyncEngine.self) private var syncEngine

    @State private var backups: [BackupSnapshotInfo] = []
    @State private var selectedBackup: BackupSnapshotInfo?
    @State private var loadedSnapshot: LibrarySnapshot?
    @State private var unlockPassphrase = ""
    @State private var errorMessage: String?
    @State private var statusBanner: String?
    @State private var confirmingFullRestore = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Backups & Restore"))
                        .font(.headline)
                    Text(backupManager.effectiveDisplayPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                Button {
                    NSWorkspace.shared.open(backupManager.resolvedBackupDirectoryURL())
                } label: {
                    Label(String(localized: "Reveal Folder"), systemImage: "folder")
                }
                .controlSize(.small)

                Button {
                    refreshBackups()
                } label: {
                    Label(String(localized: "Refresh"), systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            HStack(spacing: 0) {
                backupListColumn
                    .frame(width: 245)

                Divider()

                backupDetailColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(height: 360)

            Divider()

            HStack {
                if let statusBanner {
                    Label(statusBanner, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }

                Spacer()

                if loadedSnapshot != nil {
                    Button(String(localized: "Restore Entire Library...")) {
                        confirmingFullRestore = true
                    }
                    .controlSize(.regular)
                }

                Button(String(localized: "Done")) {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 660)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            refreshBackups()
        }
        .onChange(of: selectedBackup) { _, newSelection in
            loadSelectedBackup(newSelection)
        }
        .confirmationDialog(
            String(localized: "Restore Entire Library?"),
            isPresented: $confirmingFullRestore,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Restore Library"), role: .destructive) {
                performFullRestore()
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "Your current library will be backed up automatically before restoring this snapshot."))
        }
    }

    @ViewBuilder
    private var backupListColumn: some View {
        if backups.isEmpty {
            ContentUnavailableView {
                Label(String(localized: "No Backups Yet"), systemImage: "clock.arrow.circlepath")
            } description: {
                Text(String(localized: "Use Back Up Now to create your first snapshot."))
            }
        } else {
            List(backups, selection: $selectedBackup) { info in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(info.createdAt, format: .dateTime.month().day().hour().minute())
                            .font(.callout.weight(.medium))
                        Spacer()
                        if info.isEncrypted {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack(spacing: 6) {
                        if let reason = info.reason {
                            Text(localizedReason(reason))
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.07), in: Capsule())
                        }
                        Text(ByteCountFormatter.string(fromByteCount: info.fileSize, countStyle: .file))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let count = info.documentCount {
                            Text(String(localized: "\(count) stories"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 3)
                .tag(info)
                .contextMenu {
                    Button(String(localized: "Reveal in Finder")) {
                        NSWorkspace.shared.activateFileViewerSelecting([info.url])
                    }
                    Divider()
                    Button(String(localized: "Delete Backup"), role: .destructive) {
                        try? backupManager.deleteBackup(info)
                        refreshBackups()
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }

    @ViewBuilder
    private var backupDetailColumn: some View {
        if let loadedSnapshot {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(String(localized: "\(loadedSnapshot.documents.count) stories"))
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text(loadedSnapshot.exportedAt, format: .dateTime.year().month().day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.primary.opacity(0.03))

                Divider()

                List(loadedSnapshot.documents) { doc in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(doc.title.isEmpty ? String(localized: "Untitled") : doc.title)
                                .font(.body.weight(.medium))
                                .lineLimit(1)
                            Text(doc.updatedAt, format: .dateTime.year().month().day().hour().minute())
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button(String(localized: "Restore Copy")) {
                            restoreSingle(doc)
                        }
                        .controlSize(.small)
                    }
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
            }
        } else if let selectedBackup, selectedBackup.isEncrypted {
            VStack(spacing: 14) {
                Image(systemName: "lock.shield")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text(String(localized: "Encrypted Snapshot"))
                    .font(.headline)
                Text(String(localized: "Enter the passphrase to inspect and restore stories from this backup."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)

                HStack(spacing: 8) {
                    SecureField(String(localized: "Passphrase"), text: $unlockPassphrase)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                    Button(String(localized: "Unlock")) {
                        unlockEncryptedSelection()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(unlockPassphrase.isEmpty)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView {
                Label(String(localized: "Select a Backup"), systemImage: "doc.text.magnifyingglass")
            } description: {
                Text(String(localized: "Choose a snapshot on the left to inspect or restore stories."))
            }
        }
    }

    private func refreshBackups() {
        backups = backupManager.listBackups()
        if let current = selectedBackup, backups.contains(current) {
            return
        }
        selectedBackup = backups.first
    }

    private func loadSelectedBackup(_ info: BackupSnapshotInfo?) {
        loadedSnapshot = nil
        errorMessage = nil
        statusBanner = nil
        unlockPassphrase = ""
        guard let info else { return }

        do {
            loadedSnapshot = try backupManager.loadBackup(info)
        } catch LibraryError.passphraseRequired, LibraryError.wrongPassphraseOrCorrupted {
            // Keep locked state so the user can enter a custom passphrase manually
            if !info.isEncrypted {
                errorMessage = LibraryError.invalidFormat.localizedDescription
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func unlockEncryptedSelection() {
        guard let selectedBackup else { return }
        errorMessage = nil
        do {
            loadedSnapshot = try backupManager.loadBackup(selectedBackup, passphrase: unlockPassphrase)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restoreSingle(_ doc: LibraryDocumentDTO) {
        errorMessage = nil
        do {
            let restored = try backupManager.restoreSingleDocument(doc, into: modelContext, overwriteExisting: false)
            syncEngine.scheduleLocalChangeSync()
            statusBanner = String(localized: "Restored \"\(restored.title)\".")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func performFullRestore() {
        guard let loadedSnapshot else { return }
        errorMessage = nil
        do {
            let result = try backupManager.restoreFullLibrary(from: loadedSnapshot, into: modelContext)
            syncEngine.scheduleLocalChangeSync()
            refreshBackups()
            statusBanner = String(localized: "Restored \(result.addedCount) stories.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func localizedReason(_ raw: String) -> String {
        switch raw {
        case BackupReason.auto.rawValue: return String(localized: "Auto")
        case BackupReason.quit.rawValue: return String(localized: "On Quit")
        case BackupReason.manual.rawValue: return String(localized: "Manual")
        case BackupReason.safety.rawValue: return String(localized: "Safety")
        default: return raw
        }
    }
}
