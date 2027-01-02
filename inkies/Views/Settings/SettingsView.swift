import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppAppearanceController.self) private var appearanceController
    @Environment(LibraryBackupManager.self) private var backupManager
    @Environment(FolderSyncEngine.self) private var syncEngine

    var body: some View {
        TabView {
            GeneralSettingsTab()
                .tabItem {
                    Label(String(localized: "General"), systemImage: "gearshape")
                }

            CompilerSettingsTab()
                .tabItem {
                    Label(String(localized: "Compiler"), systemImage: "cpu")
                }

            LibrarySettingsTab()
                .environment(backupManager)
                .environment(syncEngine)
                .tabItem {
                    Label(String(localized: "Library"), systemImage: "archivebox")
                }
        }
        .frame(width: 580)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - General & Appearance Tab

private struct GeneralSettingsTab: View {
    @Environment(AppAppearanceController.self) private var appearanceController
    @AppStorage("isAutoRenderEnabled") private var isAutoRenderEnabled = true
    @AppStorage("isTagsVisible") private var isTagsVisible = true

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text(String(localized: "Choose how Inkies looks across the editor, syntax highlighting, and interactive story preview."))
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 14) {
                        ForEach(AppTheme.allCases) { theme in
                            AppearanceOptionCard(
                                theme: theme,
                                isSelected: appearanceController.theme == theme
                            ) {
                                appearanceController.theme = theme
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text(String(localized: "Appearance"))
            }

            Section {
                Toggle(isOn: $isAutoRenderEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Live Compilation"))
                        Text(String(localized: "Automatically compile and update the story preview as you type."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $isTagsVisible) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Show Ink Tags in Preview"))
                        Text(String(localized: "Display # metadata tags alongside story paragraphs and choices."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(String(localized: "Editor & Preview"))
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(minHeight: 330)
    }
}

private struct AppearanceOptionCard: View {
    let theme: AppTheme
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                miniWindowPreview
                    .frame(height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor : Color.primary.opacity(0.14),
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    )
                    .shadow(color: .black.opacity(0.08), radius: 3, y: 1)

                HStack(spacing: 4) {
                    Image(systemName: theme.symbolName)
                        .font(.caption)
                    Text(theme.localizedName)
                        .font(.callout.weight(isSelected ? .semibold : .regular))
                }
                .foregroundStyle(isSelected ? Color.accentColor : .primary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var miniWindowPreview: some View {
        switch theme {
        case .light:
            MiniWindowMock(isDark: false)
        case .dark:
            MiniWindowMock(isDark: true)
        case .system:
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    MiniWindowMock(isDark: true)
                    MiniWindowMock(isDark: false)
                        .mask(
                            Rectangle()
                                .frame(width: proxy.size.width / 2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        )
                    Rectangle()
                        .fill(Color.primary.opacity(0.18))
                        .frame(width: 1)
                        .offset(x: proxy.size.width / 2)
                }
            }
        }
    }
}

private struct MiniWindowMock: View {
    let isDark: Bool

    var body: some View {
        let sidebarBg = isDark ? Color(red: 0.14, green: 0.14, blue: 0.16) : Color(red: 0.92, green: 0.92, blue: 0.94)
        let editorBg = isDark ? Color(red: 0.10, green: 0.10, blue: 0.11) : Color.white
        let previewBg = isDark ? Color(red: 0.12, green: 0.12, blue: 0.13) : Color(red: 0.98, green: 0.976, blue: 0.965)
        let lineColor = isDark ? Color.white.opacity(0.45) : Color.black.opacity(0.32)
        let accentLine = isDark ? Color(red: 0.48, green: 0.75, blue: 1.0) : Color(red: 0.0, green: 0.37, blue: 0.80)
        let syntaxGreen = isDark ? Color(red: 0.49, green: 0.90, blue: 0.53) : Color(red: 0.07, green: 0.39, blue: 0.16)

        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 3) {
                    Circle().fill(Color.red.opacity(0.8)).frame(width: 5, height: 5)
                    Circle().fill(Color.yellow.opacity(0.8)).frame(width: 5, height: 5)
                    Circle().fill(Color.green.opacity(0.8)).frame(width: 5, height: 5)
                }
                RoundedRectangle(cornerRadius: 2).fill(accentLine.opacity(0.8)).frame(height: 6).padding(.top, 4)
                RoundedRectangle(cornerRadius: 2).fill(lineColor.opacity(0.5)).frame(width: 24, height: 4)
                RoundedRectangle(cornerRadius: 2).fill(lineColor.opacity(0.4)).frame(width: 20, height: 4)
                Spacer()
            }
            .padding(6)
            .frame(width: 40)
            .background(sidebarBg)

            Divider()

            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(accentLine).frame(width: 34, height: 4)
                RoundedRectangle(cornerRadius: 2).fill(lineColor).frame(width: 48, height: 4)
                RoundedRectangle(cornerRadius: 2).fill(lineColor.opacity(0.7)).frame(width: 40, height: 4)
                RoundedRectangle(cornerRadius: 2).fill(syntaxGreen).frame(width: 30, height: 4)
                Spacer()
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(editorBg)

            Divider()

            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(lineColor).frame(width: 42, height: 4)
                RoundedRectangle(cornerRadius: 2).fill(lineColor.opacity(0.75)).frame(width: 34, height: 4)
                Spacer()
                RoundedRectangle(cornerRadius: 6)
                    .fill(accentLine.opacity(0.20))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(accentLine.opacity(0.6), lineWidth: 0.75)
                    )
                    .frame(width: 34, height: 12)
                    .frame(maxWidth: .infinity)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(previewBg)
        }
    }
}

// MARK: - Compiler Settings Tab

private struct CompilerSettingsTab: View {
    @AppStorage(CompilerSettingsStorage.backendModeKey)
    private var backendModeRaw: String = CompilerBackendMode.embeddedJS.rawValue

    @State private var configuredPath: String = CompilerSettingsStorage.externalInklecatePath
    @State private var detectedCandidates: [String] = []
    @State private var validationState: ValidationState = .idle

    private enum ValidationState: Equatable {
        case idle
        case validating
        case valid(String)
        case invalid(String)
    }

    private var selectedMode: CompilerBackendMode {
        CompilerBackendMode(rawValue: backendModeRaw) ?? .embeddedJS
    }

    var body: some View {
        Form {
            Section {
                engineOptionRow(
                    mode: .embeddedJS,
                    title: String(localized: "Built-in Compiler (ink-full.js)"),
                    badge: String(localized: "Recommended"),
                    subtitle: String(localized: "Compiles in-process via JavaScriptCore (inkjs 2.4.1, inkVersion 21) with zero external dependencies and instant turnaround.")
                )

                engineOptionRow(
                    mode: .externalInklecate,
                    title: String(localized: "Local inklecate Executable"),
                    badge: nil,
                    subtitle: String(localized: "Delegates compilation to a local C# inklecate binary for byte-identical Unity / Unreal pipeline parity.")
                )
            } header: {
                Text(String(localized: "Compilation Engine"))
            }

            if selectedMode == .externalInklecate {
                Section {
                    LabeledContent(String(localized: "Executable Path")) {
                        HStack(spacing: 8) {
                            Text(configuredPath.isEmpty ? String(localized: "Not Selected") : configuredPath)
                                .font(.system(.callout, design: .monospaced))
                                .foregroundStyle(configuredPath.isEmpty ? .secondary : .primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                            Button(String(localized: "Choose..."), action: chooseExecutable)
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            detectCandidates()
                        } label: {
                            Label(String(localized: "Auto-Detect"), systemImage: "magnifyingglass")
                        }

                        Button {
                            runSmokeTest()
                        } label: {
                            Label(String(localized: "Test Compiler"), systemImage: "checkmark.shield")
                        }
                        .disabled(configuredPath.isEmpty || validationState == .validating)

                        Spacer()
                        validationBadge
                    }

                    if !detectedCandidates.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(String(localized: "Detected Local Installations"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)

                            ForEach(detectedCandidates, id: \.self) { candidate in
                                HStack(spacing: 8) {
                                    Image(systemName: "terminal")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(candidate)
                                        .font(.system(.caption, design: .monospaced))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer()
                                    Button(String(localized: "Use")) {
                                        selectCandidate(path: candidate)
                                    }
                                    .controlSize(.small)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                        }
                    }

                    if case .invalid(let reason) = validationState {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                                .font(.caption)
                                .padding(.top, 1)
                            Text(reason)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } header: {
                    Text(String(localized: "Local inklecate"))
                } footer: {
                    Text(String(localized: "External inklecate execution is intended for direct distribution builds (GitHub Releases / Homebrew) outside full App Sandbox restrictions."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(minHeight: selectedMode == .externalInklecate ? 360 : 240)
        .onAppear {
            configuredPath = CompilerSettingsStorage.externalInklecatePath
            if !configuredPath.isEmpty && selectedMode == .externalInklecate {
                runSmokeTest()
            }
        }
    }

    private func engineOptionRow(
        mode: CompilerBackendMode,
        title: String,
        badge: String?,
        subtitle: String
    ) -> some View {
        let isSelected = selectedMode == mode
        return Button {
            backendModeRaw = mode.rawValue
            notifyConfigChanged()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .font(.body)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        if let badge {
                            Text(badge)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.14), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    Text(subtitle)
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

    @ViewBuilder
    private var validationBadge: some View {
        switch validationState {
        case .idle:
            Label(String(localized: "Not Verified"), systemImage: "questionmark.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .validating:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(String(localized: "Testing..."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .valid(let summary):
            Label(String(localized: "Ready (\(summary))"), systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.medium))
                .foregroundStyle(.green)
        case .invalid:
            Label(String(localized: "Unavailable"), systemImage: "xmark.circle.fill")
                .font(.caption.weight(.medium))
                .foregroundStyle(.red)
        }
    }

    private func chooseExecutable() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select inklecate Executable")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true

        guard panel.runModal() == .OK, let url = panel.url else { return }
        CompilerSettingsStorage.saveExternalURL(url)
        configuredPath = url.path
        runSmokeTest()
        notifyConfigChanged()
    }

    private func detectCandidates() {
        detectedCandidates = CompilerSettingsStorage.detectCandidateInklecatePaths()
        if detectedCandidates.isEmpty {
            validationState = .invalid(
                String(localized: "No local inklecate binary was found in standard paths (Homebrew, Inky.app, ~/.local/bin).")
            )
        }
    }

    private func selectCandidate(path: String) {
        let url = URL(fileURLWithPath: path)
        CompilerSettingsStorage.saveExternalURL(url)
        configuredPath = url.path
        runSmokeTest()
        notifyConfigChanged()
    }

    private func runSmokeTest() {
        guard let resolved = CompilerSettingsStorage.resolveExternalURL() else {
            validationState = .invalid(String(localized: "No local inklecate executable is configured."))
            return
        }

        validationState = .validating
        Task {
            let accessing = resolved.isSecurityScoped ? resolved.url.startAccessingSecurityScopedResource() : false
            defer {
                if accessing {
                    resolved.url.stopAccessingSecurityScopedResource()
                }
            }

            let result = await ExternalInklecateBackend.validateExecutable(at: resolved.url)
            switch result {
            case .success(let summary):
                validationState = .valid(summary)
                notifyConfigChanged()
            case .failure(let error):
                validationState = .invalid(error.localizedDescription)
            }
        }
    }

    private func notifyConfigChanged() {
        Task {
            await InkCompiler.shared.clearCache()
            NotificationCenter.default.post(name: .inkiesCompilerConfigChanged, object: nil)
        }
    }
}
