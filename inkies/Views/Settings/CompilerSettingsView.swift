import AppKit
import SwiftUI

struct CompilerSettingsView: View {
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

    private var selectedMode: Binding<CompilerBackendMode> {
        Binding(
            get: { CompilerBackendMode(rawValue: backendModeRaw) ?? .embeddedJS },
            set: { newMode in
                backendModeRaw = newMode.rawValue
                notifyConfigChanged()
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Picker(String(localized: "Compiler Engine"), selection: selectedMode) {
                    Text(String(localized: "Built-in Compiler (ink-full.js, Recommended)"))
                        .tag(CompilerBackendMode.embeddedJS)
                    Text(String(localized: "Local inklecate Executable"))
                        .tag(CompilerBackendMode.externalInklecate)
                }
                .pickerStyle(.radioGroup)

                if selectedMode.wrappedValue == .embeddedJS {
                    Text(String(localized: "Compiles Ink scripts in-process via JavaScriptCore (inkjs 2.4.1, inkVersion 21) with zero external dependencies."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(String(localized: "Compiler"))
            }

            if selectedMode.wrappedValue == .externalInklecate {
                Section {
                    HStack(spacing: 8) {
                        Text(configuredPath.isEmpty ? String(localized: "Not Selected") : configuredPath)
                            .font(.system(.callout, design: .monospaced))
                            .foregroundStyle(configuredPath.isEmpty ? .secondary : .primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button(String(localized: "Choose..."), action: chooseExecutable)
                    }

                    HStack(spacing: 10) {
                        Button(String(localized: "Auto-Detect"), action: detectCandidates)
                        Button(String(localized: "Test Compiler"), action: runSmokeTest)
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
                                HStack {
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
                            }
                        }
                        .padding(.top, 4)
                    }

                    if case .invalid(let reason) = validationState {
                        Text(reason)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(String(localized: "External inklecate execution is intended for direct distribution builds (GitHub Releases / Homebrew) outside full App Sandbox restrictions."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text(String(localized: "Local inklecate"))
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 340)
        .onAppear {
            configuredPath = CompilerSettingsStorage.externalInklecatePath
            if !configuredPath.isEmpty && selectedMode.wrappedValue == .externalInklecate {
                runSmokeTest()
            }
        }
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
