import AppKit
import SwiftData
import SwiftUI

struct LibrarySettingsTab: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LibraryBackupManager.self) private var backupManager
    @Environment(FolderSyncEngine.self) private var syncEngine
    @Query(sort: \Item.timestamp, order: .reverse) private var items: [Item]

    @State private var showingExportSheet = false
    @State private var importInspection: LibraryImportInspection?
    @State private var showingRestoreSheet = false
    @State private var showingConflictsPopover = false
    @State private var passphraseSheetConfig: PassphraseSheetConfig?
    @State private var confirmingDisableSyncEncryption = false
    @State private var backupToast: String?
    @State private var syncErrorAlert: String?

    private struct PassphraseSheetConfig: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let requireConfirmation: Bool
        let confirmButtonTitle: String
        let onSubmit: (String, Bool) throws -> Void
    }

    var body: some View {
        Form {
            exportImportSection
            automaticBackupsSection
            folderSyncSection
        }
        .formStyle(.grouped)
        .frame(height: 560)
        .sheet(isPresented: $showingExportSheet) {
            LibraryExportSheet(items: items)
        }
        .sheet(item: $importInspection) { inspection in
            LibraryImportSheet(inspection: inspection)
                .environment(backupManager)
                .environment(syncEngine)
        }
        .sheet(isPresented: $showingRestoreSheet) {
            BackupRestoreSheet()
                .environment(backupManager)
                .environment(syncEngine)
        }
        .sheet(item: $passphraseSheetConfig) { config in
            PassphraseSetupSheet(
                title: config.title,
                subtitle: config.subtitle,
                requireConfirmation: config.requireConfirmation,
                showKeychainOption: true,
                confirmButtonTitle: config.confirmButtonTitle,
                onSubmit: config.onSubmit
            )
        }
        .confirmationDialog(
            String(localized: "Disable Sync Encryption?"),
            isPresented: $confirmingDisableSyncEncryption,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Switch to Plain Files"), role: .destructive) {
                disableSyncEncryption()
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "Synced files in your folder will be rewritten as unencrypted .inkdoc files."))
        }
        .alert(String(localized: "Sync Error"), isPresented: Binding(
            get: { syncErrorAlert != nil },
            set: { if !$0 { syncErrorAlert = nil } }
        )) {
            Button(String(localized: "OK")) { syncErrorAlert = nil }
        } message: {
            Text(syncErrorAlert ?? "")
        }
    }

    // MARK: - Section 1: Export & Import

    private var exportImportSection: some View {
        Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(String(localized: "\(items.count) stories in library"))
                        .font(.body.weight(.medium))
                    Text(String(localized: "Supports plain .ink folders, .inkiesbackup archives, and AES-256 encrypted .inkiesvault files."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 12)

                HStack(spacing: 8) {
                    Button {
                        showingExportSheet = true
                    } label: {
                        Label(String(localized: "Export..."), systemImage: "square.and.arrow.up")
                    }
                    .disabled(items.isEmpty)

                    Button {
                        if let inspection = LibraryImportPanelPresenter.pickImportSource() {
                            importInspection = inspection
                        }
                    } label: {
                        Label(String(localized: "Import..."), systemImage: "square.and.arrow.down")
                    }
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text(String(localized: "Export & Import"))
        }
    }

    // MARK: - Section 2: Automatic Backups

    private var automaticBackupsSection: some View {
        @Bindable var backup = backupManager

        return Section {
            Toggle(isOn: $backup.isAutoBackupEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Automatic Local Backups"))
                    Text(String(localized: "Save deduplicated snapshots on quit and on schedule whenever stories change."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                Text(String(localized: "Backup Folder"))
                    .frame(width: 84, alignment: .leading)

                pathCapsule(backupManager.effectiveDisplayPath, isPlaceholder: false)

                Button(String(localized: "Choose..."), action: chooseBackupFolder)
                    .controlSize(.small)

                if backupManager.isUsingCustomFolder {
                    Button(String(localized: "Reset")) {
                        backupManager.resetToDefaultFolder()
                    }
                    .controlSize(.small)
                }

                Button {
                    let url = backupManager.resolvedBackupDirectoryURL()
                    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(url)
                } label: {
                    Image(systemName: "folder")
                }
                .controlSize(.small)
                .help(String(localized: "Reveal Backup Folder in Finder"))
            }

            HStack(spacing: 16) {
                Picker(String(localized: "Frequency"), selection: $backup.frequency) {
                    ForEach(BackupFrequency.allCases) { freq in
                        Text(freq.localizedTitle).tag(freq)
                    }
                }
                .disabled(!backupManager.isAutoBackupEnabled)

                Picker(String(localized: "Keep Latest"), selection: $backup.retentionCount) {
                    ForEach(LibraryBackupManager.retentionOptions, id: \.self) { count in
                        Text(String(localized: "\(count) Backups")).tag(count)
                    }
                }
                .disabled(!backupManager.isAutoBackupEnabled)
            }

            Toggle(
                isOn: Binding(
                    get: { backupManager.isEncryptionEnabled },
                    set: { handleBackupEncryptionToggle($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Encrypt Backups (AES-256)"))
                    Text(String(localized: "Protect backup snapshots with a passphrase stored in macOS Keychain."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if backupManager.isEncryptionEnabled {
                HStack(spacing: 10) {
                    if backupManager.hasSavedPassphrase {
                        Label(String(localized: "Passphrase Saved in Keychain"), systemImage: "key.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else {
                        Label(String(localized: "Passphrase Required"), systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    Spacer()

                    Button(backupManager.hasSavedPassphrase
                        ? String(localized: "Change Passphrase...")
                        : String(localized: "Set Passphrase...")
                    ) {
                        presentBackupPassphraseSheet()
                    }
                    .controlSize(.small)
                }
            }

            HStack(spacing: 10) {
                Button {
                    triggerManualBackup()
                } label: {
                    Label(String(localized: "Back Up Now"), systemImage: "arrow.down.doc")
                }
                .disabled(backupManager.isBackingUp || items.isEmpty)

                Button {
                    showingRestoreSheet = true
                } label: {
                    Label(String(localized: "Restore & Manage..."), systemImage: "clock.arrow.circlepath")
                }

                Spacer()

                backupStatusTrailing
            }

            if let error = backupManager.lastErrorMessage {
                inlineErrorRow(error)
            }
        } header: {
            Text(String(localized: "Automatic Backups"))
        }
    }

    @ViewBuilder
    private var backupStatusTrailing: some View {
        if let toast = backupToast {
            Label(toast, systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        } else if let date = backupManager.lastBackupDate {
            Text(String(localized: "Last: \(date.formatted(.relative(presentation: .named)))"))
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text(String(localized: "Not backed up yet"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Section 3: Folder Sync

    private var folderSyncSection: some View {
        Section {
            Toggle(
                isOn: Binding(
                    get: { syncEngine.isEnabled },
                    set: { handleSyncToggle($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Enable Folder Sync"))
                    Text(String(localized: "Sync each story as an atomic file via iCloud Drive, Dropbox, Syncthing, or NAS."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                Text(String(localized: "Sync Folder"))
                    .frame(width: 84, alignment: .leading)

                pathCapsule(
                    syncEngine.folderPath.isEmpty ? String(localized: "Not Selected") : syncEngine.folderPath,
                    isPlaceholder: syncEngine.folderPath.isEmpty
                )

                Button(String(localized: "Choose..."), action: chooseSyncFolder)
                    .controlSize(.small)

                if let folderURL = syncEngine.resolvedSyncFolderURL() {
                    Button {
                        NSWorkspace.shared.open(folderURL)
                    } label: {
                        Image(systemName: "folder")
                    }
                    .controlSize(.small)
                    .help(String(localized: "Reveal Sync Folder in Finder"))
                }
            }

            Toggle(
                isOn: Binding(
                    get: { syncEngine.isEncrypted },
                    set: { handleSyncEncryptionToggle($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Encrypt Synced Files (AES-256)"))
                    Text(String(localized: "End-to-end encrypt story files before your cloud drive uploads them."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(syncEngine.folderPath.isEmpty)

            if syncEngine.isEncrypted && !syncEngine.folderPath.isEmpty {
                HStack(spacing: 10) {
                    if syncEngine.hasSavedPassphrase {
                        Label(String(localized: "Passphrase Saved in Keychain"), systemImage: "lock.shield.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else {
                        Label(String(localized: "Passphrase Required"), systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    Spacer()

                    Button(syncEngine.hasSavedPassphrase
                        ? String(localized: "Change Passphrase...")
                        : String(localized: "Unlock Sync...")
                    ) {
                        presentSyncPassphraseSheet(requireConfirmation: syncEngine.hasSavedPassphrase)
                    }
                    .controlSize(.small)
                }
            }

            HStack(spacing: 10) {
                Button {
                    triggerManualSync()
                } label: {
                    Label(String(localized: "Sync Now"), systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(!syncEngine.isEnabled || syncEngine.status == .syncing)

                if !syncEngine.recentConflicts.isEmpty {
                    Button {
                        showingConflictsPopover.toggle()
                    } label: {
                        Label(
                            String(localized: "\(syncEngine.recentConflicts.count) Conflicts"),
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(.orange)
                    }
                    .controlSize(.small)
                    .popover(isPresented: $showingConflictsPopover, arrowEdge: .bottom) {
                        conflictsPopoverContent
                    }
                }

                Spacer()

                syncStatusBadge
            }

            if case .error(let message) = syncEngine.status {
                inlineErrorRow(message)
            }
        } header: {
            Text(String(localized: "Folder Sync"))
        } footer: {
            Text(String(localized: "Each story syncs as its own file instead of syncing the SQLite database directly. Forgotten encryption passphrases cannot be recovered."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var syncStatusBadge: some View {
        switch syncEngine.status {
        case .disabled:
            Text(String(localized: "Off"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .syncing:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(String(localized: "Syncing..."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .idle(let lastSynced):
            if syncEngine.pendingDownloadCount > 0 {
                Label(
                    String(localized: "Downloading \(syncEngine.pendingDownloadCount) files..."),
                    systemImage: "icloud.and.arrow.down"
                )
                .font(.caption)
                .foregroundStyle(.blue)
            } else if let lastSynced {
                Label(
                    String(localized: "Synced \(lastSynced.formatted(.relative(presentation: .named)))"),
                    systemImage: "checkmark.circle.fill"
                )
                .font(.caption)
                .foregroundStyle(.green)
            } else {
                Label(String(localized: "Ready"), systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .error:
            Label(String(localized: "Sync Issue"), systemImage: "xmark.circle.fill")
                .font(.caption.weight(.medium))
                .foregroundStyle(.red)
        }
    }

    private func inlineErrorRow(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.caption)
                .padding(.top, 1)
            Text(message)
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var conflictsPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(String(localized: "Recent Sync Conflicts"))
                    .font(.headline)
                Spacer()
                Button(String(localized: "Clear")) {
                    syncEngine.clearConflicts()
                    showingConflictsPopover = false
                }
                .controlSize(.small)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(syncEngine.recentConflicts) { conflict in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(conflict.conflictCopyTitle)
                                .font(.callout.weight(.medium))
                                .lineLimit(2)
                            Text(conflict.detectedAt, format: .dateTime.month().day().hour().minute())
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
            .frame(maxHeight: 200)
        }
        .padding(14)
        .frame(width: 320)
    }

    // MARK: - Shared Capsule Styling

    private func pathCapsule(_ path: String, isPlaceholder: Bool) -> some View {
        Text(path)
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(isPlaceholder ? .secondary : .primary)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    // MARK: - Actions

    private func chooseBackupFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose Backup Folder")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let url = panel.url else { return }
        backupManager.setCustomFolder(url)
    }

    private func handleBackupEncryptionToggle(_ enable: Bool) {
        if enable {
            if backupManager.hasSavedPassphrase {
                backupManager.isEncryptionEnabled = true
            } else {
                presentBackupPassphraseSheet(enableAfterSave: true)
            }
        } else {
            backupManager.isEncryptionEnabled = false
        }
    }

    private func presentBackupPassphraseSheet(enableAfterSave: Bool = false) {
        passphraseSheetConfig = PassphraseSheetConfig(
            title: String(localized: "Backup Encryption Passphrase"),
            subtitle: String(localized: "Automatic and manual backups will be encrypted with AES-256-GCM using this passphrase."),
            requireConfirmation: true,
            confirmButtonTitle: String(localized: "Save Passphrase")
        ) { passphrase, saveInKeychain in
            try backupManager.savePassphrase(passphrase, storeInKeychain: saveInKeychain)
            if enableAfterSave {
                backupManager.isEncryptionEnabled = true
            }
        }
    }

    private func triggerManualBackup() {
        backupToast = nil
        do {
            _ = try backupManager.performBackup(context: modelContext, force: true, reason: .manual)
            backupToast = String(localized: "Saved")
        } catch LibraryError.passphraseRequired {
            presentBackupPassphraseSheet(enableAfterSave: true)
        } catch {
            backupManager.lastErrorMessage = error.localizedDescription
        }
    }

    private func handleSyncToggle(_ enable: Bool) {
        if !enable {
            try? syncEngine.setEnabled(false, context: modelContext)
            return
        }
        if syncEngine.folderPath.isEmpty {
            chooseSyncFolder()
            return
        }
        do {
            try syncEngine.setEnabled(true, context: modelContext)
        } catch LibraryError.passphraseRequired {
            presentSyncPassphraseSheet(requireConfirmation: false)
        } catch {
            syncErrorAlert = error.localizedDescription
        }
    }

    private func chooseSyncFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose Sync Folder")
        panel.message = String(localized: "Choose a folder inside iCloud Drive, Dropbox, Syncthing, or another synced drive.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let existingMeta = try FolderSyncEngine.inspectSyncFolder(at: url)
            if let existingMeta, existingMeta.encrypted {
                passphraseSheetConfig = PassphraseSheetConfig(
                    title: String(localized: "Unlock Encrypted Sync Folder"),
                    subtitle: String(localized: "This folder already contains encrypted Inkies stories. Enter the passphrase used on your other device."),
                    requireConfirmation: false,
                    confirmButtonTitle: String(localized: "Unlock & Sync")
                ) { passphrase, saveInKeychain in
                    try syncEngine.savePassphrase(passphrase, storeInKeychain: saveInKeychain)
                    try syncEngine.configureFolder(url, encrypted: true, passphrase: passphrase, context: modelContext)
                }
            } else {
                try syncEngine.configureFolder(url, encrypted: false, passphrase: nil, context: modelContext)
            }
        } catch {
            syncErrorAlert = error.localizedDescription
        }
    }

    private func handleSyncEncryptionToggle(_ enable: Bool) {
        guard !syncEngine.folderPath.isEmpty else { return }
        if enable {
            presentSyncPassphraseSheet(requireConfirmation: true, migrateToEncrypted: true)
        } else {
            confirmingDisableSyncEncryption = true
        }
    }

    private func presentSyncPassphraseSheet(
        requireConfirmation: Bool,
        migrateToEncrypted: Bool = false
    ) {
        passphraseSheetConfig = PassphraseSheetConfig(
            title: requireConfirmation
                ? String(localized: "Sync Encryption Passphrase")
                : String(localized: "Unlock Sync Folder"),
            subtitle: requireConfirmation
                ? String(localized: "Synced files in your folder will be end-to-end encrypted with AES-256-GCM. Use the same passphrase on your other Macs.")
                : String(localized: "Enter the passphrase for this encrypted sync folder."),
            requireConfirmation: requireConfirmation,
            confirmButtonTitle: migrateToEncrypted ? String(localized: "Encrypt & Sync") : String(localized: "Save & Sync")
        ) { passphrase, saveInKeychain in
            try syncEngine.savePassphrase(passphrase, storeInKeychain: saveInKeychain)
            if migrateToEncrypted || requireConfirmation {
                try syncEngine.setEncryptionMode(encrypted: true, passphrase: passphrase, context: modelContext)
            } else {
                try syncEngine.setEnabled(true, context: modelContext)
            }
        }
    }

    private func disableSyncEncryption() {
        do {
            try syncEngine.setEncryptionMode(encrypted: false, passphrase: nil, context: modelContext)
        } catch {
            syncErrorAlert = error.localizedDescription
        }
    }

    private func triggerManualSync() {
        do {
            try syncEngine.syncNow(context: modelContext)
        } catch LibraryError.passphraseRequired {
            presentSyncPassphraseSheet(requireConfirmation: false)
        } catch {
            syncErrorAlert = error.localizedDescription
        }
    }
}
