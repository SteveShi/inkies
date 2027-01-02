import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Library Export Sheet

struct LibraryExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let items: [Item]

    @State private var selectedFormat: LibraryExportFormat = .plainFolder
    @State private var passphrase = ""
    @State private var confirmPassphrase = ""
    @State private var isExporting = false
    @State private var errorMessage: String?
    @State private var successMessage: String?

    private var canExport: Bool {
        guard !items.isEmpty, !isExporting else { return false }
        if selectedFormat == .encryptedVault {
            return !passphrase.isEmpty && passphrase == confirmPassphrase
        }
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: selectedFormat.symbolName)
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Export Library"))
                        .font(.headline)
                    Text(String(localized: "\(items.count) stories will be included in this export."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(18)

            Divider()

            Form {
                Section {
                    ForEach(LibraryExportFormat.allCases) { format in
                        formatOptionRow(format)
                    }
                } header: {
                    Text(String(localized: "Export Format"))
                }

                if selectedFormat == .encryptedVault {
                    Section {
                        SecureField(String(localized: "Passphrase"), text: $passphrase)
                        SecureField(String(localized: "Confirm Passphrase"), text: $confirmPassphrase)

                        if !confirmPassphrase.isEmpty && passphrase != confirmPassphrase {
                            Label(
                                String(localized: "Passphrases do not match."),
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(.red)
                        }
                    } header: {
                        Text(String(localized: "Encryption"))
                    } footer: {
                        Text(String(localized: "Encrypted with AES-256-GCM and PBKDF2-SHA256. Passphrases cannot be recovered if forgotten."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                if let successMessage {
                    Section {
                        Label(successMessage, systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            Divider()

            HStack {
                Button(String(localized: "Cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(String(localized: "Export...")) {
                    performExport()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canExport)
            }
            .padding(16)
        }
        .frame(width: 470)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func formatOptionRow(_ format: LibraryExportFormat) -> some View {
        let isSelected = selectedFormat == format
        return Button {
            selectedFormat = format
            errorMessage = nil
            successMessage = nil
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(format.localizedTitle)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(format.localizedSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func performExport() {
        errorMessage = nil
        successMessage = nil

        let dateStamp = Self.exportDateStamp()
        let snapshot = LibraryArchiveService.makeSnapshot(from: items)

        switch selectedFormat {
        case .plainFolder:
            let panel = NSOpenPanel()
            panel.title = String(localized: "Choose Export Folder")
            panel.prompt = String(localized: "Export Here")
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false

            guard panel.runModal() == .OK, let parentURL = panel.url else { return }
            let targetDir = parentURL.appendingPathComponent("Inkies-Library-\(dateStamp)", isDirectory: true)
            do {
                isExporting = true
                defer { isExporting = false }
                try LibraryArchiveService.exportPlainFolder(snapshot: snapshot, to: targetDir)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }

        case .backupArchive, .encryptedVault:
            let panel = NSSavePanel()
            panel.title = String(localized: "Export Library Archive")
            panel.canCreateDirectories = true
            panel.allowedContentTypes = [selectedFormat == .encryptedVault ? .inkiesVault : .inkiesBackup]
            panel.nameFieldStringValue = "Inkies-Library-\(dateStamp).\(selectedFormat.defaultFileExtension)"

            guard panel.runModal() == .OK, let destinationURL = panel.url else { return }
            do {
                isExporting = true
                defer { isExporting = false }
                if selectedFormat == .encryptedVault {
                    try LibraryArchiveService.exportEncryptedVault(
                        snapshot: snapshot,
                        passphrase: passphrase,
                        to: destinationURL
                    )
                } else {
                    try LibraryArchiveService.exportBackupArchive(snapshot: snapshot, to: destinationURL)
                }
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private static func exportDateStamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}

// MARK: - Library Import Sheet

struct LibraryImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(LibraryBackupManager.self) private var backupManager
    @Environment(FolderSyncEngine.self) private var syncEngine

    let inspection: LibraryImportInspection
    var onCompleted: (() -> Void)?

    @State private var passphrase = ""
    @State private var loadedSnapshot: LibrarySnapshot?
    @State private var strategy: LibraryImportStrategy = .smartMerge
    @State private var errorMessage: String?
    @State private var importResult: LibraryImportResult?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: sourceSymbol)
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Import into Library"))
                        .font(.headline)
                    Text(inspection.url.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
            }
            .padding(18)

            Divider()

            Form {
                if let importResult {
                    resultSection(importResult)
                } else if let loadedSnapshot {
                    Section {
                        LabeledContent(String(localized: "Source Type"), value: sourceDescription)
                        LabeledContent(String(localized: "Stories Found"), value: "\(loadedSnapshot.documents.count)")
                    } header: {
                        Text(String(localized: "Archive Summary"))
                    }

                    Section {
                        ForEach(LibraryImportStrategy.allCases) { option in
                            strategyRow(option)
                        }
                    } header: {
                        Text(String(localized: "Import Mode"))
                    } footer: {
                        if strategy == .replaceAll {
                            Text(String(localized: "A local safety backup will be created automatically before replacing your current library."))
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                } else if inspection.requiresPassphrase {
                    Section {
                        SecureField(String(localized: "Passphrase"), text: $passphrase)
                        HStack {
                            Spacer()
                            Button(String(localized: "Unlock Archive")) {
                                unlockAndLoad()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(passphrase.isEmpty)
                        }
                    } header: {
                        Text(String(localized: "Encrypted Vault"))
                    } footer: {
                        Text(String(localized: "Enter the passphrase used when this vault was exported."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            Divider()

            HStack {
                if importResult != nil {
                    Spacer()
                    Button(String(localized: "Done")) {
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(String(localized: "Cancel")) {
                        dismiss()
                    }
                    .keyboardShortcut(.cancelAction)

                    Spacer()

                    if loadedSnapshot != nil {
                        Button(String(localized: "Import")) {
                            applyImport()
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            if !inspection.requiresPassphrase {
                loadUnencrypted()
            }
        }
    }

    @ViewBuilder
    private func resultSection(_ result: LibraryImportResult) -> some View {
        Section {
            Label(String(localized: "Import completed successfully."), systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            LabeledContent(String(localized: "Added"), value: "\(result.addedCount)")
            if result.conflictCopyCount > 0 {
                LabeledContent(String(localized: "Conflict Copies Created"), value: "\(result.conflictCopyCount)")
            }
            if result.skippedUnchangedCount > 0 {
                LabeledContent(String(localized: "Skipped Unchanged"), value: "\(result.skippedUnchangedCount)")
            }
        } header: {
            Text(String(localized: "Import Summary"))
        }

        if !result.includeWarnings.isEmpty {
            Section {
                ForEach(result.includeWarnings, id: \.self) { warning in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.caption)
                            .padding(.top, 2)
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(String(localized: "INCLUDE Notices"))
            }
        }
    }

    private func strategyRow(_ option: LibraryImportStrategy) -> some View {
        let isSelected = strategy == option
        return Button {
            strategy = option
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.localizedTitle)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(option.localizedSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var sourceSymbol: String {
        switch inspection.kind {
        case .plainFolder: return "folder"
        case .backupArchive: return "shippingbox"
        case .encryptedVault: return "lock.doc"
        }
    }

    private var sourceDescription: String {
        switch inspection.kind {
        case .plainFolder(let count):
            return String(localized: "Plain .ink Folder (\(count) files)")
        case .backupArchive:
            return String(localized: "Backup Archive (.inkiesbackup)")
        case .encryptedVault:
            return String(localized: "Encrypted Vault (.inkiesvault)")
        }
    }

    private func loadUnencrypted() {
        errorMessage = nil
        let accessing = inspection.url.startAccessingSecurityScopedResource()
        defer { if accessing { inspection.url.stopAccessingSecurityScopedResource() } }

        do {
            loadedSnapshot = try LibraryArchiveService.loadSnapshot(from: inspection.url, passphrase: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func unlockAndLoad() {
        errorMessage = nil
        let accessing = inspection.url.startAccessingSecurityScopedResource()
        defer { if accessing { inspection.url.stopAccessingSecurityScopedResource() } }

        do {
            loadedSnapshot = try LibraryArchiveService.loadSnapshot(from: inspection.url, passphrase: passphrase)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applyImport() {
        guard let loadedSnapshot else { return }
        errorMessage = nil
        do {
            let result = try LibraryArchiveService.applyImport(
                snapshot: loadedSnapshot,
                strategy: strategy,
                in: modelContext,
                preReplaceBackup: {
                    _ = try backupManager.performBackup(context: modelContext, force: true, reason: .safety)
                }
            )
            importResult = result
            syncEngine.scheduleLocalChangeSync()
            onCompleted?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Reusable Passphrase Sheet

struct PassphraseSetupSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let subtitle: String
    let requireConfirmation: Bool
    let showKeychainOption: Bool
    let confirmButtonTitle: String
    let onSubmit: (String, Bool) throws -> Void

    @State private var passphrase = ""
    @State private var confirmPassphrase = ""
    @State private var saveInKeychain = true
    @State private var errorMessage: String?

    private var canSubmit: Bool {
        guard !passphrase.isEmpty else { return false }
        if requireConfirmation {
            return passphrase == confirmPassphrase
        }
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)

            Divider()

            Form {
                Section {
                    SecureField(String(localized: "Passphrase"), text: $passphrase)
                    if requireConfirmation {
                        SecureField(String(localized: "Confirm Passphrase"), text: $confirmPassphrase)
                        if !confirmPassphrase.isEmpty && passphrase != confirmPassphrase {
                            Label(
                                String(localized: "Passphrases do not match."),
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(.red)
                        }
                    }

                    if showKeychainOption {
                        Toggle(String(localized: "Save passphrase in macOS Keychain"), isOn: $saveInKeychain)
                    }
                } footer: {
                    Text(String(localized: "Forgotten passphrases cannot be recovered. Keep a copy in your password manager."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            Divider()

            HStack {
                Button(String(localized: "Cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(confirmButtonTitle) {
                    do {
                        try onSubmit(passphrase, saveInKeychain)
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSubmit)
            }
            .padding(16)
        }
        .frame(width: 410)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Open Panel Helper

@MainActor
enum LibraryImportPanelPresenter {
    static func pickImportSource() -> LibraryImportInspection? {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Library Export or .ink Folder")
        panel.prompt = String(localized: "Select")
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.folder, .inkiesBackup, .inkiesVault, .json]

        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return try? LibraryArchiveService.inspectImportSource(at: url)
    }
}
